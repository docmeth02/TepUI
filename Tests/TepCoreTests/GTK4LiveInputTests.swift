#if os(Linux)
import Foundation
import Testing
@testable import TepCore
@testable import TepGTK

@MainActor
private final class Heard {
    var entries: [String] = []
    /// A value that says what is written to it.
    func binding<Value>(_ value: State<Value>, _ name: String) -> Binding<Value> {
        Binding(get: { value.wrappedValue }, set: { value.wrappedValue = $0; self.entries.append("\(name) \($0)") })
    }
}

/// Says whether a text has the focus.
private struct Focusable: View {
    let heard: Heard, interactions: FocusInteractions
    @FocusState private var isFocused: Bool
    var body: some View {
        Text("Words").padding(20).focusable(interactions: interactions).focused($isFocused)
            .onChange(of: isFocused) { _, now in heard.entries.append("focus \(now)") }
    }
}

private struct Row: Identifiable { let id: String }

/// One control that a person uses, and what the app hears of it.
private struct Control: Sendable, CustomTestStringConvertible {
    let name: String
    /// What xdotool does. `@kind` is the middle of the first widget of a kind, `@kind:0.9` a place at a part of its width.
    let input: String
    let hears: [String]
    let view: @MainActor @Sendable (Heard) -> AnyView
    var testDescription: String { name }

    init(_ name: String, _ input: String, hears: [String], @ViewBuilder _ view: @escaping @MainActor @Sendable (Heard) -> some View) {
        (self.name, self.input, self.hears, self.view) = (name, input, hears, { AnyView(view($0)) })
    }
}

/// Keeps a value for a control.
private struct With<Value, Content: View>: View {
    @State private var value: Value
    let heard: Heard, name: String
    let content: (Binding<Value>) -> Content
    init(_ value: Value, _ heard: Heard, _ name: String = "is", @ViewBuilder content: @escaping (Binding<Value>) -> Content) {
        _value = State(initialValue: value)
        (self.heard, self.name, self.content) = (heard, name, content)
    }
    var body: some View { content(heard.binding(_value, name)) }
}

private let click = "sleep 0.05 click 1 sleep 0.2"

