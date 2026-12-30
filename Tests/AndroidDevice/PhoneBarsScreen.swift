import SwiftUI

/// Labels in a phone's bar, a sheet with a bar of its own, and rows of fixed size.
struct PhoneBarsScreen: View {
    @State private var isPresented = false
    @State private var last = "nothing"

    var body: some View {
        TabView {
            Tab("Everything", systemImage: "star") { page }
            ForEach(["Vegetables", "Watering", "Calendar", "Settings"], id: \.self) { name in
                Tab(name, systemImage: "leaf") { Text("page of \(name)") }
            }
        }
    }

    private var page: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Text("did \(last)")
                Button("Open sheet") { isPresented = true }
                HStack(spacing: 6) {
                    Circle().frame(width: 10, height: 10)
                    Text("White")
                    Text("0 moves")
                }
                .lineLimit(1).fixedSize()
                HStack {
                    ForEach([1, 3], id: \.self) { lines in
                        VStack {
                            ForEach(0..<lines, id: \.self) { Text("line \($0) of \(lines)") }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .background(Color.yellow)
                        .named("card \(lines)")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                HStack { Button("Outlined") { last = "outlined" } }
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.1), lineWidth: 0.5))
                HStack { Button("Dashed") { last = "dashed" } }
                    .overlay(Capsule().stroke(Color.red, style: StrokeStyle(lineWidth: 1, dash: [3])))
                HStack { Button("Measured") { last = "measured" } }
                    .overlay(GeometryReader { _ in Color.clear })
                Divider()
                Text("below the line").foregroundStyle(.red)
                Spacer()
            }
            .navigationTitle("Bars")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { last = "paste" } label: { Label("Paste game", systemImage: "doc.on.clipboard") }
                    } label: {
                        Label("Import", systemImage: "square.and.arrow.down")
                    }
                }
                ToolbarItem(placement: .primaryAction) { Button("Add", systemImage: "plus") { last = "add" } }
                ToolbarItem(placement: .primaryAction) {
                    Button { last = "words" } label: { Label("Words", systemImage: "star").labelStyle(.titleAndIcon) }
                }
                ToolbarItem(placement: .primaryAction) {
                    Menu { Button("Sort") { last = "sort" } } label: { Image(systemName: "ellipsis").accessibilityLabel("More") }
                }
            }
        }
        .sheet(isPresented: $isPresented) {
            NavigationStack {
                ScrollView {
                    VStack {
                        Text("first in the sheet")
                        ForEach(0..<30) { Text("row \($0)") }
                    }
                }
                .navigationTitle("Setup")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { isPresented = false } } }
                .safeAreaInset(edge: .bottom) { Text("at the bottom") }
            }
        }
    }
}

/// A view beside a tab view, which has its bar behind that of the system.
struct BesideTabsScreen: View {
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            TabView {
                Tab("One", systemImage: "star") { Color.yellow.named("page") }
                Tab("Two", systemImage: "leaf") { Text("page two") }
            }
            Color.red.frame(width: 20, height: 120).named("floating")
        }
    }
}

/// A colored bar with light text, and pages that hide the tab bar.
struct BarColorsScreen: View {
    @State private var choice = 0
    @State private var day = Date(timeIntervalSince1970: 1_736_510_400)
    @State private var count = 0

    var body: some View {
        TabView {
            Tab("One", systemImage: "star") {
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            NavigationLink("Open the page") {
                                Color.yellow.named("detail").navigationTitle("Detail").toolbar(.hidden, for: .tabBar)
                            }
                            Picker("Size", selection: $choice) {
                                Text(verbatim: "Small").tag(0)
                                Text(verbatim: "Large").tag(1)
                            }
                            .pickerStyle(.radioGroup).horizontalRadioGroupLayout()
                            Menu("Count") {
                                Button("Add one") { count += 1 }.menuActionDismissBehavior(.disabled)
                                Button("Finish") {}
                            }
                            Text(verbatim: "count \(count)")
                            DatePicker("Day", selection: $day, displayedComponents: .date).datePickerStyle(.graphical)
                            Text(verbatim: "day \(Calendar.current.component(.day, from: day))")
                        }
                        .padding()
                    }
                    .named("scrolling")
                    .navigationTitle("Colored")
                    .toolbar { Button("Add", systemImage: "plus") {} }
                    .toolbarBackground(Color(red: 0, green: 0, blue: 0.4), for: .navigationBar)
                    .toolbarColorScheme(.dark, for: .navigationBar)
                }
            }
            Tab("Two", systemImage: "leaf") { Color.green.named("second") }
        }
    }
}
