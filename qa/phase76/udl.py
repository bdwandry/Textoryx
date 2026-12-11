#!/usr/bin/env python3
r"""udl.py — the User Defined Language parser, from the reference's own feedUser*().

WHY THIS FILE EXISTS
    A `.udl.xml` file is a small language definition written by users, and the code
    that reads it is not a plain XML→struct mapping: it has three generations of
    format in it. `NppParameters::feedUserLang` (`Parameters.cpp:4353`) reads
    `UserLang`/`Settings`/`KeywordLists`/`Styles`, and inside
    `feedUserKeywordList` (`Parameters.cpp:5180`) two legacy branches REWRITE the
    text as they read it:

      * a pre-2.0 `<Keywords name="Delimiters">` holds a 6-character string, and the
        reader scatters its characters into the 24-slot `00 … 23` list, skipping any
        slot whose character is `'0'` (`Parameters.cpp:5201-5215`);
      * a pre-2.0 `<Keywords name="Comment">` gets ` 0`→` 00`, ` 1`→` 03`,
        ` 2`→` 04`, `" 01 02"` appended, and a leading space stripped
        (`Parameters.cpp:5216-5239`);
      * everything else goes through `globalMappper().keywordIdMapper`, and a value
        of 30720 characters or more is replaced by the literal text
        `"imported string too long, needs to be < max_char(30720)"`
        (`Parameters.cpp:5243-5252`).

    A port can satisfy "the UDL dialog shows my keywords" while getting all three of
    those wrong, because the ordinary case hides them. The fixtures here are built
    around them.

THE MAPPER TABLES  (`mappers`, `contract`)
    `GlobalMappers` (`UserDefineDialog.h:42-243`) builds its maps in three passes
    with two DIFFERENT update semantics: `keywordNameMapper[id] = name` overwrites,
    while `keywordIdMapper.insert()` does not. So the id→name table ends up holding
    the NEWEST name for each id, and the name→id table keeps EVERY alias — which is
    why both `Words1` (pre-2.0) and `Keywords1` (2.0) fill the same list slot, while
    `keywordNameMapper[SCE_USER_KWLIST_KEYWORDS1]` says only `Keywords1`. The
    comment above each pass says "newer string should overwrite old one", and the
    code does that for one of the two maps. `mappers` writes the effective tables
    out; `contract` gates the port's `GlobalMappers` against the reference's, pass
    by pass, name by name.

THE FIXTURES
    `udl-21.udl.xml`     udlVersion 2.1: Global + Prefix(Keywords1..8), the 2.1
                         keyword names, an unknown keyword name (silently ignored),
                         a 30720-character value (the truncation message), two
                         `WordsStyle` entries plus the defaults the reader seeds for
                         the styles the file does not mention.
    `udl-old.udl.xml`    no udlVersion: `Prefix` with `words1..4` (only four are
                         read), `Delimiters` and `Comment` in their 6-char/short
                         forms — the two remap branches.
    `udl-broken.udl.xml` a `UserLang` with no `Settings` node: `feedUserLang` throws
                         and the entry is discarded (`Parameters.cpp:4378-4408`),
                         alongside a valid one that must survive; and a `UserLang`
                         with an empty `name`, which is skipped before anything else
                         (`:4364-4367`).

    The reference's own shipped UDL (`PowerEditor/bin/userDefineLangs/
    markdown._preinstalled.udl.xml`, MIT-licensed, copied verbatim as
    `udl-markdown.udl.xml`) is parsed too: it is the largest real-world UDL in the
    reference tree, and it exercises prefix flags on all eight groups, `((EOL))`
    markers and escaped entities in one go.

Usage:
    udl.py corpus      write the fixtures + golden/udl-parse.tsv + udl-mappers.tsv
    udl.py contract    gate the port's GlobalMappers against the reference's
"""

import os
import re
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = os.path.abspath(os.path.join(HERE, "..", ".."))
REF = "/Users/bwandrych/Desktop/notepad-plus-plus"
GOLDEN = os.path.join(HERE, "golden")

