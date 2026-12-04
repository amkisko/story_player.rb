# Public GitHub release prep

## Participants

- Andrei Makarov (@amkisko)

## Decisions

- Align repository configuration and public surface with `polyrun.rb` practices.
- Use the MIT license and enable RubyGems `allowed_push_host` for `0.1.0`.
- Keep Story Player-specific CI (package matrix and Playwright browser jobs) while adding Trunk on push/PR, Scorecard, grouped Dependabot, and issue templates.

## Effects

- Added `LICENSE`, `kisko.svg`, `.yamllint.yaml`, and `.markdownlint.yaml`.
- Replaced manual `_trunk_check` with `trunk.yml` on `main` and pull requests.
- Added Scorecard workflow, feature-request template, issue config, and Dependabot groups.
- Updated gemspec metadata, README community sections, and `CHANGELOG.md` for `0.1.0`.

## Next

- Unlock or repair 1Password SSH signing, then commit the staged release-prep tree.
- Refresh `gh` auth (`gh auth refresh -h github.com`), create `amkisko/story_player.rb`, push `main`, tag `0.1.0`, and cut the GitHub Release.
- Push the gem to RubyGems after the GitHub Release is published.

## Source

- `polyrun.rb` GitHub workflows and community files
- `story_player.gemspec`, `README.md`, `CHANGELOG.md`
