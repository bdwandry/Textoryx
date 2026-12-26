// NppPluginBridge.h — the bridge provider: Windows PE plugins, carried in-app.
//
// Phase 110 of docs/PLUGIN_BRIDGE_PLAN.md promotes the phase-109 prototype
// (qa/phase109) into the application. The shape is the prototype's, with the
// app as the native half: one stub process per bridged plugin runs under Wine
// and forwards every Win32-range message the plugin sends — NPPM_* or
// Scintilla — over a loopback socket as a raw code; this manager answers them
// against the LIVE editor (the active document's NppEditorView, the same
// Scintilla the user is typing in), holds the provider list beside the native
// loader without touching it, and owns the stubs' whole lifecycle: spawn,
// monitor, isolate, kill.
//
// The native provider is untouched by law: NppPluginsManager keeps loading
// Mach-O bundles exactly as before. A plugin is native-first, bridged-second,
// never bridged by default; the two providers sit side by side and the app
// knows which kind of plugin it is talking to.
//
// Isolation: a stub that dies — a faulted plugin, Wine's own temper — is
// marked down and logged; the app, the document and the other stubs do not
// feel it. That boundary was proven by a real page fault in phase 109 and is
// re-proven here by the harness.
//
// The heap rule (phase 109's first work item): a string-returning NPPM message
// cannot be answered from the daemon's heap — the plugin frees what the host
// returns with the host-side heap of its own process. The rule: the manager
// sends the string BY VALUE ("STR <text>"), the stub allocates the UTF-16 copy
// on the Wine heap with malloc, and the plugin frees it with its own free().
// One rule, one owner, no cross-heap pointer. NPPM_GETPLUGINSCONFIGDIR
// (NPPMSG+46) — the message Indent By Fold died on in phase 109 — is answered
// by it now, and the harness verifies with that very plugin.
//
// Settings: <settingsDir>/bridge.json, a list of {name, path, enabled}. The
// manager reads it at start; phase 112's Admin dialog will write it. A missing
// file means no bridged plugins, which is the default state of every install
// this repository has ever shipped.
#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// The synthetic menu-id range the bridge's rows carry: slot * 0x10000 + the
// command's index in the plugin's own list. Chosen far above every IDM_ so no
// native command can collide; NppCommandDispatcher's nppInvoke: routes this
// range to the bridge and nowhere else.
#define NPP_BRIDGE_CMD_BASE 0x70000000

@interface NppPluginBridge : NSObject

+ (instancetype)shared;

// Read bridge.json and spawn one stub per enabled plugin. Idempotent: a second
// call is a no-op until stop. Called from the app's boot after the native
// loader has had its turn; the Wine binary resolves env-first (tests) then
// from the bundle's Resources/wine (phase 110's packaging), and a missing
// Wine is logged, not fatal — the native path never depended on this file.
- (void)start;
- (void)stop;   // kill every stub; called from the app's terminate

// The provider list, for the app's own queries and phase 112's Admin dialog:
// one dictionary per bridged plugin — name, path, alive, funcs, cmds.
- (NSArray<NSDictionary *> *)providers;

// Document lifecycle, so bridged plugins get the notifications the native
// loader gives native ones (NPPN_FILEOPENED on load; the rest follow the
// dispatcher's own events in later phases).
- (void)notifyDocumentOpened;

// The seam the harness and phase 111's routing drive: invoke one command of
// one bridged plugin by provider index. Returns YES when the stub answered.
- (BOOL)invokeProvider:(NSInteger)idx command:(int)cmd;

// Phase 112 — the install road. The owner's decision replaced the standing
// deviation ("the port does not fetch and run third-party machine code"): the
// port fetches INTO THE BRIDGE SANDBOX ONLY, verified, and only on the plugin
// road. installCatalog: downloads the catalog entry's package, verifies its
// SHA-256 against the trust-on-first-use pin recorded at first install (a
// later download of the same version with a different hash is refused: the
// tamper road), extracts it under <settings>/bridge-installed/, records the
// pin, registers the plugin in bridge.json and spawns its stub live.
// removeInstalled: kills the stub, drops the registration and the pin, and
// deletes the directory. Both log every step; the harness reads the log.
- (void)installCatalogName:(NSString *)name repository:(NSString *)repository
                   version:(NSString *)version
                completion:(void (^)(NSString *status))done;
- (void)removeInstalled:(NSString *)name;

// The Installed tab's provenance: one dictionary per bridged plugin already
// registered, so the dialog can mark its rows without re-reading the file.
- (NSArray<NSDictionary *> *)installedBridged;

// The active view manager, assigned by the app when a window becomes current:
// SCI answers route here, into the live editor, not into a shadow.
@property (nonatomic, weak, nullable) id activeViewManager;

@end

NS_ASSUME_NONNULL_END