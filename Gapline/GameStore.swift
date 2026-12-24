import Foundation
import SwiftUI

/// Loads the day's puzzle, keeps the rounds, and remembers finished days.
///
/// The puzzle is the website's (the same five for everybody). When Arc cannot be reached, the app makes its own from saved stories,
/// and from built-in practice headlines on a first launch without a network. Nothing about the player is ever sent.
@MainActor
final class GameStore: ObservableObject {
    static let puzzleURL = URL(string: "https://arc-codex.com/api/games/today")!
    static let storiesURL = URL(string: "https://arc-codex.com/api/offline/stories")!

    /// shared = the website's puzzle, own = made on this phone from Arc's stories, practice = built-in headlines.
    enum Source: String { case shared, own, practice }
    /// Gets a web address. wifiOnly: not over mobile data or in Low Data Mode.
    typealias Fetch = (_ url: URL, _ wifiOnly: Bool) async throws -> Data

    @Published private(set) var rounds: [Round] = []
    @Published var current = 0
    @Published private(set) var source: Source = .practice
    @Published private(set) var loading = false
    @Published private(set) var streak = 0
    @Published var showSummary = false

    /// The day of the puzzle on screen, "2026-12-24" (ArcDay).
    private(set) var dayKey: String
    var day: Date { ArcDay.date(dayKey) ?? now() }
    private let defaults: UserDefaults
    private let folder: URL
    private let fetch: Fetch
    private let now: () -> Date
    private var storiesFile: URL { folder.appendingPathComponent("arc-stories.json") }
    private var puzzleFile: URL { folder.appendingPathComponent("arc-puzzle.json") }

    var finished: Bool { !rounds.isEmpty && rounds.allSatisfy { $0.outcome != .playing } }
    var totalStars: Int { rounds.reduce(0) { $0 + $1.stars } }
    private var started: Bool { rounds.contains { $0 != Round(puzzle: $0.puzzle) } }

