# Story Player

[![Test Status](https://github.com/amkisko/story_player.rb/actions/workflows/test.yml/badge.svg)](https://github.com/amkisko/story_player.rb/actions/workflows/test.yml)

Story Player runs existing browser tests as interactive demos, plays them as a playlist, and keeps recordings for later review. Use the `story_player` gem and the `story-player` command. The gem manages the test and local files in Ruby. The player and notes use browser JavaScript and CSS.

## Install

Story Player runs without Rails on Ruby 3.2 or newer. Recording, notes, playlists and history use Ruby's standard library. The browser and test-runner adapters are optional.

Add the gem to the project's Gemfile and run `bundle install`:

```ruby
group :development, :test do
  gem "story_player", require: false
end
```

For a local checkout, substitute a path gem:

```ruby
group :development, :test do
  gem "story_player", path: "../story_player.rb", require: false
end
```

Live playback and annotation use a Playwright Ruby page or a Capybara session with `capybara-playwright-driver`. Use the project's Playwright CLI and browser installation. The browser binding and init-script lifecycle are verified with Playwright Ruby 1.65 (Disposable handles). On older clients such as 1.58, Bridge skips `dispose` when the return value has no dispose API and still runs the in-page cleanup. Configure the project to run the browser headed when `ENV["HEADFUL"] == "1"`; the command sets that variable for live demos. Recording also accepts other Capybara drivers that implement screenshots.

## RSpec and Capybara

```ruby
require "story_player/rspec"

StoryPlayer::RSpec.install!(automatic: true)

RSpec.describe "Checkout", demo: true do
  include Capybara::DSL

  it "reviews the order" do
    visit "/checkout"
    click_button "Review order"
  end
end
```

```sh
bundle exec story-player live checkout -- bundle exec rspec spec/system/checkout_spec.rb
bundle exec story-player record checkout -- bundle exec rspec spec/system/checkout_spec.rb
bundle exec story-player play checkout
```

Automatic Capybara steps cover `visit`, `click_button`, `click_link`, `click_on` and `fill_in`. Omit `automatic: true` for explicit checkpoints only. For direct Playwright, set `page: -> { browser_page }` in `install!` and use explicit checkpoints.

## Minitest

```ruby
require "story_player/minitest"

class CheckoutTest < Minitest::Test
  include Capybara::DSL
  include StoryPlayer::Minitest

  def test_review
    visit "/checkout"
    demo_checkpoint!("Review the order", final: true)
  end
end
```

```sh
bundle exec story-player live checkout -- bundle exec ruby test/checkout_test.rb
```

Override `demo_stage_page` if the browser is available through a different method. Return `{automatic: true}` from `demo_stage_options` for automatic Capybara steps.

## Polyrun

Polyrun uses the same adapters when it runs RSpec or Minitest. Select one example or file for interactive playback so one browser waits for input at a time. Keep any worker timeouts longer than the planned review.

```sh
mkdir -p tmp
printf '%s\n' spec/system/checkout_spec.rb > tmp/demo-paths.txt
bundle exec story-player live checkout -- bundle exec polyrun parallel-rspec --workers 1 --paths-file tmp/demo-paths.txt
```

With Polyrun Quick 3 or newer, install the adapter in the group and call `demo_checkpoint!` from the example.

```ruby
require "story_player/polyrun"

describe "Checkout" do
  StoryPlayer::Polyrun.install!(self, title: "Checkout", page: -> { browser_page })

  it "reviews the order" do
    browser_page.goto("/checkout")
    demo_checkpoint!("Review the order")
  end
end
```

```sh
bundle exec story-player live checkout -- bundle exec polyrun quick test/checkout_test.rb
```

## Any Ruby runner

Call the block API around a journey in a Ruby script or test runner. Start the browser using the existing test setup.

```ruby
require "story_player"

StoryPlayer.run(page: browser_page, title: "Checkout") do |stage|
  browser_page.goto("/checkout")
  stage.checkpoint("Review the order", restore: -> { restore_checkout_form }, final: true)
end
```

Call `StoryPlayer.with_annotations(page: browser_page, title: "Checkout") { $stdin.gets }` for a notes-only review in a browser that is already open. End the block when review is complete.

## Applications and tests outside Ruby

The application does not need Ruby or Rails. Drive its UI with a separate Ruby Playwright script for live review, or assemble PNGs from its existing test or terminal runner for offline review. See the [host integration guide](docs/host-integration.md) for executable examples and the limits of wrapping commands.

## Playback and recovery

- Live playback starts paused. Use the app with the mouse and keyboard while the test waits. The player handles arrow keys only while a player button has focus. Use Hide to uncover the bottom of the page.
- **Play** returns to the checkpoint where the test is waiting and continues. **Forward** advances through visited steps and then releases the test one step at a time. **Backward** and the step selector revisit earlier checkpoints. **Stop** pauses at the first visited step. **Restore** reapplies the currently selected checkpoint. Set the speed to change the pause between automated steps.
- Recovery returns to the checkpoint URL, calls its optional Ruby `restore:` callback, then restores the viewport scroll. Use a repeatable callback for form fields, selections, application state, or fixtures that the next automated action needs. Restoring the browser location cannot undo writes the viewer made in the app.
- A checkpoint with `final: true` pauses before completing the test. **Check result** releases it for the remaining assertions. A failed recovery stays paused and shows a retry message.
- The controls follow navigation in the original tab on the initial web origin. For a demo across trusted origins, pass `allowed_origins: ["https://checkout.rails.fi"]`. Use browser Back to get to the controls again after visiting another origin.

## Playlists and results

List stories in a YAML file and run `bundle exec story-player playlist stories.yml`. A playlist runs its commands with your local privileges. Use playlists from your project or review them before running them. Select one example per story.

```yaml
- title: Checkout
  command: [bundle, exec, rspec, "spec/system/checkout_spec.rb:24"]
- title: Receipt
  command: [bundle, exec, ruby, test/receipt_test.rb, --name, test_review]
```

Play or step through a story as usual. At the result, Story Player shows **Passed**, **Failed** or **Skipped** and leaves the browser and annotations available. The result comes from the test before its browser cleanup. The test runner still reports errors from later cleanup. Use **Previous story**, **Replay story**, **Next story** or **Open story** to move through the list. Each selection runs that story in a fresh test process. **Exit playlist** leaves the playlist. A single story has a **Close story** control. The command returns a failure exit status if any story's latest run failed.

The RSpec and Minitest adapters hold the result before their browser cleanup. When driving Playwright directly, keep the page open until the `StoryPlayer.run` block finishes reviewing. Set `inspect_results: false` in the adapter options or block API for unattended live runs.

## Notes and recordings

Open **Annotations** and write a page note, or use **Select element** to attach a pin. Click or focus the element and press Enter to select it. While writing a note, review its accessibility path, which shows the target role and name under landmarks such as a named region or form. Open **Element details** on a saved comment to revisit its path. Use the **Targeting warnings** button to see suggested fixes when a target has warnings. Drafts survive same-tab reloads. Escape closes the panel or cancels selection.

Pins use a unique stable identifier first. A target without an identifier can also match by role and name within the stored path. If several elements share the path, the pin stays on the selected element while it remains in the current document. The saved comment stays in the list across reloads. Targeting hints suggest adding a visible label, naming an icon-only action, distinguishing repeated controls, or adding a stable `id` or `data-testid` where needed.

The path uses common HTML and ARIA roles and names observed in the page. The saved Markdown includes this path alongside the element's locator. Existing CSS-only notes still open.

Notes are Markdown files under `tmp/demo-stage/annotations`, grouped by demo and page path. Use different titles for independent journeys. A host can opt into its own stable anchor attribute and named views using `anchor_attribute:`, `surface_attribute:` and `surfaces:`. The library leaves query strings and fragments out of note metadata. Page text used for pin labels and screenshots may still contain data from the running test.

Recordings contain PNGs, the outcome, a timestamp, and a self-contained HTML player in `tmp/demo-stage/recordings`. Live runs archive the visited steps and the final screen, including failures. Runs that end before a screen can be captured still appear in the history with their outcome. **Run history** opens the story's earlier recordings in a separate tab. Use `story-player history [TITLE]` to see the archive, or `story-player play [TITLE]` to open the latest recording. Copy an individual recording directory for offline review.

Set `DEMO_STAGE_RECORDINGS` to change the output directory and `DEMO_STAGE_HISTORY=0` to disable captures during live runs. The explicit `record` command still captures. Ordinary test runs have no gates or captures unless `DEMO_STAGE_MODE` is set.

## Development

```sh
make setup
make check
```

`make check` runs Ruby syntax checks, the specs, and the installed-package check. `make test` uses Polyrun on Ruby 3.4 and 4.0, and runs RSpec directly on Ruby 3.2 and 3.3. Use `make test-rspec` to run serially on any supported Ruby.

Use the matching Appraisal Gemfile when testing a different Ruby. For example, with Ruby 3.2 active:

```sh
export BUNDLE_GEMFILE="$PWD/gemfiles/ruby32.gemfile"
make setup
make test
```

Run `make appraisals` from the default bundle after changing `Gemfile` or `Appraisals`. Refresh each affected lockfile with `bundle install` under its matching Ruby.

Set `PLAYWRIGHT_CLI` to reuse a Playwright executable matching the Ruby client. Update the Playwright versions in `Gemfile` and `Makefile` together. `make package` builds and installs a `.gem` into a temporary directory, verifies recording and history, and limits the compressed package to 48 KiB. It reports build time separately.

Run `make pray-install` after changing `Prayfile` or `.agents/project.md` to refresh the shared instructions and community files. Run `make pray-verify` to check the generated files. Both commands use the Pray version in the development bundle.

Run `make audit` to update the Ruby advisory database and check `Gemfile.lock` plus every Appraisal lockfile.

## Links

- [OpenSSF Scorecard](https://scorecard.dev/viewer/?uri=github.com/amkisko/story_player.rb)

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Andrei Makarov.

## Contributing

Bug reports and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for development setup, tests, RuboCop, optional Trunk, and PR conventions. Community participation follows [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

## Security

Do not open public issues for security vulnerabilities. See [SECURITY.md](SECURITY.md) for how to report them.

## Sponsors

Sponsored by [Kisko Labs](https://www.kiskolabs.com).

<a href="https://www.kiskolabs.com">
  <img src="kisko.svg" width="200" alt="Sponsored by Kisko Labs" />
</a>
