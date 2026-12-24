// UpdateFeed.mm — the update feed: fetch, parse, compare (Phase 103).
// See UpdateFeed.h for the wingup mapping (getUpdateInfo,
// wingup/src/winmain.cpp:1119-1198, and GupDownloadInfo,
// wingup/src/xmlTools.cpp:190-240).
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "UpdateFeed.h"

#include <Foundation/Foundation.h>

#include <vector>

namespace nppupdaterhelper
{

FeedInfo fetchFeedInfo(const std::string &infoUrl, const std::string &currentVersion,
                       const std::string &softwareName)
{
	FeedInfo info;

	if (infoUrl.empty())
	{
		info.error = "no update feed URL";
		return info;
	}

	// winmain.cpp:1133-1137 — the URL shape, kept verbatim: the feed answers
	// for the version the app reports, and this port's feed (the GitHub
	// releases API) answers the same document for any query string, so the
	// parameter stays part of the contract even while nothing reads it.
	std::string full = infoUrl;
	full += "?version=";
	full += currentVersion;

	// winmain.cpp:1160-1174 — the user-agent shape: "<SoftwareName>/<version>
	// (TextoryxUpdater/<version>)". The helper reports the app's version it
	// was handed, which is the same number the tag comparison runs on.
	NSString *ua = [NSString stringWithFormat:@"%s/%s (TextoryxUpdater/%s)",
	                                     softwareName.c_str(), currentVersion.c_str(),
	                                     currentVersion.c_str()];

	// A synchronous GET on the helper's own thread: wingup's cURL call is one
	// (winmain.cpp:1186), the helper has no other work while it runs, and the
	// 30-second ceiling turns the reference's hang into its own error answer.
	__block NSData *body = nil;
	__block NSError *transportError = nil;
	__block long statusCode = 0;
	dispatch_semaphore_t done = dispatch_semaphore_create(0);

	NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration defaultSessionConfiguration];
	cfg.timeoutIntervalForRequest = 30;
	cfg.timeoutIntervalForResource = 30;
	NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];

	NSMutableURLRequest *request =
		[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@(full.c_str())]];
	[request setValue:ua forHTTPHeaderField:@"User-Agent"];

	[[session dataTaskWithRequest:request
	              completionHandler:^(NSData *data, NSURLResponse *response, NSError *error)
	 {
		 body = data;
		 transportError = error;
		 if ([response isKindOfClass:[NSHTTPURLResponse class]])
			 statusCode = [(NSHTTPURLResponse *)response statusCode];
		 dispatch_semaphore_signal(done);
	 }] resume];

	dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 35 * NSEC_PER_SEC));
	[session finishTasksAndInvalidate];

	if (transportError != nil)
	{
		// winmain.cpp:1191-1196 — the failure answer: the reference shows the
		// transport's own error text in a box titled "curl error" when not
		// silent, and returns false either way. Tier-2: the box keeps the
		// shape — the underlying error — and the title names this port's
		// transport rather than a library it does not use.
		info.error = std::string([transportError.localizedDescription UTF8String] ?: "network error");
		return info;
	}
	if (statusCode != 200)
	{
		info.error = "the feed answered HTTP " + std::to_string(statusCode);
		return info;
	}
	if (body == nil)
	{
		info.error = "the feed answered with no body";
		return info;
	}

	// The GitHub releases/latest document: tag_name + assets[]. The reference
	// parses "<GUP><NeedToBeUpdated>…" (xmlTools.cpp:200-215) — there the
	// server decided, here the client does, on the tag below.
	NSError *jsonError = nil;
	id root = [NSJSONSerialization JSONObjectWithData:body options:0 error:&jsonError];
	if (jsonError != nil || ![root isKindOfClass:[NSDictionary class]])
	{
		info.error = "the feed is not the expected JSON";
		return info;
	}
	NSDictionary *doc = (NSDictionary *)root;

	NSString *tag = doc[@"tag_name"];
	if (![tag isKindOfClass:[NSString class]] || tag.length == 0)
	{
		info.error = "the release carries no tag_name";
		return info;
	}

	// The tag's "v" prefix is the repository's tagging convention, not part of
	// the version: v1.0.4 reads as 1.0.4, the shape the -v value carries.
	std::string available(tag.UTF8String);
	if (!available.empty() && available[0] == 'v')
		available.erase(0, 1);

	// The portable zip is the in-place update package (the portable bundle's
	// counterpart, docs/RELEASE_NOTES.md): it carries the whole .app, which is
	// what the install road replaces the running bundle with. A release without
	// one has no in-place road, and answers like the reference's "no update".
	NSArray *assets = doc[@"assets"];
	NSDictionary *chosen = nil;
	if ([assets isKindOfClass:[NSArray class]])
	{
		for (id asset in assets)
		{
			if (![asset isKindOfClass:[NSDictionary class]])
				continue;
			NSDictionary *a = (NSDictionary *)asset;
			NSString *name = a[@"name"];
			if ([name isKindOfClass:[NSString class]] &&
			    [name hasSuffix:@".portable.arm64.zip"])
			{
				chosen = a;
				break;
			}
		}
	}
	if (chosen == nil)
	{
		info.fetched = true;
		info.needUpdate = false;
		info.error = "the release carries no portable arm64 zip to update in place from";
		return info;
	}

	NSString *url = chosen[@"browser_download_url"];
	NSString *digest = chosen[@"digest"];
	if (![url isKindOfClass:[NSString class]] || url.length == 0)
	{
		info.error = "the chosen asset carries no download URL";
		return info;
	}

	info.fetched = true;
	info.version = available;
	info.downloadUrl = std::string([url UTF8String]);
	if ([digest isKindOfClass:[NSString class]])
		info.digest = std::string([digest UTF8String]);   // "sha256:<hex>"
	info.needUpdate = compareVersions(available, currentVersion);
	return info;
}

bool compareVersions(const std::string &available, const std::string &current)
{
	// The reference's comparison lives server-side (getDownloadUrl.php answers
	// NeedToBeUpdated for the version it is handed); the port performs the same
	// walk client-side: dotted components, numeric where both sides are
	// numeric, the first differing component decides. 1.0.10 > 1.0.9 falls out
	// of the numeric walk, which a lexicographic one would reverse.
	auto split = [](const std::string &v, std::vector<std::string> &out)
	{
		size_t start = 0;
		while (true)
		{
			size_t dot = v.find('.', start);
			if (dot == std::string::npos)
			{
				out.push_back(v.substr(start));
				break;
			}
			out.push_back(v.substr(start, dot - start));
			start = dot + 1;
		}
	};

	std::vector<std::string> a, c;
	split(available, a);
	split(current, c);

	size_t n = a.size() < c.size() ? a.size() : c.size();
	for (size_t i = 0; i < n; ++i)
	{
		const bool aNum = !a[i].empty() && a[i].find_first_not_of("0123456789") == std::string::npos;
		const bool cNum = !c[i].empty() && c[i].find_first_not_of("0123456789") == std::string::npos;
		if (aNum && cNum)
		{
			const long long av = strtoll(a[i].c_str(), nullptr, 10);
			const long long cv = strtoll(c[i].c_str(), nullptr, 10);
			if (av != cv)
				return av > cv;
		}
		else if (a[i] != c[i])
			return a[i] > c[i];
	}
	// Equal up to the shorter one's length: the longer one wins only when it
	// carries a further component that is not zero (1.0.3.1 > 1.0.3).
	if (a.size() > c.size())
	{
		for (size_t i = n; i < a.size(); ++i)
			if (a[i] != "0")
				return true;
	}
	return false;
}

} // namespace nppupdaterhelper