    init(defaults: UserDefaults = .standard,
         folder: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0],
         now: @escaping () -> Date = Date.init, fetch: @escaping Fetch = GameStore.download) {
        self.defaults = defaults; self.folder = folder; self.now = now; self.fetch = fetch
        dayKey = ArcDay.key(now())
        streak = defaults.integer(forKey: "streak")
    }

    nonisolated static func download(_ url: URL, wifiOnly: Bool) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Gapline-iOS/1.0", forHTTPHeaderField: "User-Agent")
        if wifiOnly {
            request.allowsExpensiveNetworkAccess = false
            request.allowsConstrainedNetworkAccess = false
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }

    func load() async {
        guard !loading else { return }      // opening the app asks twice at once: on launch and on becoming active
        loading = true
        defer { loading = false }
        let today = ArcDay.key(now())
        // One puzzle per day: what is saved for today stays, and so does the app's own puzzle once the player has begun it.
        if let saved = savedPuzzle(), saved.day == today, let puzzles = saved.puzzles {
            show(puzzles, .shared, today)
        } else if let own = ownPuzzles(today), defaults.string(forKey: "ownDay") == today, hasProgress(.own, today) {
            show(own, .own, today)
        } else if let data = try? await fetch(Self.puzzleURL, false),
                  let got = try? JSONDecoder().decode(DailyPuzzle.self, from: data), let puzzles = got.puzzles {
            if isBusy(today) { return }
            try? data.write(to: puzzleFile, options: .atomic)
            show(puzzles, .shared, got.day)
        } else {
            if defaults.string(forKey: "feedDay") != today { await saveStories(today, wifiOnly: false) }
            if isBusy(today) { return }
            if let own = ownPuzzles(today) {
                defaults.set(today, forKey: "ownDay")
                show(own, .own, today)
            } else {
                show(PuzzleMaker.dailyPuzzles(from: Practice.stories, day: ArcDay.date(today)!), .practice, today)
            }
        }
        // Fresh stories for a day without a signal: once a day, and only over Wi-Fi.
        if source == .shared, defaults.string(forKey: "feedDay") != today { await saveStories(today, wifiOnly: true) }
    }

    /// The player began this day's puzzle while a better one was still loading: leave it alone.
    private func isBusy(_ today: String) -> Bool { dayKey == today && started }

    private func show(_ puzzles: [Puzzle], _ newSource: Source, _ day: String) {
        dayKey = day
        source = newSource
        let saved = savedProgress()
        rounds = puzzles.map { p in saved[p.id].map { Round(puzzle: p, saved: $0) } ?? Round(puzzle: p) }
        current = rounds.firstIndex { $0.outcome == .playing } ?? 0
        showSummary = finished
    }

    private func savedPuzzle() -> DailyPuzzle? {
        (try? Data(contentsOf: puzzleFile)).flatMap { try? JSONDecoder().decode(DailyPuzzle.self, from: $0) }
    }

    private func saveStories(_ today: String, wifiOnly: Bool) async {
        guard let data = try? await fetch(Self.storiesURL, wifiOnly),
              (try? JSONDecoder().decode(StoryFeed.self, from: data)) != nil else { return }
        try? data.write(to: storiesFile, options: .atomic)
        defaults.set(today, forKey: "feedDay")
    }

    private func ownPuzzles(_ today: String) -> [Puzzle]? {
        guard let data = try? Data(contentsOf: storiesFile), let feed = try? JSONDecoder().decode(StoryFeed.self, from: data),
              let day = ArcDay.date(today) else { return nil }
        let puzzles = PuzzleMaker.dailyPuzzles(from: feed.stories, day: day)
        return puzzles.count == PuzzleMaker.roundsPerDay ? puzzles : nil
    }

    /// Called when the app comes back to the front: a new day brings new headlines, and a phone that is online again gets
    /// the website's puzzle if the player has not begun the app's own.
    func refresh() async {
        if ArcDay.key(now()) != dayKey || rounds.isEmpty || (source != .shared && !started) { await load() }
    }

    func update(_ change: (inout Round) -> Void) {
        guard rounds.indices.contains(current) else { return }
        let wasFinished = finished
        change(&rounds[current])
        saveProgress()
        if !wasFinished && finished { recordFinishedDay() }
    }

    // Today's play survives closing the app. One key per day and puzzle; older days are dropped.
    private func progressKey(_ source: Source, _ day: String) -> String { "play-\(day)-\(source.rawValue)" }
    private func hasProgress(_ source: Source, _ day: String) -> Bool { defaults.data(forKey: progressKey(source, day)) != nil }

    private func savedProgress() -> [String: Round.Saved] {
        guard let data = defaults.data(forKey: progressKey(source, dayKey)),
              let saved = try? JSONDecoder().decode([String: Round.Saved].self, from: data) else { return [:] }
        return saved
    }

    private func saveProgress() {
        let saved = Dictionary(uniqueKeysWithValues: rounds.map { ($0.puzzle.id, $0.saved) })
        guard let data = try? JSONEncoder().encode(saved) else { return }
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix("progress-") || (key.hasPrefix("play-") && !key.hasPrefix("play-\(dayKey)-")) {
            defaults.removeObject(forKey: key)
        }
        defaults.set(data, forKey: progressKey(source, dayKey))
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
        let key = dayKey
        let last = defaults.string(forKey: "lastFinishedDay")
        guard last != key else { return }
        let yesterday = ArcDay.key(ArcDay.calendar.date(byAdding: .day, value: -1, to: day)!)
        streak = (last == yesterday) ? streak + 1 : 1
        defaults.set(streak, forKey: "streak")
        defaults.set(key, forKey: "lastFinishedDay")
    }
}

/// Made-up practice headlines for when the phone has never reached Arc (no network on first launch).
enum Practice {
    static let stories: [Story] = [
        ("p1", "Town library adds evening hours after students ask for quiet study space",
         "Students asked the town library for more quiet study space. The library will now stay open later on weeknights."),
        ("p2", "Volunteers replant hillside forest two years after a summer storm",
         "Two years after a summer storm, volunteers planted thousands of seedlings. The forest will take decades to recover fully."),
        ("p3", "City council approves new bicycle lanes on downtown streets",
         "The city council voted to add protected bicycle lanes downtown. Work starts in the spring."),
        ("p4", "Scientists track migrating whales with underwater microphones",
         "Researchers placed underwater microphones along the coast. The recordings show where migrating whales travel each season."),
        ("p5", "High school robotics team wins regional championship with recycled parts",
         "A high school robotics team built its machine from recycled parts. It won the regional championship last weekend."),
        ("p6", "Farmers test heat-tolerant wheat as dry summers grow longer",
         "Farmers are planting heat-tolerant wheat in trial fields. Dry summers have grown longer across the region."),
        ("p7", "Museum opens free weekend exhibit on early aviation pioneers",
         "The museum's new exhibit tells the story of early aviation pioneers. Entry is free on weekends."),
    ].map { Story(id: $0.0, title: $0.1, sourceName: "Gapline practice", published: nil, summary: $0.2) }
}
