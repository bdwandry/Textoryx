#!/usr/bin/env python3
"""tools/package.py — make the artifacts a release consists of (Phase 81).

The Windows counterpart of this file is a pair of batch scripts and an NSIS
script:

    PowerEditor/installer/packageAll.bat      assembles the package folders,
                                              zips them, runs the installer
                                              builds, renames the artifacts
    PowerEditor/installer/sign-installers.bat  Authenticode-signs the results
    PowerEditor/installer/nppSetup.nsi        the installer itself

and what they produce is four kinds of artifact, all named `npp.<version>.<kind>`:

    npp.8.9.9.1.Installer.x64.exe        an NSIS installer (wizard, components,
                                         registry writes, uninstaller)
    npp.8.9.9.1.Installer.x64.msi        the MSI for managed deployment
    npp.8.9.9.1.portable.x64.zip         the portable package, run in place
    npp.8.9.9.1.portable.minimalist.7z   the same without the optional folders

macOS has no installer and no MSI. A Mac application *is* its directory, and the
distribution convention is a disk image the user drags out of: the `.app` and a
shortcut to `/Applications`, nothing else. So the artifact set here is the
reference's, with the two kinds that have no macOS counterpart dropped and named
as such:

    textoryx.8.9.9.1.Installer.arm64.dmg   the installer's counterpart — the
                                           artifact a user downloads and
                                           installs from
    textoryx.8.9.9.1.portable.arm64.zip    the portable package's counterpart,
                                           and the format notarization is
                                           delivered in

The stem is the port's own (`ARTIFACT_STEM`), not the reference's `npp`: the two
artifacts above are Textoryx's, named by the reference's scheme.

Signing is where the two platforms differ most, and the difference is not a
command-line flag. Windows signs a *file*: Authenticode puts a signature inside
the PE and the installer, and nothing else is checked. macOS signs a *seal*: the
code signature hashes the executable and every resource in the bundle, so a
bundle is a locked box, and on top of that seal sit three further steps the
reference has no equivalent of — the hardened runtime, notarization by Apple's
service, and Gatekeeper's assessment at first launch. This tool does the seal and
the hardened runtime; it *reports* the other two rather than pretending, because
they need a paid developer certificate and a network round trip that no build
tree can make on its own. `--identity` supplies the certificate and the tool then
does the whole job.

Run it:

    python3 tools/package.py all              stage, sign, verify, dmg, zip, report
    python3 tools/package.py plan --json      what would be produced, as data
    NPP_SIGN_IDENTITY="Developer ID Application: …" python3 tools/package.py all
    python3 tools/package.py --help

It never writes inside the build product: everything happens in a staging
directory, so running this next to a running instance of the app cannot make the
two disagree.
"""

import argparse
import hashlib
import embed_wine
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

PORT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REFERENCE = os.path.abspath(os.path.join(PORT, "..", "notepad-plus-plus"))
ENTITLEMENTS = os.path.join(PORT, "Resources", "Textoryx.entitlements")
PRODUCT = "Textoryx"
VOLICON = None  # a volume icon needs a bundle-scoped icns; see docs/PACKAGING.md

# The artifact stem. The reference's naming (installer/nppSetup.nsi:42-46 and
# packageAll.bat:176-206) is `npp.<version>.<kind>.<arch>.<ext>`, and the stem is
# its own product's name. The port keeps the scheme and uses its own stem, so the
# files on a download page say which product they are: textoryx.8.9.9.1.Installer
# .arm64.dmg next to npp.8.9.9.1.Installer.x64.exe, rather than two files that
# both claim to be Notepad++'s installer.
ARTIFACT_STEM = "textoryx"
KINDS = {
	"dmg": "Installer",
	"zip": "portable",
}


def warn(msg):
	sys.stderr.write("note:   %s\n" % msg)


def say(msg):
	sys.stderr.write("        %s\n" % msg)


def die(msg, code=1):
	sys.stderr.write("FAIL:   %s\n" % msg)
	sys.exit(code)


