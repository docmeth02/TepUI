# Presentation evaluation cases (`present.*`)

Platform-neutral cases for SwiftUI presentations: `.alert`, `.confirmationDialog`, `.sheet` and
`.popover`. Each case states what SwiftUI does. Every backend is scored against that.
All cases live in `TepPresentationDemoView` (`Examples/TepNativeDemo/TepNativeDemo.swift`):

| Target | Session export | How to run |
| --- | --- | --- |
| WinUI 3 (desktop) | `tepui_demo_create_winui_presentation_session` | `TepWinUI.Harness --scenario presentation` (automated) |
| Linux GTK4 (desktop) | `TepPresentationDemoView` (`TepApp`) | `GTK4Harness --scenario presentation` (`AdwAlertDialog`, `AdwDialog`, `GtkPopover`) |
| Android phone / tablet / desktop | `tepui_demo_create_android_presentation_session` | `Examples/AndroidDemo`: `TepJniBridge.createSession("tepui_demo_create_android_presentation_session")` |

| Case | SwiftUI source | Expected (all form factors) |
| --- | --- | --- |
| `present.inline-free` | All four modifiers, none presented | Nothing presented appears in the window. Only the views the modifiers are attached to are visible. |
| `present.alert.actions` | `.alert("Delete item?", isPresented:) { Button("Delete", role: .destructive){…}; Button("Cancel", role: .cancel){…} } message: { Text("This cannot be undone.") }` | A modal alert shows the title, the message and two buttons. Cancel sits in the platform's cancel position, and the destructive action is not the default (Enter) button. Tapping Delete runs its action ("Status: deleted") and closes the alert. |
| `present.alert.escape` | Same alert, dismissed with Escape, Back or a tap outside | The alert closes without running an action, and `isPresented` turns false, so pressing "Show Alert" opens it again. |
| `present.confirmation.many-choices` | `.confirmationDialog("Choose a color", isPresented:) { Red, Green, Blue, Cancel(role: .cancel) }` | All the choices show, with Cancel set apart. Choosing Green runs its action ("Status: Green") and closes the dialog. |
| `present.confirmation.long-choices` | `.confirmationDialog("Leave this page?", isPresented:) { Leave, Leave and Remove Everything Here, Cancel(role: .cancel) }` | Every choice shows its whole title: choices that do not fit side by side are in a column. |
| `present.group` | `Group { Section; Section; if saved { Section } }.confirmationDialog(…).alert(…)` inside a `Form` | Every section shows, in order, also one added later. The dialogs are attached to the first. |
| `present.sheet.dismiss` | `.sheet(isPresented:, onDismiss:) { … Button("Done") { dismiss() } }` | The sheet shows its content modally. Both `dismiss()` and a native dismissal (Escape, or swiping down on phone) close it and run `onDismiss` once each ("Sheet dismissals: 1", then 2). |
| `present.sheet.fit` | `.sheet` with a titled `ScrollView` that asks for no size | On desktop the sheet is as tall as its content; with more than fits, it stops short of the window and scrolls. A sheet holding a `List` or `Table` fills the height. |
| `present.sheet.height` | `.sheet { … .presentationDetents([.medium, .height(320)]) }` | On desktop a sheet can't be pulled up, so it is as high as the largest height in points, all of it, but not higher than the window. Its content is in the middle unless it fills the sheet. Parts of the screen (`.medium`, `.large`, `.fraction`) don't count: with only those, the sheet fits its content. |
| `present.sheet.sizing` | `.sheet { … .presentationSizing(.form) }`, `.page`, `.fitted`, `.page.fitted(horizontal: false, vertical: true)` | The sheet is 520 by 560 or 840 by 760, but not larger than the window; what is fitted is as large as the content. `.automatic` is as without it. `.sticky` changes nothing. On Windows a dialog is at least 320 wide. |
| `present.alert.options` | `.alert(…) { TextField(…); Button(…) }.dialogSeverity(.critical).dialogSuppressionToggle("Never ask again", isSuppressed:)` | The alert shows a symbol with its title, the field and the box to tick. Typing and ticking reach the app and leave the alert open; a button closes it. |
| `present.app-alert` | `NSAlert`, `UIAlertController`, shown by code while a sheet is open | The alert is above the sheet at once. Answering it leaves the sheet open and usable. An `.alert` of a view outside of the sheet waits until the sheet is closed. |
| `present.cancel-added` | `.confirmationDialog(…) { The first; The last }` and `.alert(…) { Erase(role: .destructive) }`, both without a Cancel | One is added, so that the dialog can be left with the mouse too. It closes the dialog and runs nothing. |
| `present.held` | `.sheet { … .interactiveDismissDisabled(isHeld) }`, the same in a `.popover` | Escape (and a click beside a popover) doesn't close it while it is held; the app can, and Escape can again once the app lets go. |
| `present.sheet.words-only` | `.sheet(…) { Text("Only words here") }` | Escape closes it, though nothing in it takes the keyboard. |
| `present.real-presses` | A tab view, a list, pickers, a switch, a stepper, dialogs, a popover and a menu, used with the real mouse and keyboard | Each click writes one value, and once. A click on the tab that is shown writes nothing. |
| `present.close-question` | `.dismissalConfirmationDialog("Close without saving?", shouldPresent: true) { Close Anyway; Stay(role: .cancel) }` | Closing the window asks first. It stays with the cancel button, asks again the next time, and goes with the other button. |
| `present.sheet-question` | `.sheet { … .dismissalConfirmationDialog("Discard the draft?", shouldPresent: true) { Discard; Keep editing(role: .cancel) } }` | Closing the sheet as a user (Escape, Back, a swipe, the close button) asks first. The cancel button keeps the sheet; with the other one it closes. |
| `present.popover.anchor` | `.popover(isPresented:) { Text("Popover body") }` | The body shows in a popover anchored to its button, and "Popover: open" is shown. A light dismiss closes it and "Popover: closed" is shown. |

