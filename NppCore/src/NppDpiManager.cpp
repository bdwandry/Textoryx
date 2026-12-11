// NppDpiManager.cpp — see NppDpiManager.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppDpiManager.h"

#include <cstdlib>

namespace nppdpi
{

int mulDivRounded(int number, int numerator, int denominator)
{
	// MulDiv semantics: full-precision product/quotient with round-half-away
	// on the final division. Inputs stay inside int32 for every port call
	// (chrome metrics ≪ 46341 * 96 / values).
	const bool negative = (number < 0) ^ (numerator < 0);
	const long long n = (long long)(number < 0 ? -(long long)number : number)
	                  * (long long)(numerator < 0 ? -(long long)numerator : numerator);
	const long long den = denominator < 0 ? -(long long)denominator : (long long)denominator;
	long long q = (n + den / 2) / den;
	return negative ? (int)-q : (int)q;
}

unsigned getTextScaleFactor()
{
	// DPIManagerV2::getTextScaleFactor reads HKCU ...Accessibility\TextScaleFactor
	// (default 100). macOS exposes no equivalent user text-scale registry —
	// the documented Tier-3 mapping returns the default through the seam.
	return 100;
}

} // namespace nppdpi

NppDpiManager &nppDpiManager()
{
	static NppDpiManager sInstance;
	return sInstance;
}