REF_UDL_DIALOG_H = os.path.join(REF, "PowerEditor/src/ScintillaComponent/UserDefineDialog.h")
REF_PARAMS_CPP = os.path.join(REF, "PowerEditor/src/Parameters.cpp")
PORT_PARAMS_H = os.path.join(PORT, "NppCore/include/Parameters.h")
PORT_SCILEXER = os.path.join(PORT, "Vendor/lexilla/include/SciLexer.h")
REF_MARKDOWN_UDL = os.path.join(REF, "PowerEditor/bin/userDefineLangs/markdown._preinstalled.udl.xml")

MAX_CHAR = 30720		# feedUserKeywordList:5246 (`max_char`)
TOO_LONG = "imported string too long, needs to be < max_char(30720)"

fails = 0


def bad(msg):
    global fails
    fails += 1
    print("  FAIL    " + msg)


def ok(msg):
    print("  OK      " + msg)


def read(path):
    with open(path, "r", encoding="utf-8", errors="strict") as f:
        return f.read().replace("\r\n", "\n").replace("\r", "\n")


# ---------------------------------------------------------------------------
# the constants, from the vendored SciLexer.h both programs compile against
# ---------------------------------------------------------------------------

def sce_constants():
    """The SCE_USER_* constants, resolving the symbolic ones the way the compiler does
    (`SCE_USER_STYLE_TOTAL_STYLES` is `SCE_USER_STYLE_IDENTIFIER`)."""
    raw = dict(re.findall(r"#define\s+(SCE_USER_[A-Z0-9_]+)\s+([A-Za-z0-9_]+)",
                          read(PORT_SCILEXER)))
    out = {}
    for k, v in raw.items():
        out[k] = int(v) if v.isdigit() else out.get(v, -1)
    return out


CONST = sce_constants()
KWLIST_TOTAL = CONST["SCE_USER_KWLIST_TOTAL"]
KW_GROUPS = CONST["SCE_USER_TOTAL_KEYWORD_GROUPS"]
STYLE_TOTAL = CONST["SCE_USER_STYLE_TOTAL_STYLES"]


# ---------------------------------------------------------------------------
# the mapper passes, from the reference's source
# ---------------------------------------------------------------------------

ASSIGN = re.compile(r'\btemp\["([^"]+)"\]\s*=\s*(SCE_USER_[A-Z0-9_]+)')


def mapper_passes(path, class_head):
    """The `temp["Name"] = SCE_USER_*` literals of GlobalMappers' constructor, in
    source order, split into the passes the constructor separates with `temp.clear()`
    (the comment above each pass claims "newer string should overwrite old one")."""
    lines = read(path).splitlines()
    s = next(i for i, l in enumerate(lines) if class_head in l)
    ctor = next(i for i in range(s, len(lines)) if lines[i].strip().startswith("GlobalMappers()"))
    end = next(i for i in range(ctor + 1, len(lines)) if lines[i].strip() == "}")
    block = "\n".join(lines[ctor:end])
    passes, current = [], []
    for line in block.splitlines():
        if "temp.clear()" in line:
            if current:
                passes.append(current)
                current = []
            continue
        m = ASSIGN.search(line)
        if m:
            current.append((m.group(1), m.group(2)))
    if current:
        passes.append(current)
    return passes


def split_keyword_style(passes):
    """The passes are keyword passes first, then style passes (the reference's own
    order: 3 keyword passes, then the style passes)."""
    kw, st = [], []
    for p in passes:
        (kw if all(name.startswith("SCE_USER_KWLIST_") for _n, name in p) else st).append(p)
    return kw, st


def build_mappers(kw_passes, style_passes):
    """The effective maps, with the reference's two different update semantics:
    `keywordNameMapper[id] = name` overwrites, `keywordIdMapper.insert()` does not
    (UserDefineDialog.h:70-74, :103-107, :118-122)."""
    id2name, name2id = {}, {}
    for p in kw_passes:
        for name, const in p:
            cid = CONST[const]
            id2name[cid] = name			# operator[]: overwrites
            name2id.setdefault(name, cid)	# insert(): first wins
    sid2name, name2sid = {}, {}
    for p in style_passes:
        for name, const in p:
            cid = CONST[const]
            sid2name[cid] = name
            name2sid.setdefault(name, cid)
    return id2name, name2id, sid2name, name2sid


