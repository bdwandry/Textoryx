// NppUrlScanner.cpp — the clickable-link URL scanner (Phase 58).
// Notepad_plus.cpp:3325-3672, verbatim (the InternetCrackUrl hop of isUrl is
// the documented nppInternetCrackUrlApprox, see NppUrlScanner.h).
#include "NppUrlScanner.h"

#include "NppBaseTypes.h"   // _wcsnicmp (the MSVC wcsnicmp the reference uses)
#include "Parameters.h"     // NppGUI::_uriSchemes (isUrlSchemeSupported)

#include <cstring>

bool nppIsUrlSchemeStartChar(wchar_t const c)
{
	return ((c >= L'A') && (c <= L'Z'))
		|| ((c >= L'a') && (c <= L'z'));
}

bool nppIsUrlSchemeDelimiter(wchar_t const c) // characters allowed immedeately before scheme
{
	return   ! (((c >= L'0') && (c <= L'9'))
		 || ((c >= L'A') && (c <= L'Z'))
		 || ((c >= L'a') && (c <= L'z'))
		 ||  (c == L'_'));
}

// Checks URL character if it is a part of text or a special symbol
// If the character is a part of regular text:
// - True is returned
// - Regular text is a fundamental alphanumeric which is regularly a part of the common text of the URL, and not a part of queries, http requests etc
// If the character is a whitespace, unicode equivalent of whitespace, or a special character used in URL queries (for example http queries, requests)
// - False is returned
bool nppIsUrlTextChar(wchar_t const c)
{
	if (c <= L' ') return false;

	// Checks for unicode whitespace equivalents (ex: whitespace in different languages, mathematical or other contexts)
	switch (c)
	{
		case L'\u0020':		// space
		case L'\u00A0':		// non breaking space
		case L'\u2002':		// en space
		case L'\u2003':		// em space
		case L'\u3000':		// ideographic space (east asian languages)
		case L'\u2004':		// three-per-em
		case L'\u2005':		// four-per-em
		case L'\u2006':		// six-per-em
		case L'\u2007':		// figure space
		case L'\u2008':		// punctuation space
		case L'\u2009':		// thin space
		case L'\u200A':		// hair space
		case L'\u200B':		// zero width space
		case L'\u202F':		// narrow non breaking space
		case L'\u205F':		// medium mathematical space
		case L'\uFEFF':		// zero width non breaking space (byte order mark)
			return false;
	}

	// Checks for special characters
	switch (c)
	{
		case L'"':
		case L'#':
		case L'<':
		case L'>':
		case L'{':
		case L'}':
		case L'?':
		case L'\u007F':
			return false;
	}

	return true;
}

bool nppIsUrlQueryDelimiter(wchar_t const c)
{
	switch (c)
	{
		case L'&':
		case L'+':
		case L'=':
		case L';':
			return true;
	}
	return false;
}

bool nppIsUrlSchemeSupported(const wchar_t *url, int remainingLength)
{
	std::wstring const mySchemes = L"ftp:// http:// https:// mailto: file:// "
		                           + (NppParameters::getInstance()).getNppGUI()._uriSchemes + L" ";
	const wchar_t *p = mySchemes.c_str();
	while (*p)
	{
		int i = 0;
		while (p [i] && (p [i] != L' ')) i++;
		if (i == 0) return false;
		if (i <= remainingLength && _wcsnicmp(url, p, static_cast<size_t>(i)) == 0) return true;
		p += i;
		while (*p == L' ') p++;
	}
	return false;
}

// scanToUrlStart searches for a possible URL in <text>.
// If a possible URL is found, then:
// - True is returned.
// - The number of characters between <text[start]> and the beginning of the URL candidate is stored in <distance>.
// - The length of the URL scheme is stored in <schemeLength>.
// If no URL is found, then:
// - False is returned.
// - The number of characters between <text[start]> and the end of text is stored in <distance>.
bool nppScanToUrlStart(const wchar_t *text, int textLen, int start, int* distance, int* schemeLength)
{
	int p = start;
	int p0 = 0;
	enum {sUnknown, sScheme} s = sUnknown;
	while (p < textLen)
	{
		switch (s)
		{
			case sUnknown:
				if (nppIsUrlSchemeStartChar(text [p]) && ((p == 0) || nppIsUrlSchemeDelimiter(text [p - 1])))
				{
					p0 = p;
					s = sScheme;
				}
				break;

			case sScheme:
				if (text [p] == L':' && nppIsUrlSchemeSupported(text + p0, textLen - p0))
				{
					*distance = p0 - start;
					*schemeLength = p - p0 + 1;
					return true;
				}
				if (!nppIsUrlSchemeStartChar(text [p]))
					s = sUnknown;
				break;
		}
		p++;
	}
	*schemeLength = 0;
	*distance = p - start;
	return false;
}

