// NppTextUnicode.cpp — see NppTextUnicode.h for the porting rationale.
#include "NppTextUnicode.h"

namespace NppText
{
	bool isTextUnicodeStatistics(const unsigned char *buffer, size_t length)
	{
		if (buffer == nullptr || length < 2 || (length % 2) != 0)
			return false;

		const size_t units = length / 2;
		size_t zeroHighBytes = 0;   // odd offsets == high byte of a UTF-16LE code unit

		for (size_t i = 0; i < units; ++i)
		{
			const unsigned char low  = buffer[i * 2];
			const unsigned char high = buffer[i * 2 + 1];

			if (low == 0 && high == 0)
				return false;       // a real 0x0000 code unit ⇒ not text

			if (high == 0)
				++zeroHighBytes;
		}

		// UTF-16LE of mostly-BMP text: high bytes are zero in ~100% of units.
		// Require >= 95% to call it UTF-16LE.
		return zeroHighBytes * 100 >= units * 95;
	}

	int IsTextUnicode(const unsigned char *buffer, int length, int *flags)
	{
		if (flags == nullptr || length < 2 || buffer == nullptr)
			return 0;

		if ((*flags & IS_TEXT_UNICODE_STATISTICS) != 0)
		{
			const bool ok = isTextUnicodeStatistics(buffer, static_cast<size_t>(length));
			if (ok)
				*flags |= IS_TEXT_UNICODE_STATISTICS;
			else
				*flags &= ~IS_TEXT_UNICODE_STATISTICS;
			return ok ? 1 : 0;
		}

		return 0; // only the STATISTICS heuristic is ported (sole one Notepad++ uses)
	}
}
