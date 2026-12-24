import Foundation

// Gapline: each round shows a real headline from Arc Codex with one word missing.
// The player rebuilds the word from letter tiles. This file holds the rules only (no UI),
// so the tests can check them.

/// One public story from Arc's offline feed (GET https://arc-codex.com/api/offline/stories).
struct Story: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let sourceName: String?
    let published: Double?
    /// Text the clue comes from: Arc's analysis when the feed has it, else the source's own excerpt.
    let summary: String?

    enum CodingKeys: String, CodingKey {
        case id, title, published
        case sourceName = "source_name"
        case summary = "blue_team_analysis"
        case excerpt = "source_excerpt"   // since 12-2026 the offline feed sends this instead of blue_team_analysis
    }

    init(id: String, title: String, sourceName: String?, published: Double?, summary: String?) {
        self.id = id; self.title = title; self.sourceName = sourceName; self.published = published; self.summary = summary
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        sourceName = try c.decodeIfPresent(String.self, forKey: .sourceName)
        published = try? c.decodeIfPresent(Double.self, forKey: .published)
        let analysis = try? c.decodeIfPresent(String.self, forKey: .summary)
        summary = (analysis?.isEmpty == false ? analysis : nil) ?? (try? c.decodeIfPresent(String.self, forKey: .excerpt))
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(sourceName, forKey: .sourceName)
        try c.encodeIfPresent(published, forKey: .published)
        try c.encodeIfPresent(summary, forKey: .summary)
    }

    var arcURL: URL { URL(string: "https://arc-codex.com/article/\(id)")! }
}

struct StoryFeed: Codable {
    let stories: [Story]
}

/// The website's puzzle of the day (GET https://arc-codex.com/api/games/today): the same five for everybody, on the web and here.
struct DailyPuzzle: Codable, Equatable {
    struct Item: Codable, Equatable {
        let id: String, before: String, answer: String, after: String, clue: String, source: String
        let tiles: [String]
    }
    let day: String
    let rounds: [Item]

    /// The rounds to play, or nil if anything does not fit (then the app makes its own puzzle, as it does offline).
    var puzzles: [Puzzle]? {
        guard ArcDay.date(day) != nil, rounds.count == PuzzleMaker.roundsPerDay,
              Set(rounds.map(\.id)).count == rounds.count else { return nil }
        var out: [Puzzle] = []
        for r in rounds {
            guard r.id.count == 32, r.id.allSatisfy({ $0.isASCII && $0.isHexDigit }),
                  (PuzzleMaker.minLength...PuzzleMaker.maxLength).contains(r.answer.count),
                  r.answer.allSatisfy({ $0.isASCII && $0.isLetter }),
                  r.tiles.allSatisfy({ $0.count == 1 }), r.tiles.count <= 24 else { return nil }
            let tiles = r.tiles.compactMap { $0.uppercased().first }
            var pool = tiles
            for letter in r.answer.uppercased() {
                guard let i = pool.firstIndex(of: letter) else { return nil }
                pool.remove(at: i)
            }
            let story = Story(id: r.id, title: r.before + r.answer + r.after, sourceName: r.source, published: nil, summary: nil)
            out.append(Puzzle(story: story, answer: r.answer, before: r.before, after: r.after, tiles: tiles, givenClue: r.clue))
        }
        return out
    }
}

/// The day as Arc counts it. TZ in arc_stack backend/read_counter.py must match: a new puzzle starts at midnight in Colorado, everywhere.
enum ArcDay {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Denver")!
        return c
    }()

    static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Noon of that day, or nil if the text is not a day.
    static func date(_ key: String) -> Date? {
        let n = key.split(separator: "-").compactMap { Int($0) }
        guard n.count == 3, let d = calendar.date(from: DateComponents(year: n[0], month: n[1], day: n[2], hour: 12)),
              self.key(d) == key else { return nil }
        return d
    }
}

