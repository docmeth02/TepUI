import SwiftUI

struct Bird: Identifiable, Hashable {
    let id: String
    let latin: String
    let color: Color
    /// Sightings by hour, from 5 in the morning.
    var sightings: [Int]
    var isOnWatchlist = false

    var total: Int { sightings.reduce(0, +) }

    static let all = [
        Bird(id: "Tepui Swift", latin: "Streptoprocne phelpsi", color: .indigo, sightings: [2, 7, 12, 9, 5, 4, 3, 2, 3, 6, 11, 8], isOnWatchlist: true),
        Bird(id: "Tepui Goldenthroat", latin: "Polytmus milleri", color: .orange, sightings: [0, 1, 3, 4, 6, 5, 4, 4, 3, 2, 1, 0]),
        Bird(id: "Rose-collared Piha", latin: "Lipaugus streptophorus", color: .pink, sightings: [1, 3, 4, 2, 1, 1, 0, 0, 1, 2, 2, 1]),
        Bird(id: "Velvet-browed Brilliant", latin: "Heliodoxa xanthogonys", color: .green, sightings: [0, 2, 2, 3, 2, 3, 2, 1, 2, 2, 1, 0]),
        Bird(id: "Scarlet-horned Manakin", latin: "Ceratopipra cornuta", color: .red, sightings: [1, 2, 5, 4, 2, 1, 1, 0, 0, 1, 2, 0]),
        Bird(id: "Tepui Spinetail", latin: "Cranioleuca demissa", color: .brown, sightings: [0, 1, 1, 2, 1, 0, 0, 1, 0, 1, 1, 0]),
    ]
}

public struct ContentView: View {
    @State private var birds = Bird.all
    @State private var selection: Bird.ID? = "Tepui Swift"

    public init() {}

    public var body: some View {
        NavigationSplitView {
            List(birds, selection: $selection) { bird in
                Label {
                    Text(bird.id)
                } icon: {
                    Image(systemName: bird.isOnWatchlist ? "star.fill" : "circle.fill").foregroundStyle(bird.color)
                }
                    .badge(bird.total)
            }
            .navigationTitle("Fieldbook")
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        } detail: {
            if let index = birds.firstIndex(where: { $0.id == selection }) {
                BirdView(bird: $birds[index])
            } else {
                ContentUnavailableView("Choose a bird", systemImage: "bird")
            }
        }
    }
}

struct BirdView: View {
    @Binding var bird: Bird
    @State private var hour = 7.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(bird.latin).italic().foregroundStyle(.secondary)
                GroupBox("Sightings today") {
                    HourChart(bird: bird, hour: Int(hour)).frame(height: 180)
                }
                GroupBox("New sighting") {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Seen at \(Int(hour)):00").monospacedDigit()
                        Slider(value: $hour, in: 5...16, step: 1)
                        Button("Add Sighting", systemImage: "plus") {
                            withAnimation { bird.sightings[Int(hour) - 5] += 1 }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Toggle("On my watchlist", isOn: $bird.isOnWatchlist)
            }
            .padding()
        }
        .navigationTitle(bird.id)
    }
}

struct HourChart: View {
    let bird: Bird
    let hour: Int

    var body: some View {
        GeometryReader { space in
            let most = CGFloat(max(bird.sightings.max() ?? 1, 1))
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(bird.sightings.indices, id: \.self) { index in
                    VStack(spacing: 4) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(bird.color.opacity(index + 5 == hour ? 1 : 0.45))
                            .frame(height: max(2, (space.size.height - 24) * CGFloat(bird.sightings[index]) / most))
                        Text("\(index + 5)").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }
}
