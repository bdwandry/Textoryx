// NppChromeAccessibility.h — one accessible child of a custom-drawn chrome view.
//
// Phase 79 (Accessibility + keyboard navigation). The reference contains no
// accessibility code at all: `grep -r "WM_GETOBJECT\|IAccessible" PowerEditor/src`
// finds nothing. Its screen-reader surface is the OS bridge over the control
// classes it happens to create —
//
//   main menu      SetMenu + IDR_M30_MENU (Notepad_plus_Window.cpp:77)
//                  -> ROLE_SYSTEM_MENUBAR, one ROLE_SYSTEM_MENUITEM per title
//   toolbar        TOOLBARCLASSNAME (ToolBar.cpp:468-470)
//                  -> ROLE_SYSTEM_TOOLBAR, one ROLE_SYSTEM_PUSHBUTTON per button,
//                     named by getNameStrFromCmd (shortcut.cpp:455) — the command's
//                     own menu label, minus the "\t accelerator" tail
//   tab bar        WC_TABCONTROL (TabBar.cpp:69-71, :313)
//                  -> ROLE_SYSTEM_PAGETABLIST with one ROLE_SYSTEM_PAGETAB per
//                     document, named by the drawn tab label
//   status bar     STATUSCLASSNAME (StatusBar.cpp:231)
//                  -> ROLE_SYSTEM_STATUSBAR with one ROLE_SYSTEM_STATICTEXT per
//                     part, named by the part's own text
//
// The port draws all four itself (the locked in-window-chrome design from Phase 0),
// and a plain NSView that draws its own content exposes nothing: measured with
// tools/nppax against the running port, the whole main window tree was 12 elements —
// window, split group, the Scintilla text area and margin (both inherited from the
// vendored Cocoa frontend, which does implement NSAccessibility: ScintillaView.mm
// 256-257, 992+), the scrollbars and the traffic lights. The menu bar, the toolbar,
// the tab bar and the status bar were not in the tree at all: invisible to VoiceOver,
// and with the menu bar among them, that meant no command in the application was
// reachable by a screen reader.
//
// So each of those four views answers the same six questions about the things it
// draws, and this file supplies the element objects that carry the answers to the
// Accessibility API. The roles are the macOS equivalents of the Win32 roles above,
// chosen from what AppKit itself vends for the standard controls (a real NSToolbar
// is AXToolbar with AXButton children; a real NSTabView is AXTabGroup with
// AXRadioButton children; a real menu bar is AXMenuBar with AXMenuBarItem children),
// so a screen reader treats the port's chrome the way it treats the reference's.
//
// Two rules the implementation keeps, both of which are the difference between
// "exposes a tree" and "exposes the right tree":
//
//   * The answers are asked of the view **live**, never cached in the element. The
//     tab's name changes when a buffer is renamed, its frame changes when the strip
//     scrolls or shrinks, a toolbar button's enabled state changes with every
//     validation pass. An element that reported a stale label is worse than none:
//     it is a confident wrong answer, which is the failure mode Phase 76 found in
//     its own goldens.
//   * The name is the **same string the view draws**. Not a paraphrase, not an
//     invented description: the menu title, the tooltip text, the tab label, the
//     status part's text. That is what the reference's bridge exposes, and it is
//     what makes the check in qa/phase79 a comparison rather than an opinion.
//
// Three things AppKit does that its wording does not make obvious, each measured
// with a throwaway probe read back by tools/nppax as an outside client (an
// in-process read only confirms what was set, which is the self-confirming trap):
//
//   1. A container view must have `accessibilityElement = YES`. With NO it is
//      ignored, and being ignored does not merely hoist its children into the
//      parent — it removes the container itself, so the AXMenuBar/AXToolbar/
//      AXTabGroup role disappears and the items are spoken as loose children of
//      the window. "Walk into it" is not what NO means here.
//   2. Vending plain `NSAccessibilityElement`s from -accessibilityChildren DOES
//      reach an outside client, provided each one has its role, label, parent and
//      accessibilityFrameInParentSpace set and the view retains them (the header
//      warns "the vendor of NSAccessibilityElements must maintain ownership ...
//      as long as the UI is around"; a freshly built array per call reads back as
//      an empty container). Real child NSViews work too, but they would sit in the
//      hierarchy of views that are pixel-measured and own their own mouse
//      tracking, so they are not used.
//   3. `accessibilityFrameInParentSpace` is enough: AppKit derives the screen
//      frame itself, and derives it correctly for a **flipped** parent (measured:
//      an item at (10,0,60,18) in a flipped bar whose AX frame is
//      (200,821,300,18) reads back as (210,821,60,18)). So the element does not
//      compute a screen rect — a hand-rolled flip would be a second owner of that
//      fact and would be wrong on a secondary display.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later.
#pragma once

