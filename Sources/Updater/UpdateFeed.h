// UpdateFeed.h — the update feed: fetch, parse, compare (Phase 103).
//
// wingup's counterpart is getUpdateInfo (wingup/src/winmain.cpp:1119-1198, one
// cURL GET of "<infoUrl>?version=<current>") plus GupDownloadInfo
// (xmlTools.cpp:190-240, the "<GUP><NeedToBeUpdated>…" answer). The reference
// does its version comparison server-side — getDownloadUrl.php answers
// NeedToBeUpdated yes/no — and this port's feed is the GitHub releases API of
// this repository, which answers for every product at once, so the comparison
// moves client-side into compareVersions() below (the same numeric-component
// walk the reference's server performs, applied to the tag and the -v value).
//
// The answer shape the helper works from (FeedInfo):
//   needUpdate      the feed's NeedToBeUpdated, here the comparison's answer
//   version         the newest release's version (tag_name, "v" stripped)
//   downloadUrl     the asset's browser_download_url (the portable zip)
//   digest          the asset's "sha256:…" digest when the API carries one
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

namespace nppupdaterhelper
{

struct FeedInfo
{
	bool fetched = false;      // the GET answered at all
	bool needUpdate = false;   // the answer: a release newer than -v exists
	std::string version;       // the release's version, "v" stripped
	std::string downloadUrl;   // the portable zip's browser_download_url
	std::string digest;        // "sha256:<hex>" when the API carries one, else empty
	std::string error;         // the failure text for the log / the error box
};

// wingup winmain.cpp:1131-1152's URL shape — infoUrl plus "?version=" plus the
// current version — kept verbatim even though this feed ignores the query
// (the GitHub API answers the same document for any query string): the
// parameter line the app hands out is the reference's, and a feed that ever
// grows a version parameter again finds the helper already asking with it.
// The GET carries wingup's user-agent shape (SoftwareName/version
// (TextoryxUpdater/version), winmain.cpp:1160-1174) and a 30-second ceiling:
// the reference sets no CURLOPT_TIMEOUT and a dead feed hangs the helper for
// as long as the TCP stack cares, which is a defect rather than a behaviour —
// a timeout turns the hang into the reference's own "curl error" answer.
FeedInfo fetchFeedInfo(const std::string &infoUrl, const std::string &currentVersion,
                       const std::string &softwareName);

// The client-side half of the reference's server comparison: dotted numeric
// components, compared numerically component by component (so 1.0.10 answers
// newer than 1.0.9, which a string walk would get backwards), shorter version
// padded with zeros, non-numeric components falling back to a string compare
// of the pair that differs. Answers whether `available` is newer than
// `current` — the "v" prefix wingup's tags carry is stripped by the caller.
bool compareVersions(const std::string &available, const std::string &current);

} // namespace nppupdaterhelper
