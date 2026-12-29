# What works where

<!-- Written by Tools/compatibility/scorecard.py from Tools/compatibility/evidence.txt. Edit that file, not this one. -->

This looks at 165 parts of SwiftUI. Each claim below names a check, and CI fails if that check didn't run or didn't pass.

- **✅ works**: a check uses it and sees the effect, such as a result, a measured place or a changed native control.
- **🟡 shown**: a check only sees that it appears. It may not behave as in SwiftUI.
- **untested**: no check covers it. Most of these are implemented; nothing here says that they work.

A ✅ means that the main use is checked, not every option. **Shared logic** is the Swift code that every platform uses, tested without a native toolkit. Apple platforms aren't listed, since apps use Apple's own SwiftUI there.

## Totals

| | ✅ works | 🟡 shown | untested |
| --- | ---: | ---: | ---: |
| Shared logic | 129 | 4 | 32 |
| Linux | 137 | 16 | 12 |
| Windows | 123 | 22 | 20 |
| Android | 152 | 7 | 6 |

On Android most checks use the real Compose toolkit with a stand-in for the Swift side; those marked `device` in `evidence.txt` run a release app with the real Swift library on emulators.

## Known gaps

| | Where | What |
| --- | --- | --- |
| `DocumentGroup` | Windows | shows one document at a time (strata-ogi) |
| `DocumentGroup` | Android | shows one document at a time (strata-ogi) |
| `DocumentGroup` | Windows | closing the window doesn't ask to save (strata-ogi) |
| `@FocusedValue` | all | until a view has had the focus, the value of the last one built is there; Apple's is nil |
| `@FocusedBinding` | all | until a view has had the focus, the value of the last one built is there; Apple's is nil |
| `LazyVStack` | Windows | pinned headers and footers scroll away (strata-9r6d.35) |
| `.containerRelativeFrame` | all | in a scroll view or a column of a split view it takes the size of the window (strata-da2h) |
| `ScrollView` | all | .defaultScrollAnchor doesn't move content that is shorter than the view (strata-7vc) |
| `Table` | Windows | .tableStyle and .alternatingRowBackgrounds change nothing (strata-roi.9) |
| `NavigationSplitView` | Windows | a narrow window still shows all columns (strata-6b4) |
| `MeshGradient` | Windows | the colors are cells of one color (strata-b55r) |
| `Canvas / GraphicsContext / Path` | Windows | a text drawn in a canvas ignores .baselineOffset |
| `.transition / AnyTransition` | Windows | moves and offsets only fade (strata-8st) |
| `.clipShape / .cornerRadius` | Windows | an app's own shape doesn't clip (strata-b55r) |
| `.clipShape / .cornerRadius` | Windows | Circle() clips to a pill unless the view is square (strata-b55r) |
| `.buttonStyle / ButtonStyle` | Windows | configuration.isPressed is always false (strata-akh.16) |
| `.blur / .blendMode / .mask` | Linux | .blendMode mixes with the views below in the same ZStack only, and .plusLighter is like .screen |
| `.accessibilityLabel / Hint / Value / Hidden` | Linux | .accessibilityElement(children: .combine) and .accessibilitySortPriority have no effect (strata-akh.15) |
| `.accessibilityLabel / Hint / Value / Hidden` | Windows | .accessibilityElement(children: .combine) and .accessibilitySortPriority have no effect (strata-akh.15) |
| `.accessibilityLabel / Hint / Value / Hidden` | all | .accessibilityRotor has no effect: TalkBack, Narrator and Orca have nothing like it |
| `.accessibilityLabel / Hint / Value / Hidden` | Linux | .accessibilityFocused has no effect: GTK can't move the screen reader's focus |
| `.accessibilityLabel / Hint / Value / Hidden` | Windows | .accessibilityFocused has no effect (strata-akh.15) |
| `@Environment(\.layoutDirection)` | Windows | .environment(\.layoutDirection, …) on part of an app has no effect (strata-akh.20) |

Modifiers that TepUI accepts but ignores say so once in the console of a debug build.

## Do existing apps compile?

