// NppBufferSelfTest.h — in-process verification of the Phase-8 Buffer port
// (Buffer data model, FileManager basics, NppFileStatus, NppCommon path/
// string helpers, NppAppDefaults seam).
//
// Runs against a fake ScintillaEditView engine and real temp files; called
// at startup from main.mm next to NppCore::selfTest().
#pragma once

#include "NppSelfTest.h" // reuses NppCore::SelfTestResult

namespace NppCore
{
	SelfTestResult bufferSelfTest();
}