// scanToUrlEnd searches the end of an URL, coarsly parsing its main parts HostAndPath, Query and Fragment.
//
// In the query part, a simple pattern is enforced, to avoid that everything goes through as a query.
// The pattern is kept simple, since there seem to be many different forms of queries used in the world.
// The objective here is not to detect whether or not a query is malformed. The objective is, to let through
// most of the real world's queries, and to sort out what is certainly not a query.
//
// The approach is:
// - A query begins with '?', followed by any number of values,
//   which are separated by a single delimiter character '&', '+', '=' or ';'.
// - Each value may be enclosed in single or double quotes.
//
// The query pattern going through looks like this:
// - ?abc;def;fgh="i j k"&'l m n'+opq
//
void nppScanToUrlEnd(const wchar_t *text, int textLen, int start, int* distance)
{
	int p = start;
	wchar_t q = 0;
	enum {sHostAndPath, sQuery, sQueryAfterDelimiter, sQueryQuotes, sQueryAfterQuotes, sFragment} s = sHostAndPath;
	while (p < textLen)
	{
		switch (s)
		{
			case sHostAndPath:
				if (text [p] == L'?')
					s = sQuery;
				else if (text [p] == L'#')
					s = sFragment;
				else if (!nppIsUrlTextChar (text [p]))
				{
					*distance = p - start;
					return;
				}
				break;

			case sQuery:
				if (text [p] == L'#')
					s = sFragment;
				else if (nppIsUrlQueryDelimiter (text [p]))
					s = sQueryAfterDelimiter;
				else if (!nppIsUrlTextChar(text [p]))
				{
					*distance = p - start;
					return;
				}
				break;

			case sQueryAfterDelimiter:
				if ((text [p] == L'\'') || (text [p] == L'"') || (text [p] == L'`'))
				{
					q = text [p];
					s = sQueryQuotes;
				}
				else if (text [p] == L'(')
				{
					q = L')';
					s = sQueryQuotes;
				}
				else if (text [p] == L'[')
				{
					q = L']';
					s = sQueryQuotes;
				}
				else if (text [p] == L'{')
				{
					q = L'}';
					s = sQueryQuotes;
				}
				else if (nppIsUrlTextChar(text [p]))
					s = sQuery;
				else
				{
					*distance = p - start;
					return;
				}
				break;

			case sQueryQuotes:
				if (text [p] < L' ')
				{
					*distance = p - start;
					return;
				}
				if (text [p] == q)
					s = sQueryAfterQuotes;
				break;

			case sQueryAfterQuotes:
				if (nppIsUrlQueryDelimiter (text [p]))
					s = sQueryAfterDelimiter;
				else
				{
					*distance = p - start;
					return;
				}
				break;

			case sFragment:
				if (text [p] != L'?' && !nppIsUrlTextChar(text [p]))
				{
					*distance = p - start;
					return;
				}
				break;
		}
		p++;
	}
	*distance = p - start;
}

// removeUnwantedTrailingCharFromEnclosedUrl removes a single unwanted trailing character from a URL if the URL is enclosed by a pair of characters.
void nppRemoveUnwantedTrailingCharFromEnclosedUrl(int start, wchar_t const * text, int * length)
{
	// Check if URL is enclosed in apostrophes.
	if (start > 0 && text [start - 1] == L'\'' && text [start + *length - 1] == L'\'')
		*length -= 1;

	// Check if URL is enclosed in grave accents.
	if (start > 0 && text [start - 1] == L'`' && text [start + *length - 1] == L'`')
		*length -= 1;
}

