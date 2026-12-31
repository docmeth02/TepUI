# Menu commands (`commands.*`)

Platform-neutral cases using `TepCommandsDemoApp` (`Examples/TepNativeDemo`): a
`WindowGroup` with `.commands { CommandMenu("Tools") { … }; CommandGroup(replacing: .help) { … };
CommandGroup(after: .newItem) { … }; CommandGroup(after: .sidebar) { Toggle … } }`.

| Case | Expectation (SwiftUI on macOS) | WinUI 3 | Android | GTK4 (Linux) |
| --- | --- | --- | --- | --- |
| `commands.menubar` | The commands form the window's menu bar above its content. Groups go into their standard menu (File, Edit, View, Window, Help), custom `CommandMenu`s sit between View and Window, and `Divider` is a separator. Edit has Undo and Redo, unless the app replaces them. | harness `commands` (`MenuBar`) | verified on device (horizontal M3 menu bar + `DropdownMenu`) | GNOME has no menu bars: the menus are in the main menu at the end of the header bar, or above a sidebar, which F10 opens; harness `commands`, live test `liveMainMenu` |
| `commands.invoke` | Choosing an item runs its `Button` action. This covers custom menus, groups and a nested `Menu`, which becomes a submenu. | harness `commands` | verified on device (`Tools` → `More` → `Deep Tool`) | harness `commands` (`Deep Tool` invoked) |
| `commands.toggle` | A `Toggle` is a checkable item bound to its state. | harness `commands` (`ToggleMenuFlyoutItem`) | verified on device (`View` → `✓ Show Sidebar`) | harness `commands` (`Show Sidebar` toggle) |
| `commands.shortcut` | `.keyboardShortcut` is the item's shortcut and appears in the menu (⌘ maps to Ctrl). | harness `commands` (`KeyboardAccelerator`) | verified on device (`Ctrl+Shift+R` hint) | harness `commands` (`GtkShortcutController` `<Control><Shift>r`) |
| `commands.delete-shortcut` | `.keyboardShortcut(.delete, modifiers: [])` | Windows: the Delete key, which deletes there as the key above Return does on a Mac. | harness `changes` | not checked | not checked |
| `commands.windows` | A scene has a command that opens its window, with the scene's `.keyboardShortcut`: in the Window menu for a `Window`, File for a named `WindowGroup` and View for a `UtilityWindow`. The menus are those of the first window. Without a shortcut the commands are there only if the app has menus anyway, and not on phones. `.commandsRemoved()` leaves it out. | shared logic, not looked at | shared logic, not looked at | looked at in an app: Ctrl+0, Ctrl+J and Ctrl+, open windows |
| `commands.keys` | Windows only: an open menu has the focus on its first enabled item, however it was opened, so the arrow keys and letters work at once. An item shows its shortcut in the menu and not again in a tooltip. | harness `commands` | not applicable | not applicable |
| `commands.access-letters` | Windows only: Alt and a letter open a menu, and a letter then runs an item, also in a submenu. The letters come from the titles, differ within a menu, and show after Alt. An app's own shortcuts with Alt keep their letters. | harness `commands` | not applicable | not applicable |
| `commands.undo-keys` | In a focused text field Ctrl+Z (⌘Z) undoes the typing and Ctrl+Shift+Z (⇧⌘Z) brings it back. Anywhere else they are the menu's. | harness `undokeys` | not checked | not checked |
| `commands.edit-keys` | While a text field has the focus, Ctrl+C and Ctrl+X are its own, also with nothing selected, and not those of `.onCopyCommand` and `.cuttable` around it. Elsewhere they are the app's. | harness `editkeys` | not checked | not checked |
| `commands.find` | Ctrl+F goes to the field of a `.searchable` and selects its text, unless the app has a shortcut of its own with these keys. | harness `searchkey` | not checked here | not checked here |
| `commands.changed-menu` | A shortcut runs its item once, also after items in that menu have come, gone, changed their title or turned on or off, and in a submenu. The key of an item that is off or gone does nothing. | harness `undokeys` | not checked | not checked |
| `commands.menu-extra` | A `MenuBarExtra` is a menu of the menu bar outside macOS, and on Linux an icon in the desktop's bar where there is one (KDE, Xfce, GNOME with the AppIndicator extension). On Windows it is an icon in the notification area: a click opens a menu of Windows' own, also while the window is minimized, or the extra's window with `.menuBarExtraStyle(.window)`. It goes and comes back with `isInserted`. Without any menus the bar takes no room, and the window's content keeps its state. | harness `menuextra`, `loneextra` | there is no menu bar | a menu in the main menu (test) |

Entry points: `tepui_demo_create_winui_commands_session`, `tepui_demo_create_android_commands_session`.

TepCore renders `.commands` as views: a `vStack` marked `hostsCommandMenus` whose first
children are `.menu` nodes marked `isCommandMenu`, followed by the window content. On WinUI the
stack becomes a `MenuBar` over the content, and each menu's views become `MenuFlyoutItem`s,
`ToggleMenuFlyoutItem`s, `MenuFlyoutSeparator`s and `MenuFlyoutSubItem`s. On Android Jetpack
Compose the stack becomes a horizontal Material 3 menu bar (`commandMenuRole == "bar"`) with
`DropdownMenu`s supporting buttons, checkable toggles, dividers, expandable nested submenus, and
trailing shortcut hints (`Ctrl+Shift+R`). On Linux the menus are submenus of one `GtkMenuButton` in
the header bar. In a window without a header bar there is no menu, but the shortcuts work.
`CommandGroup(replacing:)` has no system items to replace on non-Apple platforms, so it adds its
items like `after:`/`before:`.