/// A small, repeatable random number generator (SplitMix64), so one day's seed gives one puzzle set.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// One headline with its missing word.
struct Puzzle: Equatable, Identifiable {
    let story: Story
    /// The hidden word exactly as the headline spells it (e.g. "Montreal").
    let answer: String
    /// The headline before and after the gap.
    let before: String
    let after: String
    /// Letter tiles: the answer's letters plus a few decoys, shuffled.
    let tiles: [Character]
    /// The website's own clue, when the puzzle comes from there.
    var givenClue: String?

    var id: String { story.id }
    var letters: [Character] { Array(answer.uppercased()) }

    /// The first summary sentence that uses the word, with the word blanked out. Nil if none does.
    var clue: String? {
        if let givenClue { return givenClue.isEmpty ? nil : givenClue }
        guard let summary = story.summary else { return nil }
        let sentences = summary
            .replacingOccurrences(of: "\n", with: " ")
            .components(separatedBy: ". ")
        guard let hit = sentences.first(where: { PuzzleMaker.containsWord(answer, in: $0) }) else { return nil }
        let blank = String(repeating: "_", count: answer.count)
        var text = PuzzleMaker.replaceWord(answer, in: hit, with: blank)
        if !text.hasSuffix(".") { text += "." }
        return text
    }
}

enum PuzzleMaker {
    static let minLength = 5
    static let maxLength = 9
    static let tileCount = 12
    static let roundsPerDay = 5

    /// Common words that make dull or unfair gaps.
    static let stopWords: Set<String> = [
        "about", "after", "again", "against", "among", "before", "being", "between", "could", "every",
        "first", "from", "great", "their", "there", "these", "those", "three", "under", "until", "where",
        "which", "while", "would", "years", "still", "since", "other", "should", "people", "says", "said",
        "over", "into", "with", "what", "when", "will", "your", "today", "report", "reports", "update",
        "news", "latest", "video", "watch", "live", "check", "interview", "analysis", "opinion",
    ]

    // The word lists below are copies of arc_stack backend/daily_game.py (PREFIXES, WORDS, POLITICS…): change both.

    /// Headlines about death, violence, crime, abuse or disaster are never used: a word game should not turn someone's
    /// tragedy into a puzzle (App Review guideline 1.1 also rejects insensitive content). Matched case-insensitively.
    /// Prefixes match the start of a word ("kill" catches "killed", "killings"); whole words match only as written,
    /// so "dead" does not catch "deadline" and "war" does not catch "warm".
    static let sensitivePrefixes = list("""
        abduct abuse airstrike assassin assault atrocit behead bomb casualt corpse drown explosi famine fatalit funeral
        genocid hostage injur kidnap kill massacr missile molest murder overdos rapist shooting shooter slaughter stabb suicid
        terror tortur traffick victim violen weapon wounded addict alcohol arrest bully bullie cardiac catastroph convict
        crimin deport detain disaster drought earthquake epidemic epstein evacuat extremis harass homicid hurricane landslid
        militant obituar pandemic poison porn prison prosecut racis refugee starv terminally tornado tragedy tragic troop
        tsunami typhoon wildfire
        """)
    static let sensitiveWords = Set(list("""
        attack attacks attacked bodies crash crashed crashes dead deadly death deaths die died dies dying executed execution
        executions grave graves gun gunfire gunman gunmen gunshot guns invade invaded invasion rape raped raping riot riots
        sex sexual shot shots slain survive war wars wartime abortion accident accidents army battle battles blast blasts body
        buried cancer carnage casket ceasefire charged clash clashes coffin collapse collapsed conflict crime crimes cult
        cyclone disease diseases drone drones drug drugs fire fires fled flee flood floods forces fraud guilty hate heroin
        hitler holocaust hunger indicted indicts internment jail jailed kkk lynching manslaughter military mourn mourning
        mourns nazi nazis occupation offensive outbreak plague police raid raids ransom rescue rescued shoot shoots siege
        slavery slur slurs smuggling soldier soldiers stab strike strikes struck targeted threat threaten threatens threats
        toll tumor unrest veteran virus widow
        """))

