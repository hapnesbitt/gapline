# Gapline launch day (held until the App Store listing is live)

Built 2026-12-09 (Ross: "build and hold"). Nothing below is public until step 2.

## What is already on Arc (arc_stack branch gapline-promo)
- arc-codex.com/apps/gapline: what the game is, privacy policy (#privacy) and support (#support). Always up, not linked,
  noindex. Use these two URLs in App Store Connect:
  - Privacy Policy URL: https://arc-codex.com/apps/gapline#privacy
  - Support URL: https://arc-codex.com/apps/gapline#support
- Hidden until the App Store URL is set: an amber "New: Gapline" link under the home-page masthead, a Games entry on
  /about/products, the "Get it on the App Store" button on /apps/gapline, and indexing of that page.

## Launch steps (after Apple approves the app)
1. Copy the App Store page URL from App Store Connect (App Information → View on App Store), e.g.
   `https://apps.apple.com/us/app/gapline/id6740000000`. Only that shape is accepted (no query string).
2. On resolute: `cp /home/www/arc_stack/arc.cfg /home/www/arc_stack/arc.cfg.bak-$(date +%Y%m%d)-gapline`, then in arc.cfg
   [api] set `gapline_app_store_url = "<URL>"`, restart the Arc backend only (outside 00:30-04:30).
3. Check: `curl -s https://arc-codex.com/api/apps/gapline` shows the URL; within 5 min the home page shows the link.
4. Post the announcement below (Ross's go-ahead first: it is a public post).
Rollback: set the value back to "" and restart the backend.

## Announcement (draft, for Arc's Bluesky, Mastodon and Facebook)

Short (Bluesky, under 300 characters):
> New from Arc Codex: Gapline, a daily word game made from the news. Five real headlines a day, one word missing from each.
> Free, no ads, no accounts, no tracking. iPhone and iPad. https://arc-codex.com/apps/gapline

Long (Mastodon, Facebook):
> Gapline is a small daily word game built from Arc Codex headlines. Each day it picks five real headlines and hides one word;
> you rebuild it from twelve letter tiles, then read the full story with its sources. Headlines about death, violence or
> crime are never turned into puzzles. It's free, with no ads, no sign-in and no tracking, and the code is public on GitHub.
> https://arc-codex.com/apps/gapline