# ---------------------------------------------------------------------------
# the fixtures
# ---------------------------------------------------------------------------

def udl21():
    long_kw = "k" * MAX_CHAR
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<NotepadPlus>
    <UserLang name="P76 Two-One" ext="p76 p76x" udlVersion="2.1" darkModeTheme="yes">
        <Settings>
            <Global caseIgnored="yes" allowFoldOfComments="no" foldCompact="yes" forcePureLC="2" decimalSeparator="1" />
            <Prefix Keywords1="yes" Keywords2="no" Keywords3="yes" Keywords4="no" Keywords5="yes" Keywords6="no" Keywords7="yes" Keywords8="no" />
        </Settings>
        <KeywordLists>
            <Keywords name="Comments">00// 01 02 03/* 04*/</Keywords>
            <Keywords name="Numbers, prefix1">$</Keywords>
            <Keywords name="Numbers, prefix2">0x</Keywords>
            <Keywords name="Numbers, extras1">A</Keywords>
            <Keywords name="Numbers, extras2">a</Keywords>
            <Keywords name="Numbers, suffix1">f</Keywords>
            <Keywords name="Numbers, suffix2">u</Keywords>
            <Keywords name="Numbers, range">..</Keywords>
            <Keywords name="Operators1">+ - *</Keywords>
            <Keywords name="Operators2">AND OR</Keywords>
            <Keywords name="Folders in code1, open">&lt;begin&gt;</Keywords>
            <Keywords name="Folders in code1, middle">|</Keywords>
            <Keywords name="Folders in code1, close">&lt;end&gt;</Keywords>
            <Keywords name="Folders in code2, open">BEGIN</Keywords>
            <Keywords name="Folders in code2, middle"></Keywords>
            <Keywords name="Folders in code2, close">END</Keywords>
            <Keywords name="Folders in comment, open">/*</Keywords>
            <Keywords name="Folders in comment, middle"></Keywords>
            <Keywords name="Folders in comment, close">*/</Keywords>
            <Keywords name="Keywords1">one two three</Keywords>
            <Keywords name="Keywords2">four</Keywords>
            <Keywords name="Keywords3"></Keywords>
            <Keywords name="Keywords4">four</Keywords>
            <Keywords name="Keywords5">five</Keywords>
            <Keywords name="Keywords6">six</Keywords>
            <Keywords name="Keywords7">seven</Keywords>
            <Keywords name="Keywords8">eight</Keywords>
            <Keywords name="Delimiters">00" 01\\ 02" 03' 04 05' 06 07 08 09 10 11 12 13 14 15 16 17 18 19 20 21 22 23</Keywords>
            <Keywords name="Words1">legacy alias still fills Keywords1</Keywords>
            <Keywords name="Not A Real Keyword Group">ignored entirely</Keywords>
            <Keywords name="Numbers, prefix1">{long_kw}</Keywords>
        </KeywordLists>
        <Styles>
            <WordsStyle name="DEFAULT" fgColor="102030" bgColor="F0E0D0" fontStyle="0" />
            <WordsStyle name="COMMENT" fgColor="008000" bgColor="FFFFFF" fontStyle="2" />
        </Styles>
    </UserLang>
</NotepadPlus>
"""


def udl_old():
    return """<?xml version="1.0" encoding="UTF-8"?>