Per-form-factor expectations, where SwiftUI itself differs:
- **Phone:** a confirmationDialog is an action sheet from the bottom. A sheet is a bottom sheet
  that can be swiped down. A popover becomes a sheet.
- **Tablet / desktop:** a confirmationDialog is a centered dialog or a popover. A sheet is a
  centered modal card. A popover is anchored to its source view.
- **WinUI 3:** alert, confirmationDialog and sheet render as a `ContentDialog`. With two actions
  or fewer, an alert uses the dialog's own buttons. With more, they show as a column of buttons.
  A popover renders as a `Flyout`.

## Scorecard

| Case | WinUI 3 | GTK4 (Linux) | Android phone | Android tablet | Android desktop |
| --- | --- | --- | --- | --- | --- |
| `present.inline-free` | pass | pass (`GTK4Harness --scenario presentation`) | pass (device + Robolectric `w360dp`) | pass (Robolectric `w860dp`) | pass (Robolectric `w1280dp`) |
| `present.alert.actions` | pass | pass (`AdwAlertDialog`, `Status: deleted`) | pass (device + Robolectric `w360dp`; `Status: deleted`) | pass (Robolectric `w860dp`) | pass (Robolectric `w1280dp`) |
| `present.alert.escape` | pass | pass (`AdwAlertDialog`, Escape dismiss & reopen) | pass (device + Robolectric `w360dp`; Esc/Back dismisses) | pass (Robolectric `w860dp`; Esc dismisses) | pass (Robolectric `w1280dp`; Esc dismisses) |
| `present.confirmation.many-choices` | pass | pass (`AdwAlertDialog`, `Status: Green`) | pass (device + Robolectric `w360dp`; bottom sheet) | pass (Robolectric `w860dp`; centered dialog) | pass (Robolectric `w1280dp`; centered dialog) |
| `present.confirmation.long-choices` | pass | not checked | not checked | not checked | not checked |
| `present.group` | pass | shared core test | shared core test | shared core test | shared core test |
| `present.sheet.dismiss` | pass | pass (`AdwDialog`, `Done` + close → `2`) | pass (device + Robolectric `w360dp`; bottom sheet + Esc) | pass (verified at 832dp + Robolectric `w860dp`; centered dialog + Esc) | pass (Robolectric `w1280dp`; centered dialog <= 560dp + Esc) |
| `present.sheet.fit` | pass | not checked | not checked | not checked | not checked |
| `present.sheet.height` | pass (`sheetheights`) | pass (`GTK4LiveBackendTests`) | opens at the height the app chose (device) | not checked | not checked |
| `present.sheet.sizing` | pass (`sheetheights`) | pass (`GTK4LiveBackendTests`) | no effect | not checked | not checked |
| `present.alert.options` | pass (`dialogs`) | not checked | not checked | not checked | not checked |
| `present.app-alert` | pass (`appalerts`) | not checked | not checked | not checked | not checked |
| `present.cancel-added` | pass (`realpresses`) | not checked | not checked | not checked | not checked |
| `present.held` | pass (`heldsheets`; the click beside a popover not checked) | not checked | not checked | not checked | not checked |
| `present.sheet.words-only` | pass (`realpresses`) | not checked | not checked | not checked | not checked |
| `present.real-presses` | pass (`realpresses`) | not checked | not checked | not checked | not checked |
| `present.close-question` | pass (`dialogs`) | shared core test | not asked | not asked | not asked |
| `present.sheet-question` | `heldsheets` | live test | Compose test | Compose test | Compose test |
| `present.popover.anchor` | pass | pass (`GtkPopover`, light-dismiss → `closed`) | pass (device + Robolectric `w360dp`; bottom sheet + Esc) | pass (verified at 832dp + Robolectric `w860dp`; anchored popup + Esc) | pass (Robolectric `w1280dp`; anchored popup <= 420dp + Esc) |

Notes for Android:
- Presentation nodes register a dismiss click action in TepCore, and `TepComposeHost` filters the alert message `Text` out of action buttons via `filterAlertActionChildren`, so `present.alert.actions`, `present.alert.escape`, `present.confirmation.many-choices`, `present.sheet.dismiss`, and `present.popover.anchor` all pass live on Android phone.