    /// Politics is allowed, one headline a day: teachers open the game with students.
    static let maxPolitical = 1
    static let politicalWords = Set(list("""
        asylum biden border cabinet congress dem democrat democrats ecowas erdogan eu farage gop governor governors harris ice
        kremlin labour lawmaker lawmakers legislature lobbying macron maga mamdani mayor merz milei minister ministers modi mp
        mps nato netanyahu newsom obama oval parliament partisan party pentagon pm policymaker politician politicians premier
        president presidents putin referendum republican republicans rubio sanctions senate senator senators starmer tariff
        tariffs tory tories treaty trump trumps vance veto voter voters vote votes voted voting xi zelensky zelenskyy
        """))
    static let politicalPrefixes = list("""
        activis campaign conservativ deregulat diploma election elector geopolit government immigra impeach legislat midterm
        politic president protest redistrict
        """)
    static let politicalPhrases = ["white house", "supreme court", "ballot", "executive order", "united nations", "european union",
                                   "attorney general", "bills on ", " bill to "]

    private static func list(_ text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }

    static func isPolitical(_ text: String) -> Bool {
        let low = text.lowercased().replacingOccurrences(of: "’", with: "'")
        if politicalPhrases.contains(where: { low.contains($0) }) { return true }
        return parts(of: text).contains { part in
            (politicalWords.contains(part) && (part != "ice" || containsWord("ICE", in: text, caseSensitive: true)))
                || politicalPrefixes.contains { part.hasPrefix($0) }
        }
    }

    /// Every word in lowercase, without 's, and the pieces of a hyphenated word too.
    private static func parts(of text: String) -> [String] {
        words(in: text).flatMap { word, _ -> [String] in
            let w = word.lowercased().replacingOccurrences(of: "’", with: "'")
            let base = w.hasSuffix("'s") ? String(w.dropLast(2)) : w
            return base.contains("-") ? [base] + base.split(separator: "-").map(String.init) : [base]
        }
    }

    static func isSensitive(_ text: String) -> Bool {
        parts(of: text).contains { part in sensitiveWords.contains(part) || sensitivePrefixes.contains { part.hasPrefix($0) } }
    }

    /// The app's own puzzle, for when the website's cannot be reached. Same stories and same day give the same puzzles.
    static func dailyPuzzles(from stories: [Story], day: Date, calendar: Calendar = ArcDay.calendar) -> [Puzzle] {
        var rng = SeededRandom(seed: daySeed(day, calendar: calendar))
        let ordered = stories.sorted { $0.id < $1.id }.shuffled(using: &rng)
        var seen = Set<String>()
        var result: [Puzzle] = []
        var political = 0
        for story in ordered {
            guard let puzzle = makePuzzle(from: story, rng: &rng) else { continue }
            let isPolitics = isPolitical("\(puzzle.story.title) \(puzzle.clue ?? "")")
            if isPolitics, political == maxPolitical { continue }
            // Never ask for the same word twice in one day.
            guard seen.insert(puzzle.answer.lowercased()).inserted else { continue }
            if isPolitics { political += 1 }
            result.append(puzzle)
            if result.count == roundsPerDay { break }
        }
        return result
    }

    static func daySeed(_ day: Date, calendar: Calendar = ArcDay.calendar) -> UInt64 {
        let c = calendar.dateComponents([.year, .month, .day], from: day)
        return UInt64((c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0))
    }

    static func makePuzzle<R: RandomNumberGenerator>(from story: Story, rng: inout R) -> Puzzle? {
        let title = story.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (25...150).contains(title.count), !isSensitive(title), !isSensitive(story.summary ?? "") else { return nil }
        guard let (answer, range) = chooseAnswer(in: title, story: story) else { return nil }
        let before = String(title[..<range.lowerBound])
        let after = String(title[range.upperBound...])
        return Puzzle(story: story, answer: answer, before: before, after: after,
                      tiles: makeTiles(for: answer, rng: &rng))
    }