Unchanged source of 26 sample and open-source apps, compiled on Linux on 2026-12-29 (commit b7cd9da). Compiling says nothing about how an app looks or behaves. Files that import something TepUI has no replacement for, such as another package, are left out, and count as not compiling. Other files use names from those; where that is all that is wrong with a file, it says nothing about TepUI, and the table counts it separately.

**For an app of your own, expect something like the last group.** The first has guided the work on TepUI, so it does better.

### Reference apps

Gaps found in these were fixed. 6 of 14 compile completely. 373 of 448 files have no errors, which is 83%, or 88% of the 420 that could be tried.

| App | Files without errors | Tried | Only miss a file left out | Left out, for importing |
| --- | ---: | ---: | ---: | --- |
| ComposingCustomLayouts (Apple) | 12 of 12 | 12 | 0 |  |
| FocusCookbook (Apple) | 20 of 20 | 20 | 0 |  |
| NavigationCookbook (Apple) | 19 of 21 | 21 | 0 |  |
| BuildingAGreatMacApp / GardenApp (Apple) | 22 of 22 | 22 | 0 |  |
| ManagingModelData (Apple) | 8 of 8 | 8 | 0 |  |
| FoodTruckKit (Apple) | 25 of 30 | 29 | 0 | `AuthenticationServices` |
| DestinationVideo (Apple) | 24 of 45 | 38 | 3 | `RealityKit`, `GroupActivities`, `AVFoundation`, `Studio` |
| Landmarks Liquid Glass (Apple) | 35 of 37 | 37 | 0 |  |
| TodoListMVVM (SwiftfulThinking) | 7 of 7 | 7 | 0 |  |
| HackerNews (matteom) | 5 of 5 | 5 | 0 |  |
| NavMultiplatform (tunds) | 29 of 32 | 30 | 0 | `UserNotifications`, `FirebaseCore`, `FirebaseMessaging` |
| GithubUsers (meetAhmed) | 18 of 19 | 19 | 0 |  |
| Basic-Car-Maintenance (mikaelacaron) | 13 of 47 | 31 | 6 | `FirebaseFirestore`, `FirebaseAuth`, `PDFKit`, `AuthenticationServices`, `FirebaseAnalytics`, `FirebaseCore`, `WidgetKit`, `CryptoKit` … |
| NativeAppTemplate-Free-iOS | 136 of 143 | 141 | 3 | `Security`, `Network` |

### New apps used to find gaps

Chosen by a rule in `corpus-manifest.json`, before any was compiled. When they were first compiled, 524 files had no errors. 0 of 6 compile completely. 576 of 1426 files have no errors, which is 40%, or 56% of the 1013 that could be tried.

| App | Files without errors | Tried | Only miss a file left out | Left out, for importing |
| --- | ---: | ---: | ---: | --- |
| CodeEdit | 305 of 630 | 513 | 68 | `LanguageServerProtocol`, `CodeEditSourceEditor`, `CodeEditTextView`, `CodeEditSymbols`, `SwiftTerm`, `WelcomeWindow`, `CodeEditLanguages`, `CodeEditKit` … |
| Queryable (mazzzystar) | 4 of 31 | 12 | 5 | `Photos`, `CoreML`, `Accelerate`, `CoreImage`, `MetalPerformanceShadersGraph`, `Metal`, `MetalPerformanceShaders`, `AVFoundation` … |
| swift-paperless (paulgessinger) | 2 of 78 | 2 | 0 | `AppShared`, `AppViews`, `DataModel`, `Networking`, `Persistence`, `Common`, `Nuke`, `MarkdownUI` … |
| Harbour (rrroyal) | 34 of 183 | 65 | 16 | `PortainerKit`, `CommonHaptics`, `CommonFoundation`, `CommonOSLog`, `CoreSpotlight`, `IndicatorsKit`, `AppIntents`, `UserNotifications` … |
| legado-ios (Aminark) | 1 of 77 | 37 | 0 | `LegadoCore`, `AVFoundation`, `ImageIO`, `WebKit`, `CryptoKit`, `MediaPlayer`, `Photos`, `ReadiumStreamer` … |
| Grocy-SwiftUI (supergeorg) | 230 of 427 | 384 | 16 | `AppIntents`, `Vision`, `WebKit`, `AVFoundation`, `FoundationModels`, `ImageIO`, `Translation`, `WidgetKit` … |

