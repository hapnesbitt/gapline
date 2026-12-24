import SwiftUI

struct GameView: View {
    @EnvironmentObject var store: GameStore
    @State private var showHelp = false

    var body: some View {
        ZStack {
            Theme.ink.ignoresSafeArea()
            VStack(spacing: 16) {
                header
                if store.rounds.isEmpty {
                    Spacer()
                    ProgressView("Getting today's headlines…").tint(Theme.amber)
                    Spacer()
                } else if store.showSummary {
                    SummaryView()
                } else {
                    RoundView(round: store.rounds[store.current])
                        .id(store.current)
                }
            }
            // A readable column on wide screens (iPhone Duo open, iPad): stretched tiles and
            // one-line headlines are hard to use, so cap the width and center it.
            .frame(maxWidth: 600)
            .padding(.horizontal, 18)
            .padding(.top, 8)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $showHelp) { HelpView() }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Gapline").font(.system(.largeTitle, design: .serif, weight: .bold))
                    .foregroundStyle(Theme.amber)
                Text(sourceLine).font(.caption).foregroundStyle(Theme.dim)
            }
            Spacer()
            if store.streak > 0 {
                Label("\(store.streak)", systemImage: "flame.fill")
                    .font(.subheadline.bold()).foregroundStyle(Theme.amber)
                    .accessibilityLabel("Streak: \(store.streak) days")
            }
            Button { showHelp = true } label: {
                Image(systemName: "questionmark.circle").font(.title2)
            }
            .tint(Theme.dim)
            .accessibilityLabel("How to play")
        }
        .overlay(alignment: .bottom) { if !store.rounds.isEmpty { progressDots.offset(y: 22) } }
        .padding(.bottom, 18)
    }

    private var sourceLine: String {
        if store.rounds.isEmpty { return "Loading…" }
        switch store.source {
        case .shared: return "Today's puzzle, the same for everyone"
        case .own: return "Made on this device (Arc not reached)"
        case .practice: return "Practice headlines (offline)"
        }
    }

    private var progressDots: some View {
        HStack(spacing: 8) {
            ForEach(store.rounds.indices, id: \.self) { i in
                let r = store.rounds[i]
                Circle()
                    .fill(r.outcome == .solved ? Theme.amber : r.outcome == .gaveUp ? Color.gray : Theme.card)
                    .overlay(Circle().stroke(i == store.current ? Theme.amber : .clear, lineWidth: 2))
                    .frame(width: 12, height: 12)
                    .onTapGesture { if !store.showSummary { store.current = i } }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Round \(store.current + 1) of \(store.rounds.count)")
    }
}

struct RoundView: View {
    @EnvironmentObject var store: GameStore
    let round: Round
    @State private var shake = 0
    @Environment(\.openURL) private var openURL

    private var done: Bool { round.outcome != .playing }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                headline
                if round.clueShown || done, let clue = round.puzzle.clue {
                    Text(clue).font(.callout).italic().foregroundStyle(Theme.dim)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if done { result } else { board }
            }
            .padding(.top, 12)
        }
        .scrollIndicators(.hidden)
    }

    // The headline, with the gap showing the guess so far.
    private var headline: some View {
        let p = round.puzzle
        let gap: Text = {
            if done {
                return Text(p.answer).foregroundColor(round.outcome == .solved ? Theme.amber : .gray).bold()
            }
            let shown = (0..<p.answer.count).map { i in
                i < round.guess.count ? String(round.guess[i]) : "_"
            }.joined(separator: " ")
            return Text(" \(shown) ").foregroundColor(Theme.amber).font(.system(.title2, design: .monospaced).bold())
        }()
        return VStack(alignment: .leading, spacing: 8) {
            (Text(p.before) + gap + Text(p.after))
                .font(.system(.title2, design: .serif))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(p.answer.count) letters · \(p.story.sourceName ?? "")")
                .font(.caption).foregroundStyle(Theme.dim)
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
        .modifier(Shake(amount: CGFloat(shake)))
        .accessibilityElement(children: .combine)
    }

    private var board: some View {
        VStack(spacing: 18) {
            slots
            tiles
            HStack(spacing: 12) {
                Button("Clear") { store.update { $0.clear() } }
                    .buttonStyle(.bordered).tint(Theme.dim)
                Button("Check") {
                    var right = false
                    store.update { right = $0.submit() }
                    if !right { withAnimation(.default) { shake += 1 } }
                }
                .buttonStyle(.borderedProminent).tint(Theme.amber).foregroundStyle(.black)
                .disabled(!round.isFull)
            }
            .font(.headline)
            HStack(spacing: 18) {
                if round.puzzle.clue != nil && !round.clueShown {
                    Button("Clue (−1 ★)") { store.update { $0.showClue() } }
                }
                Button("Letter (−1 ★)") { store.update { $0.revealNextLetter() } }
                Button("Give up") { store.update { $0.giveUp() } }.tint(.gray)
            }
            .font(.subheadline).tint(Theme.amber)
            Text(String(repeating: "★", count: round.stars) + String(repeating: "☆", count: 3 - round.stars))
                .foregroundStyle(Theme.amber).accessibilityLabel("\(round.stars) stars left")
        }
    }

    private var slots: some View {
        HStack(spacing: 6) {
            ForEach(0..<round.puzzle.answer.count, id: \.self) { i in
                let letter = i < round.guess.count ? String(round.guess[i]) : ""
                Text(letter)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .frame(width: 34, height: 44)
                    .background(RoundedRectangle(cornerRadius: 8).stroke(Theme.amber, lineWidth: 2))
                    .foregroundStyle(.white)
                    .onTapGesture { store.update { $0.remove(slot: i) } }
                    .accessibilityLabel(letter.isEmpty ? "Empty slot \(i + 1)" : "Slot \(i + 1), \(letter)")
            }
        }
    }

    private var tiles: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
            ForEach(round.puzzle.tiles.indices, id: \.self) { i in
                let used = round.isUsed(i)
                Button { store.update { $0.place(tile: i) } } label: {
                    Text(String(round.puzzle.tiles[i]))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(used ? Theme.card.opacity(0.4) : Theme.card, in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(used ? Theme.dim.opacity(0.3) : .white)
                }
                .disabled(used || round.isFull)
                .accessibilityLabel("Letter \(String(round.puzzle.tiles[i]))")
            }
        }
    }

    private var result: some View {
        VStack(spacing: 14) {
            Text(round.outcome == .solved ? "Got it! " + String(repeating: "★", count: round.stars) : "The word was “\(round.puzzle.answer)”.")
                .font(.title3.bold()).foregroundStyle(Theme.amber)
            if round.puzzle.story.sourceName != "Gapline practice" {
                Button { openURL(round.puzzle.story.arcURL) } label: {
                    Label("Read the story on Arc", systemImage: "newspaper")
                }
                .buttonStyle(.bordered).tint(Theme.amber)
            }
            Button(store.rounds.filter { $0.outcome == .playing }.isEmpty ? "See today's score" : "Next headline") {
                withAnimation { store.next() }
            }
            .buttonStyle(.borderedProminent).tint(Theme.amber).foregroundStyle(.black).font(.headline)
        }
        .padding(.top, 8)
    }
}