#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// What a custom-drawn chrome view must be able to say about the things it draws.
// Index 0 is the first item in the order the view draws them, which is the order a
// screen reader should walk them — the same order the reference's control reports
// (a Win32 toolbar/tab control enumerates its buttons/tabs by index).
@protocol NppChromeAXProvider <NSObject>

// How many accessible items the view has right now. Items the view does not draw
// are not reported (a hidden right shortcut, a separator button, a toolbar band
// that is switched off): the reference's control has no element for those either.
- (NSUInteger)chromeAccessibleItemCount;

- (NSAccessibilityRole)chromeAccessibleRoleForItem:(NSUInteger)item;

// The name a screen reader speaks: the drawn text. Vended as **AXTitle**, because
// that is where AppKit puts it for every control this replaces — measured with
// tools/nppax against real AppKit controls: an NSButton's title, an NSTabView tab's
// label and an NSMenuItem's text all arrive as AXTitle with AXDescription empty
// (tools/nppax's title and description columns). accessibilityLabel would put the
// same text in AXDescription, which VoiceOver only falls back to, so the port would
// read as a control of a different kind.
//
// Never empty for a role that needs a name: qa/phase79 fails such a row, because
// VoiceOver then says "button" and nothing else — the classic unlabelled control.
- (nullable NSString *)chromeAccessibleTitleForItem:(NSUInteger)item;

// The value a screen reader reads after the name: a selected tab's 1, a status
// part's text (measured: a real NSTextField label vends its string as AXValue and
// its AXTitle is empty, so a status part is a value, not a title). nil means no
// value, which is right for a menu title.
- (nullable id)chromeAccessibleValueForItem:(NSUInteger)item;

// The item's rect in the view's own coordinates. The element converts it to screen
// coordinates when asked, so a scrolled or resized bar reports where the item is
// NOW — a stale frame makes VoiceOver's highlight land on the wrong tab.
- (NSRect)chromeAccessibleFrameForItem:(NSUInteger)item;

- (BOOL)chromeAccessibleIsEnabledForItem:(NSUInteger)item;

// VoiceOver's "open" (VO-SPACE) / AXPress. Return NO when the item cannot act
// right now (a disabled button): the reference's greyed toolbar button does not
// send its command either.
- (BOOL)performChromeAccessiblePressForItem:(NSUInteger)item;

@optional
// Which verbs a screen reader is OFFERED for this item. AppKit advertises an AX
// action for an element because the element responds to the matching method, so an
// element that answers every question would advertise AXPress on a status part that
// has nothing to press — VoiceOver then offers a press that beeps, which is the
// confident wrong answer again. Measured baselines the port matches: a real
// NSTextField label advertises no actions at all, a real NSTabView tab advertises
// AXPress only, and in the reference's own menu table "＋" and "✕" are MENUITEMs
// (no submenu) while "▼" is a POPUP, so only the titles and ▼ have a menu to show.
//
// A provider that does not answer these is taken to mean NO: an action is offered
// only when the view says it exists.
- (BOOL)chromeAccessibleSupportsPressForItem:(NSUInteger)item;
- (BOOL)chromeAccessibleSupportsShowMenuForItem:(NSUInteger)item;

