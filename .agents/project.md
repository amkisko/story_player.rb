## Story Player

- Keep the runtime independent of Rails, browser drivers, and test runners.
- Keep shipped browser assets under `lib/story_player/assets` and the executable under `exe`.
- Use `make test` for the specs and `make package` to check the installed gem.
- Use `make pray-install` and `make pray-verify` with the bundled Pray CLI.
- Use synthetic page data in specs. Keep generated recordings, notes, and test artifacts out of Git.
- Publish from the MIT-licensed GitHub repository `amkisko/story_player.rb` to RubyGems when cutting a release.