### New apps that are only measured

Chosen by the same rule. Their errors aren't looked at, so this is the fairest number. When they were first compiled, 114 files had no errors. 0 of 6 compile completely. 119 of 416 files have no errors, which is 28%, or 47% of the 248 that could be tried.

| App | Files without errors | Tried | Only miss a file left out | Left out, for importing |
| --- | ---: | ---: | ---: | --- |
| CountriesSwiftUI (nalexn) | 24 of 36 | 32 | 2 | `EnvironmentOverrides`, `UserNotifications` |
| Edhita (tnantoka) | 9 of 20 | 15 | 1 | `AppTrackingTransparency`, `GoogleMobileAds`, `UserMessagingPlatform`, `Introspect`, `WebKit`, `Ink`, `SafariServices` |
| macai (Renset) | 14 of 86 | 40 | 9 | `CoreData`, `AttributedText`, `Highlightr`, `PDFKit`, `Sparkle`, `CloudKit`, `UserNotifications`, `SQLite3` … |
| V2exOS (isaced) | 4 of 20 | 8 | 0 | `V2exAPI`, `Kingfisher`, `MarkdownUI`, `KeychainAccess`, `SwiftUIIntrospect`, `RichText` |
| Hacker News (IronsideXXVI) | 7 of 21 | 16 | 2 | `Sparkle`, `WebKit`, `Security` |
| Cronica (eggerco) | 61 of 233 | 137 | 13 | `CronicaCore`, `NukeUI`, `CoreData`, `AppIntents`, `WidgetKit`, `CoreSpotlight`, `ActivityKit`, `EventKit` … |

## Everything

### App & Scenes

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `App` | ✅ works | ✅ works | untested | ✅ works |
| `WindowGroup` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Settings` | ✅ works | ✅ works | untested | ✅ works |
| `DocumentGroup` | ✅ works | ✅ works | 🟡 shown (gap) | untested (gap) |
| `Window` | ✅ works | 🟡 shown | ✅ works | ✅ works |
| `MenuBarExtra` | 🟡 shown | untested | untested | untested |
| `Commands` | ✅ works | ✅ works | ✅ works | ✅ works |
| `CommandMenu` | ✅ works | ✅ works | ✅ works | ✅ works |
| `CommandGroup` | ✅ works | 🟡 shown | ✅ works | ✅ works |
| `SidebarCommands` | ✅ works | ✅ works | untested | untested |
| `ScenePhase` | ✅ works | 🟡 shown | ✅ works | ✅ works |
| `#Preview` | ✅ works | untested | untested | untested |

### State & Data Flow

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `@State` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Binding` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Environment` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Observable / @Bindable` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@StateObject` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@ObservedObject` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@EnvironmentObject` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@AppStorage` | ✅ works | untested | 🟡 shown | ✅ works |
| `@SceneStorage` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@FocusState` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@FocusedValue` | ✅ works (gap) | 🟡 shown (gap) | 🟡 shown (gap) | ✅ works (gap) |
| `@FocusedBinding` | ✅ works (gap) | 🟡 shown (gap) | 🟡 shown (gap) | ✅ works (gap) |
| `@Namespace` | ✅ works | 🟡 shown | 🟡 shown | ✅ works |
| `PreferenceKey` | ✅ works | 🟡 shown | 🟡 shown | ✅ works |
| `.task` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onAppear` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onDisappear` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onChange` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onReceive` | ✅ works | ✅ works | ✅ works | ✅ works |

### Layout & Geometry

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `VStack` | ✅ works | ✅ works | ✅ works | ✅ works |
| `HStack` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ZStack` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Spacer` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Divider` | untested | ✅ works | ✅ works | ✅ works |
| `Grid` | untested | ✅ works | ✅ works | ✅ works |
| `GridRow` | untested | ✅ works | ✅ works | ✅ works |
| `LazyVGrid` | ✅ works | ✅ works | ✅ works | ✅ works |
| `LazyHGrid` | untested | ✅ works | untested | ✅ works |
| `LazyVStack` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `LazyHStack` | untested | ✅ works | 🟡 shown | ✅ works |
| `GeometryReader` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Layout` | ✅ works | ✅ works | ✅ works | ✅ works |
| `AnyLayout` | ✅ works | ✅ works | 🟡 shown | ✅ works |
| `ViewThatFits` | ✅ works | ✅ works | ✅ works | ✅ works |
| `CGAffineTransform` | untested | ✅ works | 🟡 shown | ✅ works |
| `.frame` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.padding` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.overlay` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.background` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.aspectRatio` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.fixedSize` | untested | ✅ works | ✅ works | ✅ works |
| `.layoutPriority` | 🟡 shown | ✅ works | 🟡 shown | ✅ works |
| `.ignoresSafeArea` | 🟡 shown | untested | ✅ works | ✅ works |
| `.containerRelativeFrame` | ✅ works (gap) | 🟡 shown (gap) | 🟡 shown (gap) | ✅ works (gap) |