// The subrole, for the one case where AppKit uses one: a tab is
// AXRadioButton/AXTabButton (measured against a real NSTabView). nil for the rest.
- (nullable NSString *)chromeAccessibleSubroleForItem:(NSUInteger)item;
// A stable identifier for automated checks (the command id of a toolbar button,
// the document index of a tab). Exposed as AXIdentifier, which is what lets a
// harness tie an element to a command without matching on a label that a
// localization pack may rename.
- (nullable NSString *)chromeAccessibleIdentifierForItem:(NSUInteger)item;
// The role description a screen reader speaks in place of the generic one. Used
// once, for the status bar: macOS has no AXStatusBar role, and "status bar" is
// what the reference's ROLE_SYSTEM_STATUSBAR is bridged to on Windows.
- (nullable NSString *)chromeAccessibleRoleDescriptionForItem:(NSUInteger)item;
@end

// The element object. One per item, owned by the view's accessibility-children
// cache, answering everything through its provider.
@interface NppChromeAXItem : NSAccessibilityElement

- (instancetype)initWithProvider:(id<NppChromeAXProvider>)provider index:(NSUInteger)index;
@property (nonatomic, readonly) NSUInteger chromeIndex;

@end

// The three helpers are free functions, not members: they operate on a view and a
// cache from outside. (Getting this wrong is not a style problem — an unterminated
// @interface leaves every later include parsing inside an interface, and the first
// error clang reports is then "expected unqualified-id" inside libc++'s `namespace
// std`, four files away from the missing @end.)

// Kept in sync with the provider's live item count: the same element object stays
// in place while the count holds, so a screen reader's existing reference to "the
// third tab" does not become a dangling pointer because a buffer was renamed.
// Returns the (possibly grown or shrunk) cache to vend from accessibilityChildren.
FOUNDATION_EXPORT NSMutableArray<NppChromeAXItem *> *
	NppSyncChromeAXChildren(NSMutableArray<NppChromeAXItem *> *cache,
	                        id<NppChromeAXProvider> provider, NSUInteger count);

// The container's own accessibility setup, called once from the view's init.
// `accessibilityElement` is YES on purpose (see the three measurements above): a
// container set to NO is dropped from the tree entirely and its items are spoken
// as loose children of the window, losing the "menu bar"/"toolbar"/"tab bar"
// context that tells a screen-reader user what kind of thing they are in.
FOUNDATION_EXPORT void NppMakeChromeAXContainer(NSView *view, NSAccessibilityRole role,
                                                NSString *_Nullable desc);

// A view that is deliberately invisible to a screen reader (a splitter gripper, a
// hover overlay): the reference's equivalent is not an accessible object either,
// and "ignored" is a different answer from "present but nameless". Note what this
// does to its children — they are hoisted, not hidden (measurement 1).
FOUNDATION_EXPORT void NppIgnoreChromeAXView(NSView *view);

