// NppCore.cpp — the version block: the reference's resource.h:20-30.
#include "NppCore.h"

#include <sstream>

#include "NppProductName.h"      // NppProductNameUtf8 — the name this product reports

namespace NppCore
{
	Version version()
	{
		// resource.h:29 — `#define VERSION_DIGITALVALUE 8, 9, 9, 1`.
		return {8, 9, 9, 1};
	}

	std::string versionString()
	{
		// resource.h:22 — `#define NOTEPAD_PLUS_VERSION L"Notepad++ v8.9.9.1"`.
		// The reference builds that string from the same four numbers it puts in
		// the file-version resource, so this is the same derivation, not a copy of
		// the literal: change version() and every notation moves with it. The one
		// difference is the name in front of the number — the reference names
		// itself, this line names Textoryx (NppProductName.h), because the string
		// is what the About dialog and the Debug Info dialog's first line show as
		// the identity of the running program. The *number* stays the reference's:
		// 8.9.9.1 is the release this port was made from, and docs/PACKAGING.md
		// keeps the port's own milestone on a separate axis.
		const Version v = version();
		std::ostringstream oss;
		oss << NppProductNameUtf8 << " v" << v.major << '.' << v.minor << '.'
		    << v.patch << '.' << v.rev;
		return oss.str();
	}

	std::string versionProductString()
	{
		// resource.h:26 — VERSION_PRODUCT_VALUE "8.9.9.1", the file-version
		// resource's product string and the reference's package-name field
		// (installer/nppSetup.nsi:42 `npp.${APPVERSION}.Installer.x64.exe`).
		const Version v = version();
		std::ostringstream oss;
		oss << v.major << '.' << v.minor << '.' << v.patch << '.' << v.rev;
		return oss.str();
	}

	std::string versionInternalString()
	{
		// resource.h:24-25 — VERSION_INTERNAL_VALUE, the X.Y form, by the rule the
		// reference writes above it: "should be X.Y : ie. if VERSION_DIGITALVALUE
		// == 4, 7, 1, 0 , then X = 4, Y = 71". So X is the major and Y is the other
		// three digits with the trailing zeros dropped — which is why 8,9,9,1 is
		// "8.991" and the comment's own example is "4.71", both reproduced here
		// rather than hardcoded. This is the number NPPM_GETNPPVERSION answers
		// (NppBigSwitch.cpp:1580) and the number the plugin index gates on
		// (Parameters.cpp:9529 feeds it to the updater's parameters).
		const Version v = version();
		std::ostringstream digits;
		digits << v.minor << v.patch << v.rev;
		std::string y = digits.str();
		while (y.size() > 1 && y.back() == '0')
			y.pop_back();
		return std::to_string(v.major) + "." + y;
	}
}
