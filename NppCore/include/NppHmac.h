// NppHmac.h — the shortcuts.xml integrity check's two primitives (Phase 44).
//
// Windows source: PowerEditor/src/MISC/hmac/hmac.h:11-21 (getMachineGUID) and
//                 :24-58 (computeHMAC).
//
// The reference keys an HMAC-SHA256 over the shortcuts.xml bytes with the
// machine's GUID, keeps the digest in config.xml
// (<GUIConfig name="shortcutsXmlHMAC" value="…"/>) and refuses to run a saved
// macro or user command while the two disagree (NppCommands.cpp:4337-4381,
// NppBigSwitch.cpp:1689-1736). The point is that hand-edited shortcuts.xml —
// macros being an arbitrary command chain, and the Run menu's user commands
// being an arbitrary command line — must be reviewed before they execute.
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * `RegOpenKeyExA(HKLM\SOFTWARE\Microsoft\Cryptography)` +
//     `RegQueryValueExA("MachineGuid")` → **Tier-3**: the I/O Kit registry's
//     `IOPlatformUUID` on the `IOPlatformExpertDevice` — the same "one stable
//     id of this physical machine" role, installed at factory time and stable
//     across reboots. "" when the lookup fails, like the reference's "" when
//     the registry key does not open.
//   * `BCryptOpenAlgorithmProvider(BCRYPT_SHA256_ALGORITHM,
//     BCRYPT_ALG_HANDLE_HMAC_FLAG)` + `BCryptHashData` + `BCryptFinishHash` →
//     **Tier-2**: `CCHmac(kCCHmacAlgSHA256, …)` (CommonCrypto). Same algorithm,
//     same key, same input bytes, so the same digest; the `%02x` lowercase hex
//     encoding is reproduced verbatim, because the digest string is what
//     config.xml stores and what the comparison uses.
//
// Digests are therefore *machine*-comparable but not *platform*-comparable: a
// config.xml copied from a Windows install carries that machine's digest, so the
// first macro run on the Mac reports the file as unreviewed — which is exactly
// the behaviour the reference wants on a fresh machine.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>

// hmac.h:11 — the machine's stable identifier (Tier-3: IOPlatformUUID).
std::string getMachineGUID();

// hmac.h:24 — HMAC-SHA256(key, data) as lowercase hex.
std::string computeHMAC(const std::string& key, const std::string& data);