// ---------------------------------------------------------------------------
// Phase 79 — the dialog key loop (Win32's IsDialogMessage)
// ---------------------------------------------------------------------------
// Every Win32 dialog gets its keyboard navigation from the dialog manager:
// Notepad_plus_Window.cpp:469 runs ::IsDialogMessageW over each modeless dialog, and
// that is what moves the focus on Tab through the WS_TABSTOP controls in the order
// the .rc template lists them, Shift+Tab backwards, Enter to the DEFPUSHBUTTON and
// Esc to the IDCANCEL one.
//
// A programmatic NSWindow gets none of that. Measured on this machine:
// `autorecalculatesKeyViewLoop` is NO for a window built in code, and the loop it
// starts with is just the content view — so in the port's dialogs Tab did nothing at
// all, which was Phase 79's keyboard defect.
//
// This installs the equivalent: the window's focusable descendants, depth-first in
// subview order, chained circularly through -setNextKeyView:, with the first stop as
// the window's initial first responder. Two facts make that order the reference's
// order rather than an accident of AppKit:
//
//   * the port's dialog builders add their controls in the order the .rc block
//     declares them (that is what makes the pixel geometry match), so subview order
//     IS template order; and
//   * `acceptsFirstResponder` answers the WS_TABSTOP question for the control set a
//     Notepad++ dialog is made of — measured: editable text field 1, check 1, radio 1,
//     push button 1, static label 0, group box 0 — so one question excludes the
//     controls Win32 excludes and no per-class table is needed. Two measured
//     adjustments are documented at `isTabStop` in the implementation: the chrome
//     around a control (a scroll view and its clip view both answer 1 and would
//     duplicate the control inside them) is not a stop, and a list or tree is one
//     (AppKit answers 0 where the reference has WS_TABSTOP).
//
// autorecalculatesKeyViewLoop is deliberately left NO: turning it on would let
// AppKit rebuild the chain geometrically and replace the template order with a
// position heuristic.
//
// Two things this does NOT do, both measured rather than assumed:
//
//   * It does not make Tab visit every control. With macOS's Keyboard Navigation
//     ("Full Keyboard Access") off, AppKit's -nextValidKeyView skips buttons —
//     measured: a chain of label → B0 → B1 → B2 → edit walked as B0 → edit. That is
//     the user's system setting, not something this process may override: writing
//     AppleKeyboardUIMode into the app's own defaults changed nothing (measured),
//     and writing it to NSGlobalDomain would change the setting for every
//     application on the user's machine, which is not ours to do. With Keyboard
//     Navigation on, the walk is the full reference order. The port's work is the
//     chain and its order; the set AppKit admits is the platform's.
//   * It is never applied to the main window. Win32's main window has no dialog
//     manager, so Tab in the editor inserts a tab character; a key loop there would
//     steal that key and move focus instead. Only dialogs get this.
//
// Enter and Esc need nothing: a programmatic window already honours a button's
// keyEquivalent (measured: -performKeyEquivalent: returned YES for both \r and \033),
// which is how the port's DEFPUSHBUTTON and IDCANCEL counterparts already work.
//
// Returns the number of stops installed, so a caller can assert it found the controls
// it expected. Re-call it whenever a dialog's visible controls change (the Find
// dialog's four panels, for instance): hidden views are not stops, so the chain
// always describes what is on screen.
FOUNDATION_EXPORT NSUInteger NppInstallDialogKeyLoop(NSWindow *window);

// The chain as installed, in the order Tab meets it. Stops only: a view AppKit puts
// between two stops (an NSTabView answers its own internal view rather than the
// nextKeyView that was set on it — measured with tabloop.m) is passed through, not
// reported. So the list is the sequence the user gets, and its length is the number of
// stops only when the loop really covers them all.
FOUNDATION_EXPORT NSArray<NSView *> *NppDialogKeyLoop(NSWindow *window);

// Whether that chain is a closed loop over exactly the dialog's stops: every stop in it,
// and the last one's next link arriving back at the first. A window with no stops, or
// with one stop that has nowhere to go, is closed — there is nothing to leak.
FOUNDATION_EXPORT BOOL NppDialogKeyLoopIsClosed(NSWindow *window);

// The dialog's tab stops as Win32 would list them: (kind, name) per stop, in
// template order, without installing anything. This is the question qa/phase79 asks
// against the reference's .rc — the reference declares its stops in the dialog
// template, so the comparison is "the controls the reference declares" against "the
// controls the port builds", and neither side is an opinion about the other.
//
// `kind` is the Win32 control kind the view stands for (push, pushicon, radio, check,
// combo, comboedit, popup, edit, text, list, tree, slider, or the AppKit class name
// for anything else), because that is the level the .rc speaks. It is decided from the
// control's accessibility role — measured with kindprobe3: the CELL answers
// AXButton/AXCheckBox/AXRadioButton/AXPopUpButton/AXComboBox/AXTextField/AXSlider,
// while the view answers AXUnknown in-process — so the kind a harness compares can
// never disagree with the role VoiceOver speaks. `name` is the control's own text
// where it has one (a button's title, with the '&' mnemonic consumed), which makes a
// mismatch readable without guessing which control a row means.
// The (kind, caption) pair for one control, in the shape a reference dialog template
// line can be compared against: the kinds whose .rc line carries a string report it with
// the access key consumed, the kinds whose line carries none report "".
FOUNDATION_EXPORT NSArray<NSString *> *NppTabStopKindAndTitle(NSView *view);

