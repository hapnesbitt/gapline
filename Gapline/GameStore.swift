import Foundation
import SwiftUI

/// Loads today's stories, keeps the rounds, and remembers finished days.
@MainActor
final class GameStore: ObservableObject {
    static let feedURL = URL(string: "https://arc-codex.com/api/offline/stories")!

    enum Source: Equatable { case live, cached, practice }

    @Published private(set) var rounds: [Round] = []
    @Published var current = 0
    @Published private(set) var source: Source = .practice
    @Published private(set) var loading = false
    @Published private(set) var streak = 0
    @Published var showSummary = false

    private(set) var day = Date()
    private let defaults = UserDefaults.standard
    private var cacheFile: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("arc-stories.json")
    }

    var finished: Bool { !rounds.isEmpty && rounds.allSatisfy { $0.outcome != .playing } }
    var totalStars: Int { rounds.reduce(0) { $0 + $1.stars } }

    init() {
        streak = defaults.integer(forKey: "streak")
    }

    func load() async {
        loading = true
        defer { loading = false }
        day = Date()
        var stories: [Story] = []
        do {
            var request = URLRequest(url: Self.feedURL, timeoutInterval: 15)
            request.setValue("Gapline-iOS/1.0", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            stories = try JSONDecoder().decode(StoryFeed.self, from: data).stories
            try? data.write(to: cacheFile, options: .atomic)
            source = .live
        } catch {
            if let data = try? Data(contentsOf: cacheFile),
               let feed = try? JSONDecoder().decode(StoryFeed.self, from: data) {
                stories = feed.stories
                source = .cached
            }
        }
        var puzzles = PuzzleMaker.dailyPuzzles(from: stories, day: day)
        if puzzles.count < PuzzleMaker.roundsPerDay {
            puzzles = PuzzleMaker.dailyPuzzles(from: Practice.stories, day: day)
            source = .practice
        }
        rounds = puzzles.map(Round.init)
        current = 0
        showSummary = false
    }

    func update(_ change: (inout Round) -> Void) {
        guard rounds.indices.contains(current) else { return }
        let wasFinished = finished
        change(&rounds[current])
        if !wasFinished && finished { recordFinishedDay() }
    }

    func next() {
        if let open = rounds.indices.first(where: { $0 > current && rounds[$0].outcome == .playing })
            ?? rounds.indices.first(where: { rounds[$0].outcome == .playing }) {
            current = open
        } else {
            showSummary = true
        }
    }

    /// Streak counts days in a row with every round played (practice days don't count).
    private func recordFinishedDay() {
        guard source != .practice else { return }
        let key = Self.dayKey(day)
        let last = defaults.string(forKey: "lastFinishedDay")
        guard last != key else { return }
        let yesterday = Self.dayKey(Calendar.current.date(byAdding: .day, value: -1, to: day)!)
        streak = (last == yesterday) ? streak + 1 : 1
        defaults.set(streak, forKey: "streak")
        defaults.set(key, forKey: "lastFinishedDay")
    }

    static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

/// Made-up practice headlines for when the phone has never reached Arc (no network on first launch).
enum Practice {
    static let stories: [Story] = [
        ("p1", "Town library adds evening hours after students ask for quiet study space",
         "Students asked the town library for more quiet study space. The library will now stay open later on weeknights."),
        ("p2", "Volunteers replant hillside forest two years after summer wildfire",
         "Two years after a summer wildfire, volunteers planted thousands of seedlings. The forest will take decades to recover fully."),
        ("p3", "City council approves new bicycle lanes on downtown streets",
         "The city council voted to add protected bicycle lanes downtown. Work starts in the spring."),
        ("p4", "Scientists track migrating whales with underwater microphones",
         "Researchers placed underwater microphones along the coast. The recordings show where migrating whales travel each season."),
        ("p5", "High school robotics team wins regional championship with recycled parts",
         "A high school robotics team built its machine from recycled parts. It won the regional championship last weekend."),
        ("p6", "Farmers test drought-tolerant wheat as dry summers grow longer",
         "Farmers are planting drought-tolerant wheat in trial fields. Dry summers have grown longer across the region."),
        ("p7", "Museum opens free weekend exhibit on early aviation pioneers",
         "The museum's new exhibit tells the story of early aviation pioneers. Entry is free on weekends."),
    ].map { Story(id: $0.0, title: $0.1, sourceName: "Gapline practice", published: nil, summary: $0.2) }
}
