// NppSelfTest.h — in-process verification of the ported base utilities.
//
// Runs the ported Utf8/Utf8_16/FileInterface/keys/menuCmdID code and reports
// pass/fail counts. Called at startup (visible in the console log) and later
// reused by the Xcode unit-test target (Phase 73 golden tests).
#pragma once

#include <string>

namespace NppCore
{
	struct SelfTestResult
	{
		int passed = 0;
		int failed = 0;
		std::string report; // human-readable, one line per failure
		bool allPassed() const { return failed == 0; }
	};

	SelfTestResult selfTest();
}