<NotepadPlus>
    <UserLang name="P76 Legacy" ext="p76old">
        <Settings>
            <Global caseIgnored="no" foldCompact="no" />
            <Prefix words1="yes" words2="no" words3="yes" words4="no" words5="yes" />
        </Settings>
        <KeywordLists>
            <Keywords name="Delimiters">0([{,}</Keywords>
            <Keywords name="Comment">0# 1 2 0((EOL))</Keywords>
            <Keywords name="Words1">alpha beta</Keywords>
            <Keywords name="Words2">gamma</Keywords>
            <Keywords name="Operators">+ -</Keywords>
            <Keywords name="Folder+">BEGIN</Keywords>
            <Keywords name="Folder-">END</Keywords>
        </KeywordLists>
        <Styles>
            <WordsStyle name="DEFAULT" fgColor="000000" bgColor="FFFFFF" fontStyle="0" />
        </Styles>
    </UserLang>
</NotepadPlus>
"""


def udl_broken():
    """The first entry has no `Settings` node (the throw discards it), the second has
    no `name` at all (skipped before anything is allocated), the third is valid and
    must survive in the slot the discarded one would have taken."""
    return """<?xml version="1.0" encoding="UTF-8"?>
<NotepadPlus>
    <UserLang name="P76 NoSettings" ext="x1">
        <KeywordLists>
            <Keywords name="Keywords1">never read</Keywords>
        </KeywordLists>
        <Styles />
    </UserLang>
    <UserLang name="" ext="x2">
        <Settings />
        <KeywordLists />
        <Styles />
    </UserLang>
    <UserLang name="P76 Survives" ext="x3">
        <Settings>
            <Global caseIgnored="yes" />
        </Settings>
        <KeywordLists>
            <Keywords name="Keywords1">survivor</Keywords>
        </KeywordLists>
        <Styles />
    </UserLang>
</NotepadPlus>
"""


FIXTURES = {"21": udl21, "old": udl_old, "broken": udl_broken}


# ---------------------------------------------------------------------------
# the expected model — Python's own reading of feedUser*()
# ---------------------------------------------------------------------------

def remap_delimiters(kwl):
    """The pre-2.0 branch, Parameters.cpp:5201-5215, line for line."""
    temp = "00"
    temp += "" if kwl[0] == "0" else kwl[0]
    temp += " 01 02"
    temp += "" if kwl[3] == "0" else kwl[3]
    temp += " 03"
    temp += "" if kwl[1] == "0" else kwl[1]
    temp += " 04 05"
    temp += "" if kwl[4] == "0" else kwl[4]
    temp += " 06"
    temp += "" if kwl[2] == "0" else kwl[2]
    temp += " 07 08"
    temp += "" if kwl[5] == "0" else kwl[5]
    temp += " 09 10 11 12 13 14 15 16 17 18 19 20 21 22 23"
    return temp


def remap_comment(kwl):
    """The pre-2.0 `Comment` branch, Parameters.cpp:5216-5239 — including its
    replace-then-rescan loops, which are why the order of the three substitutions
    matters (` 0`→` 00` first, then ` 1`→` 03`, then ` 2`→` 04`)."""
    temp = " " + kwl
    for old, new in ((" 0", " 00"), (" 1", " 03"), (" 2", " 04")):
        pos = temp.find(old)
        while pos != -1:
            temp = temp[:pos] + new + temp[pos + 2:]
            pos = temp.find(old, pos + 1) if old == " 0" else temp.find(old)
    temp += " 01 02"
    if temp[0] == " ":
        temp = temp[1:]
    return temp


def parse_udl(xml_text, name2id):
    """What `feedUserLang` leaves behind: the surviving entries (in model order), the
    names it threw away, and how many entries had no name at all."""
    root = ET.fromstring(xml_text)
    entries, discarded, unnamed = [], [], 0
    for ul in root.findall("UserLang"):
        name = ul.get("name", "")
        if not name:
            unnamed += 1				# :4364-4367 — skipped before anything else
            continue
        settings = ul.find("Settings")
        if settings is None:
            discarded.append(name)		# :4378-4381 the throw, then :4402-4405 reset
            continue
        version = ul.get("udlVersion", "")
        glob = settings.find("Global")

        def attr(name_, default=""):
            return glob.get(name_, default) if glob is not None else default

        def battr(name_):
            return "true" if attr(name_) == "yes" else "false"

        def iattr(name_):
            v = attr(name_, "0")
            try:
                return str(int(v))
            except ValueError:		# pugixml as_int(): unparseable → the default
                return "0"

        entry = {
            "name": name, "ext": ul.get("ext", ""), "udlVersion": version,
            "darkModeTheme": "true" if ul.get("darkModeTheme") == "yes" else "false",
            # feedUserSettings (:5143-5177)
            "isCaseIgnored": battr("caseIgnored"),
            "allowFoldOfComments": battr("allowFoldOfComments"),
            "foldCompact": battr("foldCompact"),
            "forcePureLC": iattr("forcePureLC"),
            "decimalSeparator": iattr("decimalSeparator"),
        }
        prefix = settings.find("Prefix")
        for i in range(KW_GROUPS):
            on = False
            if prefix is not None:
                if version in ("2.0", "2.1"):
                    on = prefix.get(f"Keywords{i + 1}") == "yes"
                elif i < 4:		# pre-2.0: only four groups are read (:5170-5175)
                    on = prefix.get(f"words{i + 1}") == "yes"
            entry[f"isPrefix{i + 1}"] = "true" if on else "false"

        lists = [""] * KWLIST_TOTAL
        kl = ul.find("KeywordLists")
        if kl is not None:
            for kws in kl.findall("Keywords"):
                kname = kws.get("name", "")
                value = kws.text
                if value is None:	# `NppXml::firstChild` == no value node at all
                    continue		# :5190-5192 — an empty element changes nothing
                if not version and kname == "Delimiters":
                    lists[CONST["SCE_USER_KWLIST_DELIMITERS"]] = remap_delimiters(value)
                elif kname == "Comment":
                    lists[CONST["SCE_USER_KWLIST_COMMENTS"]] = remap_comment(value)
                elif kname in name2id:
                    lists[name2id[kname]] = TOO_LONG if len(value) >= MAX_CHAR else value
                # else: an unknown group name is ignored (:5243)
        for i in range(KWLIST_TOTAL):
            entry[f"kwlist{i}"] = lists[i]
        entries.append(entry)
    return entries, discarded, unnamed


def parse_table():
    ref_passes = mapper_passes(REF_UDL_DIALOG_H, "class GlobalMappers")
    kw_passes, style_passes = split_keyword_style(ref_passes)
    _id2name, name2id, _sid2name, _name2sid = build_mappers(kw_passes, style_passes)

    rows = ["# Phase 76 golden: the UDL model feedUserLang/feedUserSettings/feedUserKeywordList",
            "# leaves behind. One row per (fixture, entry, field); entry is the index in the",
            "# model, so a discarded entry shifts the survivors up (the reference decrements",
            "# _nbUserLang again, Parameters.cpp:4404).",
            "# Derived by parsing the fixtures with Python's own XML reader and re-reading",
            "# the reference's algorithm (Parameters.cpp:4353-4409, :5143-5177, :5180-5257).",
            "# The keyword id table is the reference's own GlobalMappers, extracted from",
            "# UserDefineDialog.h — including that keywordIdMapper.insert() keeps every",
            "# alias while keywordNameMapper[id] = name keeps only the newest.",
            "# entry -1 rows are fixture-level: nbEntries, discardedName, skippedUnnamed.",
            "# nbStyles is the seeding loop (Parameters.cpp:4396-4401): every entry ends up",
            "# with a style for each SCE_USER style id, named from styleNameMapper.",
            "# Columns: fixture, entry, field, value."]
    rows.append("fixture\tentry\tfield\tvalue")
    fixtures = dict(FIXTURES)
    fixtures["markdown"] = lambda: read(REF_MARKDOWN_UDL)
    for fname, gen in fixtures.items():
        entries, discarded, unnamed = parse_udl(gen(), name2id)
        rows.append(f"{fname}\t-1\tnbEntries\t{len(entries)}")
        for name in discarded:
            rows.append(f"{fname}\t-1\tdiscardedName\t{name}")
        if unnamed:
            rows.append(f"{fname}\t-1\tskippedUnnamed\t{unnamed}")
        for i, e in enumerate(entries):
            rows.append(f"{fname}\t{i}\tnbStyles\t{STYLE_TOTAL}")
            for field in sorted(e, key=lambda k: (k.startswith("kwlist"), k)):
                rows.append(f"{fname}\t{i}\t{field}\t{e[field]}")
    return "\n".join(rows) + "\n"



def mappers_table():
    ref_passes = mapper_passes(REF_UDL_DIALOG_H, "class GlobalMappers")
    kw_passes, style_passes = split_keyword_style(ref_passes)
    id2name, name2id, sid2name, name2sid = build_mappers(kw_passes, style_passes)
    rows = ["# Phase 76 golden: the effective GlobalMappers tables.",
            "# Extracted from the reference's own constructor (UserDefineDialog.h:60-243):",
            "# keywordNameMapper uses operator[] (newest name wins), keywordIdMapper uses",
            "# insert() (every alias survives, first wins on a repeated name).",
            "# Columns: kind (keyword|style), id, the id->name the reference ends up with,",
            "#          every name that maps to that id (source order)."]
    rows.append("kind\tid\tname\taliases")
    for cid in sorted(id2name):
        aliases = [n for n, i in name2id.items() if i == cid]
        rows.append(f"keyword\t{cid}\t{id2name[cid]}\t{';'.join(aliases)}")
    for cid in sorted(sid2name):
        aliases = [n for n, i in name2sid.items() if i == cid]
        rows.append(f"style\t{cid}\t{sid2name[cid]}\t{';'.join(aliases)}")
    return "\n".join(rows) + "\n"


def cmd_corpus():
    os.makedirs(GOLDEN, exist_ok=True)
    with open(os.path.join(GOLDEN, "udl-markdown.udl.xml"), "w", encoding="utf-8") as f:
        f.write(read(REF_MARKDOWN_UDL))
    print(f"  copied   qa/phase76/golden/udl-markdown.udl.xml (verbatim from {REF_MARKDOWN_UDL})")
    for name, gen in (("udl-21.udl.xml", udl21), ("udl-old.udl.xml", udl_old),
                      ("udl-broken.udl.xml", udl_broken)):
        with open(os.path.join(GOLDEN, name), "w", encoding="utf-8") as f:
            f.write(gen())
        print(f"  wrote    qa/phase76/golden/{name}")
    for name, text in (("udl-parse.tsv", parse_table()), ("udl-mappers.tsv", mappers_table())):
        with open(os.path.join(GOLDEN, name), "w", encoding="utf-8") as f:
            f.write(text)
        print(f"  wrote    qa/phase76/golden/{name} ({len(text.splitlines())} lines)")
    return 0


def cmd_contract():
    print("--- GlobalMappers: the reference's passes vs the port's")
    ref = mapper_passes(REF_UDL_DIALOG_H, "class GlobalMappers")
    port = mapper_passes(PORT_PARAMS_H, "class GlobalMappers")
    if not port:
        bad("no GlobalMappers passes found in the port")
        return 1
    print(f"  reference {len(ref)} passes / {sum(len(p) for p in ref)} entries, "
          f"port {len(port)} passes / {sum(len(p) for p in port)} entries")
    if ref == port:
        ok("every pass, every name and every constant matches, in the same order")
        return 0
    for i, (a, b) in enumerate(zip(ref, port)):
        if a != b:
            only_ref = [x for x in a if x not in b]
            only_port = [x for x in b if x not in a]
            bad(f"pass {i} differs: only-ref {only_ref[:6]} only-port {only_port[:6]}")
            break
    if len(ref) != len(port):
        bad(f"pass count differs: reference {len(ref)} vs port {len(port)}")
    return 1 if fails else 0


def main(argv):
    if not argv or argv[0] not in ("corpus", "contract"):
        print(__doc__.strip().splitlines()[-3:])
        return 2
    return {"corpus": cmd_corpus, "contract": cmd_contract}[argv[0]]()


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
