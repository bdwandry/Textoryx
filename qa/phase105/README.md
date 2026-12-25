# Phase 105 — the translation packs: the UI beyond English

Phase 61 ported the whole localization mechanism — the `LocalizationSwitcher`
boot scan, `switchToLang`, the `nativeLang.xml` boot chapter, the
`NativeLangSpeaker` — but shipped `english.xml` alone, because the live
reference bottle carries `english.xml` alone (verified at the time: its
`localization/` dir holds exactly one file). The mechanism was complete; the
data was not. This phase ships the data.

## What changed

`Resources/localization/` now carries **95 packs**:

- the port's own generated `english.xml` (`tools/make_localization.py`, the
  Textoryx rebrand — unchanged by this phase), and
- the **94 non-English packs verbatim** from the reference's installer source,
  `PowerEditor/installer/nativeLang/*.xml` (the 96 files there, less
  `english.xml` — which the port generates itself — and less
  `english_customizable.xml`, an installer-time English variant the runtime
  bottle never carried, so it is not shipped either).

The bundle's `Resources/localization` is a folder resource, so the build copies
all 95 into `Contents/Resources/localization/` (7.3 MB). The boot scan
(`bootstrapLocalizationSwitcher`, `Notepad_plus_Window.cpp:220-226`) reads that
dir and adds every pack its name table knows (`localizationDefs`,
`Parameters.cpp:3027-3122`, 96 entries), so the **? ▸ Preferences ▸ General**
language combo now offers all 95. Picking one runs `switchToLang`, which copies
it to `<userPath>/nativeLang.xml`; the next boot's `loadNativeLangXml` reads it
back and the `NativeLangSpeaker` localises the UI by string id.

The packs keep the Windows program's name where they name it — they are
translations of the reference's own UI, and the port's identity rule
(`NppProductName.h`) keeps a string that names the Windows program as it is.
Only the English pack carries the Textoryx rebrand, and it is generated, not
copied.

## Steps

| step | what it proves |
|---|---|
| `plan` | this table and `run.sh`'s step list are the same list |
| `scan` | the boot scan populated the language list from the bundle: count 95, english/french/korean/arabic present, the unshipped `english_customizable` absent |
| `localized` | a French `nativeLang.xml` pre-set in the sandbox boots the UI into French — `summary-nbchar` comes back `Caractères (sans fin de ligne) :` and the status-bar template `longueur : …`, not the English defaults the seam hands in as fallback |
| `untouched` | the owner's settings tree is byte-for-byte where it was found |

## The oracle, and what is not one

The `scan` count (95) is the reference's own arithmetic: 96 installer files less
`english.xml` (the port generates it) and `english_customizable.xml` (an
installer-time variant). The `localized` strings are the exact French values in
`french.xml` (`summary-nbchar` at `:1853`), read out of the pack rather than
typed beside the code that loads it — the English fallback the seam passes would
pass a weaker check, so the French value is compared exactly. The status-bar
template is checked for its French word (`longueur`), not its placeholders,
which are substituted at draw time and are not the pack's concern.

## Known limits

- The non-English packs name the Windows program (they translate its UI); the
  Textoryx rebrand lives only in the generated English pack. A user who picks
  French sees the reference's French, which is the honest state of a translation
  of the Windows program.
- This phase ships the data and proves the mechanism end to end for one language
  (French). The other 93 packs are the same verbatim copies through the same
  scan and the same `nativeLang.xml` boot chapter; they are well-formed XML
  (all 95 parse) but are not each booted here.