private let controls: [Control] = [
    Control("button", "mousemove @button \(click)", hears: ["pressed"]) { heard in Button("Press") { heard.entries.append("pressed") } },
    Control("disabled button", "mousemove @button \(click)", hears: []) { heard in
        Button("Press") { heard.entries.append("pressed") }.disabled(true)
    },
    Control("toggle", "mousemove @toggle:0.95 \(click)", hears: ["is true"]) { heard in
        With(false, heard) { Toggle("Choice", isOn: $0) }
    },
    Control("checkbox", "mousemove @toggle \(click)", hears: ["is true"]) { heard in
        With(false, heard) { Toggle("Choice", isOn: $0).toggleStyle(.checkbox) }
    },
    Control(
        "field with several lines", "mousemove @textEditor \(click) key a key shift+Return key b key Return sleep 0.1",
        hears: ["is a", "is a\n", "is a\nb", "submitted"]
    ) { heard in
        With("", heard) { TextField("Message", text: $0, axis: .vertical).onSubmit { heard.entries.append("submitted") } }
    },
    Control("notes", "mousemove @textEditor \(click) key a key Return key b", hears: ["is a", "is a\n", "is a\nb"]) { heard in
        With("", heard) { TextField("Notes", text: $0, axis: .vertical) }
    },
    Control("focusable view", "mousemove @text \(click)", hears: ["focus true"]) { heard in
        VStack { Button("First") {}; Focusable(heard: heard, interactions: .automatic) }
    },
    Control("view that is only activated", "mousemove @text \(click) key Tab sleep 0.1", hears: ["focus true"]) { heard in
        VStack { Button("First") {}; Focusable(heard: heard, interactions: .activate) }
    },
    Control("button in a focusable view", "mousemove @button \(click)", hears: ["pressed"]) { heard in
        VStack { HStack { Text("Words"); Button("Press") { heard.entries.append("pressed") } }.focusable() }
    },
    Control("menu", "mousemove @menu \(click) key Down key Return", hears: ["two"]) { heard in
        Menu("Menu") {
            Button("One") { heard.entries.append("one") }
            Button("Two") { heard.entries.append("two") }
        }
    },
    Control("context menu", "mousemove @text sleep 0.1 click 3 sleep 0.3 key Down key Return", hears: ["two"]) { heard in
        Text("Words").contextMenu {
            Button("One") { heard.entries.append("one") }
            Button("Two") { heard.entries.append("two") }
        }
    },
    Control("picker", "mousemove @picker:0.97 \(click) key Down key Return", hears: ["is 2"]) { heard in
        With(1, heard) { Picker("Number", selection: $0) { ForEach(1..<4) { Text("\($0)").tag($0) } } }
    },
    Control("segmented picker", "mousemove @picker:0.9 \(click)", hears: ["is 3"]) { heard in
        With(1, heard) { Picker("Number", selection: $0) { ForEach(1..<4) { Text("\($0)").tag($0) } }.labelsHidden().pickerStyle(.segmented) }
    },
    Control("stepper", "mousemove @stepper:0.98 \(click)", hears: ["is 1"]) { heard in
        With(0, heard) { Stepper("Count", value: $0) }
    },
    Control("disclosure group", "mousemove 12 12 \(click)", hears: ["is true"]) { heard in
        With(false, heard) { DisclosureGroup("More", isExpanded: $0) { Text("Inside") } }
    },
    Control("default button, pressed from a field", "mousemove @textField \(click) key Return", hears: ["submitted", "pressed"]) { heard in
        VStack {
            With("", heard) { TextField("Name", text: $0).onSubmit { heard.entries.append("submitted") } }
            Button("Go") { heard.entries.append("pressed") }.keyboardShortcut(.defaultAction)
        }
    },
    Control("text field", "mousemove @textField \(click) type --delay 40 ab", hears: ["is a", "is ab"]) { heard in
        With("", heard) { TextField("Name", text: $0) }
    },
    Control("Return in a text field", "mousemove @textField \(click) key Return", hears: ["submitted"]) { heard in
        With("", heard) { TextField("Name", text: $0) }.onSubmit { heard.entries.append("submitted") }
    },
    Control("secure field", "mousemove @secureField \(click) type --delay 40 ab", hears: ["is a", "is ab"]) { heard in
        With("", heard) { SecureField("Name", text: $0) }
    },
    Control("text editor", "mousemove @textEditor \(click) type --delay 40 ab", hears: ["is a", "is ab"]) { heard in
        With("", heard) { TextEditor(text: $0).frame(height: 100) }
    },
    Control("list row", "mousemove 200 85 \(click)", hears: ["is Optional(\"b\")"]) { heard in
        With(String?.none, heard) { List(["a", "b", "c"], id: \.self, selection: $0) { Text($0).frame(height: 30) } }
    },
    Control("tabs", "mousemove 60 65 \(click)", hears: ["is 2"]) { heard in
        With(1, heard) { TabView(selection: $0) { Text("A").tabItem { Text("First") }.tag(1); Text("B").tabItem { Text("Second") }.tag(2) } }
    },
    Control("tabs above a page", "mousemove 340 20 \(click)", hears: ["is 2"]) { heard in
        With(1, heard) { TabView(selection: $0) { Text("A").tabItem { Text("First") }.tag(1); Text("B").tabItem { Text("Second") }.tag(2) } }
            .tabViewStyle(.tabBarOnly)
    },
    Control("link in a stack, and back", "mousemove @navigationLink \(click) sleep 0.5 key alt+Left sleep 0.5", hears: ["appeared", "gone"]) { heard in
        NavigationStack {
            NavigationLink("Go") { Text("Page").onAppear { heard.entries.append("appeared") }.onDisappear { heard.entries.append("gone") } }
        }
    },
    Control("web link", "mousemove @link \(click)", hears: ["https://example.com"]) { heard in
        Link("Site", destination: URL(string: "https://example.com")!)
            .environment(\.openURL, OpenURLAction { heard.entries.append($0.absoluteString); return .handled })
    },
    Control("tap", "mousemove @text \(click)", hears: ["tap"]) { heard in
        Text("Words").onTapGesture { heard.entries.append("tap") }
    },
    Control("double tap", "mousemove @text sleep 0.1 click --repeat 2 --delay 60 1", hears: ["tap"]) { heard in
        Text("Words").onTapGesture(count: 2) { heard.entries.append("tap") }
    },
    Control("long press", "mousemove @text sleep 0.1 mousedown 1 sleep 0.9 mouseup 1", hears: ["long"]) { heard in
        Text("Words").onLongPressGesture { heard.entries.append("long") }
    },
    Control("long press that takes a second", "mousemove @text sleep 0.1 mousedown 1 sleep 1.6 mouseup 1", hears: ["long"]) { heard in
        Text("Words").onLongPressGesture(minimumDuration: 1.2) { heard.entries.append("long") }
    },
    Control("long press that ends too early", "mousemove @text sleep 0.1 mousedown 1 sleep 0.9 mouseup 1", hears: ["down", "up"]) { heard in
        Text("Words").onLongPressGesture(minimumDuration: 1.5) { heard.entries.append("long") } onPressingChanged: { heard.entries.append($0 ? "down" : "up") }
    },
    Control("long press that moves away", "mousemove @text sleep 0.1 mousedown 1 sleep 0.8 mousemove_relative 14 0 sleep 0.8 mouseup 1", hears: ["down", "up"]) { heard in
        Text("Words").onLongPressGesture(minimumDuration: 1.2) { heard.entries.append("long") } onPressingChanged: { heard.entries.append($0 ? "down" : "up") }
    },
    Control("pointer over a view", "mousemove 5 390 sleep 0.1 mousemove @text sleep 0.2 mousemove 5 390", hears: ["over true", "over false"]) { heard in
        // Alone it would be as large as the window, which the mouse doesn't leave.
        VStack { Text("Words").onHover { heard.entries.append("over \($0)") } }
    },
    Control("popover, closed with Escape", "mousemove @button \(click) sleep 0.3 key Escape", hears: ["is true", "is false"]) { heard in
        With(false, heard) { shows in Button("Open") { shows.wrappedValue = true }.popover(isPresented: shows) { Text("Inside") } }
    },
    Control("popover, closed by a click beside it", "mousemove @button \(click) sleep 0.3 mousemove 10 10 \(click)", hears: ["is true", "is false"]) { heard in
        With(false, heard) { shows in Button("Open") { shows.wrappedValue = true }.popover(isPresented: shows) { Text("Inside") } }
    },
    Control("button in a popover", "mousemove @button \(click) sleep 0.3 key space", hears: ["is true", "inside"]) { heard in
        With(false, heard) { shows in
            Button("Open") { shows.wrappedValue = true }.popover(isPresented: shows) { Button("Inside") { heard.entries.append("inside") } }
        }
    },
    Control("sheet, closed with Escape", "sleep 0.3 key Escape sleep 0.3", hears: ["is false"]) { heard in
        With(true, heard) { shows in Text("Page").sheet(isPresented: shows) { Text("Inside").frame(width: 200, height: 200) } }
    },
    Control("button in a sheet", "mousemove 300 200 \(click)", hears: ["inside"]) { heard in
        With(true, heard) { shows in
            Text("Page").sheet(isPresented: shows) { Button { heard.entries.append("inside") } label: { Text("In").frame(width: 200, height: 200) } }
        }
    },
    Control("confirmation dialog", "sleep 0.3 key Return sleep 0.3", hears: ["delete", "is false"]) { heard in
        With(true, heard) { shows in
            Text("Page").confirmationDialog("Sure?", isPresented: shows) { Button("Delete") { heard.entries.append("delete") } }
        }
    },
    Control("Cancel in a confirmation dialog", "mousemove 230 235 \(click)", hears: ["is false"]) { heard in
        With(true, heard) { shows in
            Text("Page").confirmationDialog("Sure?", isPresented: shows) { Button("Delete", role: .destructive) { heard.entries.append("delete") } }
        }
    },
    Control("confirmation dialog, closed with Escape", "sleep 0.3 key Escape sleep 0.3", hears: ["is false"]) { heard in
        With(true, heard) { shows in
            Text("Page").confirmationDialog("Sure?", isPresented: shows) { Button("Delete") { heard.entries.append("delete") } }
        }
    },
    Control("shortcut", "mousemove 5 5 key ctrl+k", hears: ["shortcut"]) { heard in
        Button("Press") { heard.entries.append("shortcut") }.keyboardShortcut("k")
    },
    Control("row of an outline", "mousemove 12 12 \(click) sleep 0.2", hears: ["leaf"]) { heard in
        VStack(alignment: .leading) {
            OutlineGroup([Branch(id: "tree", children: [Branch(id: "leaf")])], children: \.children) { branch in
                Text(branch.id).onAppear { if branch.children == nil { heard.entries.append(branch.id) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    },
    Control("path of a stack, and back", "mousemove @button \(click) sleep 0.5 key alt+Left sleep 0.5", hears: ["path 1", "page 7", "path 0"]) { heard in
        PathPage(heard: heard)
    },
    Control("stored value", "mousemove @button \(click) click 1 sleep 0.2", hears: ["stored 1", "stored 2"]) { heard in
        HStack { StoredButton(); StoredReader(heard: heard) }
    },
    Control("value of what has the focus", "mousemove @textField \(click) mousemove @secureField \(click)", hears: ["first", "second"]) { heard in
        VStack {
            TextField("Name", text: .constant("")).focusedValue(\.namedField, "first")
            SecureField("Name", text: .constant("")).focusedValue(\.namedField, "second")
            FocusReader(heard: heard)
        }
    },
    Control("binding of what has the focus", "mousemove @textField \(click) mousemove @button \(click)", hears: ["is written"]) { heard in
        With("", heard) { text in
            VStack { TextField("Name", text: text).focusedValue(\.editedField, text); FocusWriter() }
        }
    },
    Control("modifier of the app", "mousemove @text \(click) click 1 sleep 0.2", hears: ["taps 1", "taps 2"]) { heard in
        Text("Words").modifier(CountsTaps(heard: heard))
    },
    // Space picks the day under the calendar's cursor, which starts in its corner: Sunday, February 22.
    Control("date", "mousemove @datePicker:0.9 \(click) sleep 0.3 key Right key space sleep 0.2 key Right key space sleep 0.2", hears: ["2/22", "2/23"]) { heard in
        DayPage(first: .distantPast, heard: heard)
    },
    Control("date, no earlier than allowed", "mousemove @datePicker:0.9 \(click) sleep 0.3 key Right key space sleep 0.2", hears: ["3/12"]) { heard in
        DayPage(first: day(12), heard: heard)
    },
    // March 2026 starts on a Sunday, so Wednesday, the 18th, is in the middle.
    Control("dates", "mousemove @grid:0.5 click 1 sleep 0.4 click 1 sleep 0.2", hears: ["17 18", "17"]) { heard in DaysPage(heard: heard) },
    Control("time of a timeline", "sleep 0.6", hears: ["third"]) { heard in
        TimelineView(.periodic(from: .now, by: 0.1)) { time in TickCounter(date: time.date, heard: heard) }
    },
    Control("phases of an animation", "mousemove @button \(click) sleep 0.8", hears: ["phase 1", "phase 2", "phase 0"]) { heard in
        With(0, heard, "asked") { asked in
            Button("Go") { asked.wrappedValue += 1; heard.entries = [] }
                .phaseAnimator([0, 1, 2], trigger: asked.wrappedValue) { view, phase in
                    PhaseReader(view: view, phase: phase, heard: heard)
                } animation: { _ in .linear(duration: 0.1) }
        }
    },
    Control("refreshing", "sleep 0.2 key F5 sleep 0.3", hears: ["refreshed"]) { heard in
        List(["a", "b"], id: \.self) { Text($0) }.refreshable { heard.entries.append("refreshed") }
    },
    Control("preference of a view", "sleep 0.2", hears: ["width 120"]) { heard in
        VStack {
            GeometryReader { proxy in Color.red.preference(key: WidthKey.self, value: proxy.size.width) }.frame(width: 120, height: 20)
        }
        .onPreferenceChange(WidthKey.self) { if $0 > 0 { heard.entries.append("width \(Int($0))") } }
    },
]

private struct Branch: Identifiable { let id: String; var children: [Branch]? }

private struct PathPage: View {
    @State private var path = NavigationPath()
    let heard: Heard
    var body: some View {
        NavigationStack(path: $path) {
            Button("Go") { path.append(7) }
                .navigationDestination(for: Int.self) { number in Text("Page").onAppear { heard.entries.append("page \(number)") } }
        }
        .onChange(of: path.count) { _, count in heard.entries.append("path \(count)") }
    }
}

private let storedKey = "GTK4LiveInputTests.stored"

private struct StoredButton: View {
    @AppStorage(storedKey) private var count = 0
    var body: some View { Button("Add") { count += 1 }.onAppear { count = 0 }.onDisappear { UserDefaults.standard.removeObject(forKey: storedKey) } }
}

private struct StoredReader: View {
    @AppStorage(storedKey) private var count = 0
    let heard: Heard
    var body: some View { Text("\(count)").onChange(of: count) { _, new in heard.entries.append("stored \(new)") } }
}

private func day(_ day: Int) -> Date { Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: day, hour: 12))! }

private struct DayPage: View {
    @State private var date = day(14)
    let first: Date, heard: Heard
    var body: some View {
        DatePicker("Day", selection: Binding(get: { date }, set: {
            date = $0
            let parts = Calendar.current.dateComponents([.month, .day], from: $0)
            heard.entries.append("\(parts.month!)/\(parts.day!)")
        }), in: first..., displayedComponents: .date)
    }
}

private struct DaysPage: View {
    @State private var days: Set = [DateComponents(year: 2026, month: 3, day: 17)]
    let heard: Heard
    var body: some View {
        MultiDatePicker("Days", selection: Binding(get: { days }, set: {
            days = $0
            heard.entries.append($0.compactMap(\.day).sorted().map(String.init).joined(separator: " "))
        }))
        .environment(\.calendar, { var calendar = Calendar(identifier: .gregorian); calendar.firstWeekday = 1; return calendar }())
    }
}

private struct TickCounter: View {
    @State private var ticks = 0
    let date: Date, heard: Heard
    var body: some View {
        Text("\(ticks)").onChange(of: date) { ticks += 1; if ticks == 3 { heard.entries.append("third") } }
    }
}

private struct PhaseReader<Content: View>: View {
    let view: Content, phase: Int, heard: Heard
    var body: some View { view.onChange(of: phase, initial: true) { _, new in heard.entries.append("phase \(new)") } }
}

private struct NamedFieldKey: FocusedValueKey { typealias Value = String }
private struct EditedFieldKey: FocusedValueKey { typealias Value = Binding<String> }

private extension FocusedValues {
    var namedField: String? { get { self[NamedFieldKey.self] } set { self[NamedFieldKey.self] = newValue } }
    var editedField: Binding<String>? { get { self[EditedFieldKey.self] } set { self[EditedFieldKey.self] = newValue } }
}

private struct FocusReader: View {
    @FocusedValue(\.namedField) private var name
    let heard: Heard
    var body: some View { Text(name ?? "none").onChange(of: name) { _, new in if let new { heard.entries.append(new) } } }
}

private struct FocusWriter: View {
    @FocusedBinding(\.editedField) private var text
    var body: some View { Button("Write") { text = "written" }.focusable(false) }
}

private struct CountsTaps: ViewModifier {
    @State private var count = 0
    let heard: Heard
    func body(content: Content) -> some View {
        content.padding(4).onTapGesture { count += 1; heard.entries.append("taps \(count)") }
    }
}

private struct WidthKey: PreferenceKey {
    static var defaultValue: CGFloat { 0 }
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension GTK4LiveBackendTests {
    // A control's signals, which other tests emit, may come in another order or not at all when somebody uses it.
    @Test("The app hears what a real mouse and keyboard do", arguments: controls)
    private func liveInput(_ control: Control) async throws {
        try #require(FileManager.default.isExecutableFile(atPath: "/usr/bin/xdotool"), "install xdotool")
        let backend = GTK4AdwaitaBackend(enableLiveDisplay: true)
        guard backend.isLiveDisplayActive else { return }
        let heard = Heard(), reconciler = Reconciler(backend: backend)
        reconciler.mount(control.view(heard).frame(maxWidth: .infinity, maxHeight: .infinity))
        defer { reconciler.unmount() }
        await backend.withLiveTestWindow(width: 600, height: 400, hostsDialogs: true) {
            @MainActor func wait(_ rounds: Int) async {
                for _ in 0..<rounds {
                    GTK4MainQueueBridge.iteratePendingMainLoopEvents()
                    reconciler.flushIfNeeded()
                    try? await Task.sleep(for: .milliseconds(10))
                }
            }
            await wait(10)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xdotool")
            process.arguments = control.input.split(separator: " ").flatMap { word -> [String] in
                guard word.hasPrefix("@") else { return [String(word)] }
                let parts = word.dropFirst().split(separator: ":")
                guard let view = backend.liveWidgets.first(where: { $0.value.kind.rawValue == String(parts[0]) })?.key else { return ["no-such-view"] }
                let place = backend.livePlace(of: view)
                let part = parts.count > 1 ? Double(parts[1]) ?? 0.5 : 0.5
                return [String(Int(place.minX + place.width * part)), String(Int(place.midY))]
            }
            try? process.run()
            while process.isRunning { await wait(1) }
            for _ in 0..<100 where heard.entries != control.hears { await wait(1) }
            await wait(10) // for what would come too often
        }
        #expect(heard.entries == control.hears)
    }
}
#endif