### Structural Containers

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `List` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ForEach` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ScrollView` | untested (gap) | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) |
| `ScrollViewReader` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Form` | untested | ✅ works | ✅ works | ✅ works |
| `Section` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Group` | ✅ works | ✅ works | ✅ works | ✅ works |
| `GroupBox` | untested | ✅ works | ✅ works | 🟡 shown |
| `DisclosureGroup` | ✅ works | ✅ works | ✅ works | ✅ works |
| `OutlineGroup` | ✅ works | untested | untested | ✅ works |
| `Table` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `ContentUnavailableView` | untested | ✅ works | ✅ works | 🟡 shown |
| `HSplitView / VSplitView` | untested | ✅ works | 🟡 shown | 🟡 shown |
| `EditButton / .onDelete / .onMove` | untested | ✅ works | ✅ works | ✅ works |

### Navigation & Chrome

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `NavigationStack` | ✅ works | ✅ works | ✅ works | ✅ works |
| `NavigationSplitView` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `NavigationView` | ✅ works | ✅ works | untested | ✅ works |
| `NavigationLink` | ✅ works | ✅ works | ✅ works | ✅ works |
| `NavigationPath` | ✅ works | untested | untested | ✅ works |
| `.navigationDestination` | ✅ works | untested | ✅ works | ✅ works |
| `.navigationTitle` | untested | ✅ works | ✅ works | ✅ works |
| `TabView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Tab / TabSection` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.toolbar` | untested | ✅ works | ✅ works | ✅ works |
| `ToolbarItem` | untested | ✅ works | ✅ works | ✅ works |
| `.searchable` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.inspector` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.refreshable` | ✅ works | untested | untested | ✅ works |
| `.swipeActions` | ✅ works | ✅ works | untested | ✅ works |
| `.badge` | ✅ works | ✅ works | ✅ works | ✅ works |

### Presentations & Menus

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `.sheet` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.fullScreenCover` | untested | ✅ works | ✅ works | ✅ works |
| `.popover` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.alert` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.confirmationDialog` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.contextMenu` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Menu` | ✅ works | 🟡 shown | ✅ works | ✅ works |
| `.fileImporter / .fileExporter` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ShareLink` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Environment(\.dismiss)` | ✅ works | ✅ works | ✅ works | ✅ works |