def run(argv, cwd=None, capture=False, expected=0):
	"""Run one external command, echoing it. Every external tool this file uses is
	named in docs/PACKAGING.md, and the exit status is checked: a packaging script
	that ignores a nonzero status is how a broken artifact gets shipped."""
	proc = subprocess.run(argv, cwd=cwd, stdout=subprocess.PIPE if capture else None,
	                      stderr=subprocess.PIPE, text=True)
	if proc.returncode != expected:
		sys.stderr.write("        $ %s\n" % " ".join(argv))
		sys.stderr.write((proc.stderr or "")[-2000:])
		die("command exited %d: %s" % (proc.returncode, " ".join(os.path.basename(a) for a in argv)))
	return proc.stdout or ""


# ---------------------------------------------------------------------------
# the facts this tool works from
# ---------------------------------------------------------------------------

def arch_name():
	"""The bundle's architecture, as the artifact name spells it.

	The reference builds one package per Windows architecture
	(`nppSetup.nsi:42-46`: x86, x64, arm64). The port targets Apple Silicon only
	(AGENTS.md rule 4), so there is one name; `--arch` overrides it for a build
	that has been ported to another slice, and `qa/phase81` checks that the name
	and the bundle's actual `lipo` architecture agree.
	"""
	out = run(["uname", "-m"], capture=True).strip()
	return {"arm64": "arm64", "aarch64": "arm64", "x86_64": "x64"}.get(out, out)


def product_version(config):
	"""CFBundleVersion — the PORT's own release number, from NppPortVersion.

	It names the artifacts and the mounted volume, exactly as the reference's
	CFBundleVersion names its `npp.<version>.Installer.x64.exe`. It is NOT the
	upstream version: that is `NppCore::version()` and it stays what plugins are
	told. Neither number is written here: this tool reads both from their homes, so
	cutting a release is an edit in one file and not an edit here.
	"""
	b = bundle_path(config)
	with open(os.path.join(b, "Contents", "Info.plist"), "rb") as fh:
		info = plistlib.load(fh)
	for key in ("CFBundleVersion", "CFBundleShortVersionString"):
		if key in info:
			return str(info[key]), info
	die("the built bundle carries no version key: %s" % b)


def bundle_path(config):
	return os.path.join(PORT, "build", "Products",
	                    config, "%s.app" % PRODUCT)


