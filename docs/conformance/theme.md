# Theme-following styles (`theme.*`)

Platform-neutral cases using `TepThemeDemoView` (`Examples/TepNativeDemo`). Each must look
right in both Light and Dark Mode; run it in each.

| Case | Expectation (SwiftUI) | WinUI 3 | GTK4 (Linux) | Android |
| --- | --- | --- | --- | --- |
| `theme.text-on-accent` | Labels of `.borderedProminent` buttons, check marks and switch knobs on an app's own `AccentColor` are white in both themes, and black on an accent too pale for white. | harness `theme` | test `accentColorCSSLinearizedLuminanceContrast` (the colors, not the picture) | test `tepAccentColorSchemeDerivesHarmoniousBrandSlotsInLightAndDark` (the colors, not the picture) |
| `theme.secondary-text` | `.foregroundStyle(.secondary)` / `.tertiary` text is a dimmer shade of the theme's text color, legible on its background. | harness `theme` (TextFillColorSecondary/Tertiary) | harness `theme` (`alpha(@window_fg_color, …)`) | verified on device (onSurfaceVariant / 65% alpha) |
| `theme.style-levels` | `.foregroundStyle(.red)`, or `(.red, .blue)`, around views that use `.primary` … `.quinary` | The levels are of that style: 50, 25 and 18 % of one style, or the styles given, the last one also for the levels after it. `Color.secondary` stays the theme's color, and so do the levels in a `.tint`. As measured on macOS 27. | `StyleLevelsTests` (shared logic) | `StyleLevelsTests` (shared logic) | `StyleLevelsTests` (shared logic) |
| `theme.font-width` | `.fontWidth(.condensed)`, `Font.width(_:)`, `.fontDesign(.serif)` on a text, a part of one, or a container (`FontsScreen`) | The letters are narrower or wider, or have serifs, also where a font is set inside. On Linux widths show only in fonts that have them. | not yet: widths have no effect | tests `widths`, `designs`, `hosts` | phone `fonts` |
| `theme.gradient-part` | `Text("\(Text("a")) \(Text("b").foregroundStyle(LinearGradient(…)))")` (`PaintedPartsDemoView`) | The gradient lies over the box around the part, and the rest of the text has its own color. | harness `paintedparts`: also radial and angular ones | not checked | not checked |
| `theme.custom-font` | `.font(.custom("Lora", size: 20))` on a text, a part of one, a button or a canvas's text, with a font file among the resources | The app's own font is shown, or the PC's font of that name, or else the usual one. | harness `fonts` | test `ownFont` | phone `fonts` |
| `theme.font-width` | `.fontWidth(.condensed)`, `.font(.system(size: 30).width(.compressed))` on a text or a part of one (`FontsDemoView`) | Narrower letters, where the system has them. | harness `fonts`: those of Bahnschrift; no font of the system has wider ones | not checked | not checked |
| `theme.backgrounds` | `.background` and `.background.secondary` fills match the theme's window and grouped-content backgrounds (dark in Dark Mode). | harness `theme` (SolidBackgroundFillColorBase/Secondary) | harness `theme` (`@window_bg_color` / `@view_bg_color`) | verified on device (surface / surfaceVariant) |
| `theme.material` | `.thinMaterial` (any material) is a translucent fill of the theme, not light grey in Dark Mode. | harness `theme` (AcrylicInAppFillColorDefault) | harness `theme` (`alpha(@headerbar_bg_color, …)`) | verified on device (surfaceContainer translucent) |
| `theme.separator` | `.separator` is the theme's divider color. | harness `theme` (DividerStrokeColorDefault) | harness `theme` (`@borders` + `GtkSeparator`) | verified on device (outlineVariant) |
| `theme.named-colors` | `.blue`, `.purple.opacity(0.5)` and the other named colors are the brighter system colors in Dark Mode. | harness `theme` | not checked | not checked |
| `theme.switch` | Switching between light and dark while the app runs recolors secondary text, backgrounds, materials, separators and `Divider` to the new theme. | harness `theme` (flips the window's theme) | harness `theme` (`AdwStyleManager` light/dark) | verified on device (`cmd uimode night yes/no` live recolor) |
| `theme.preferred` | `.preferredColorScheme(.dark)` on any view of a window, `.fullScreenCover` or `.sheet` | All of that window or sheet is dark: its ground, texts, colors, controls and title bar, and what its views read from `@Environment(\.colorScheme)`; nothing around it changes. A sheet opened from it is dark too. With `nil` it is again as what it is in, and follows the system. | harness `ownscheme`, `ownschemestart` | harness `preferred scheme`: one scheme for the app, that of the window or cover in front | tests `aCoverHasTheSchemeItsContentAsksFor`, `PreferredColorSchemeTests`; device `schemes` |
| `theme.part` | `.environment(\.colorScheme, .dark)` or `.colorScheme(.dark)` on a part of a light window: its texts, controls and semantic colors are the dark ones, and a sheet on it is dark. The window around it stays light. | harness `theme` (two cards, also after the window's theme changes, and the sheet that each opens) | live test `ownColorScheme`; a menu that is made later can keep the app's colors | test `aPartOfTheWindowHasAColorSchemeOfItsOwn` |

Entry points: `tepui_demo_create_winui_theme_session`, `tepui_demo_create_android_theme_session`.

TepCore tags these colors with semantic cases (`_ColorValue.Semantic` `.secondary`,
`.background`, `.secondaryBackground`, `.tertiaryBackground`, `.material`, `.separator`); their RGB
is only a light-theme fallback. On WinUI they travel as `theme:<FluentBrushKey>`; on Android
`WireRGBA.semantic` resolves live against `MaterialTheme.colorScheme`; on GTK4 `GTK4StyleRenderer`
emits libadwaita named CSS colors (`@window_fg_color`, `alpha(@window_fg_color, 0.55)`,
`@window_bg_color`, `@view_bg_color`, `@card_bg_color`, `alpha(@headerbar_bg_color, …)`, `@borders`).
On WinUI, brushes follow a live theme switch only after the next update (strata-637.18). Material
thickness levels share one brush.
