#!/usr/bin/env python3
"""product_name.py — the one product-name table every generator shares.

The product is Textoryx. The reference it is a port of is Notepad++, and its
sources say so in thousands of strings. So every generator that copies text out
of the reference has to answer the same question for every occurrence it meets:

    does this sentence mean *this application*, or does it name the Windows one?

A sentence that means this application says Textoryx. A sentence that names the
upstream program keeps Notepad++'s name, because renaming it would misdescribe
what the row opens or what the file is. The rule and its full keep-list are
written down on the C++ side in `NppCore/include/NppProductName.h`; this module
is the same rule for the Python side, so a generator cannot invent its own.

Two generators use it:

  * `tools/gen_menu_mnemonics.py` — the menu titles, which become the mnemonic
    table the owner-drawn menu chrome looks up by title;
  * `tools/make_localization.py` — the English language pack.

Both apply it the same way: protect the KEEP strings, substitute the rest, put
the protected ones back. The order matters — the substitution is a plain text
replacement, so an unprotected `edit-readonlyInNotepad++` would become
`edit-readonlyInTextoryx` and the menu-position lookup that uses that key as a
literal would stop finding its entry.

Usage (as a library):

    import product_name
    text, replaced, kept = product_name.rename(text)
"""
PRODUCT = "Textoryx"
REFERENCE = "Notepad++"

# Strings that keep the upstream's name, each with the reason. Longest first is
# not required — every entry is protected as a whole before any substitution
# happens — but each entry has to be an exact substring of the input it protects.
KEEP = [
    ("edit-readonlyInNotepad++",
     "the subMenuId key the menu-position table looks the entry up by "
     "(NppLocalization.cpp's menu positions), not a label"),
    ("Notepad++ User Defined Languages Collection",
     "the row opens the upstream project's UDL collection"),
    ("Notepad++ Online User Manual", "the row opens npp-user-manual.org"),
    ("Notepad++ Community (Forum)", "the row opens community.notepad-plus-plus.org"),
    ("Notepad++ Project Page", "the row opens the upstream repository"),
    ("Notepad++ Home", "the row opens notepad-plus-plus.org"),
]

# What the code keeps, for the record: identifiers and persisted data, never
# user-visible text. `NppCore/include/NppProductName.h` carries the same list
# with the citations; it is repeated here only so a reader of this file does not
# have to go and find it.
KEEP_IDENTIFIERS = """
    Npp*, NppCore, NPPM_*, IDM_*, NppReleasesUrl, the file names
    `L"Notepad++::InternalFunction"` and `@"notepad++"` — keys persisted in
    config.xml, and the reason a Windows-written <PluginDlg> chapter still
    loads here
    `-chkCertName=NOTEPAD++` and the updater's Authenticode signer constants
    `notepad++.exe` in the fixtures that test Windows-written config files
    the `.npp` session extension, `nppPluginList.json`, `english.xml`'s
    `HowToReproduce` comments — upstream data, read as the upstream wrote it
    every `file:line` citation in the tree: it points at the reference's source,
    which does not rename itself
"""


def rename(text, keep=KEEP, strict=False):
    """Replace every product-naming occurrence of REFERENCE with PRODUCT.

    Returns `(text, replaced, kept)`: the rewritten text, how many occurrences
    became PRODUCT, and how many stayed REFERENCE because they are in `keep`.

    `strict` fails when a keep-list entry is not in `text` at all. A generator
    that processes one whole file should set it: a keep entry that matches
    nothing is an entry nobody needs, and the way to find out is to fail loudly
    rather than let it quietly stop protecting anything. A generator that calls
    this one string at a time — `gen_menu_mnemonics.py`, for one menu title —
    cannot, because no single title contains the whole list.
    """
    protected = []
    for s, _why in keep:
        if s not in text:
            if strict:
                raise SystemExit("product_name: keep-list entry is not in the "
                                 "input any more: %r" % s)
            continue
        protected.append(s)
        text = text.replace(s, "\x00K%d\x00" % (len(protected) - 1))
    kept = sum(text.count("\x00K%d\x00" % i) for i in range(len(protected)))

    replaced = text.count(REFERENCE)
    text = text.replace(REFERENCE, PRODUCT)

    for i, s in enumerate(protected):
        text = text.replace("\x00K%d\x00" % i, s)
    # Only this function's own placeholders are checked: a caller may be stashing
    # text of its own the same way (make_localization.py protects the comments
    # before calling), and that text comes back on the caller's terms, not ours.
    for i in range(len(protected)):
        assert "\x00K%d\x00" % i not in text, "a keep placeholder survived the restore"
    return text, replaced, kept


def remaining(text):
    """The REFERENCE occurrences `rename()` left in place, with their line numbers.

    Reporting, not a gate: `make_localization.py` prints these so the exceptions
    are visible in the generator's output instead of being discovered by whoever
    reads the file next.
    """
    out = []
    for n, line in enumerate(text.splitlines(), 1):
        if REFERENCE in line:
            why = next((w for s, w in KEEP if s in line),
                       "not a label: a comment or upstream data, left as written")
            out.append((n, line.strip()[:120], why))
    return out


def count(text):
    """`(product, reference)` — how many of each name are in `text`."""
    return text.count(PRODUCT), text.count(REFERENCE)


def _main():
    import sys
    if len(sys.argv) != 2:
        raise SystemExit("usage: python3 tools/product_name.py <file>")
    text = open(sys.argv[1], encoding="utf-8").read()
    p, r = count(text)
    print("%s: %d %s, %d %s" % (sys.argv[1], p, PRODUCT, r, REFERENCE))
    for n, line, why in remaining(text):
        print("  %5d  %s\n         kept: %s" % (n, line, why))


if __name__ == "__main__":
    _main()