class Plan:
	"""Everything a run will do, computed before anything is touched.

	`plan` prints this and stops. It is also what `--json` serialises, because a
	harness should assert on the same object the tool acts on rather than
	re-deriving the names with a second implementation.
	"""

	def __init__(self, args):
		self.config = args.config
		self.identity = args.identity
		self.adhoc = not args.identity
		self.hardened = not args.no_hardened
		self.src = bundle_path(self.config)
		if not os.path.isdir(self.src):
			die("the %s bundle is not built: %s\n"
			    "        build it first: xcodebuild -scheme \"%s\" -configuration %s …"
			    % (self.config, self.src, PRODUCT, self.config))
		self.version, self.info = product_version(self.config)
		self.short_version = str(self.info.get("CFBundleShortVersionString", ""))
		self.bundle_id = str(self.info.get("CFBundleIdentifier", ""))
		self.arch = args.arch or arch_name()
		self.out = args.out or os.path.join(PORT, "build", "pkg", self.version)
		self.stage = os.path.join(self.out, "stage")
		self.dmg_root = os.path.join(self.out, "dmg")
		self.app = os.path.join(self.stage, "%s.app" % PRODUCT)
		self.dmg = os.path.join(self.out, "%s.%s.%s.%s.dmg"
		                        % (ARTIFACT_STEM, self.version, KINDS["dmg"], self.arch))
		self.zip = os.path.join(self.out, "%s.%s.%s.%s.zip"
		                        % (ARTIFACT_STEM, self.version, KINDS["zip"], self.arch))
		self.volume = "%s %s" % (PRODUCT, self.short_version)
		self.entitlements = args.entitlements or ENTITLEMENTS
		if not os.path.isfile(self.entitlements):
			die("the entitlements file is missing: %s" % self.entitlements)
		# Parse it here, before anything is copied or signed. codesign's own plist
		# reader is lenient enough to accept a file that `plutil` and Gatekeeper's
		# toolchain will not agree about, and a bundle signed from a malformed
		# request is the worst kind of artifact: it builds, it runs, and the
		# entitlement in it is not the one the file appeared to ask for.
		try:
			with open(self.entitlements, "rb") as fh:
				asked = plistlib.load(fh)
		except Exception as exc:
			die("%s is not a plist codesign can be trusted with: %s"
			    % (self.entitlements, exc))
		if not isinstance(asked, dict) or not asked:
			die("%s asks for no entitlements at all" % self.entitlements)
		self.sign_args = ["--force", "--sign", self.identity or "-",
		                  "--entitlements", self.entitlements]
		if self.hardened:
			# `--options runtime` is the hardened runtime. Its library validation is
			# what the entitlements file's one substantive key exists to relax, and
			# `qa/phase81/run.sh` proves that relationship by signing twice.
			self.sign_args += ["--options", "runtime"]
		if not self.adhoc:
			# A secure timestamp is what keeps a signature valid after the
			# certificate expires. An ad-hoc signature has no certificate to age, and
			# codesign has no timestamp to fetch for it. No `--deep`: the one code
			# object nested in the bundle since Phase 103 — the updater helper at
			# Contents/Resources/updater/gup — is signed innermost-first by
			# cmd_sign, so `--deep` would only hide it if something unsealed ever
			# did get in.
			self.sign_args += ["--timestamp"]

	def as_dict(self):
		return {
			"config": self.config,
			"identity": self.identity or "-",
			"tier": "adhoc" if self.adhoc else "identity",
			"hardened": self.hardened,
			"source_bundle": self.src,
			"staged_bundle": self.app,
			"version": self.version,
			"short_version": self.short_version,
			"bundle_id": self.bundle_id,
			"arch": self.arch,
			"volume_name": self.volume,
			# The two names a gate needs in order to check the other names. The
			# reference's scheme is `<stem>.<version>.<kind>.<arch>.<ext>`
			# (installer/nppSetup.nsi:42-46, packageAll.bat:176-206), and `qa/phase81`
			# and `qa/phase83` both prove the files on disk match it — so they ask the
			# plan what the stem is instead of each carrying its own copy of it.
			"product": PRODUCT,
			"artifact_stem": ARTIFACT_STEM,
			"entitlements": os.path.relpath(self.entitlements, PORT),
			"artifacts": {
				"dmg": {"path": self.dmg, "kind": KINDS["dmg"],
				        "reference_counterpart": "npp.<ver>.Installer.x64.exe"},
				"zip": {"path": self.zip, "kind": KINDS["zip"],
				        "reference_counterpart": "npp.<ver>.portable.x64.zip"},
			},
			"not_shipped": {
				"msi": "no installer database on macOS — a `.app` is installed by "
				       "moving it, so there is nothing for an MSI to install",
				"minimalist": "the reference's minimalist package is the portable "
				              "package minus the optional folders; a bundle cannot "
				              "be partially shipped — its resources are sealed",
				"uninstaller": "the uninstaller exists because Windows keeps "
				               "registry entries and a Start-Menu group; deleting "
				               "the bundle and the settings folder is the whole "
				               "uninstall here",
			},
		}


def cmd_plan(args):
	plan = Plan(args)
	if args.json:
		print(json.dumps(plan.as_dict(), indent=1))
		return 0
	d = plan.as_dict()
	say("source     %s" % d["source_bundle"])
	say("version    %s (short %s, id %s)" % (d["version"], d["short_version"], d["bundle_id"]))
	say("arch       %s" % d["arch"])
	say("identity   %s — %s" % (d["identity"], "ad-hoc: Gatekeeper will not accept it"
	                           if d["tier"] == "adhoc" else "a real certificate"))
	say("hardened   %s" % ("yes (--options runtime)" if d["hardened"] else "no"))
	say("entitlements %s" % d["entitlements"])
	say("volume     %s" % d["volume_name"])
	for name, a in d["artifacts"].items():
		say("%-8s %s" % (name, os.path.relpath(a["path"], PORT)))
		say("         the reference ships %s" % a["reference_counterpart"])
	for name, why in d["not_shipped"].items():
		say("%-8s not shipped — %s" % (name, why))
	return 0


# ---------------------------------------------------------------------------
# staging and signing
# ---------------------------------------------------------------------------

