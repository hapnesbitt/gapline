import XCTest
@testable import Gapline

/// The website's puzzle in the app: read, saved, and replaced by the app's own only when Arc cannot be reached.
@MainActor
final class DailyPuzzleTests: XCTestCase {
    private var defaults: UserDefaults!
    private var folder: URL!
    private var clock = ArcDay.date("2026-12-24")!
    private var web: [URL: Data] = [:]          // what "the internet" answers; empty = no signal
    private var asked: [(URL, Bool)] = []

    override func setUp() async throws {
        defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws { try? FileManager.default.removeItem(at: folder) }

    private func store() -> GameStore {
        GameStore(defaults: defaults, folder: folder, now: { self.clock }, fetch: { url, wifiOnly in
            self.asked.append((url, wifiOnly))
            guard let data = self.web[url] else { throw URLError(.notConnectedToInternet) }
            return data
        })
    }

    private let words = ["strong", "housing", "inflation", "computing", "citations"]

    private func puzzleJSON(day: String = "2026-12-24", drop: String = "") -> Data {
        let rounds = words.enumerated().map { i, w -> [String: Any] in
            var tiles = Array(w.uppercased()).map(String.init) + ["X", "Q", "Z"]
            if w == drop { tiles.removeFirst() }
            return ["id": String(format: "%032x", i + 1), "before": "Headline \(i) about ", "answer": w, "after": " today",
                    "clue": i == 0 ? "" : "The ______ clue.", "source": "Wire \(i)", "tiles": tiles]
        }
        return try! JSONSerialization.data(withJSONObject: ["day": day, "rounds": rounds])
    }

    private var storiesJSON: Data {
        try! JSONEncoder().encode(StoryFeed(stories: Practice.stories.enumerated().map { i, s in
            Story(id: String(format: "%032x", i + 100), title: s.title, sourceName: "Wire", published: nil, summary: s.summary)
        }))
    }

    private func solve(_ s: GameStore) {
        s.update { r in
            for ch in r.puzzle.letters { r.place(tile: r.puzzle.tiles.indices.first { r.puzzle.tiles[$0] == ch && !r.isUsed($0) }!) }
            r.submit()
        }
    }

    func testPlaysTheWebsitesPuzzleWithItsTilesAndClues() async {
        web = [GameStore.puzzleURL: puzzleJSON(), GameStore.storiesURL: storiesJSON]
        let s = store(); await s.load()
        XCTAssertEqual(s.source, .shared)
        XCTAssertEqual(s.rounds.map(\.puzzle.answer), words)
        XCTAssertEqual(s.rounds[0].puzzle.story.title, "Headline 0 about strong today")
        XCTAssertNil(s.rounds[0].puzzle.clue)
        XCTAssertEqual(s.rounds[1].puzzle.clue, "The ______ clue.")
        XCTAssertEqual(s.rounds[0].puzzle.tiles, Array("STRONGXQZ"))
        XCTAssertEqual(asked.map(\.1), [false, true], "the big story file is for Wi-Fi only")
    }

    func testStaysPutAllDayAndRemembersProgress() async {
        web = [GameStore.puzzleURL: puzzleJSON()]
        let first = store(); await first.load(); solve(first)
        web = [:]                                   // no signal later in the day
        let later = store(); await later.load()
        XCTAssertEqual(later.source, .shared)
        XCTAssertEqual(later.rounds[0].outcome, .solved)
        XCTAssertEqual(later.current, 1)
    }

    func testWithoutASignalMakesItsOwnThenSwitchesOnlyIfNotBegun() async {
        web = [GameStore.storiesURL: storiesJSON]
        let s = store(); await s.load()
        XCTAssertEqual(s.source, .own)
        web[GameStore.puzzleURL] = puzzleJSON()
        await s.refresh()
        XCTAssertEqual(s.source, .shared)

        try? FileManager.default.removeItem(at: folder.appendingPathComponent("arc-puzzle.json"))
        web[GameStore.puzzleURL] = nil
        let begun = store(); await begun.load(); solve(begun)
        let mine = begun.rounds
        web[GameStore.puzzleURL] = puzzleJSON()
        await begun.refresh()
        XCTAssertEqual(begun.rounds, mine)
        let reopened = store(); await reopened.load()
        XCTAssertEqual(reopened.rounds, mine, "closing the app must not lose a puzzle that was begun")
        clock = ArcDay.date("2026-12-25")!
        web[GameStore.puzzleURL] = puzzleJSON(day: "2026-12-25")
        await reopened.refresh()
        XCTAssertEqual(reopened.source, .shared)
        XCTAssertEqual(reopened.rounds[0].outcome, .playing)
    }

    func testFirstLaunchWithoutANetworkIsPractice() async {
        let s = store(); await s.load()
        XCTAssertEqual(s.source, .practice)
        XCTAssertEqual(s.rounds.count, 5)
    }

    func testStreakGoesUpOnTheNextDay() async {
        for day in ["2026-12-24", "2026-12-25"] {
            clock = ArcDay.date(day)!
            web = [GameStore.puzzleURL: puzzleJSON(day: day)]
            let s = store(); await s.load()
            while !s.finished { solve(s); s.next() }
        }
        XCTAssertEqual(defaults.integer(forKey: "streak"), 2)
    }

    func testAPuzzleThatDoesNotFitIsRefused() throws {
        func read(_ d: Data) throws -> [Puzzle]? { try JSONDecoder().decode(DailyPuzzle.self, from: d).puzzles }
        XCTAssertNotNil(try read(puzzleJSON()))
        XCTAssertNil(try read(puzzleJSON(drop: "housing")), "a letter is missing from the tiles")
        XCTAssertNil(try read(puzzleJSON(day: "2026-13-45")))
        XCTAssertThrowsError(try read(Data("{}".utf8)))
    }

    func testTheDayTurnsAtMidnightInColorado() {
        let utc = ISO8601DateFormatter()
        XCTAssertEqual(ArcDay.key(utc.date(from: "2026-12-25T06:59:00Z")!), "2026-12-24")
        XCTAssertEqual(ArcDay.key(utc.date(from: "2026-12-25T07:00:00Z")!), "2026-12-25")
    }

    func testOwnPuzzleHasAtMostOnePoliticalHeadline() {
        let votes = ["garden", "ceiling", "entrance", "windows", "kitchen", "library"].enumerated().map { i, w in
            Story(id: "v\(i)", title: "Senators vote on the \(w) of the new museum in town", sourceName: "P", published: nil, summary: nil)
        }
        for d in 1...28 {
            let p = PuzzleMaker.dailyPuzzles(from: Practice.stories + votes, day: ArcDay.date(String(format: "2027-02-%02d", d))!)
            XCTAssertEqual(p.count, 5)
            XCTAssertLessThanOrEqual(p.filter { PuzzleMaker.isPolitical($0.story.title) }.count, 1)
        }
        for t in ["Trump’s education tax credit", "CEO endorsed ICE at gas stations", "Ruling by the Supreme Court"] {
            XCTAssertTrue(PuzzleMaker.isPolitical(t), t)
        }
        for t in ["Skaters enjoy the ice on the lake", "Traditional rice wine brewers in Borneo", "Phone bills rise again"] {
            XCTAssertFalse(PuzzleMaker.isPolitical(t), t)
        }
    }
}
