# What works where

<!-- Written by Tools/compatibility/scorecard.py from Tools/compatibility/evidence.txt and the code. Edit those, not this one. -->

This looks at 165 parts of SwiftUI. Each claim below names a check, and CI fails if that check didn't run or didn't pass.

- **✅ works**: a check uses it and sees the effect, such as a result, a measured place or a changed native control.
- **🟡 shown**: a check only sees that it appears. It may not behave as in SwiftUI.
- **untested**: no check covers it. Most of these are implemented; nothing here says that they work.
- **–**: the platform has nothing to show for it.

A ✅ means that the main use is checked, not every option. **Shared logic** is the Swift code that every platform uses, tested without a native toolkit. Apple platforms aren't listed, since apps use Apple's own SwiftUI there.

## Totals

| | ✅ works | 🟡 shown | untested |
| --- | ---: | ---: | ---: |
| Shared logic | 165 | 0 | 0 |
| Linux | 164 | 0 | 0 |
| Windows | 161 | 1 | 2 |
| Android | 163 | 0 | 0 |

On Android most checks use the real Compose toolkit with a stand-in for the Swift side; those marked `device` in `evidence.txt` run a release app with the real Swift library on emulators.

## Known gaps

| | Where | What |
| --- | --- | --- |
| `DocumentGroup` | Windows | shows one document at a time (strata-ogi) |
| `DocumentGroup` | Android | shows one document at a time (strata-ogi) |
| `DocumentGroup` | Windows | closing the window doesn't ask to save (strata-ogi) |
| `MenuBarExtra` | Linux | no icon in the system's bar, where there is one (strata-3bze) |
| `@FocusedValue` | all | until a view has had the focus, the value of the last one built is there; Apple's is nil |
| `@FocusedBinding` | all | until a view has had the focus, the value of the last one built is there; Apple's is nil |
| `Grid` | Windows | .gridCellColumns, .gridCellAnchor, .gridColumnAlignment and .gridCellUnsizedAxes have no effect (strata-roi.9) |
| `List` | Windows | .listRowSeparatorTint and .scrollContentBackground have no effect: rows have no line between them |
| `NavigationStack` | Windows | .navigationBarBackButtonHidden has no effect (strata-roi.9) |
| `.navigationTitle` | Windows | .navigationSubtitle has no effect (strata-roi.9) |
| `.toolbar` | Windows | .toolbarBackground has no effect (strata-roi.9) |
| `.sheet` | Windows | .interactiveDismissDisabled has no effect (strata-b4zx) |
| `.sheet` | Windows | .presentationBackground and .presentationCornerRadius have no effect (strata-roi.9) |
| `.alert` | Windows | .dialogIcon and .dialogSeverity have no effect (strata-roi.9) |
| `.fileImporter / .fileExporter` | Windows | .fileDialogMessage, .fileDialogConfirmationLabel and .fileDialogCustomizationID have no effect (strata-9r6d.30) |
| `Image` | Windows | .renderingMode, .imageScale and the cap insets of .resizable have no effect (strata-roi.9) |
| `.font / Font` | Windows | .fontWidth has no effect (strata-9r6d.62) |
| `.buttonStyle / ButtonStyle` | Windows | .buttonBorderShape has no effect (strata-roi.9) |
| `.blur / .blendMode / .mask` | Linux | .blendMode mixes with the views below in the same ZStack only, and .plusLighter is like .screen |
| `.blur / .blendMode / .mask` | Windows | .destinationOut and the other blend modes that erase what is below only work within a Canvas |
| `.accessibilityLabel / Hint / Value / Hidden` | Linux | .accessibilitySortPriority has no effect: Orca reads widgets in their order |
| `.accessibilityLabel / Hint / Value / Hidden` | all | .accessibilityRotor has no effect: TalkBack, Narrator and Orca have nothing like it |
| `.accessibilityLabel / Hint / Value / Hidden` | Linux | .accessibilityFocused has no effect: GTK can't move the screen reader's focus |
| `DragGesture / MagnificationGesture` | Windows | .highPriorityGesture has no effect (strata-j4yi) |

### Accepted, but ignored

So that code compiles. An app that uses one says so once in the console of a debug build. Some are only ignored in one of their forms or for some values. This list is read from the code.