def cmd_stage(args, plan=None):
	plan = plan or Plan(args)
	if os.path.isdir(plan.out):
		shutil.rmtree(plan.out)
	os.makedirs(plan.stage)
	# `ditto`, not `cp -R`: it is the copy that preserves the metadata a bundle
	# needs (resource forks are gone, but symlinks, permissions and the quarantine
	# and provenance xattrs are not, and `cp` has historically flattened some of
	# that). Everything in this file that copies or packs a bundle uses ditto.
	run(["ditto", plan.src, plan.app])
	say("staged %s" % os.path.relpath(plan.app, PORT))
	# Phase 110 — the owner's amendment: Wine ships inside the artifact, so a
	# user downloads the release and runs it with nothing to install. The pinned
	# official build is embedded into Resources/wine with its manifest and the
	# LGPL notice beside it; a manifest that is not the pin is an error, not a
	# silent overwrite, and the directory stays replaceable by the owner. The
	# bridge's stub host rides beside it: the helper process needs both halves.
	embed_wine.ensure_embedded(plan.app)
	stub_src = os.path.join(PORT, "qa", "phase109", "build", "stubhost.exe")
	if not os.path.exists(stub_src):
		die("no qa/phase109/build/stubhost.exe — run zsh qa/phase109/build.sh "
		    "first; the bridge's stub host is part of the bundle now")
	stub_dest_dir = os.path.join(plan.app, "Contents", "Resources", "bridge")
	os.makedirs(stub_dest_dir, exist_ok=True)
	shutil.copy2(stub_src, os.path.join(stub_dest_dir, "stubhost.exe"))
	say("embedded the bridge's stub host into Contents/Resources/bridge")
	if plan.adhoc:
		warn("no identity: NPP_SIGN_IDENTITY is unset, so the bundle is signed ad-hoc. "
		     "It runs on this machine and nowhere else that Gatekeeper watches.")
	return plan


def cmd_sign(args, plan=None):
	plan = plan or cmd_stage(args)
	if args.resign_without_entitlements:
		# The harness's control arm: the same hardened bundle with no entitlements,
		# so that "the entitlement is what makes plugins load" is a measured claim
		# rather than an assertion in a comment.
		argv = ["codesign", "--force", "--sign", "-"]
		if plan.hardened:
			argv += ["--options", "runtime"]
		argv += [plan.app]
		run(argv)
		say("signed WITHOUT entitlements (the control arm)")
		return plan
	# Phase 103 — the bundle carries one nested code object now: the updater
	# helper at Contents/Resources/updater/gup (the build's copy script puts it
	# there; the app's own parameter line names that path — NppUpdater.cpp's
	# pathsFrom). Innermost first, as codesign's model requires: the helper is
	# signed with the same identity but WITHOUT the entitlements file (the
	# helper loads no plugins and needs no library-validation relief) and
	# WITHOUT the hardened runtime (it runs the file operations a hardened
	# process would need entitlements for — and the reference's gup.exe carries
	# no special rights either; it is the app's own updater, launched by the app
	# with the app's trust). The bundle's seal then covers a nested code object
	# that is signed, which is what makes the whole seal verifiable.
	helper = os.path.join(plan.app, "Contents", "Resources", "updater", "gup")
	if os.path.isfile(helper):
		helper_args = ["--force", "--sign", plan.identity or "-"]
		if not plan.adhoc:
			helper_args += ["--timestamp"]
		run(["codesign"] + helper_args + [helper])
		say("signed the nested updater helper as %s"
		    % ("ad-hoc" if plan.adhoc else plan.identity))
	run(["codesign"] + plan.sign_args + [plan.app])
	say("signed %s as %s%s" % (os.path.relpath(plan.app, PORT),
	                           "ad-hoc" if plan.adhoc else plan.identity,
	                           " with the hardened runtime" if plan.hardened else ""))
	return plan


def entitlements_of(path):
	"""The entitlements a signed bundle actually carries, as a dict.

	The only answer that matters is the one the signature sealed in: the file on
	disk says what was asked for, the bundle says what was granted. Getting it out
	depends on which codesign is running — the current one writes a human-readable
	`[Dict]` dump when given a file path and XML only for the spelling it calls
	deprecated, the older one wrote XML to both — so this tries the file first and
	falls back to the XML on stdout. Both are codesign's own reading of the
	signature; neither is a guess.
	"""
	fd, tmp = tempfile.mkstemp(suffix=".plist")
	os.close(fd)
	try:
		run(["codesign", "-d", "--entitlements", tmp, path], capture=True)
		with open(tmp, "rb") as fh:
			blob = fh.read()
		if blob[:1] in (b"<", b"b") and len(blob) > 1:
			return plistlib.loads(blob)
		text = run(["codesign", "-d", "--entitlements", ":-", path], capture=True)
		start = text.find("<?xml")
		if start < 0:
			die("cannot read the entitlements of %s: codesign printed %r"
			    % (path, (blob[:40] or text[:40])))
		return plistlib.loads(text[start:].encode("utf-8"))
	finally:
		os.unlink(tmp)