    /// Picks the best word to hide: plain A–Z letters, 5–9 long, not a stop word, not part of the
    /// source's name. Longer words and words the summary also uses (so the clue helps) score higher;
    /// names score lower.
    static func chooseAnswer(in title: String, story: Story) -> (String, Range<String.Index>)? {
        let source = (story.sourceName ?? "").lowercased()
        let summary = story.summary ?? ""
        var best: (score: Int, word: String, range: Range<String.Index>)?
        for (word, range) in words(in: title) {
            let lower = word.lowercased()
            guard (minLength...maxLength).contains(word.count),
                  word.allSatisfy({ $0.isASCII && $0.isLetter }),
                  !stopWords.contains(lower),
                  !source.contains(lower) else { continue }
            var score = word.count
            if containsWord(word, in: summary) { score += 4 }
            // Names are hard to guess: a capitalized word the summary never writes in lowercase
            // (e.g. "Murakami", but not a sentence-case "Executive") ranks lower.
            if word.first?.isUppercase == true, !containsWord(word.lowercased(), in: summary, caseSensitive: true) {
                score -= 3
            }
            if best == nil || score > best!.score { best = (score, word, range) }
        }
        return best.map { ($0.word, $0.range) }
    }

    /// Words of the title with their positions, trimmed of edge punctuation.
    static func words(in text: String) -> [(String, Range<String.Index>)] {
        var out: [(String, Range<String.Index>)] = []
        var start: String.Index?
        for i in text.indices {
            let ch = text[i]
            let partOfWord = ch.isLetter || ch.isNumber || ch == "'" || ch == "’" || ch == "-"
            if partOfWord, start == nil { start = i }
            if !partOfWord, let s = start {
                out.append(trimmed(text, s..<i)); start = nil
            }
        }
        if let s = start { out.append(trimmed(text, s..<text.endIndex)) }
        return out.filter { !$0.0.isEmpty }
    }

    private static func trimmed(_ text: String, _ r: Range<String.Index>) -> (String, Range<String.Index>) {
        var lo = r.lowerBound, hi = r.upperBound
        while lo < hi, !text[lo].isLetter && !text[lo].isNumber { lo = text.index(after: lo) }
        while hi > lo, !text[text.index(before: hi)].isLetter && !text[text.index(before: hi)].isNumber {
            hi = text.index(before: hi)
        }
        return (String(text[lo..<hi]), lo..<hi)
    }

    static func makeTiles<R: RandomNumberGenerator>(for answer: String, rng: inout R) -> [Character] {
        let decoyPool = Array("EEETTAAOOIINNSSRRHHLLDCUMPGBYWFKV")
        var tiles = Array(answer.uppercased())
        while tiles.count < max(tileCount, answer.count + 3) {
            tiles.append(decoyPool.randomElement(using: &rng)!)
        }
        return tiles.shuffled(using: &rng)
    }

    static func containsWord(_ word: String, in text: String, caseSensitive: Bool = false) -> Bool {
        text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: word))\\b",
                   options: caseSensitive ? [.regularExpression] : [.regularExpression, .caseInsensitive]) != nil
    }

    static func replaceWord(_ word: String, in text: String, with replacement: String) -> String {
        text.replacingOccurrences(of: "\\b\(NSRegularExpression.escapedPattern(for: word))\\b",
                                  with: replacement, options: [.regularExpression, .caseInsensitive])
    }
}

/// Play state for one round.
struct Round: Equatable {
    let puzzle: Puzzle
    /// Indexes into puzzle.tiles, in the order the player placed them.
    private(set) var placed: [Int] = []
    private(set) var hintsUsed = 0
    private(set) var misses = 0
    private(set) var outcome: Outcome = .playing
    private(set) var clueShown = false

    enum Outcome: String, Codable, Equatable { case playing, solved, gaveUp }

