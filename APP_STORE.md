# Gapline on the App Store: status and checklist (2026-12-09)

## Done in the code
- App icon (Arc black + amber, a headline with one amber gap): `tools/make_icon.swift` draws light, dark and tinted 1024 px variants.
- Privacy manifest `Gapline/PrivacyInfo.xcprivacy`: no tracking, no data collected; UserDefaults (CA92.1) for on-device progress only.
- `ITSAppUsesNonExemptEncryption = NO` (HTTPS only), category Word Games, iPad allows all four orientations (upload rule).
- Headlines about death, violence, crime, abuse and disaster are never used as puzzles (guideline 1.1; `PuzzleMaker.isSensitive`, tested).
- Clues come back: the feed now sends `source_excerpt`, not `blue_team_analysis`.
- Release build compiles with no warnings; 17 tests pass.

## Still to do (Claude, next session)
- Screenshots: 6.9" iPhone (sim "iPhone 17 Pro Max", 1320x2868) and 13" iPad (2064x2752), 3 each. Pick non-political headlines
  (the first live one was about Epstein/Mamdani: retake, or add a screenshot mode with practice headlines).
- Check iPad landscape layout.
- Privacy policy and support: done 12-09 on Arc, https://arc-codex.com/apps/gapline#privacy and #support (arc_stack
  branch gapline-promo). The Arc home-page promo is built and held until the App Store URL exists: LAUNCH.md.
- Store text: subtitle, description, keywords, review notes (below).
- Arc bug that shows in the game: some Arc titles are cut at a hyphen ("…ends its record-setting 25"; the rest starts the
  source excerpt). Fix in Arc's ingest; until then Gapline may show a cut headline.

## Only Ross can do
1. Join the Apple Developer Program ($99/year) with the Apple ID used for signing (team 288BLG63G5 today is the free Personal Team).
2. In App Store Connect: create the app (name "Gapline", bundle id com.arccodex.gapline, SKU gapline), accept the agreements.
3. An App Store Connect API key (Users and Access → Integrations, role App Manager) so Claude can upload builds with xcodebuild.
4. Answer the age-rating questions (suggest 12+: news headlines may mention mature themes infrequently and mildly) and
   App Privacy ("Data Not Collected").
5. Submit for review after checking the screenshots and text.

## Review notes (draft)
Gapline is a free daily word game with no ads, accounts or tracking. Each day it shows five public news headlines from
Arc Codex (arc-codex.com, run by the developer) with one word missing; headlines are short titles from public RSS feeds,
shown with the source's name and a link to the story. Headlines about death, violence or crime are filtered out.
