// NppSelfTest.cpp — verifies the Phase-4 ported base utilities at runtime.
//
// Every check exercises the *ported* code paths (copied Windows logic), not
// re-implementations: Utf8.h classification, Utf8_16 converters (Scott Kirkwood /
// Jens Lorenz logic, copied verbatim except documented platform adaptations),
// POSIX_IO_File (Tier-3 port), BOM/encoding detection (incl. the ported
// IsTextUnicode statistics heuristic), and the keys/menuCmdID data model.
#include "NppSelfTest.h"

#include <cstdio>
#include <cstring>
#include <fstream>
#include <string>
#include <tuple>
#include <utility>
#include <vector>
#include <unistd.h>

#include "Utf8.h"
#include "Utf8_16.h"
#include "NppConstants.h"
#include "NppDpiManager.h"
#include "keys.h"
#include "menuCmdID.h"
// Phase 19 (encoding + load-path helpers):
#include "Scintilla.h"             // SC_CP_UTF8
#include "EncodingMapper.h"
#include "WcharMbcsConvertor.h"
#include "NppCommon.h"             // nppGetFullPathName, nppIsUnsupportedFileName
// Phase 58 (URL scanner + Date value type):
#include "NppUrlScanner.h"
#include "Parameters.h"            // NppGUI::_uriSchemes, Date
// Phase 59 (print header/footer variable expansion):
#include "NppInternalVars.h"
// Phase 60 (the Run dialog's command pipeline):
#include "NppRunCommand.h"
// Phase 61 (the localization engine — NativeLangSpeaker + LocalizationSwitcher):
#include "NppLocalization.h"

namespace NppCore
{
	namespace
	{
		struct Checker
		{
			SelfTestResult r;

			void check(bool cond, const char *what)
			{
				if (cond)
					++r.passed;
				else
				{
					++r.failed;
					r.report += std::string("  FAIL: ") + what + "\n";
				}
			}
		};

		std::string tempPath(const char *tag)
		{
			return "/tmp/npp-selftest-" + std::to_string(getpid()) + "-" + tag + ".txt";
		}

		std::wstring widen(const std::string &s)
		{
			return std::wstring(s.begin(), s.end()); // ASCII temp paths only
		}

		std::string slurp(const std::string &path)
		{
			std::ifstream f(path, std::ios::binary);
			return std::string((std::istreambuf_iterator<char>(f)), std::istreambuf_iterator<char>());
		}
	}

