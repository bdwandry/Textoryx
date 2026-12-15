#!/usr/bin/env python3
"""make_localization.py — the port's English language pack.

Source: <reference>/PowerEditor/installer/nativeLang/english.xml (read-only,
        pinned at the commit docs/PORTING_CONVENTIONS.md records).
Output: Resources/localization/english.xml

The file is the reference's, and nearly all of it is copied unchanged: every id,
every attribute, every order, every one of the `<!-- HowToReproduce: … -->` notes
the upstream file carries. The one thing done to it is what the Textoryx rebrand
does to every user-visible string in this tree — where the sentence means *this
application*, it says Textoryx:

    <Item id="47000" name="About Notepad++"/>     →  name="About Textoryx"
    <DocReloadWarning … lose the changes made in Notepad++?"/>  →  … in Textoryx?

The rule and the exceptions are not this script's to invent: they live in
`tools/product_name.py`, which `gen_menu_mnemonics.py` uses for the same job on
the menu titles, so the two generators cannot drift. In short — a string that
names the upstream project rather than this one keeps the upstream's name. The
five Help-menu rows are the clearest case: "Notepad++ Home" opens
notepad-plus-plus.org, and renaming the row would misdescribe the page it opens.
`edit-readonlyInNotepad++` is not a label at all: it is the `subMenuId` key the
code looks the entry up by (NppLocalization.cpp's menu positions), so renaming it
would break the lookup, not the spelling.

Comments are untouched for the same kind of reason: a `HowToReproduce` note is
documentation about how the Windows program behaves, and it is read by whoever
maintains the upstream file, not by a user of this one.

The pack is not loaded at boot — English is compiled in, and
`changeMenuLang` is inert until a user switches language (that is the
`p61: no nativeLang.xml is loaded` the suite asserts). It is what a person gets
when they *do* switch to English, which is exactly why it needs the same
treatment as the compiled-in strings rather than a pass.

Usage: python3 tools/make_localization.py [path-to-reference-repo]
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import product_name

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
REF = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(REPO), "notepad-plus-plus")

SRC = os.path.join(REF, "PowerEditor", "installer", "nativeLang", "english.xml")
OUT = os.path.join(REPO, "Resources", "localization", "english.xml")

HEADER = ("""<!-- Resources/localization/english.xml — Textoryx's English language pack.

     Generated from the reference's PowerEditor/installer/nativeLang/english.xml
     by tools/make_localization.py, and identical to it except where a sentence
     names this application: those say Textoryx. The five rows that name the
     upstream project's own pages, the `edit-readonlyInNotepad++` subMenuId key
     and every `HowToReproduce` comment keep Notepad++'s name — the rule and the
     list are in tools/product_name.py.

     This file is not loaded at boot. English is compiled into the application,
     and this pack is what a user gets when they choose English in Settings >
     Preferences > General > Localization.
-->\n""")


def main():
    src = open(SRC, encoding="utf-8").read()

    # The comments are protected first, by stashing them: a HowToReproduce note
    # quotes the Windows program's behaviour, and the substitution below is a
    # plain text replacement that cannot tell a comment from a label.
    comments = []

    def stash_comment(m):
        comments.append(m.group(0))
        return "\x00C%d\x00" % (len(comments) - 1)

    text = re.sub(r"<!--.*?-->", stash_comment, src, flags=re.S)

    # strict: this is a whole file, so every keep-list entry has to be in it.
    text, replaced, kept = product_name.rename(text, strict=True)

    text = re.sub(r"\x00C(\d+)\x00", lambda m: comments[int(m.group(1))], text)
    assert "\x00" not in text

    # The XML declaration has to stay the first thing in the file, so the note
    # about provenance goes directly after it.
    head, sep, rest = text.partition("\n")
    assert head.startswith("<?xml"), head
    out = head + "\n" + HEADER + rest.lstrip("\n")
    open(OUT, "w", encoding="utf-8").write(out)

    print("%s: %d occurrence(s) renamed to %s, %d kept"
          % (os.path.relpath(OUT, REPO), replaced, product_name.PRODUCT, kept))
    for s, why in product_name.KEEP:
        print("  kept %d x %-46s %s" % (out.count(s), s, why))
    print("  plus every comment: %d occurrence(s) of %s in them, untouched"
          % (sum(c.count(product_name.REFERENCE) for c in comments),
             product_name.REFERENCE))


if __name__ == "__main__":
    main()
