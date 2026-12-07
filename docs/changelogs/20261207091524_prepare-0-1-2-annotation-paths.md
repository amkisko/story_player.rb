# Prepare 0.1.2 annotation paths

Intent: cut `0.1.2` for the annotation path fixes that landed after the `0.1.1` tag.

## Participants

- Andrei Makarov

## Decisions

- Cut `0.1.2` from `main` after `0.1.1` already has a git tag.
- Include the role-less grid naming and composed-path annotation targeting that landed in `f9915f2`.
- Leave the GitHub Actions bump and the lockfile release guard as maintainer-only; they stay out of `CHANGELOG.md`.
- Prepare the source cut here. Deliver stays a separate `make release`.

## Effects

- Bumped `StoryPlayer::VERSION` to `0.1.2`.
- Moved the Unreleased annotation notes into `## 0.1.2 (2026-12-07)` in `CHANGELOG.md`.
- Pinned `story_player (0.1.2)` in `Gemfile.lock` and the four appraisal lockfiles.
- `env -u PLAYWRIGHT_BROWSERS_PATH make check` passed: RuboCop clean on 35 files; polyrun parallel-rspec 43 examples, 0 failures; `usr/scripts/check-package.rb` built and installed `story_player-0.1.2` (43,008 compressed bytes, limit 49,152).
- Release notes and path-gem lock pins for `0.1.2` satisfy `ReleaseVersionCheck`.

## Next

- Commit the version cut, then run `make release` to push the gem, tag `0.1.2`, and create the GitHub Release.

## Source

- `lib/story_player/version.rb`, `CHANGELOG.md`, `f9915f2`
- `docs/issues/20261204171243_annotation-path-roleless-grids.md`
- `docs/changelogs/20261204171243_annotation-path-roleless-grids.md`
