"""Phase-92 probe: who asks for the AppIntents connection, and is the
LaunchServices gate consulted on the way?

Two breakpoints, both cheap and both continuing, so the launch runs to
completion under the harness's own deadline:

  -[LS*Record ln_isAppIntentsEnabled]   counted. Set with `breakpoint set -S`,
      which is reported as unresolved when it is set — LinkMetadata is not in
      the process yet — and resolves later, on its own, printing
      "N locations added to breakpoint 1". That line is what makes the count
      mean something: lldb itself reports the live locations, and the harness
      pins it. Without it a zero would only say the symbol was never found.

  xpc_connection_create_mach_service    prints the frames that asked for the
      linkd connection: the whole call path, with no gap in it.

Both callbacks must stay cheap. An earlier version of this file called
frame.EvaluateExpression for every mach service the process creates, and the
expression parser is slow enough that a Debug instance sat in the debugger for
100 s without finishing its boot — the measurement then describes nothing.
The name is therefore read straight out of the process's memory.

Remember the lldb contract for a scripted breakpoint callback: returning True
STOPS the process, returning False CONTINUES it. Both callbacks here continue.
"""

import lldb


def _bt(frame, limit=8):
    t = frame.GetThread()
    out = []
    for i in range(min(t.GetNumFrames(), limit)):
        f = t.GetFrameAtIndex(i)
        mod = f.GetModule()
        img = mod.GetFileSpec().GetFilename() if mod else "?"
        fn = f.GetFunctionName()
        if not fn:
            sym = f.GetSymbol()
            fn = sym.GetMangled().GetMangledName().GetString() if sym.IsValid() else "?"
        out.append("%s`%s" % (img, fn))
    return out


def gate(frame, bp_loc, internal):
    """-[LSApplicationRecord(LNAdditions) ln_isAppIntentsEnabled] and friends"""
    print("GATE consulted: %s" % (frame.GetFunctionName() or "?"))
    return False        # continue


def mach_create(frame, bp_loc, internal):
    """xpc_connection_create_mach_service(name, queue, options) -- x0 is a C string."""
    addr = frame.FindRegister("x0").unsigned
    name = None
    if addr:
        err = lldb.SBError()
        try:
            name = frame.GetThread().GetProcess().ReadCStringFromMemory(addr, 256, err)
        except Exception:
            name = None
    if name and "linkd" in name:
        print("CHAIN the %s connection was asked for by:" % name)
        for i, f in enumerate(_bt(frame)):
            print("  #%02d %s" % (i, f))
    return False        # continue


def __lldb_init_module(debugger, internal):
    print("phase92 probe loaded")