// The stop views themselves, in the order the walk that installs the loop finds them.
// A caller checking that the chain covers the stops needs the views: the pair-returning
// NppDialogTabStops() below answers "what does Tab say", and two controls with the same
// kind and caption are indistinguishable in its output.
FOUNDATION_EXPORT NSArray<NSView *> *NppDialogStopViews(NSWindow *window);

FOUNDATION_EXPORT NSArray<NSArray<NSString *> *> *NppDialogTabStops(NSWindow *window);

// One view's Win32 kind, as above. Exposed for the same reason: the dump and the
// suite ask it, and a second table of the same mapping would drift.
FOUNDATION_EXPORT NSString *NppTabStopKind(NSView *view);

// Whether a view is on the screen its window shows — the question Win32's dialog manager
// asks before it calls a control a tab stop, and the question the port's key loop has to
// ask too. Two tests, both measured (tabpage.mm):
//
//   * neither the view nor any ancestor isHidden, and none has an alphaValue of 0 — what
//     a dialog does when it takes a panel away (the Find dialog's less mode, the Plugins
//     Admin's one-button-at-a-time row), and the same thing one level up;
//   * the view has a window. A control on a tab page nobody has selected is answered by
//     this half: an NSTabView keeps only the page it is showing in its hierarchy, and
//     selectTabViewItemAtIndex: detaches the page it replaces, so the other page's
//     controls report isHidden=NO and window=nil — measured before the window was shown
//     and after the page had been shown once and replaced. The user-defined-language
//     dialog's three keyword edit boxes and their Styler buttons are that case, and the
//     installed key loop leaked through them until this rule named it: two dialogs
//     reported a chain of the right length that was not the loop that had been installed.
//
// The reference behaves the same way with its own property pages: a control on a page
// that is not visible is not in the tab order.
FOUNDATION_EXPORT BOOL NppViewIsOnScreen(NSView *view);

// Whether AppKit installed `view` to edit somebody else's control.
//
// A window has one shared field editor and hands it to whichever text field is being
// edited; while it holds one, the editor is a subview of that field (measured with
// fieditor.m: the editor's superview is the NSTextField, and the NSTextField's own
// subview count goes to three). It is an NSTextView, it accepts first responder, and it
// is therefore a stop to any rule built from acceptsFirstResponder — but it is not a
// control. The reference has no counterpart at all: an EDITTEXT edits itself, so its
// dialog template has no line for it and its dialog manager can never stop on it. The
// column editor was the dialog that showed it, because it opens with a field being
// edited: the walk reported a `text` control the template never named.
//
// So both halves of this phase decline it — the key loop does not install it, and the
// harness's control walk does not report it.
FOUNDATION_EXPORT BOOL NppViewIsFieldEditor(NSView *view);

// Whether `view` is AppKit's own machinery inside a control the dialog owns, rather than
// a control the dialog owns. This is the question both walks ask; -NppViewIsFieldEditor
// above is one of its two answers.
//
// The other answer is an NSTabView's children. Measured (tabpage.mm), a tab view's
// subviews are exactly two things: the strip it draws (the private
// NSTabViewSegmentedControl) and one holder for the page it is showing, which
// -selectTabViewItemAtIndex: swaps for the new page's. Neither is a control: the
// reference's tab strip is one control created with WS_TABSTOP (TabBar.cpp:66-67), so it
// is one tab stop, and the port's stand-in for that control is the NSTabView itself.
// Counting the strip as well gave the user a Tab press that visited the same tab strip
// twice — and the harness reported a second control the reference's templates have no
// line for, because the strip is not one of the port's kinds.
//
// The page holder's own children are still walked: those are the page's controls, and
// they are what the user Tabs to once the strip has handed it focus.
FOUNDATION_EXPORT BOOL NppViewIsAppKitOwnView(NSView *view);

NS_ASSUME_NONNULL_END
