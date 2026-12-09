import XCTest
@testable import Gapline

final class GameCoreTests: XCTestCase {
    private func story(_ id: String, _ title: String, source: String = "Example Wire", summary: String? = nil) -> Story {
        Story(id: id, title: title, sourceName: source, published: nil, summary: summary)
    }

    func testChoosesLongPlainWordAndSkipsStopWordsAndSource() {
        let s = story("a", "Global News reports Montreal police chief speaks about scandal", source: "Global News")
        let (word, _) = PuzzleMaker.chooseAnswer(in: s.title, story: s)!
        XCTAssertEqual(word, "scandal")   // "Montreal" is a name mid-headline, so it ranks lower
    }

    func testPrefersWordTheSummaryUses() {
        let s = story("b", "Engineers celebrated at annual awards in Seattle",
                      summary: "The awards honored engineers. The awards took place in Seattle.")
        let (word, _) = PuzzleMaker.chooseAnswer(in: s.title, story: s)!
        // "Engineers" and "celebrated" are longer, but only "awards"/"Seattle"/"Engineers" are in the summary.
        XCTAssertEqual(word, "Engineers")
    }

    func testSkipsAccentedAndHyphenatedWords() {
        let s = story("c", "Clarín says drought-tolerant crops spread in México and Brazil")
        let (word, _) = PuzzleMaker.chooseAnswer(in: s.title, story: s)!
        XCTAssertEqual(word, "spread")   // not Clarín, drought-tolerant or México
    }

    func testGapSplitsTitleExactly() {
        var rng = SeededRandom(seed: 1)
        let s = story("d", "FACT CHECK: Volunteers replant hillside forest after wildfire")
        let p = PuzzleMaker.makePuzzle(from: s, rng: &rng)!
        XCTAssertEqual(p.before + p.answer + p.after, s.title)
    }

    func testTilesHoldTheAnswerLetters() {
        var rng = SeededRandom(seed: 7)
        let tiles = PuzzleMaker.makeTiles(for: "Seattle", rng: &rng)
        XCTAssertEqual(tiles.count, 12)
        var pool = tiles
        for ch in "SEATTLE" {
            let i = pool.firstIndex(of: ch)
            XCTAssertNotNil(i, "missing \(ch)")
            pool.remove(at: i!)
        }
    }

    func testSameDaySamePuzzles() {
        let day = Date(timeIntervalSince1970: 1_796_818_264)
        let a = PuzzleMaker.dailyPuzzles(from: Practice.stories, day: day)
        let b = PuzzleMaker.dailyPuzzles(from: Practice.stories.reversed(), day: day)
        XCTAssertEqual(a.count, PuzzleMaker.roundsPerDay)
        XCTAssertEqual(a, b)
        XCTAssertEqual(Set(a.map { $0.answer.lowercased() }).count, a.count)
    }

    func testClueBlanksTheAnswer() throws {
        var rng = SeededRandom(seed: 3)
        let s = story("e", "Scientists track migrating whales with underwater microphones",
                      summary: "Researchers placed underwater microphones along the coast. The recordings show where whales travel.")
        let p = PuzzleMaker.makePuzzle(from: s, rng: &rng)!
        let clue = try XCTUnwrap(p.clue)
        XCTAssertFalse(PuzzleMaker.containsWord(p.answer, in: clue))
        XCTAssertTrue(clue.contains("_"))
    }

    // MARK: rounds

    private func round(_ answer: String = "Seattle") -> Round {
        var rng = SeededRandom(seed: 11)
        let s = story("r", "Engineers gather in \(answer) for a week of talks")
        let p = Puzzle(story: s, answer: answer, before: "", after: "",
                       tiles: PuzzleMaker.makeTiles(for: answer, rng: &rng))
        return Round(puzzle: p)
    }

    private func spell(_ r: inout Round, _ word: String) {
        for ch in word.uppercased() {
            let i = r.puzzle.tiles.indices.first { r.puzzle.tiles[$0] == ch && !r.isUsed($0) }!
            r.place(tile: i)
        }
    }

    func testSolveFirstTryGivesThreeStars() {
        var r = round()
        spell(&r, "seattle")
        XCTAssertTrue(r.submit())
        XCTAssertEqual(r.outcome, .solved)
        XCTAssertEqual(r.stars, 3)
    }

    func testMissClearsAndCostsAStar() {
        var r = round()
        spell(&r, "seattle".reversed().map(String.init).joined())
        XCTAssertFalse(r.submit())
        XCTAssertEqual(r.guess, [])
        spell(&r, "seattle")
        XCTAssertTrue(r.submit())
        XCTAssertEqual(r.stars, 2)
    }

    func testSolvedNeverBelowOneStar() {
        var r = round()
        r.useHint(); r.useHint(); r.useHint()
        spell(&r, "seattle")
        r.submit()
        XCTAssertEqual(r.stars, 1)
    }

    func testGiveUpIsZeroAndLocks() {
        var r = round()
        r.giveUp()
        r.place(tile: 0)
        XCTAssertEqual(r.stars, 0)
        XCTAssertEqual(r.guess, [])
    }

    func testRevealNextLetterKeepsRightPrefix() {
        var r = round()
        spell(&r, "SE")
        let wrong = r.puzzle.tiles.indices.first { r.puzzle.tiles[$0] != "A" && !r.isUsed($0) }!
        r.place(tile: wrong)
        r.revealNextLetter()
        XCTAssertEqual(String(r.guess), "SEA")
        XCTAssertEqual(r.hintsUsed, 1)
    }

    func testRemoveSlotDropsThatSlotAndLater() {
        var r = round()
        spell(&r, "SEAT")
        r.remove(slot: 1)
        XCTAssertEqual(String(r.guess), "S")
    }

    func testSavedRoundRestoresExactly() throws {
        var r = round()
        spell(&r, "SEA")
        r.showClue()
        r.showClue()                      // a second tap costs nothing
        let data = try JSONEncoder().encode(r.saved)
        let back = Round(puzzle: r.puzzle, saved: try JSONDecoder().decode(Round.Saved.self, from: data))
        XCTAssertEqual(back, r)
        XCTAssertEqual(back.hintsUsed, 1)
        XCTAssertTrue(back.clueShown)
    }

    func testShareTextHasNoAnswers() {
        var r = round()
        spell(&r, "seattle"); r.submit()
        let text = shareText(rounds: [r], day: Date())
        XCTAssertFalse(text.lowercased().contains("seattle"))
        XCTAssertTrue(text.contains("3/3"))
    }
}
