# Gapline

A daily word game for iPhone. Each day brings five real headlines from
[Arc Codex](https://arc-codex.com), each with one word missing. Rebuild the word from letter tiles;
then read the full story on Arc.

- Three stars per headline; a wrong guess, a clue or a revealed letter costs one. Solving keeps at least one.
- Everyone gets the same five each day, here and at [arc-codex.com/games](https://arc-codex.com/games)
  (`https://arc-codex.com/api/games/today`). A new puzzle starts at midnight in Colorado.
- If Arc cannot be reached, the app makes its own puzzle from the stories it saved last
  (`https://arc-codex.com/api/offline/stories`, refreshed once a day over Wi-Fi), or uses built-in practice headlines on a first
  launch without a network. A puzzle you have begun is never swapped.
- No headlines about death, violence or disaster, and at most one about politics a day.
- The app sends nothing about you or your play. Scores and streaks stay on the device.

## Build

```bash
brew install xcodegen
xcodegen generate
xcodebuild test -project Gapline.xcodeproj -scheme Gapline -destination 'platform=iOS Simulator,name=iPhone 17'
```

The game rules live in `Gapline/GameCore.swift` (no UI) with tests in `GaplineTests/`.

## License

MIT
