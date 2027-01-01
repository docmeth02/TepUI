# Accessibility (`a11y.*`)

Platform-neutral cases using `TepAccessibilityDemoView` (`Examples/TepNativeDemo`).

| Case | SwiftUI source | Expectation | WinUI 3 | GTK4 (Linux) | Android |
| --- | --- | --- | --- | --- | --- |
| `a11y.value` | `Text("Volume").accessibilityValue("\(volume) percent")` | Assistive technology reads the value with the element ("Volume, 50 percent") and the new value after state changes. | harness `a11y` (UIA ItemStatus) | harness `a11y` (`GTK_ACCESSIBLE_PROPERTY_VALUE_TEXT`) | wired (`semantics { stateDescription }`) + verified on device |
| `a11y.tap-name` | A view with `.onTapGesture` | It is announced by the texts in it, or by the first `.accessibilityLabel` where its parts have their own. | harness `a11y` | not checked | not checked |
| `a11y.combine` | `VStack { … }.accessibilityElement(children: .combine)` | One element with the texts and values in it. On Windows a button in it stays an element of its own. | harness `a11y` | not checked | not checked |
| `a11y.tap-focusable` | `.focusable().onTapGesture { … }` | Only the view is read, without a button around it. | harness `a11y` | not checked | not checked |
| `a11y.button-name` | A `Button` or `Menu` whose label is an icon and texts | It is announced by the texts in its label, joined with commas, and follows them; hidden parts are left out and an `.accessibilityLabel` wins. | harness `a11y` | not checked | not checked |
| `a11y.hidden` | `Image(systemName:).accessibilityHidden(true)`, `VStack { … }.accessibilityHidden(true)` | The view and everything inside it are skipped; other views are still announced. | harness `a11y` (AccessibilityView.Raw) | harness `a11y` (recursive `GTK_ACCESSIBLE_STATE_HIDDEN`) | verified on device (`clearAndSetSemantics` strips decorative nodes from UIAutomator/TalkBack tree) |
| `a11y.actions` | `.accessibilityAction`, `.accessibilityActions { … }`, `.accessibilityAdjustableAction`, `.accessibilityScrollAction`, `.accessibilityZoomAction` | A screen reader lists the actions of the view, and runs them. In `accessibilityActions`, each button that can be used is one, by the text of its label. Zooming is the actions "Zoom in" and "Zoom out". | The default action is UI Automation's Invoke (`TepWinUI.Harness --scenario spokenactions`). The others are in a menu for the context menu key, Shift+F10 and Narrator, with GTK's names | `liveAccessibilityActions` (the widget's action group, which AT-SPI lists) | `screenReadersGetTheActions` (semantics actions) |
| `a11y.order` | `.accessibilitySortPriority` | A screen reader goes through the views of a stack by priority, equal ones as they are shown. The order counts among the views of the same stack. | harness `readingorder` | no effect: Orca reads widgets in their order | `traversalIndex` |
| `a11y.focus` | `.accessibilityFocused`, `.accessibilityDefaultFocus` | The view gets the screen reader's focus when the state says so, and the state follows. Without a screen reader the state goes back. | harness `readingorder` | no effect | `TepComposeConformanceTest` |
| `a11y.list` | `List(selection: $many) { Section { ForEach … } }` | The rows are items of a list. Each says its place among all rows, also those not built yet ("1 of 1035"), and the list says which are chosen and whether several can be. | harness `listkeyslong`, by the automation peers; not listened to with Narrator. In a list without a selection the rows are announced as what is in them | not checked | not checked |
| `a11y.content` | `.accessibilityCustomContent("Age", "3")` | More about a view. With `.high` importance it is read after its value. Otherwise the desktops read it last, and Android has it in the menu of the view's actions. | shared test `HeaderAndContentTests` | shared test `HeaderAndContentTests` | not checked |
| `a11y.transparent` | `pane.opacity(isShown ? 1 : 0)` | A view at opacity 0, and what is inside it, is skipped, down to the parts of its controls. | harness `a11y` | not checked | not checked |
| `a11y.announcement` | `AccessibilityNotification.Announcement("Saved").post()`, `UIAccessibility.post(notification: .announcement, argument: "Saved")` | A screen reader says the text, also when it is posted from a task. A newer one takes the place of one that is still being read. | harness `a11y` (a UI Automation notification) | from GTK 4.14 on; seen on the accessibility bus from a whole app, not heard with a screen reader yet | test `aScreenReaderHearsWhatTheAppAnnounces`; not heard with TalkBack yet |
| `a11y.settings` | `@Environment(\.accessibilityVoiceOverEnabled)`, `accessibilityReduceMotion`, `colorSchemeContrast`, `legibilityWeight`, `accessibilityInvertColors`, and the same in `UIAccessibility` | They have what the person has set up, at the start and after a change. Linux and Windows have no bold text and no inverted colors to tell of. | harness `a11y`; test `tepui_winui_set_accessibility` | test `GTK4LiveBarsTests`, `liveAccessibilitySettings` (animations; the screen reader was checked by hand on a session bus) | test `theAppHearsWhatIsSetUpForAccessibility`, device screen `easier` |
| `a11y.text-size` | `@Environment(\.dynamicTypeSize)`, `@ScaledMetric` | They follow the size of text that the person has set up, or the zoom of the window on Linux, also while the app runs, and `@State` stays. | harness `a11y` | tests `TextSizeTests`, `textZoomShortcutsAndDynamicTypeSize` | test `TextSizeTests`, device screen `easier` |
| `a11y.fixed-size` | `.font(.system(size: 20))`, `.font(.custom("Inter", fixedSize: 20))` | They stay as large when the person sets up larger text, or zooms the window on Linux: as a text, a part of one, a symbol, and in a `Canvas`. Text styles and `.custom(_:size:)` grow. | harness `a11y` | test `liveFixedFonts` (symbols grow with the zoom, not with the desktop's setting for large text); nothing in a `Canvas` grows | tests `aFixedFontStaysWhenTheTextSizeOfTheSystemChanges`, `onlyTheSizesThatAreFixedStay` |
| `a11y.room-for-text` | sidebars, `.windowTabs`, `.badge(132)` | A sidebar whose width the app didn't give and the tabs in a title bar get wider for larger titles; a badge's number keeps its size, as its capsule does. | harness `a11y`, `sidebar` | not checked | badges only: not wider, number at its usual size |
| `hit.transparent`, `hit.disallowed` | `.opacity(0)`, `.allowsHitTesting(false)` | Clicks and taps pass through to what is behind. | harness `a11y` (`IsHitTestVisible`) | property only, not applied | property only, not applied |

Entry points: `tepui_demo_create_winui_a11y_session`, `tepui_demo_create_android_a11y_session`.

What only Apple's screen reader has, so that it is accepted without effect elsewhere: rotors of an app's
own, a point of a view to act on (`.accessibilityActivationPoint`), dragging
(`.accessibilityDragPoint`, `.accessibilityDropPoint`), and areas that touches go straight to
(`.accessibilityDirectTouch`). `.accessibilityFocused` and `.accessibilityDefaultFocus` move TalkBack;
GTK can't move a screen reader's focus. The screen readers of Windows follow the keyboard's focus, so there the view,
or the first in it that is read, gets that one, and the state doesn't follow Narrator's scan mode over texts. `AccessibilityAttachmentModifier`, the type that Apple's
modifiers return, isn't there: write `some View`.

On WinUI, `.accessibilityLabel` → `AutomationProperties.Name`, `.accessibilityHint` → `HelpText`,
`.accessibilityIdentifier` → `AutomationId`, `.accessibilityValue` → `ItemStatus` (WinUI has no
per-element value outside controls with a value pattern), and `.accessibilityHidden(true)` sets
`AccessibilityView.Raw` on the view and its descendants.