// removeUnwantedTrailingCharFromUrl removes a single unwanted trailing character from an URL.
// It has to be called repeatedly, until it returns false, meaning that all unwanted characters are gone.
bool nppRemoveUnwantedTrailingCharFromUrl (wchar_t const *text, int* length)
{
	int l = *length - 1;
	if (l <= 0) return false;
	{ // remove unwanted single characters
		const wchar_t *singleChars = L".,:;?!#";
		for (int i = 0; singleChars [i]; i++)
			if (text [l] == singleChars [i])
			{
				*length = l;
				return true;
			}
	}
	{ // remove unwanted closing parenthesis
		const wchar_t *closingParenthesis = L")]";
		const wchar_t *openingParenthesis = L"([";
		for (int i = 0; closingParenthesis [i]; i++)
			if (text [l] == closingParenthesis [i])
			{
				int count = 0;
				for (int j = l - 1; j >= 0; j--)
				{
					if (text [j] == closingParenthesis [i])
						count++;
					if (text[j] == openingParenthesis[i])
					{
						if (count > 0)
							count--;
						else
							return false;
					}
				}
				if (count != 0)
					return false;
				*length = l;
				return true;
			}
	}
	return false;
}

// The InternetCrackUrl(url, len, 0, &components) gate, approximated — the
// header documents the modeled decision table. The URL spans url[0..len).
bool nppInternetCrackUrlApprox(const wchar_t* url, int len)
{
	if (len <= 0)
		return false;

	// scheme ':' rest — the scanner guarantees the ':' exists, but the gate
	// models it (CrackUrl's ERROR_WINHTTP_UNRECOGNIZED_SCHEME without one).
	int schemeEnd = -1;
	for (int i = 0; i < len; ++i)
	{
		if (url [i] == L':')
		{
			schemeEnd = i;
			break;
		}
	}
	if (schemeEnd <= 0)
		return false;	// empty scheme (or none) — CrackUrl fails

	int p = schemeEnd + 1;
	const bool hasDoubleSlash = (p + 1 < len) && url [p] == L'/' && url [p + 1] == L'/';
	if (!hasDoubleSlash)
	{
		// Hostless form (mailto:/news:/skype: ...): the rest must be non-empty.
		return p < len;
	}
	p += 2;

	// Host: up to the first '/', '?' or '#' (or the span end).
	int hostEnd = p;
	while (hostEnd < len && url [hostEnd] != L'/' && url [hostEnd] != L'?' && url [hostEnd] != L'#')
		hostEnd++;

	// Optional userinfo — only the part after the last '@' is the host.
	int hostStart = p;
	for (int i = p; i < hostEnd; ++i)
		if (url [i] == L'@')
			hostStart = i + 1;

	if (hostStart >= hostEnd)
		return false;	// "scheme://" with an empty host — CrackUrl fails

	// Optional ":port" tail — digits only (an empty port parses as the
	// default port, the parse_port semantics).
	int h = hostEnd;
	if (h > hostStart && url [h - 1] == L':')
		return false;	// "scheme://host:" — no digits after the colon
	for (int i = hostStart; i < hostEnd; ++i)
	{
		if (url [i] == L':')
		{
			if (i == hostStart)
				return false;	// "scheme://:80/p" — empty host before the port
			for (int d = i + 1; d < hostEnd; ++d)
				if (url [d] < L'0' || url [d] > L'9')
					return false;	// non-numeric port
			break;
		}
	}

	// The path/query/fragment tail: the scanner's state machine has already
	// cut it at the first character CrackUrl would reject.
	return true;
}

// isUrl checks, whether there is a valid URL at <text [start]>.
// If yes:
// - True is returned.
// - The length of the URL is stored in <segmentLen>.
// If no:
// - False is returned.
// - The number of characters between <text[start]> and the next URL is stored in <segementLen>.
// - If no URL is found at all, then the number of characters between <text[start]> and the end of text is stored in <segmentLen>.
bool nppIsUrl(const wchar_t * text, int textLen, int start, int* segmentLen)
{
	int dist = 0, schemeLen = 0;
	if (nppScanToUrlStart(text, textLen, start, & dist, & schemeLen))
	{
		if (dist)
		{
			*segmentLen = dist;
			return false;
		}
		int len = 0;
		nppScanToUrlEnd (text, textLen, start + schemeLen, & len);
		if (len)
		{
			len += schemeLen;
			if (nppInternetCrackUrlApprox(& text [start], len))
			{
				nppRemoveUnwantedTrailingCharFromEnclosedUrl(start, & text [0], & len);

				while (nppRemoveUnwantedTrailingCharFromUrl (& text [start], & len));
				*segmentLen = len;
				return true;
			}
			else // to avoid potentially catastrophic backtracking, skip the entire text that looked like a URL
			{
				*segmentLen = len;
				return false;
			}
		}
		len = 1;
		int lMax = textLen - start;
		while (nppIsUrlSchemeStartChar(text[start+len]) && (len < lMax)) len++;
		*segmentLen = len;
		return false;
	}
	*segmentLen = dist;
	return false;
}