    /// What a round needs to be saved and restored (the puzzle itself is rebuilt from the feed).
    struct Saved: Codable, Equatable {
        var placed: [Int], hintsUsed: Int, misses: Int, outcome: Outcome, clueShown: Bool
    }

    init(puzzle: Puzzle) { self.puzzle = puzzle }

    init(puzzle: Puzzle, saved: Saved) {
        self.puzzle = puzzle
        placed = saved.placed.filter { puzzle.tiles.indices.contains($0) }
        if placed.count > puzzle.answer.count { placed = [] }
        hintsUsed = saved.hintsUsed
        misses = saved.misses
        outcome = saved.outcome
        clueShown = saved.clueShown
    }

    var saved: Saved {
        Saved(placed: placed, hintsUsed: hintsUsed, misses: misses, outcome: outcome, clueShown: clueShown)
    }

    var guess: [Character] { placed.map { puzzle.tiles[$0] } }
    var isFull: Bool { placed.count == puzzle.answer.count }
    func isUsed(_ tile: Int) -> Bool { placed.contains(tile) }

    /// Stars for the round: 3, minus one per hint or miss, at least 1 when solved, 0 after giving up.
    var stars: Int {
        switch outcome {
        case .solved: return max(1, 3 - hintsUsed - misses)
        case .gaveUp: return 0
        case .playing: return max(1, 3 - hintsUsed - misses)
        }
    }

    mutating func place(tile: Int) {
        guard outcome == .playing, !isFull, !isUsed(tile), puzzle.tiles.indices.contains(tile) else { return }
        placed.append(tile)
    }

    mutating func removeLast() {
        guard outcome == .playing, !placed.isEmpty else { return }
        placed.removeLast()
    }

    mutating func remove(slot: Int) {
        guard outcome == .playing, placed.indices.contains(slot) else { return }
        placed.removeSubrange(slot...)
    }

    mutating func clear() { if outcome == .playing { placed.removeAll() } }

    /// Checks a full guess. Returns true when right. A wrong guess counts a miss and clears the slots.
    @discardableResult
    mutating func submit() -> Bool {
        guard outcome == .playing, isFull else { return false }
        if guess == puzzle.letters {
            outcome = .solved
            return true
        }
        misses += 1
        placed.removeAll()
        return false
    }

    mutating func useHint() { if outcome == .playing { hintsUsed += 1 } }

    /// Hint: shows the summary sentence with the word blanked. Costs a hint once.
    mutating func showClue() {
        guard outcome == .playing, !clueShown else { return }
        clueShown = true
        hintsUsed += 1
    }

    /// Hint: keeps the correct start of the guess and places the next right letter. Costs a hint.
    mutating func revealNextLetter() {
        guard outcome == .playing else { return }
        let target = puzzle.letters
        var keep = 0
        while keep < placed.count, guess[keep] == target[keep] { keep += 1 }
        placed.removeSubrange(keep...)
        guard keep < target.count else { return }
        guard let tile = puzzle.tiles.indices.first(where: { puzzle.tiles[$0] == target[keep] && !isUsed($0) })
        else { return }
        placed.append(tile)
        hintsUsed += 1
    }
    mutating func giveUp() { if outcome == .playing { outcome = .gaveUp } }
}

/// Text to share a finished day, without giving answers away: one mark per round.
func shareText(rounds: [Round], day: Date) -> String {
    let date = day.formatted(Date.FormatStyle(timeZone: ArcDay.calendar.timeZone).year().month(.abbreviated).day())
    let marks = rounds.map { r -> String in
        switch r.stars { case 3: return "🟨"; case 2: return "🟧"; case 1: return "🟫"; default: return "⬛️" }
    }.joined()
    let total = rounds.reduce(0) { $0 + $1.stars }
    return "Gapline \(date): \(total)/\(rounds.count * 3)\n\(marks)\nhttps://arc-codex.com/games"
}
