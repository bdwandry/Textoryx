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

	std::string portVersion()
	{
		// The port's own release, from the seam. Deliberately NOT derived from
		// version(): that struct is the upstream release, and the day this port is
		// rebased on a newer one the two numbers move independently — upstream's
		// because the code being ported changed, this one because a release of the
		// port was cut. Tying them together would make the second event invisible.
		return NppPortVersionUtf8;
	}

	std::string versionString()
	{
		// resource.h:22 — `#define NOTEPAD_PLUS_VERSION L"Notepad++ v8.9.9.1"`.
		// The reference names itself and one number, because for it there is only
		// one number to name. This line carries two, because for a port there are:
		// the release of THIS project that the person installed (portVersion(), and
		// the same value the bundle, the artifact file name and the disk volume
		// carry), and the upstream release that code was ported from, spelled out
		// rather than implied.
		//
		// Showing only the upstream number was the old behaviour, and it was a
		// small lie: a reader comparing the About dialog with the GitHub release
		// they downloaded saw 8.9.9.1 against a tag of 1.0.0 and could not tell
		// which of the two was broken. Showing only the port's own number would be
		// the opposite lie — the compatibility questions plugins ask are answered by
		// the upstream number, which is why versionInternalString() stays 8.991.
		const Version v = version();
		std::ostringstream oss;
		oss << NppProductNameUtf8 << " v" << portVersion() << " (port of Notepad++ "
		    << v.major << '.' << v.minor << '.' << v.patch << '.' << v.rev << ')';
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