	SelfTestResult selfTest()
	{
		Checker c;

		// ---- Utf8.h (copied verbatim from Windows reference) --------------
		c.check(Utf8::isSingleByte('A'), "Utf8::isSingleByte('A')");
		c.check(!Utf8::isSingleByte(0xC3), "!isSingleByte(0xC3)");
		c.check(Utf8::isFirstOfMultibyte(0xC3) && !Utf8::isFirstOfMultibyte(0xC0)
			&& !Utf8::isFirstOfMultibyte(0xF5), "Utf8::isFirstOfMultibyte boundaries");
		c.check(Utf8::isContinuation(0xA9) && !Utf8::isContinuation('A'), "Utf8::isContinuation");
		c.check(Utf8::continuationBytes(0xC3) == 1 && Utf8::continuationBytes(0xE2) == 2
			&& Utf8::continuationBytes(0xF0) == 3, "Utf8::continuationBytes 1/2/3");
		{
			const char *eAcute = "\xC3\xA9";            // é
			const char *euro   = "\xE2\x82\xAC";        // €
			c.check(Utf8::isValid(eAcute, 2) && Utf8::isValid(euro, 3), "Utf8::isValid full chars");
			c.check(!Utf8::isValid("\xC3", 1), "Utf8::isValid truncated lead byte");
			c.check(Utf8::characterStart("a\xE2\x82\xAC", 3) == 1, "Utf8::characterStart rewinds to lead");
		}

		// ---- BOM table + determineEncodingFromBOM -------------------------
		c.check(Utf8_16::k_Boms[uniUTF8][0] == 0xEF && Utf8_16::k_Boms[uniUTF8][1] == 0xBB
			&& Utf8_16::k_Boms[uniUTF8][2] == 0xBF, "k_Boms UTF-8");
		c.check(Utf8_16::k_Boms[uni16BE][0] == 0xFE && Utf8_16::k_Boms[uni16LE][0] == 0xFF, "k_Boms UTF-16");
		{
			const unsigned char bom8[]  = {0xEF, 0xBB, 0xBF, 'x'};
			const unsigned char bom16le[] = {0xFF, 0xFE, 'h', 0};
			const unsigned char bom16be[] = {0xFE, 0xFF, 0, 'h'};
			const unsigned char plain[] = {'A', 'B'};
			c.check(Utf8_16_Read::determineEncodingFromBOM(bom8, 4) == uniUTF8, "BOM detect UTF-8");
			c.check(Utf8_16_Read::determineEncodingFromBOM(bom16le, 4) == uni16LE, "BOM detect UTF-16LE");
			c.check(Utf8_16_Read::determineEncodingFromBOM(bom16be, 4) == uni16BE, "BOM detect UTF-16BE");
			c.check(Utf8_16_Read::determineEncodingFromBOM(plain, 2) == uni8Bit, "BOM detect none");
		}

		// ---- Utf8_16_Read::convert — UTF-8 with BOM passes through --------
		{
			std::vector<char> data = {'\xEF', '\xBB', '\xBF', 'h', (char)0xC3, (char)0xA9}; // "hé"
			Utf8_16_Read reader;
			const size_t n = reader.convert(data.data(), data.size());
			c.check(reader.getEncoding() == uniUTF8, "convert UTF-8 BOM encoding");
			c.check(n == 3 && std::string(reader.getNewBuf(), n) == std::string("h\xC3\xA9"),
				"convert UTF-8 BOM stripped");
		}

		// ---- Utf8_16_Read::convert — UTF-16LE BOM → UTF-8 -----------------
		{
			std::vector<char> data = {(char)0xFF, (char)0xFE, 'h', 0, (char)0xE9, 0x00}; // "hé" UTF-16LE
			Utf8_16_Read reader;
			const size_t n = reader.convert(data.data(), data.size());
			c.check(reader.getEncoding() == uni16LE, "convert UTF-16LE encoding");
			c.check(n == 3 && std::string(reader.getNewBuf(), n) == std::string("h\xC3\xA9"),
				"convert UTF-16LE → UTF-8 bytes");
		}

		// ---- UTF-16LE without BOM via ported IsTextUnicode heuristic ------
		{
			std::vector<char> data = {'h', 0, 'i', 0}; // "hi" UTF-16LE, no BOM
			Utf8_16_Read reader;
			const size_t n = reader.convert(data.data(), data.size());
			c.check(reader.getEncoding() == uni16LE_NoBOM && n == 2
				&& std::string(reader.getNewBuf(), n) == "hi", "UTF-16LE no-BOM heuristic detect");
		}

		// ---- Utf8_Iter ⇄ Utf16_Iter round trip (incl. astral char) --------
		{
			const std::string src = "h\xC3\xA9llo \xE2\x82\xAC \xF0\x9D\x84\x9E\n"; // hé llo € 𝄞
			Utf8_Iter iter8;
			iter8.set(reinterpret_cast<const Utf8_16::ubyte *>(src.data()), src.size(), uniUTF8_NoBOM);
			std::vector<Utf8_16::utf16> u16;
			while (iter8)
			{
				++iter8;
				Utf8_16::utf16 w = 0;
				while (iter8.canGet() && iter8.get(&w))
					u16.push_back(w);
			}
			c.check(u16.size() == 11, "Utf8_Iter produced 11 UTF-16 units (incl. surrogate pair)");

			Utf16_Iter iter16;
			iter16.set(reinterpret_cast<const Utf8_16::ubyte *>(u16.data()), u16.size() * 2, uni16LE);
			std::string back;
			while (iter16)
			{
				++iter16;
				Utf8_16::utf8 b = 0;
				while (iter16.get(&b))
					back.push_back(static_cast<char>(b));
			}
			c.check(back == src, "UTF-8 → UTF-16LE → UTF-8 round trip identical");
		}

		// ---- Utf8_16_Write + POSIX_IO_File (Tier-3 port) ------------------
		{
			const std::string utf8NoBom = tempPath("u8nb");
			{
				Utf8_16_Write w;
				w.setEncoding(uniUTF8_NoBOM);
				c.check(w.openFile(widen(utf8NoBom).c_str()), "Utf8_16_Write open (uniUTF8_NoBOM)");
				const std::string text = "h\xC3\xA9llo \xE2\x82\xAC\n";
				w.writeFile(text.data(), text.size());
				c.check(w.getLastFileErrorState() == NO_ERROR, "write error state clean");
				w.closeFile();
			}
			c.check(slurp(utf8NoBom) == "h\xC3\xA9llo \xE2\x82\xAC\n", "UTF-8 no-BOM file round trip");
			::unlink(utf8NoBom.c_str());

			const std::string utf16le = tempPath("u16le");
			{
				Utf8_16_Write w;
				w.setEncoding(uni16LE);
				w.openFile(widen(utf16le).c_str());
				w.writeFile("hi", 2); // UTF-8 in → UTF-16LE + BOM out
				w.closeFile();
			}
			c.check(slurp(utf16le) == std::string("\xFF\xFE" "h\0i\0", 6), "UTF-16LE write emits BOM + LE units");
			::unlink(utf16le.c_str());

			const std::string utf8bom = tempPath("u8bom");
			{
				Utf8_16_Write w;
				w.setEncoding(uniUTF8);
				w.openFile(widen(utf8bom).c_str());
				w.writeFile("x", 1);
				w.closeFile();
			}
			c.check(slurp(utf8bom) == std::string("\xEF\xBB\xBF" "x", 4), "UTF-8 write emits BOM");
			::unlink(utf8bom.c_str());
		}

		// ---- menuCmdID.h (byte-copy of the Windows command map) -----------
		c.check(IDM == 40000, "IDM base == 40000");
		c.check(IDM_FILE_NEW == 41001 && IDM_FILE_SAVE == 41006, "IDM_FILE_* values");
		c.check(IDM_EDIT_COPY - IDM_EDIT_CUT == 1, "IDM_EDIT cut/cut adjacency");

		// ---- keys.h + WindowsVKCodes.h (key model data) --------------------
		c.check(VK_A == 0x41 && VK_0 == 0x30 && VK_NULL == 0x00, "keys.h VK_A/VK_0/VK_NULL");
		c.check(VK_F1 == 0x70 && VK_OEM_102 == 0xE2, "WindowsVKCodes VK_F1/VK_OEM_102");
		c.check(VK_RETURN == 0x0D && VK_CONTROL == 0x11, "WindowsVKCodes VK_RETURN/VK_CONTROL");

		// ---- NppConstants (ported enums; macOS-specific osdefault) --------
		c.check(uniUTF8_NoBOM == 4 && uniEnd == 8, "UniMode values");
		c.check(EolType::osdefault == EolType::unix, "EolType::osdefault == unix on macOS");
		c.check(static_cast<int>(TextCase::RANDOMCASE) == 7, "TextCase enum");

		// ---- NppDpiManager (dpiManagerV2 model, Phase 18) -----------------
		{
			using namespace nppdpi;
			c.check(mulDivRounded(20, 120, 96) == 25, "MulDiv 20*120/96 == 25");
			c.check(mulDivRounded(12, 144, 96) == 18, "MulDiv 12*144/96 == 18");
			c.check(mulDivRounded(11, 120, 96) == 14, "MulDiv 11*120/96 == 14 (round-half-up)");
			c.check(mulDivRounded(9, 150, 100) == 14, "MulDiv 9*150/100 == 14 (13.5 rounds away)");
			c.check(scale(20, 120) == 25 && scale(20, 96) == 20, "dpi scale(20,120/96)");
			c.check(unscale(25, 120) == 20, "dpi unscale(25,120) == 20");
			c.check(scaleFont(9, 96) == -12 && scaleFont(9, 120) == -15, "scaleFont 9pt -12/-15");
			c.check(scaleFontForFactor(9, 150) == 14 && scaleFontForFactor(9, 100) == 9,
				"scaleFontForFactor 150/100");
			c.check(getTextScaleFactor() == 100, "getTextScaleFactor default 100 on macOS");
			NppDpiManager m;
			c.check(m.getDpi() == kDefaultScreenDpi, "system dpi == 96 on macOS");
			m.setDpi(144);
			c.check(m.scale(22) == 33 && m.guiFontHeight(0) == -18, "instance scale(22@144)=33, menu font -18");
			m.setDpiWithSystem();
			c.check(m.getDpi() == 96 && m.scale(22) == 22, "setDpiWithSystem resets to 96");
		}

		// ---- Phase 19: EncodingMapper / WcharMbcsConvertor / path helpers --
		{
			EncodingMapper &em = EncodingMapper::getInstance();
			c.check(em.getEncodingFromString("utf-8") == SC_CP_UTF8, "EncodingMapper utf-8");
			c.check(em.getEncodingFromString("UTF8") == SC_CP_UTF8, "EncodingMapper UTF8 alias");
			c.check(em.getEncodingFromString("windows-1251") == 1251, "EncodingMapper windows-1251");
			c.check(em.getEncodingFromString("ISO_8859-5") == 28595, "EncodingMapper ISO_8859-5");
			c.check(em.getEncodingFromString("big5") == 950, "EncodingMapper big5");
			c.check(em.getEncodingFromString("Shift_JIS") == 932, "EncodingMapper Shift_JIS");
			c.check(em.getEncodingFromString("koi8_u") == 21866, "EncodingMapper koi8_u");
			c.check(em.getEncodingFromString("tis-620") == 874, "EncodingMapper tis-620");
			c.check(em.getEncodingFromString("no-such-cs") == -1, "EncodingMapper unknown -> -1");
			c.check(em.getEncodingFromIndex(0) == 1250, "EncodingMapper index 0 -> 1250");
			c.check(em.getIndexFromEncoding(1252) == 2, "EncodingMapper 1252 -> index 2");
			c.check(isInListA("WINDOWS-1252", "windows-1252"), "isInListA case-insensitive single");
			c.check(isInListA("l1", "latin1 ISO_8859-1 l1"), "isInListA multi-token");
			c.check(!isInListA("l9", "latin1 ISO_8859-1 l1"), "isInListA miss");

			WcharMbcsConvertor &wmc = WcharMbcsConvertor::getInstance();
			{	// "Привет" in windows-1251 -> UTF-8 (iconv backend, Tier-3)
				const unsigned char cp1251[] = { 0xCF, 0xF0, 0xE8, 0xE2, 0xE5, 0xF2 };
				int outLen = 0;
				const char *out = wmc.encode(1251, SC_CP_UTF8,
				                            reinterpret_cast<const char *>(cp1251), 6, &outLen);
				c.check(out && std::string(out, static_cast<size_t>(outLen)) ==
				                     "\xD0\x9F\xD1\x80\xD0\xB8\xD0\xB2\xD0\xB5\xD1\x82",
				      "WcharMbcsConvertor cp1251 -> UTF-8");
			}
			{	// "日本" in Shift_JIS -> UTF-8
				const unsigned char sjis[] = { 0x93, 0xFA, 0x96, 0x7B };
				int outLen = 0;
				const char *out = wmc.encode(932, SC_CP_UTF8,
				                            reinterpret_cast<const char *>(sjis), 4, &outLen);
				c.check(out && std::string(out, static_cast<size_t>(outLen)) ==
				                     "\xE6\x97\xA5\xE6\x9C\xAC",
				      "WcharMbcsConvertor Shift-JIS -> UTF-8");
			}
			{	// UTF-8 pass-through with cut-multibyte-tail carry (mirrors
				// the reference's MB_ERR_INVALID_CHARS retry on the block edge)
				const char data[] = { 'a', 'b', static_cast<char>(0xE6) };
				int outLen = 0, carried = 0;
				const char *out = wmc.encode(SC_CP_UTF8, SC_CP_UTF8, data, 3, &outLen, &carried);
				c.check(carried == 1 && out && std::string(out, static_cast<size_t>(outLen)) == "ab",
				        "WcharMbcsConvertor UTF-8 tail carry");
			}
			{	// unmapped code page -> documented raw passthrough
				const char data[] = { 0x01, 0x02, 0x03 };
				int outLen = 0;
				const char *out = wmc.encode(9999, SC_CP_UTF8, data, 3, &outLen);
				c.check(outLen == 3 && out && std::memcmp(out, data, 3) == 0,
				        "WcharMbcsConvertor unknown cp passthrough");
			}

			c.check(nppGetFullPathName(L"/tmp/foo/../bar.txt") == L"/tmp/bar.txt", "GetFullPathName ..");
			c.check(nppGetFullPathName(L"/tmp//./x") == L"/tmp/x", "GetFullPathName . //");
			c.check(nppGetFullPathName(L"/") == L"/", "GetFullPathName root");

			c.check(!nppIsUnsupportedFileName(L"/tmp/ok.txt"), "supported name accepted");
			c.check(nppIsUnsupportedFileName(L"a<b>.txt"), "unsupported: '<'");
			c.check(nppIsUnsupportedFileName(std::wstring(L"tab\tname")), "unsupported: control char");
			c.check(!nppIsUnsupportedFileName(L"NUL"), "reserved device name OK on APFS (Tier-4)");
			c.check(!nppIsUnsupportedFileName(L"trailing-dot."), "trailing dot OK on APFS (Tier-4)");

			// ---- Phase 58: the clickable-link URL scanner -------------------
			// The addHotSpot loop (Notepad_plus.cpp:3755-3778) as the scanner
			// family is exercised through it: successive nppIsUrl calls with
			// the advancing start, segments recorded as (pos, len, isUrl).
			{
				auto scanAll = [](const std::wstring& src)
				{
					std::vector<std::tuple<int, int, bool>> segs;
					std::vector<wchar_t> buf(src.begin(), src.end());
					const int textLen = static_cast<int>(buf.size());
					int start = 0;
					while (true)
					{
						int lenWide = 0;
						const bool r = nppIsUrl(buf.data(), textLen, start, &lenWide);
						if (lenWide <= 0)
							break;
						segs.emplace_back(start, lenWide, r);
						start += lenWide;
						if (start >= textLen)
							break;
					}
					return segs;
				};

				{	// plain http URL between words
					const auto segs = scanAll(L"Go to http://example.com now.");
					c.check(segs.size() == 3, "scanner: three segments (skip, url, skip)");
					if (segs.size() == 3)
					{
						c.check(std::get<0>(segs[1]) == 6 && std::get<1>(segs[1]) == 18 && std::get<2>(segs[1]),
						        "scanner: http://example.com found at 6 len 18");
						c.check(!std::get<2>(segs[0]) && !std::get<2>(segs[2]), "scanner: skips are not URLs");
					}
				}
				{	// trailing period stripped (removeUnwantedTrailingCharFromUrl)
					const auto segs = scanAll(L"Visit http://example.com.");
					c.check(segs.size() >= 2 && std::get<0>(segs[1]) == 6 && std::get<1>(segs[1]) == 18 && std::get<2>(segs[1]),
					        "scanner: trailing '.' excluded from the URL");
				}
				{	// hostless mailto: form + trailing '!' stripped (the '!'
					// tail is the third skip segment)
					const auto segs = scanAll(L"mail me: mailto:a@b.com!");
					c.check(segs.size() >= 2 && std::get<0>(segs[1]) == 9 && std::get<1>(segs[1]) == 14 && std::get<2>(segs[1]),
					        "scanner: mailto:a@b.com (hostless form, '!' stripped)");
				}
				{	// factory-custom scheme (uriSchemes list) cracks as UNKNOWN scheme
					const auto segs = scanAll(L"see svn://host/trunk now");
					c.check(segs.size() >= 2 && std::get<2>(segs[1]) && std::get<1>(segs[1]) == 16,
					        "scanner: custom scheme svn:// detected");
				}
				{	// unsupported scheme never reaches the crack gate
					const auto segs = scanAll(L"xyz://host/path");
					c.check(segs.empty() || !std::get<2>(segs[0]), "scanner: unknown scheme xyz:// rejected");
				}
				{	// "http://" alone: empty host fails the crack gate, whole
					// candidate skipped (the no-backtracking branch)
					c.check(!nppInternetCrackUrlApprox(L"http://", 7), "crack: empty host rejected");
					c.check(nppInternetCrackUrlApprox(L"http://h", 8), "crack: bare host accepted");
					c.check(!nppInternetCrackUrlApprox(L"http:", 5), "crack: empty rest rejected");
					c.check(nppInternetCrackUrlApprox(L"http:foo", 8), "crack: hostless rest accepted");
					c.check(!nppInternetCrackUrlApprox(L"http://:80/p", 12), "crack: hostless // form rejected");
					c.check(!nppInternetCrackUrlApprox(L"http://h:", 9), "crack: colon without digits rejected");
					c.check(nppInternetCrackUrlApprox(L"http://h:80", 11), "crack: numeric port accepted");
					c.check(!nppInternetCrackUrlApprox(L"http://h:ab", 11), "crack: non-numeric port rejected");
					c.check(nppInternetCrackUrlApprox(L"http://u@h/p", 12), "crack: userinfo accepted");
				}
				{	// quoted query values pass the state machine (spaces inside)
					const auto segs = scanAll(L"http://x.com/?a=\"b c\"&d end");
					c.check(segs.size() >= 1 && std::get<2>(segs[0]) && std::get<1>(segs[0]) == 23,
					        "scanner: quoted query values kept");
				}
				{	// apostrophe-enclosed URL loses the wrapper (the leading
					// apostrophe is the first skip segment)
					const auto segs = scanAll(L"'http://x.com'");
					c.check(segs.size() >= 2 && std::get<2>(segs[1]) && std::get<1>(segs[1]) == 12,
					        "scanner: apostrophe enclosure removed");
				}
				{	// the isUrlSchemeSupported token walk: the trailing
					// `while (*p == L' ') p++;` consumes every space before the
					// next round, so the `if (i == 0) return false;` guard is
					// dead code in the reference (Notepad_plus.cpp:3401-3416) —
					// a scheme behind a double space still matches. The quirk
					// is kept verbatim.
					NppGUI& gui = NppParameters::getInstance().getNppGUI();
					const std::wstring saved = gui._uriSchemes;
					gui._uriSchemes = L"z  svn://";	// double space = skipped
					c.check(nppIsUrlSchemeSupported(L"svn://x", 6), "scheme list: double spaces skipped (i==0 dead)");
					gui._uriSchemes = L"z svn://";
					c.check(nppIsUrlSchemeSupported(L"svn://x", 6), "scheme list: custom scheme matches");
					c.check(nppIsUrlSchemeSupported(L"http://x", 7), "scheme list: built-ins still match");
					c.check(!nppIsUrlSchemeSupported(L"xyz://x", 6), "scheme list: unlisted scheme rejected");
					gui._uriSchemes = saved;
				}
			}

			// ---- Phase 58: the Date value type (noUpdate chapter) ------------
			{
				const Date d("20261203");
				c.check(d.toString() == "20261203", "Date: YYYYMMDD round trip");
				Date today;
				today.now();
				// Wrong length -> now(). (An 8-character *non-numeric* string
				// is not testable: the reference's constructor has no stoi
				// catch (Parameters.cpp:9275-9305) and aborts on it — the port
				// keeps that behavior verbatim.)
				const Date shorty("2026");
				c.check(shorty.toString() == today.toString(), "Date: short string falls to now()");
				// 8 numeric characters but an invalid month -> now() (the
				// range gate, not the parse).
				const Date badMonth("20261303");
				c.check(badMonth.toString() == today.toString(), "Date: month 13 falls to now()");
				c.check(Date(2008, 4, 26) < Date(2026, 12, 3), "Date: ordering");
				c.check(Date(2026, 12, 3) == Date("20261203"), "Date: equality");
			}

			// ---- Phase 59: the $(INTERNAL_VAR) expansion engine -------------
			// RunDlg.cpp:99-190 through a stub provider (the
			// RUNCOMMAND_USER handler stand-ins, NppBigSwitch.cpp:1071-1240).
			{
				struct StubProvider : npp::NppVarProvider
				{
					intptr_t valueFor(int) const override { return 42; }
					void stringFor(int varId, wchar_t *buf, size_t) const override
					{
						if (varId == npp::CURRENT_WORD)
							wcscpy(buf, L"wordy");
						// Everything else stays untouched: the reference's
						// handlers answer FALSE and copy nothing when the
						// buffer is too small (or the path is empty).
					}
				};
				const StubProvider provider;

				auto expand = [&](const wchar_t *src, size_t destLen)
				{
					std::vector<wchar_t> dest(destLen, L'\0');
					npp::expandNppEnvironmentStrs(src, dest.data(), destLen, provider);
					return std::wstring(dest.data());
				};

				c.check(npp::whichVar(L"CURRENT_LINE") == npp::CURRENT_LINE,
				        "whichVar: CURRENT_LINE = 8");
				c.check(npp::whichVar(L"current_line") == npp::VAR_NOT_RECOGNIZED,
				        "whichVar: case-sensitive (lstrcmp)");
				c.check(npp::whichVar(L"FILE_NAME") == npp::FILE_NAME, "whichVar: FILE_NAME = 3");
				c.check(npp::whichVar(L"CURRENT_LINESTR") == npp::CURRENT_LINESTR,
				        "whichVar: CURRENT_LINESTR = 12");
				c.check(npp::whichVar(L"GETFILENAMEATCURSOR") == npp::VAR_NOT_RECOGNIZED,
				        "whichVar: no GETFILENAMEATCURSOR token (not a $(...) name)");

				c.check(expand(L"page $(CURRENT_LINE) col $(CURRENT_COLUMN)", 64)
				        == L"page 42 col 42",
				        "expand: numeric pair through valueFor");
				c.check(expand(L"w=$(CURRENT_WORD)! ", 64) == L"w=wordy! ",
				        "expand: string answer through stringFor");
				c.check(expand(L"$(FILE_NAME)", 64) == L"",
				        "expand: untouched provider buffer expands to nothing");

				// The passthrough quirks: unrecognized and unclosed tokens
				// rewind i to the '$' and copy that one character, so the
				// outer ++i rescans the rest literally.
				c.check(expand(L"$(FOO)", 64) == L"$(FOO)",
				        "expand: unknown token passes through verbatim");
				c.check(expand(L"$(BAR", 64) == L"$(BAR",
				        "expand: unclosed token passes through verbatim");
				c.check(expand(L"a$(NOPE)b$(CURRENT_LINE)c", 64) == L"a$(NOPE)b42c",
				        "expand: passthrough then a real token");

				// The MAX_PATH name window: a 300-character name is cut at
				// 259, which matches nothing, so the whole token passes
				// through (:93 — m < MAX_PATH - 1).
				std::wstring longName = L"$(" + std::wstring(300, L'A') + L")";
				c.check(expand(longName.c_str(), 512) == longName,
				        "expand: name truncated at MAX_PATH, token passes through");

				// The destination cap: writes stop at strDestLen - 1, the
				// expanded value is cut mid-token and the loop breaks (:120-126).
				c.check(expand(L"AB$(CURRENT_LINE)", 4) == L"AB4",
				        "expand: destination cap cuts the value");
			}

			// ---- Phase 60: the Run dialog's command pipeline -----------------
			// RunDlg.cpp:46-93 (Command::extractArgs), the ShellExecute failure
			// text (Common.cpp:1139-1160 GetLastErrorAsString's message table),
			// the CommandLineToArgvW split the child process sees, the
			// ExpandEnvironmentStringsW buffer contract, and RunDlg.cpp:202-262
			// (Command::run) end to end through the two seams.
			{
				struct Split { std::wstring exec; std::wstring args; };
				auto splitArgs = [](const wchar_t *cmdLine, size_t execLen,
				                    size_t argsLen) -> Split
				{
					std::vector<wchar_t> exec(execLen, L'\0');
					std::vector<wchar_t> args(argsLen, L'\0');
					npp::extractArgs(exec.data(), execLen, args.data(), argsLen, cmdLine);
					return Split{ exec.data(), args.data() };
				};

				const Split plain = splitArgs(L"notepad++.exe -n2 file.txt", 260, 260);
				c.check(plain.exec == L"notepad++.exe" && plain.args == L"-n2 file.txt",
				        "extractArgs: the first unquoted space splits program and arguments");

				const Split quoted = splitArgs(L"\"C:\\Program Files\\a b.exe\" -x y", 260, 260);
				c.check(quoted.exec == L"\"C:\\Program Files\\a b.exe\"" && quoted.args == L"-x y",
				        "extractArgs: a quoted program keeps its spaces, quotes included (:57-63)");

				const Split sole = splitArgs(L"notepad", 260, 260);
				c.check(sole.exec == L"notepad" && sole.args.empty(),
				        "extractArgs: no space means no arguments (the else branch, :90-93)");

				const Split trailing = splitArgs(L"abc ", 260, 260);
				c.check(trailing.exec == L"abc" && trailing.args.empty(),
				        "extractArgs: a trailing space leaves no arguments");

				const Split gap = splitArgs(L"a   b", 260, 260);
				c.check(gap.exec == L"a" && gap.args == L"b",
				        "extractArgs: the whole space run is skipped, not just one (:74)");

				const Split quotedArg = splitArgs(L"a \"b c\"", 260, 260);
				c.check(quotedArg.exec == L"a" && quotedArg.args == L"\"b c\"",
				        "extractArgs: the argument is copied verbatim, quotes and inner spaces kept");

				const Split capped = splitArgs(L"abcdefgh", 4, 100);
				c.check(capped.exec == L"abc" && capped.args.empty(),
				        "extractArgs: both outputs are capped by the shorter buffer (`shortest`, :53-55)");

				const Split empty = splitArgs(L"", 260, 260);
				c.check(empty.exec.empty() && empty.args.empty(),
				        "extractArgs: an empty command line splits into two empty strings");

				const Split token = splitArgs(L"$(FILE_NAME) -v", 260, 260);
				c.check(token.exec == L"$(FILE_NAME)" && token.args == L"-v",
				        "extractArgs: a $(...) token is just characters at this stage");

				// --- the ShellExecute failure texts (the reference's own answers,
				// captured from the live app: qa/phase60/ref-err-empty.png and
				// ref-err-fnf.png).
				c.check(npp::shellExecuteErrorText(npp::SE_ERR_BADFORMAT) == L"Bad format.\r\n",
				        "errorText: 11 is the empty command's answer, FormatMessage's trailing CRLF included");
				c.check(npp::shellExecuteErrorText(npp::SE_ERR_NOASSOC) == L"General failure.\r\n",
				        "errorText: 31 is the unresolvable command's answer");
				c.check(npp::shellExecuteErrorText(npp::SE_ERR_FNF)
				        == L"The system cannot find the file specified.\r\n",
				        "errorText: 2 is the file-not-found text");
				c.check(npp::shellExecuteErrorText(7).find(L"(Error code: 7)") != std::wstring::npos,
				        "errorText: an unmapped code still names itself");

				// --- CommandLineToArgvW, the split the child's C runtime performs
				auto argv = [](const wchar_t *line) { return npp::commandLineToArgv(line); };
				c.check(argv(L"a b  c") == std::vector<std::wstring>({ L"a", L"b", L"c" }),
				        "argv: whitespace runs separate arguments");
				c.check(argv(L"\"a b\" c") == std::vector<std::wstring>({ L"a b", L"c" }),
				        "argv: a quoted section keeps its spaces and loses its quotes");
				c.check(argv(L"\"\"") == std::vector<std::wstring>({ L"" }),
				        "argv: \"\" is an empty argument, not no argument");
				c.check(argv(L"\\\"x") == std::vector<std::wstring>({ L"\"x" }),
				        "argv: an odd backslash run escapes the quote (2n+1 -> n + a literal quote)");
				c.check(argv(L"\\\\\"x\"") == std::vector<std::wstring>({ L"\\x" }),
				        "argv: an even run is literal and the quotes toggle quoting");
				c.check(argv(L"") == std::vector<std::wstring>(),
				        "argv: an empty command line has no arguments at all");

				// --- ExpandEnvironmentStringsW's buffer semantics
				auto expandEnv = [](const wchar_t *src, size_t dstLen)
				{
					std::vector<wchar_t> dst(dstLen, L'x');
					const int n = npp::expandEnvironmentStrings(src, dst.data(), dstLen);
					return std::make_pair(n, std::wstring(dst.data()));
				};
				const std::pair<int, std::wstring> plain2 = expandEnv(L"/usr/bin/true", 260);
				c.check(plain2.first == 14 && plain2.second == L"/usr/bin/true",
				        "expandEnv: a token-free line returns its stored length, terminator included");
				const std::pair<int, std::wstring> nothing = expandEnv(L"", 260);
				c.check(nothing.first == 1 && nothing.second.empty(),
				        "expandEnv: the empty line stores the terminator and returns 1");
				c.check(npp::expandEnvironmentStrings(nullptr, nullptr, 0) == 0,
				        "expandEnv: a NULL parameter is the API's zero answer");
				const std::pair<int, std::wstring> tight = expandEnv(L"/usr/bin/true", 5);
				c.check(tight.first == 14 && tight.second == L"/usr",
				        "expandEnv: too small reports the needed size, the reference's >= MAX_PATH branch");
				const std::pair<int, std::wstring> nppVar = expandEnv(L"$(FILE_NAME) $", 260);
				c.check(nppVar.first == 15 && nppVar.second == L"$(FILE_NAME) $",
				        "expandEnv: $(...) is not %NAME% syntax, it survives this stage verbatim");

				// --- Command::run, the whole pipeline through the two seams
				struct RunVars : npp::NppVarProvider
				{
					intptr_t valueFor(int) const override { return 7; }
					void stringFor(int varId, wchar_t *buf, size_t) const override
					{
						if (varId == npp::FILE_NAME)
							wcscpy(buf, L"doc.txt");
						else if (varId == npp::CURRENT_DIRECTORY)
							wcscpy(buf, L"/tmp");
					}
				};
				struct FakeShell : npp::NppShellProvider
				{
					int answer;
					mutable std::wstring cmd;
					mutable std::wstring args;
					mutable std::wstring cwd;
					mutable int calls = 0;

					explicit FakeShell(int a) : answer(a) {}
					int openWith(const wchar_t *c, const wchar_t *a, const wchar_t *w) const override
					{
						cmd = c; args = a; cwd = w; ++calls;
						return answer;
					}
				};
				const RunVars vars;

				const FakeShell okShell(npp::kShellExecuteSuccessAbove + 1);
				const npp::CommandResult ok = npp::Command(L"$(FILE_NAME) --flag=1").run(vars, okShell);
				c.check(okShell.calls == 1 && okShell.cmd == L"doc.txt"
				      && okShell.args == L"--flag=1" && okShell.cwd == L".",
				      "run: $(...) expands in both halves and the dialog's cwd is \".\" (RunDlg.cpp:204/238)");
				c.check(!ok.failed() && ok.errorText.empty(),
				        "run: anything above 32 is success, so no box text (RunDlg.cpp:240-244)");

				const FakeShell badShell(npp::SE_ERR_NOASSOC);
				const npp::CommandResult bad = npp::Command(L"$(FILE_NAME) --flag=1").run(vars, badShell);
				c.check(bad.failed() && bad.errorText ==
				      std::wstring(L"General failure.\r\nAn attempt was made to execute the below command.")
				      + L"\n----------------------------------------------------------"
				      + L"\nCommand: doc.txt\nArguments: --flag=1\nError Code: 31"
				      + L"\n----------------------------------------------------------",
				      "run: the failure box body is the code's text plus the command/arguments/error block (:245-257)");

				const FakeShell emptyShell(npp::SE_ERR_BADFORMAT);
				const npp::CommandResult emptyRun = npp::Command(L"").run(vars, emptyShell);
				c.check(emptyShell.cmd.empty() && emptyRun.failed()
				      && emptyRun.errorText.find(L"Bad format.") == 0
				      && emptyRun.errorText.find(L"Error Code: 11") != std::wstring::npos,
				      "run: an empty command reaches the seam empty and answers 11, the live app's answer");

				const FakeShell cwdShell(npp::kShellExecuteSuccessAbove + 1);
				npp::Command(L"echo").run(vars, cwdShell, L"$(CURRENT_DIRECTORY)");
				c.check(cwdShell.cwd == L"/tmp",
				        "run: the working directory goes through the same $(...) expansion (:236)");

				// The 260-wide cmd2Exec buffer: a value longer than the buffer is
				// cut where the buffer ends (expandNppEnvironmentStrs' cap).
				struct LongVars : npp::NppVarProvider
				{
					intptr_t valueFor(int) const override { return 0; }
					void stringFor(int, wchar_t *buf, size_t) const override
					{
						wcscpy(buf, L"01234567890123456789012345678901234567890123456789"
						             L"01234567890123456789012345678901234567890123456789"
						             L"01234567890123456789012345678901234567890123456789"
						             L"01234567890123456789012345678901234567890123456789"
						             L"01234567890123456789012345678901234567890123456789"
						             L"01234567890123456789012345678901234567890123456789");
					}
				};
				const LongVars longVars;
				const FakeShell longShell(npp::kShellExecuteSuccessAbove + 1);
				npp::Command(L"$(FILE_NAME)").run(longVars, longShell);
				c.check(longShell.cmd.size() == 259,
				        "run: cmd2Exec stays a MAX_PATH buffer, so the expanded value is cut at 259");
			}

			// ---- Phase 61: the localization engine -------------------------
			// localization.cpp (NativeLangSpeaker) + Parameters.cpp
			// (LocalizationSwitcher) ported verbatim over the port's NppXml;
			// every getter is pinned here against a synthetic pack, and the
			// shipped english.xml is parsed to prove the native-English
			// resource parity (the reference's own native strings).
			{
				// --- MenuPosition (localization.cpp:41-137) ---
				c.check(MenuPosition::getMenuPosition("file")._x == 0
				      && MenuPosition::getMenuPosition("file")._y == -1
				      && MenuPosition::getMenuPosition("file")._z == -1,
				      "MenuPosition: file is a top-level menu (x=0, y/z=-1)");
				c.check(MenuPosition::getMenuPosition("run")._x == 9,
				      "MenuPosition: run is the 10th top-level menu (x=9)");
				c.check(MenuPosition::getMenuPosition("encoding-arabic")._x == 4
				      && MenuPosition::getMenuPosition("encoding-arabic")._y == 5
				      && MenuPosition::getMenuPosition("encoding-arabic")._z == 0,
				      "MenuPosition: encoding-arabic is a third-level folder (4,5,0)");
				c.check(MenuPosition::getMenuPosition("no-such-id")._x == -1,
				      "MenuPosition: an unknown id answers the end-of-array sentinel (x=-1)");

				// --- a synthetic pack exercising every section ---
				const char *kPack = R"XML(<?xml version="1.0" encoding="utf-8"?>
<NotepadPlus>
  <Native-Langue name="TestPack" filename="test.xml">
    <Menu>
      <Main>
        <Entries><Item menuId="file" name="&amp;File"/></Entries>
        <Commands>
          <Item id="40001" name="Open"/>
          <Item id="40002" name="Close"/>
        </Commands>
        <SubEntries>
          <Item subMenuId="file-openFolder" name="Open Containing &amp;Folder"/>
        </SubEntries>
      </Main>
      <TabBar>
        <Item CMDID="0" name="Close Multiple Tabs"/>
        <Item CMDID="10001" name="Go to another view"/>
        <Item CMDID="40004" name="Pin tab" alternativeName="Unpin tab"/>
      </TabBar>
      <TrayIcon><Item id="43101" name="Activate"/></TrayIcon>
    </Menu>
    <Dialog>
      <Run title="Run...">
        <Item id="1903" name="The Program to Run"/>
        <Item id="1" name="Run"/>
        <Menu>
          <Item id="1905" name="Swap under Run"/>
        </Menu>
        <ComboBox id="1902">
          <Element name="cmd-a"/>
          <Element name="cmd-b"/>
        </ComboBox>
      </Run>
      <ShortcutMapper>
        <MacrosTab name="Macros"/>
        <MainCommandNames><Item id="40001" name="Open command"/></MainCommandNames>
      </ShortcutMapper>
      <DoSaveOrNot title="Save">
        <Item id="1761" name="Save file &quot;$STR_REPLACE$&quot; ?"/>
      </DoSaveOrNot>
      <StyleConfig title="Style Configurator">
        <Item id="2" name="Cancel"/>
        <SubDialog><Item id="2204" name="Bold"/></SubDialog>
      </StyleConfig>
      <Nested><Deep title="Deep tag"/></Nested>
    </Dialog>
    <MessageBox>
      <ShortcutsXmlHMACMissing title="Security Warning" message="HMAC $INT_REPLACE$ missing"/>
    </MessageBox>
    <ProjectManager>
      <Menus><WorkspaceMenu><Item id="0" name="Workspace"/></WorkspaceMenu></Menus>
    </ProjectManager>
    <MiscStrings>
      <tab-untitled-string value="new "/>
      <common-error value="Error"/>
    </MiscStrings>
  </Native-Langue>
</NotepadPlus>)XML";

				auto makeDoc = [](const char *xml) {
					auto *doc = new NppXml::NewDocument();
					doc->load_string(xml);
					return doc;
				};
				auto releaseDoc = [](NppXml::Document d) { delete d; };

				NppXml::Document packDoc = makeDoc(kPack);

				NativeLangSpeaker spk;
				spk.init(packDoc);   // loadIfEnglish = false (the default)
				c.check(spk.getNativeLang() != nullptr,
				      "init: a non-english pack stays active with loadIfEnglish=false");
				c.check(spk.getFileName() == "test.xml",
				      "init: _fileName is the pack's filename attribute");
				c.check(!spk.isRTL() && !spk.isEditZoneRTL(),
				      "init: a pack without RTL attributes answers false/false");

				// --- getNativeLangMenuString (Menu/Main/Commands by id) ---
				c.check(spk.getNativeLangMenuString(40001) == L"Open",
				      "getNativeLangMenuString: 40001 reads its name");
				c.check(spk.getNativeLangMenuString(99999, L"fb") == L"fb",
				      "getNativeLangMenuString: a missing id answers the fallback");
				c.check(spk.getNativeLangMenuString(40002, L"", true) == L"Close",
				      "getNativeLangMenuString: removeMarkAnd leaves a mark-free name alone");

				// --- getSubMenuEntryName (Menu/Main/SubEntries by subMenuId) ---
				c.check(spk.getSubMenuEntryName("file-openFolder") == L"Open Containing &Folder",
				      "getSubMenuEntryName: the XML entity &amp; decodes to a bare &");
				c.check(spk.getSubMenuEntryName("nope").empty(),
				      "getSubMenuEntryName: an unknown subMenuId answers empty");

				// --- getShortcutNameString (Dialog/ShortcutMapper/MainCommandNames) ---
				c.check(spk.getShortcutNameString(40001) == L"Open command",
				      "getShortcutNameString: the MainCommandNames id reads its name");
				c.check(spk.getShortcutNameString(7).empty(),
				      "getShortcutNameString: a missing id answers empty");

				// --- getLocalizedStrFromID (MiscStrings/<id>@value) ---
				c.check(spk.getLocalizedStrFromID("tab-untitled-string", L"new") == L"new ",
				      "getLocalizedStrFromID: the wide overload reads the value attribute");
				c.check(spk.getLocalizedStrFromID("missing", L"dflt") == L"dflt",
				      "getLocalizedStrFromID: a missing id answers the default");

				// --- getMsgBoxLang (MessageBox/<tag>@title|message) ---
				std::wstring mbTitle, mbMsg;
				c.check(spk.getMsgBoxLang("ShortcutsXmlHMACMissing", mbTitle, mbMsg)
				      && mbTitle == L"Security Warning" && mbMsg == L"HMAC $INT_REPLACE$ missing",
				      "getMsgBoxLang: the tag reads title+message verbatim");
				c.check(!spk.getMsgBoxLang("Nope", mbTitle, mbMsg),
				      "getMsgBoxLang: an unknown tag answers false and empties both");

				// --- getDoSaveOrNotStrings (Dialog/DoSaveOrNot) ---
				std::wstring saveTitle, saveMsg;
				c.check(spk.getDoSaveOrNotStrings(saveTitle, saveMsg)
				      && saveTitle == L"Save" && saveMsg == L"Save file \"$STR_REPLACE$\" ?",
				      "getDoSaveOrNotStrings: title + the id-1761 message");

				// --- getShortcutMapperLangStr (Dialog/ShortcutMapper/<node>@name) ---
				c.check(spk.getShortcutMapperLangStr("MacrosTab", L"Macros") == L"Macros",
				      "getShortcutMapperLangStr: the node reads its name");
				c.check(spk.getShortcutMapperLangStr("Nope", L"dflt") == L"dflt",
				      "getShortcutMapperLangStr: a missing node answers the default");

				// --- getProjectPanelLangMenuStr (ProjectManager/Menus/<node>) ---
				c.check(spk.getProjectPanelLangMenuStr("WorkspaceMenu", 0, L"d") == L"Workspace",
				      "getProjectPanelLangMenuStr: the id-0 item reads its name");

				// --- getDlgLangMenuStr (first/second/Menu Item by id) ---
				c.check(spk.getDlgLangMenuStr("Dialog", "Run", 1905, L"d") == L"Swap under Run",
				      "getDlgLangMenuStr: the id reads its name under Dialog/Run/Menu");

				// --- getCmdLangStr (nodeNames path Item by id) ---
				const std::vector<const char*> path{"Dialog", "Run"};
				c.check(spk.getCmdLangStr(path, 1, L"d") == L"Run",
				      "getCmdLangStr: the id reads its name down the node path");

				// --- getAttrNameByIdStr (Item nodeL1==value -> nodeL2) ---
				NppXml::Element runNode = spk.getNativeLang();
				runNode = NppXml::firstChildElement(runNode, "Dialog");
				runNode = NppXml::firstChildElement(runNode, "Run");
				c.check(NativeLangSpeaker::getAttrNameByIdStr(L"d", runNode, "1") == L"Run",
				      "getAttrNameByIdStr: id=1 reads the name attribute");

				// --- searchDlgNode (recursive descent) ---
				c.check(NativeLangSpeaker::searchDlgNode(spk.getNativeLang(), "Deep") != nullptr,
				      "searchDlgNode: a nested tag is found by recursion");
				c.check(NativeLangSpeaker::searchDlgNode(spk.getNativeLang(), "Ghost") == nullptr,
				      "searchDlgNode: a missing tag answers null");

				// --- getMainMenuEntryName (map cache + the about branch) ---
				std::wstring dest;
				spk.getMainMenuEntryName(dest, L"&File", "file", L"File");
				c.check(dest == L"File",
				      "getMainMenuEntryName: a top-level menuId strips the '&' mnemonic");
				spk.getMainMenuEntryName(dest, L"", "file", L"Other");
				c.check(dest == L"File",
				      "getMainMenuEntryName: the second call reads the cache, not the menu");

				// --- getAlternativeNameFromTabContextMenu ---
				std::wstring alt;
				spk.getAlternativeNameFromTabContextMenu(alt, 40004, false, L"d");
				c.check(alt == L"Pin tab",
				      "getAlternativeName: isAlternative=false reads name");
				spk.getAlternativeNameFromTabContextMenu(alt, 40004, true, L"d");
				c.check(alt == L"Unpin tab",
				      "getAlternativeName: isAlternative=true reads alternativeName");

				// --- changeLangTabContextMenu (the sink records the walk) ---
				{
					std::vector<std::pair<int, std::wstring>> cmdTitles;
					std::vector<std::pair<int, std::wstring>> subTitles;
					TabMenuLangTarget cm;
					cm.setCommandTitle = [&](int cmd, const std::wstring& t)
					{ cmdTitles.emplace_back(cmd, t); };
					cm.setSubMenuTitleAtPos = [&](int pos, const std::wstring& t)
					{ subTitles.emplace_back(pos, t); };
					spk.changeLangTabContextMenu(cm);
					// CMDID 0 (<= nbSubEntry=5) is a sub-menu folder head ->
					// positional set at tabCmSubMenuEntryPos[0]=1; CMDID 10001 and
					// 40004 (> 5) are menu items -> by command.
					c.check(cmdTitles.size() == 2 && subTitles.size() == 1
					      && subTitles[0].first == 1 && subTitles[0].second == L"Close Multiple Tabs"
					      && cmdTitles[0].first == 10001 && cmdTitles[0].second == L"Go to another view",
					      "changeLangTabContextMenu: folder heads go positional, items go by command");
				}

				// --- changeMenuLang (the sink records the walk) ---
				{
					std::vector<std::pair<int, std::wstring>> tops;
					std::vector<std::pair<int, std::wstring>> cmds;
					MenuLangTarget menu;
					menu.setTopLevelTitle = [&](int pos, const std::wstring& t)
					{ tops.emplace_back(pos, t); };
					menu.setCommandTitle = [&](int cmd, const std::wstring& t)
					{ cmds.emplace_back(cmd, t); };
					menu.setSubMenuTitle = [](int, int, int, const std::wstring&) { return true; };
					spk.changeMenuLang(menu);
					c.check(tops.size() == 1 && tops[0].first == 0 && tops[0].second == L"&File"
					      && cmds.size() == 2 && cmds[0].first == 40001 && cmds[1].first == 40002,
					      "changeMenuLang: Entries rename the top level, Commands rename by id");
				}

				// --- changeDlgLang (the sink records title + items + combo) ---
				{
					std::wstring title;
					std::vector<std::pair<int, std::wstring>> items;
					std::vector<std::wstring> comboItems;
					int selSet = -1;
					DlgLangTarget dlg;
					dlg.setTitle = [&](const std::wstring& t) { title = t; };
					dlg.setControlText = [&](int id, const std::wstring& t)
					{ items.emplace_back(id, t); return true; };
					dlg.controlExists = [](int) { return true; };
					dlg.comboCount = [](int) { return 2; };   // matches comboElms.size()
					dlg.comboSel = [](int) { return 1; };
					dlg.comboReset = [](int) {};
					dlg.comboAdd = [&](int, const std::wstring& i) { comboItems.push_back(i); };
					dlg.comboSetSel = [&](int, int sel) { selSet = sel; };
					char titleOut[64] = {0};
					const bool ok = spk.changeDlgLang(dlg, "Run", titleOut, sizeof(titleOut));
					c.check(ok && title == L"Run..." && titleOut[0] == 'R'
					      && items.size() == 2 && items[0].first == 1903 && items[1].first == 1
					      && comboItems.size() == 2 && comboItems[0] == L"cmd-a" && selSet == 1,
					      "changeDlgLang: title, items and the matched-count combo swap all fire");
				}

				// --- messageBox (the handler resolves + substitutes) ---
				{
					std::wstring seenTitle, seenMsg;
					int seenType = -1;
					spk.setMessageBoxHandler([&](const std::wstring& t, const std::wstring& m, int ty)
					{ seenTitle = t; seenMsg = m; seenType = ty; return IDYES; });
					const int ans = spk.messageBox("ShortcutsXmlHMACMissing", L"def", L"Def", MB_OK, 42);
					c.check(ans == IDYES && seenTitle == L"Security Warning"
					      && seenMsg == L"HMAC 42 missing" && seenType == MB_OK,
					      "messageBox: the tag resolves and $INT_REPLACE$ substitutes");
					spk.setMessageBoxHandler(nullptr);
					c.check(spk.messageBox("ShortcutsXmlHMACMissing", L"def", L"Def", MB_OK) == IDOK,
					      "messageBox: no handler answers IDOK (the reference's MB_OK)");
				}

				// --- the english.xml quirk (init nulls the speaker) ---
				{
					const char *kEnglish = R"XML(<?xml version="1.0"?>
<NotepadPlus><Native-Langue name="English" filename="english.xml"><MiscStrings><a value="b"/></MiscStrings></Native-Langue></NotepadPlus>)XML";
					NppXml::Document engDoc = makeDoc(kEnglish);
					NativeLangSpeaker engSpk;
					engSpk.init(engDoc);                 // loadIfEnglish = false
					c.check(engSpk.getFileName() == "english.xml" && engSpk.getNativeLang() == nullptr,
					      "init: an english.xml pack is disabled at boot (English is built in)");
					c.check(engSpk.getLocalizedStrFromID("a", L"dflt") == L"dflt",
					      "init: the disabled english speaker falls through to defaults");
					NativeLangSpeaker engSpk2;
					engSpk2.init(engDoc, true);          // loadIfEnglish = true
					c.check(engSpk2.getNativeLang() != nullptr,
					      "init: loadIfEnglish=true keeps the english pack active (the combo switch)");
					releaseDoc(engDoc);
				}

				// --- RTL parsing (hebrew.xml / arabic.xml attributes) ---
				{
					const char *kRtl = R"XML(<?xml version="1.0"?>
<NotepadPlus><Native-Langue name="Hebrew" RTL="yes" filename="hebrew.xml"/></NotepadPlus>)XML";
					NppXml::Document rtlDoc = makeDoc(kRtl);
					NativeLangSpeaker rtlSpk;
					rtlSpk.init(rtlDoc, true);
					c.check(rtlSpk.isRTL() && rtlSpk.isEditZoneRTL(),
					      "init: RTL=yes with no editZoneRTL defaults the edit zone to RTL too");
					releaseDoc(rtlDoc);

					const char *kRtl2 = R"XML(<?xml version="1.0"?>
<NotepadPlus><Native-Langue name="Hebrew" RTL="yes" editZoneRTL="no" filename="hebrew.xml"/></NotepadPlus>)XML";
					NppXml::Document rtl2Doc = makeDoc(kRtl2);
					NativeLangSpeaker rtl2Spk;
					rtl2Spk.init(rtl2Doc, true);
					c.check(rtl2Spk.isRTL() && !rtl2Spk.isEditZoneRTL(),
					      "init: editZoneRTL=no keeps the edit zone LTR under an RTL UI");
					releaseDoc(rtl2Doc);
				}

				// --- LocalizationSwitcher (the name <-> file table) ---
				{
					c.check(LocalizationSwitcher::getLangFromXmlFileName(L"english.xml") == L"English",
					      "getLangFromXmlFileName: english.xml is English");
					c.check(LocalizationSwitcher::getLangFromXmlFileName(L"french.xml") == L"Français",
					      "getLangFromXmlFileName: french.xml is Français");
					c.check(LocalizationSwitcher::getLangFromXmlFileName(L"nope.xml").empty(),
					      "getLangFromXmlFileName: an unknown file answers empty");

					LocalizationSwitcher sw;
					c.check(sw.addLanguageFromXml(L"/npp/localization/english.xml"),
					      "addLanguageFromXml: a known file is added");
					c.check(!sw.addLanguageFromXml(L"/npp/localization/unknown.xml"),
					      "addLanguageFromXml: an unknown file is refused");
					c.check(sw.size() == 1,
					      "addLanguageFromXml: only the known file landed on the list");
					c.check(sw.getElementFromIndex(0).first == L"English"
					      && sw.getElementFromIndex(0).second == L"/npp/localization/english.xml",
					      "getElementFromIndex: the pair is (langName, xmlFullPath)");
					c.check(sw.getXmlFilePathFromLangName(L"English") == L"/npp/localization/english.xml",
					      "getXmlFilePathFromLangName: the name resolves back to its path");
					c.check(sw.getXmlFilePathFromLangName(L"German").empty(),
					      "getXmlFilePathFromLangName: an unlisted name answers empty");
					c.check(sw.getElementFromIndex(9).first.empty(),
					      "getElementFromIndex: an out-of-range index answers an empty pair");
					sw.clearLanguageList();
					c.check(sw.size() == 0,
					      "clearLanguageList: the PORT SEAM empties the chooser list");
				}

				// --- the shipped english.xml parses + its native strings ---
				// Native-English resource parity: the reference ships
				// english.xml and even with English selected the UI text goes
				// through it after a reload; these are the reference's own
				// native strings the port must answer identically.
				{
					const std::string engPath = std::string("Resources/localization/english.xml");
					std::ifstream f(engPath, std::ios::binary);
					if (f)   // the bundle-relative path only resolves inside the app;
					{        // the suite reads it when the CWD is the repo root
						std::string xml((std::istreambuf_iterator<char>(f)),
						                std::istreambuf_iterator<char>());
						NppXml::Document engDoc = makeDoc(xml.c_str());
						NativeLangSpeaker engSpk;
						engSpk.init(engDoc, true);
						c.check(engSpk.getNativeLang() != nullptr
						      && engSpk.getFileName() == "english.xml",
						      "english.xml: the shipped pack loads and names itself");
						c.check(engSpk.getLocalizedStrFromID("tab-untitled-string", L"") == L"new ",
						      "english.xml: the untitled-tab string is 'new ' (the port's built-in)");
						c.check(engSpk.getLocalizedStrFromID("common-error", L"") == L"Error",
						      "english.xml: common-error is 'Error'");
						std::wstring t, m;
						c.check(engSpk.getDoSaveOrNotStrings(t, m) && t == L"Save"
						      && m == L"Save file \"$STR_REPLACE$\" ?",
						      "english.xml: the DoSaveOrNot strings match the port's built-in box");
						releaseDoc(engDoc);
					}
				}

				releaseDoc(packDoc);
			}
		}

		return c.r;
	}
}