### Controls & Inputs

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `Text` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Label` | ✅ works | untested | ✅ works | ✅ works |
| `Button` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Toggle` | untested | ✅ works | ✅ works | ✅ works |
| `TextField` | untested | ✅ works | ✅ works | ✅ works |
| `SecureField` | ✅ works | untested | untested | ✅ works |
| `TextEditor` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Picker` | ✅ works | ✅ works | ✅ works | ✅ works |
| `DatePicker` | ✅ works | 🟡 shown | untested | ✅ works |
| `ColorPicker` | ✅ works | ✅ works | untested | ✅ works |
| `Slider` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Stepper` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ProgressView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Gauge` | ✅ works | ✅ works | 🟡 shown | ✅ works |
| `Link` | ✅ works | ✅ works | ✅ works | ✅ works |
| `MultiDatePicker` | ✅ works | 🟡 shown | 🟡 shown | ✅ works |
| `PasteButton` | ✅ works | ✅ works | ✅ works | ✅ works |
| `RenameButton` | ✅ works | ✅ works | ✅ works | ✅ works |

### Drawing, Media & Animation

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `Image` | ✅ works | ✅ works | ✅ works | ✅ works |
| `AsyncImage` | ✅ works | 🟡 shown | 🟡 shown | 🟡 shown |
| `Color` | untested | ✅ works | ✅ works | ✅ works |
| `Shape (Rect/Circle/Capsule/RoundedRect)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `LinearGradient` | untested | ✅ works | ✅ works | ✅ works |
| `RadialGradient` | untested | ✅ works | ✅ works | ✅ works |
| `AngularGradient` | ✅ works | ✅ works | ✅ works | ✅ works |
| `MeshGradient` | ✅ works | ✅ works | 🟡 shown (gap) | ✅ works |
| `Canvas / GraphicsContext / Path` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `TimelineView` | ✅ works | 🟡 shown | 🟡 shown | ✅ works |
| `withAnimation / .animation` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.transition / AnyTransition` | ✅ works | ✅ works | 🟡 shown (gap) | ✅ works |
| `PhaseAnimator / KeyframeAnimator` | ✅ works | 🟡 shown | 🟡 shown | ✅ works |
| `.matchedGeometryEffect` | ✅ works | 🟡 shown | 🟡 shown | ✅ works |
| `.visualEffect / .scrollTransition` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ImageRenderer` | ✅ works | ✅ works | ✅ works | ✅ works |

### Styling & Modifiers

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `.font / Font` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.foregroundStyle / .foregroundColor` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.tint` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.opacity` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.clipShape / .cornerRadius` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `.border` | 🟡 shown | ✅ works | untested | ✅ works |
| `.shadow` | untested | ✅ works | ✅ works | ✅ works |
| `.buttonStyle / ButtonStyle` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `.pickerStyle` | untested | ✅ works | ✅ works | ✅ works |
| `.textFieldStyle` | untested | ✅ works | ✅ works | untested |
| `.listStyle` | untested | ✅ works | ✅ works | untested |
| `.toggleStyle / ToggleStyle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.progressViewStyle / ProgressViewStyle` | untested | ✅ works | ✅ works | ✅ works |
| `.tabViewStyle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ViewModifier` | ✅ works | untested | untested | ✅ works |
| `Material (.ultraThinMaterial, etc.)` | untested | ✅ works | ✅ works | 🟡 shown |
| `.scaleEffect / .rotationEffect / .offset` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.blur / .blendMode / .mask` | untested | ✅ works (gap) | 🟡 shown | 🟡 shown |
| `.glassEffect (Liquid Glass)` | untested | 🟡 shown | 🟡 shown | 🟡 shown |

### Accessibility, Input & Services

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `.accessibilityLabel / Hint / Value / Hidden` | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) |
| `.onTapGesture` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onLongPressGesture` | ✅ works | ✅ works | ✅ works | ✅ works |
| `DragGesture / MagnificationGesture` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onHover` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onKeyPress / KeyPress` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.keyboardShortcut` | untested | ✅ works | ✅ works | ✅ works |
| `.draggable / .dropDestination` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.help (Tooltip)` | untested | ✅ works | untested | ✅ works |
| `.disabled` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onSubmit` | ✅ works | untested | untested | ✅ works |
| `@Environment(\.openURL)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Environment(\.colorScheme)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Environment(\.layoutDirection)` | ✅ works | ✅ works | untested (gap) | ✅ works |
| `Asset Catalog (.xcassets)` | ✅ works | ✅ works | untested | ✅ works |
| `NativeRepresentable Escape Hatch` | ✅ works | ✅ works | ✅ works | ✅ works |

## Changing this

Add a check, name it in `Tools/compatibility/evidence.txt`, then run `python3 Tools/compatibility/scorecard.py render`. The comment at the top of `evidence.txt` explains the format.