- **Everywhere**: `.accessibilityActivationPoint`, `.accessibilityChartDescriptor`, `.accessibilityDirectTouch`, `.accessibilityDragPoint`, `.accessibilityDropPoint`, `.accessibilityInputLabels`, `.accessibilityRespondsToUserInteraction`, `.accessibilityRotor`, `.allowsWindowActivationEvents`, `.backgroundTask`, `.blendMode`, `.bounds`, `.colorEffect`, `.contentMargins`, `.datePickerStyle`, `.defersSystemGestures`, `.directTouchSystemGesturesDisabled`, `.distortionEffect`, `.documentBrowserContextMenu`, `.dragPreviewsFormation`, `.dropDestination`, `.dropPreviewsFormation`, `.exportsItemProviders`, `.fileDialogBrowserOptions`, `.fileDialogURLEnabled`, `.focusSection`, `.horizontalRadioGroupLayout`, `.importsItemProviders`, `.keyboardShortcut`, `.layerEffect`, `.listSectionSeparator`, `.matchedTransitionSource`, `.menuActionDismissBehavior`, `.multilineTextAlignment`, `.navigationSplitViewStyle`, `.navigationTransition`, `.onContinueUserActivity`, `.paletteSelectionEffect`, `.presentationContentInteraction`, `.presentationPlacement`, `.presentedWindowStyle`, `.presentedWindowToolbarStyle`, `.scrollClipDisabled`, `.sectionActions`, `.sourceRect`, `.symbolColorRenderingMode`, `.symbolRenderingMode`, `.symbolVariableValueMode`, `.textVariant`, `.toolbarBackground`, `.toolbarColorScheme`, `.toolbarForegroundStyle`, `.toolbarVisibility`, `.typeSelectEquivalent`, `.windowIdealPlacement`, `.windowIdealSize`, `.windowLevel`, `.windowResizability`, `.windowResizeAnchor`, `.windowStyle`, `.windowToolbarFullScreenVisibility`, `.windowToolbarLabelStyle`, `DocumentGroupLaunchScene`, `HelpLink`
- **Linux and Windows**: `.badgeProminence`, `.presentationBackgroundInteraction`
- **Windows and Android**: `.dismissalConfirmationDialog`, `.fileDialogDefaultDirectory`, `.presentationSizing`
- **Linux**: `.accessibilityFocused`, `.indexViewStyle`, `.scrollGestureAxisLock`
- **Windows**: `.buttonBorderShape`, `.dialogIcon`, `.dialogSeverity`, `.fileDialogConfirmationLabel`, `.fileDialogCustomizationID`, `.fileDialogMessage`, `.fontWidth`, `.gridCell`, `.highPriorityGesture`, `.imageScale`, `.interactiveDismissDisabled`, `.listRowSeparatorTint`, `.navigationBarBackButtonHidden`, `.navigationSubtitle`, `.presentationBackground`, `.presentationCornerRadius`, `.renderingMode`, `.resizable`, `.rotation3DEffect`, `.scrollContentBackground`, `.windowFullScreenBehavior`
- **Android**: `.focusEffectDisabled`, `.toolbarMinimizationBehavior`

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
| `App` | ✅ works | ✅ works | ✅ works | ✅ works |
| `WindowGroup` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Settings` | ✅ works | ✅ works | ✅ works | ✅ works |
| `DocumentGroup` | ✅ works | ✅ works | 🟡 shown (gap) | ✅ works (gap) |
| `Window` | ✅ works | ✅ works | ✅ works | ✅ works |
| `MenuBarExtra` | ✅ works | ✅ works (gap) | untested | – |
| `Commands` | ✅ works | ✅ works | ✅ works | ✅ works |
| `CommandMenu` | ✅ works | ✅ works | ✅ works | ✅ works |
| `CommandGroup` | ✅ works | ✅ works | ✅ works | ✅ works |
| `SidebarCommands` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ScenePhase` | ✅ works | ✅ works | ✅ works | ✅ works |
| `#Preview` | ✅ works | – | – | – |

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
| `@AppStorage` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@SceneStorage` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@FocusState` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@FocusedValue` | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) |
| `@FocusedBinding` | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) |
| `@Namespace` | ✅ works | ✅ works | ✅ works | ✅ works |
| `PreferenceKey` | ✅ works | ✅ works | ✅ works | ✅ works |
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
| `Divider` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Grid` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `GridRow` | ✅ works | ✅ works | ✅ works | ✅ works |
| `LazyVGrid` | ✅ works | ✅ works | ✅ works | ✅ works |
| `LazyHGrid` | ✅ works | ✅ works | ✅ works | ✅ works |
| `LazyVStack` | ✅ works | ✅ works | ✅ works | ✅ works |
| `LazyHStack` | ✅ works | ✅ works | ✅ works | ✅ works |
| `GeometryReader` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Layout` | ✅ works | ✅ works | ✅ works | ✅ works |
| `AnyLayout` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ViewThatFits` | ✅ works | ✅ works | ✅ works | ✅ works |
| `CGAffineTransform` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.frame` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.padding` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.overlay` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.background` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.aspectRatio` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.fixedSize` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.layoutPriority` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.ignoresSafeArea` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.containerRelativeFrame` | ✅ works | ✅ works | ✅ works | ✅ works |

### Structural Containers

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `List` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `ForEach` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ScrollView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ScrollViewReader` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Form` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Section` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Group` | ✅ works | ✅ works | ✅ works | ✅ works |
| `GroupBox` | ✅ works | ✅ works | ✅ works | ✅ works |
| `DisclosureGroup` | ✅ works | ✅ works | ✅ works | ✅ works |
| `OutlineGroup` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Table` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ContentUnavailableView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `HSplitView / VSplitView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `EditButton / .onDelete / .onMove` | ✅ works | ✅ works | ✅ works | ✅ works |

### Navigation & Chrome

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `NavigationStack` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `NavigationSplitView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `NavigationView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `NavigationLink` | ✅ works | ✅ works | ✅ works | ✅ works |
| `NavigationPath` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.navigationDestination` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.navigationTitle` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `TabView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Tab / TabSection` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.toolbar` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `ToolbarItem` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.searchable` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.inspector` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.refreshable` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.swipeActions` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.badge` | ✅ works | ✅ works | ✅ works | ✅ works |

### Presentations & Menus

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `.sheet` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `.fullScreenCover` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.popover` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.alert` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `.confirmationDialog` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.contextMenu` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Menu` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.fileImporter / .fileExporter` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `ShareLink` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Environment(\.dismiss)` | ✅ works | ✅ works | ✅ works | ✅ works |

### Controls & Inputs

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `Text` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Label` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Button` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Toggle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `TextField` | ✅ works | ✅ works | ✅ works | ✅ works |
| `SecureField` | ✅ works | ✅ works | ✅ works | ✅ works |
| `TextEditor` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Picker` | ✅ works | ✅ works | ✅ works | ✅ works |
| `DatePicker` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ColorPicker` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Slider` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Stepper` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ProgressView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Gauge` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Link` | ✅ works | ✅ works | ✅ works | ✅ works |
| `MultiDatePicker` | ✅ works | ✅ works | ✅ works | ✅ works |
| `PasteButton` | ✅ works | ✅ works | ✅ works | ✅ works |
| `RenameButton` | ✅ works | ✅ works | ✅ works | ✅ works |

### Drawing, Media & Animation

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `Image` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `AsyncImage` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Color` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Shape (Rect/Circle/Capsule/RoundedRect)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `LinearGradient` | ✅ works | ✅ works | ✅ works | ✅ works |
| `RadialGradient` | ✅ works | ✅ works | ✅ works | ✅ works |
| `AngularGradient` | ✅ works | ✅ works | ✅ works | ✅ works |
| `MeshGradient` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Canvas / GraphicsContext / Path` | ✅ works | ✅ works | ✅ works | ✅ works |
| `TimelineView` | ✅ works | ✅ works | ✅ works | ✅ works |
| `withAnimation / .animation` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.transition / AnyTransition` | ✅ works | ✅ works | ✅ works | ✅ works |
| `PhaseAnimator / KeyframeAnimator` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.matchedGeometryEffect` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.visualEffect / .scrollTransition` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ImageRenderer` | ✅ works | ✅ works | ✅ works | ✅ works |

### Styling & Modifiers

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `.font / Font` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `.foregroundStyle / .foregroundColor` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.tint` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.opacity` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.clipShape / .cornerRadius` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.border` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.shadow` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.buttonStyle / ButtonStyle` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `.pickerStyle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.textFieldStyle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.listStyle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.toggleStyle / ToggleStyle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.progressViewStyle / ProgressViewStyle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.tabViewStyle` | ✅ works | ✅ works | ✅ works | ✅ works |
| `ViewModifier` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Material (.ultraThinMaterial, etc.)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.scaleEffect / .rotationEffect / .offset` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.blur / .blendMode / .mask` | ✅ works | ✅ works (gap) | ✅ works (gap) | ✅ works |
| `.glassEffect (Liquid Glass)` | ✅ works | ✅ works | ✅ works | ✅ works |

### Accessibility, Input & Services

| | Shared logic | Linux | Windows | Android |
| --- | --- | --- | --- | --- |
| `.accessibilityLabel / Hint / Value / Hidden` | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) | ✅ works (gap) |
| `.onTapGesture` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onLongPressGesture` | ✅ works | ✅ works | ✅ works | ✅ works |
| `DragGesture / MagnificationGesture` | ✅ works | ✅ works | ✅ works (gap) | ✅ works |
| `.onHover` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onKeyPress / KeyPress` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.keyboardShortcut` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.draggable / .dropDestination` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.help (Tooltip)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.disabled` | ✅ works | ✅ works | ✅ works | ✅ works |
| `.onSubmit` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Environment(\.openURL)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Environment(\.colorScheme)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `@Environment(\.layoutDirection)` | ✅ works | ✅ works | ✅ works | ✅ works |
| `Asset Catalog (.xcassets)` | ✅ works | ✅ works | untested | ✅ works |
| `NativeRepresentable Escape Hatch` | ✅ works | ✅ works | ✅ works | ✅ works |

## Changing this

Add a check, name it in `Tools/compatibility/evidence.txt`, then run `python3 Tools/compatibility/scorecard.py render`. The comment at the top of `evidence.txt` explains the format.
