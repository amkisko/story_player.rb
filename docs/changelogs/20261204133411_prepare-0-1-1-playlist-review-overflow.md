# Prepare 0.1.1 playlist review overflow

## Participants

- Andrei Makarov (@amkisko)

## Decisions

- Cut `0.1.1` from `main` after `0.1.0` already shipped to RubyGems and the `0.1.0` git tag.
- Include the short-viewport playlist review layout fix that landed after the `0.1.0` tag.

## Effects

- Bumped `StoryPlayer::VERSION` to `0.1.1`.
- Moved the Unreleased playlist review control note into `## 0.1.1 (2026-12-04)` in `CHANGELOG.md`.
- `make check` passed: RuboCop clean on 34 files; polyrun parallel-rspec 39 examples, 0 failures; `usr/scripts/check-package.rb` built and installed `story_player-0.1.1` (42,496 compressed bytes, limit 49,152).

## Next

- Run `make check`, then `make release` to push the gem, tag `0.1.1`, and create the GitHub Release.
- Refresh `gh` auth (`gh auth refresh -h github.com`) if GitHub API calls still fail, and create the missing `0.1.0` GitHub Release from the existing tag if it is absent.

## Source

- `lib/story_player/version.rb`, `CHANGELOG.md`, `88d9bfd`
- `docs/changelogs/20261204151200_public-github-release-prep.md`