def codesign_flags(path):
	"""(flags, flag text) of a signature. `codesign -dvvv` reports the signature on
	stderr — every diagnostic codesign prints about a bundle goes to stderr, which
	is the opposite of what a caller expects and the reason this reads stderr."""
	proc = subprocess.run(["codesign", "-dvvv", path], stdout=subprocess.PIPE,
	                      stderr=subprocess.PIPE, text=True)
	m = re.search(r"flags=(0x[0-9a-f]+)\(([^)]*)\)", proc.stderr or "")
	return (int(m.group(1), 16), m.group(2)) if m else (0, "")


def cmd_verify(args, plan=None):
	plan = plan or Plan(args)
	target = args.target or plan.app
	if args.json:
		flags, flagtext = codesign_flags(target)
		print(json.dumps({
			"target": target,
			"flags": flags,
			"flags_text": flagtext,
			"hardened": bool(flags & 0x10000),
			"adhoc": bool(flags & 0x2),
			"entitlements": {k: v for k, v in entitlements_of(target).items()
			                 if not k.startswith("com.apple.derived")},
		}, indent=1))
		return 0
	# --strict is the option that matters: it checks the resource seal, the
	# launcher's permissions and the plist, not just that a signature exists.
	run(["codesign", "--verify", "--strict", "--verbose=2", target])
	say("codesign --verify --strict: the seal is intact")
	# Phase 103 — the nested updater helper is part of the seal's story: the
	# app's signature gate (NppUpdater.cpp's checkModule) verifies THIS file
	# before it will run it, so a release that ships an unsealed helper would
	# disable its own updater. Verify it here, where the seal is verified.
	helper = os.path.join(target, "Contents", "Resources", "updater", "gup")
	if os.path.isfile(helper):
		run(["codesign", "--verify", "--strict", "--verbose=2", helper])
		say("codesign --verify --strict: the nested updater helper is intact")
	flags, flagtext = codesign_flags(target)
	say("signature flags: %s (%s)" % (hex(flags), flagtext or "none"))
	if plan.hardened and not flags & 0x10000:
		die("the bundle was expected to carry the hardened runtime flag (0x10000)")
	granted = {k: v for k, v in entitlements_of(target).items()
	           if not k.startswith("com.apple.derived")}
	requested = {}
	with open(plan.entitlements, "rb") as fh:
		requested = plistlib.load(fh)
	for key in sorted(requested):
		if key not in granted:
			die("entitlement %s was requested and is not in the signature" % key)
		if granted[key] != requested[key]:
			die("entitlement %s: bundle says %r, the file says %r"
			    % (key, granted[key], requested[key]))
	for key in sorted(set(granted) - set(requested)):
		die("entitlement %s is in the bundle but not in %s" % (key, plan.entitlements))
	say("entitlements: %d requested, %d granted, identical" % (len(requested), len(granted)))
	# Gatekeeper's own answer. `-t install` asks the question a first launch asks:
	# would you be allowed to run this if you had just downloaded it? For an ad-hoc
	# bundle the honest answer is no, and it is worth printing that, because the
	# whole point of the reference's `signtool` step is that a user can tell where
	# the bits came from — an ad-hoc signature says "somebody's build machine".
	#
	# One trap, measured on the machine this phase was written on: if Gatekeeper
	# has been turned off globally (`spctl --master-disable`, the "allow apps from
	# anywhere" setting), `spctl --assess` answers *accepted* for everything and
	# puts `override=security disabled` in its reason. A script that read only the
	# exit status would report a green light that means nothing, so the override is
	# checked and the verdict is called inconclusive when it is set.
	gate = subprocess.run(["spctl", "-a", "-vv", "-t", "install", target],
	                      stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
	reason = " ".join((gate.stdout or "").strip().splitlines()[-1:])
	if "override=security disabled" in reason:
		say("spctl --assess -t install: inconclusive — Gatekeeper assessment is turned "
		    "off on this machine (%s)" % reason)
		say("  so this machine cannot tell an accepted bundle from a rejected one; the "
		    "signature, the entitlements and the seal above are the checks that mean "
		    "something here")
	elif gate.returncode == 0:
		say("spctl --assess -t install: accepted (%s)" % reason)
		say("  acceptance needs a Developer ID certificate and a notarization ticket")
	else:
		say("spctl --assess -t install: rejected (%s)" % reason)
		if plan.adhoc:
			say("  expected for an ad-hoc signature: distribute with a Developer ID "
			    "identity and the `notarize` step")
	return 0


# ---------------------------------------------------------------------------
# the artifacts
# ---------------------------------------------------------------------------

def dmg_root(plan):
	"""The directory tree that becomes the mounted volume.

	macOS users expect exactly two things in a download: the application and a
	shortcut into /Applications. The symlink is resolved by Finder at the moment
	the user double-clicks it, which is why the volume can be read-only and the
	copy still works — the same reason the reference's install directory can hold
	`doLocalConf.xml`: here it cannot, and docs/PACKAGING.md says which behaviour
	that costs.
	"""
	if os.path.isdir(plan.dmg_root):
		shutil.rmtree(plan.dmg_root)
	os.makedirs(plan.dmg_root)
	run(["ditto", plan.app, os.path.join(plan.dmg_root, "%s.app" % PRODUCT)])
	os.symlink("/Applications", os.path.join(plan.dmg_root, "Applications"))
	# The license beside the application: the reference installs `LICENSE` next to
	# the exe (mainSectionFuncs.nsh:92) and the portable package carries it as
	# `license.txt` (packageAll.bat:69). In a bundle the same file is inside
	# Contents/Resources, where no user looks, so the DMG shows it too.
	lic = os.path.join(plan.dmg_root, "LICENSE")
	shutil.copyfile(os.path.join(PORT, "Resources", "LICENSE"), lic)
	for name in ("tabContextMenu_example.xml", "toolbarButtonsConf_example.xml"):
		shutil.copyfile(os.path.join(PORT, "Resources", name),
		                os.path.join(plan.dmg_root, name))
	return plan.dmg_root


def cmd_dmg(args, plan=None):
	plan = plan or cmd_sign(args)
	root = dmg_root(plan)
	# UDZO is the compressed read-only image — the format every Mac download is,
	# and the read-only part is load-bearing: it is what proves the app never needs
	# to write into its own bundle, which is the property a Windows install
	# directory quietly permits. `-imagekey zlib-level=9` for size.
	run(["hdiutil", "create", "-volname", plan.volume, "-srcfolder", root,
	     "-ov", "-format", "UDZO", "-imagekey", "zlib-level=9", plan.dmg])
	run(["hdiutil", "verify", plan.dmg])
	say("%s (%s)" % (os.path.relpath(plan.dmg, PORT), sizeof(plan.dmg)))
	return plan


def cmd_zip(args, plan=None):
	plan = plan or cmd_sign(args)
	# `--keepParent` gives the archive a top-level folder, `--sequesterRsrc` keeps
	# resource forks out of the way, and ditto (rather than zip) is the one that
	# preserves the permission bits and symlinks a code signature covers. A bundle
	# zipped with plain `zip` and unzipped can fail `codesign --verify` — the
	# classic packaging bug this step exists to catch, so `verify` is run on the
	# *extracted* copy in qa/phase81, not on the staged one.
	run(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", plan.app, plan.zip])
	say("%s (%s)" % (os.path.relpath(plan.zip, PORT), sizeof(plan.zip)))
	return plan


def cmd_notarize(args, plan=None):
	plan = plan or cmd_sign(args)
	if plan.adhoc:
		die("notarization needs a Developer ID certificate: set NPP_SIGN_IDENTITY.\n"
		    "        An ad-hoc bundle cannot be notarized — Apple's service rejects\n"
		    "        it, and Gatekeeper would reject the result either way.")
	if not args.notarize:
		die("notarization talks to Apple over the network and needs credentials:\n"
		    "        re-run with --notarize to mean it (xcrun notarytool, then stapler)")
	# Notarize the zip, staple the ticket onto the bundle, then rebuild the DMG so
	# the stapled ticket travels with it. The submission is the zip because that is
	# the format the service accepts for a signed app bundle.
	run(["xcrun", "notarytool", "submit", plan.zip, "--keychain-profile", args.keychain_profile,
	     "--wait"])
	run(["xcrun", "stapler", "staple", plan.app])
	run(["xcrun", "stapler", "validate", plan.app])
	cmd_dmg(args, plan)
	return plan


def sizeof(path):
	n = os.path.getsize(path)
	for unit in ("B", "KB", "MB", "GB"):
		if n < 1024:
			return "%d %s" % (n, unit) if unit == "B" else "%.1f %s" % (n, unit)
		n /= 1024.0
	return "%.1f TB" % n


def cmd_report(args, plan=None):
	plan = plan or Plan(args)
	rows = []
	for name in ("dmg", "zip"):
		path = getattr(plan, name)
		if not os.path.isfile(path):
			warn("%s was not produced" % os.path.basename(path))
			continue
		digest = hashlib.sha256()
		with open(path, "rb") as fh:
			for chunk in iter(lambda: fh.read(1 << 20), b""):
				digest.update(chunk)
		rows.append((os.path.basename(path), sizeof(path), digest.hexdigest()[:32]))
	if args.json:
		print(json.dumps({"artifacts": [{"name": n, "size": s, "sha256": h}
		                                for n, s, h in rows]}, indent=1))
		return 0
	for name, size, digest in rows:
		say("%-40s %8s  sha256:%s…" % (name, size, digest))
	say("sha256 is what the reference's release page publishes beside each download;")
	say("a user who cannot check the hash cannot check the download.")
	return 0


def cmd_all(args):
	plan = cmd_stage(args)
	plan = cmd_sign(args, plan)
	plan = cmd_verify(args, plan)
	plan = cmd_dmg(args, plan)
	plan = cmd_zip(args, plan)
	if args.notarize:
		plan = cmd_notarize(args, plan)
	return cmd_report(args, plan)


# ---------------------------------------------------------------------------
# the command line
# ---------------------------------------------------------------------------

def main(argv):
	p = argparse.ArgumentParser(
		description="Build the signed .app, the DMG and the portable zip (Phase 81).",
		epilog="The default identity is ad-hoc (\"-\"), which signs a bundle that runs "
		       "on the machine that built it. Set NPP_SIGN_IDENTITY to a "
		       "\"Developer ID Application: …\" identity for a distributable one.")
	p.add_argument("command", choices=["plan", "stage", "sign", "verify", "dmg", "zip",
	                                   "notarize", "report", "all"])
	p.add_argument("--config", default="Release", choices=["Debug", "Release"])
	p.add_argument("--identity", default=os.environ.get("NPP_SIGN_IDENTITY") or None,
	               help="codesign identity; default: ad-hoc")
	p.add_argument("--no-hardened", action="store_true",
	               help="sign without the hardened runtime (never for a release)")
	p.add_argument("--resign-without-entitlements", action="store_true",
	               help="the control arm qa/phase81 uses to measure the entitlement")
	p.add_argument("--entitlements", help="override the entitlements file")
	p.add_argument("--arch", help="the architecture field of the artifact names")
	p.add_argument("--out", help="the output directory (default build/pkg/<version>)")
	p.add_argument("--target", help="verify/inspect this bundle instead of the staged one")
	p.add_argument("--notarize", action="store_true", help="really submit to Apple")
	p.add_argument("--keychain-profile", default="textoryx-macos",
	               help="xcrun notarytool keychain profile")
	p.add_argument("--json", action="store_true", help="machine-readable output")
	args = p.parse_args(argv)

	handlers = {"plan": cmd_plan, "stage": cmd_stage, "sign": cmd_sign,
	            "verify": cmd_verify, "dmg": cmd_dmg, "zip": cmd_zip,
	            "notarize": cmd_notarize, "report": cmd_report, "all": cmd_all}
	rc = handlers[args.command](args)
	# The steps that do work return the Plan so `all` can thread it through; only
	# the exit status may reach the shell.
	return rc if isinstance(rc, int) else 0


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
