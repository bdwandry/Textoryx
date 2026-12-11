#!/usr/bin/env python3
"""Read and edit the DockingManager chapter of a config.xml, textually.

The harness compares what the port WRITES against what the port REPORTS, and the
two are only comparable in one shape. `parse` prints the chapter as the same lines
the `NPP_QA_PHASE85` seam prints, so a `diff` between the file and the log is a
statement about the port rather than about two formats:

    file:  sizes left 260 right 240 top 160 bottom 140
    log:   p85: collected sizes left 260 right 240 top 160 bottom 140

`raw` prints the chapter's exact bytes, for the -nosession step, whose claim is
that the chapter is not touched at all — the reference copies the old node into
the tree it rebuilds (Parameters.cpp:7639-7666 + :8300-8304) and the port, which
never rebuilds the tree, leaves it alone.

Edits are textual on purpose. ElementTree would reparse and rewrite the whole
file — re-indenting every other chapter and destroying the byte comparison the
-nosession step needs.
"""
import re
import sys

HEAD = re.compile(r'<GUIConfig name="DockingManager"[^>]*>')
CHILD = re.compile(r'<(FloatingWindow|PluginDlg|ActiveTabs)\b([^>]*)/?>')
ANY = re.compile(r'([A-Za-z0-9_]+)="([^"]*)"')


def chapter(text):
    """The chapter's full text, or None. The reference writes both shapes:
    the empty one self-closing (`<GUIConfig name="DockingManager" ... />`), the
    one with children as an element."""
    m = HEAD.search(text)
    if not m:
        return None
    if m.group(0).endswith('/>'):
        return m.group(0)
    end = text.find('</GUIConfig>', m.end())
    return text[m.start():end + len('</GUIConfig>')] if end >= 0 else None


def attrs(fragment):
    return dict(ANY.findall(fragment))


def parse(path):
    """The chapter, one normalized line per fact, in the file's own order."""
    ch = chapter(read(path))
    if ch is None:
        print('NONE')
        return 1
    head = HEAD.search(ch)
    a = attrs(head.group(0))
    out = ['sizes left %s right %s top %s bottom %s'
           % (a.get('leftWidth'), a.get('rightWidth'), a.get('topHeight'),
              a.get('bottomHeight'))]
    for m in CHILD.finditer(ch):
        tag, b = m.group(1), attrs(m.group(2))
        if tag == 'FloatingWindow':
            out.append('float cont %s x %s y %s width %s height %s'
                       % (b.get('cont'), b.get('x'), b.get('y'), b.get('width'),
                          b.get('height')))
        elif tag == 'PluginDlg':
            out.append('panel %s id %s curr %s prev %s visible %s'
                       % (b.get('pluginName'), b.get('id'), b.get('curr'),
                          b.get('prev'), '1' if b.get('isVisible') == 'yes' else '0'))
        else:
            out.append('activetabs cont %s activeTab %s'
                       % (b.get('cont'), b.get('activeTab')))
    print('\n'.join(out))
    return 0


def read(path):
    with open(path, encoding='utf-8') as f:
        return f.read()


def set_attrs(path, pattern, pairs):
    """Rewrite the attributes in the first element matching `pattern`."""
    text = read(path)
    m = re.search(pattern, text)
    if not m:
        print('no element matching %s in %s' % (pattern, path), file=sys.stderr)
        return 1
    frag = m.group(0)
    for k, v in pairs:
        if not re.search(r'\b%s="[^"]*"' % re.escape(k), frag):
            print('no attribute %s on %s' % (k, frag[:60]), file=sys.stderr)
            return 1
        frag = re.sub(r'\b%s="[^"]*"' % re.escape(k), '%s="%s"' % (k, v), frag)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text[:m.start()] + frag + text[m.end():])
    return 0


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    cmd, path = argv[1], argv[2]
    if cmd == 'parse':
        return parse(path)
    if cmd == 'raw':
        ch = chapter(read(path))
        print(ch if ch is not None else 'NONE')
        return 0 if ch is not None else 1
    if cmd == 'set-docking':
        return set_attrs(path, r'<GUIConfig name="DockingManager"[^>]*>',
                         [p.split('=', 1) for p in argv[3:]])
    if cmd == 'set-float':
        # set-float <file> k=v ... — the first <FloatingWindow>. Every chapter
        # these steps write has exactly one, and the id selector <PluginDlg>
        # needs is the chapter's own identity rule, which this one has none of.
        return set_attrs(path, r'<FloatingWindow\b[^>]*/>',
                         [p.split('=', 1) for p in argv[3:]])
    if cmd == 'set-panel':
        # set-panel <file> <id> k=v ... — the id picks the row, exactly as the
        # chapter's own identity rule does (name + id).
        want = argv[3]
        text = read(path)
        for m in CHILD.finditer(text):
            if m.group(1) != 'PluginDlg':
                continue
            b = attrs(m.group(2))
            if b.get('id') == want:
                return set_attrs(path, re.escape(m.group(0)),
                                 [p.split('=', 1) for p in argv[4:]])
        print('no PluginDlg with id=%s' % want, file=sys.stderr)
        return 1
    if cmd == 'set-multiinst':
        return set_attrs(path, r'<GUIConfig name="multiInst"[^>]*/>',
                         [p.split('=', 1) for p in argv[3:]])
    print('unknown command %s' % cmd, file=sys.stderr)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv))
