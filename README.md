# Gapline

A daily word game for iPhone. Each day brings five real headlines from
[Arc Codex](https://arc-codex.com), each with one word missing. Rebuild the word from letter tiles;
then read the full story on Arc.

- Three stars per headline; a wrong guess, a clue or a revealed letter costs one. Solving keeps at least one.
- The same day gives the same puzzles (seeded by date). Offline, it uses the last saved headlines, or
  built-in practice headlines on a first launch without network.
- Headlines come from Arc's public feed `https://arc-codex.com/api/offline/stories` (public news stories only).

## Build

```bash
brew install xcodegen
xcodegen generate
xcodebuild test -project Gapline.xcodeproj -scheme Gapline -destination 'platform=iOS Simulator,name=iPhone 17'
```

The game rules live in `Gapline/GameCore.swift` (no UI) with tests in `GaplineTests/`.

## License

MIT