struct SummaryView: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("\(store.totalStars) of \(store.rounds.count * 3) stars")
                    .font(.system(.title, design: .serif, weight: .bold)).foregroundStyle(Theme.amber)
                    .padding(.top, 16)
                ShareLink(item: shareText(rounds: store.rounds, day: store.day)) {
                    Label("Share your score", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.borderedProminent).tint(Theme.amber).foregroundStyle(.black)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Today's stories").font(.headline).foregroundStyle(.white)
                    ForEach(store.rounds, id: \.puzzle.id) { r in
                        Button {
                            if r.puzzle.story.sourceName != "Gapline practice" { openURL(r.puzzle.story.arcURL) }
                        } label: {
                            HStack(alignment: .top) {
                                Text(String(repeating: "★", count: r.stars)).frame(width: 44, alignment: .leading)
                                    .foregroundStyle(Theme.amber)
                                Text(r.puzzle.story.title).multilineTextAlignment(.leading).foregroundStyle(.white)
                            }
                            .font(.callout)
                        }
                    }
                }
                .padding(16)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                Text("New headlines tomorrow.").font(.footnote).foregroundStyle(Theme.dim)
            }
        }
    }
}

struct HelpView: View {
    var body: some View {
        NavigationStack {
            List {
                Section("How to play") {
                    Text("Each day brings five real headlines from Arc Codex. One word is missing from each. Everyone gets the same five, here and at arc-codex.com/games.")
                    Text("Tap letter tiles to spell the word, then tap Check. Tap a filled slot to take letters back.")
                    Text("Every headline starts with three stars. A wrong guess, a clue or a letter costs one star. Solving it always keeps at least one.")
                    Text("After each round you can read the full story on Arc.")
                    Text("Without a connection, the app makes a puzzle from the headlines it saved last. A new puzzle starts at midnight in Colorado.")
                }
                Section("About") {
                    Text("Gapline is open source. Headlines come from Arc Codex's public feed of news stories from around the world.")
                    Link(destination: URL(string: "https://hapnesbitt.github.io/classroom-games/")!) {
                        Label("More classroom games", systemImage: "square.grid.2x2")
                    }
                    .accessibilityHint("Opens the free classroom games website.")
                }
            }
            .navigationTitle("Gapline")
        }
        .presentationDetents([.medium, .large])
    }
}

/// Side-to-side shake for a wrong guess.
struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(amount * .pi * 4), y: 0))
    }
}
