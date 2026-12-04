# Use Story Player with another stack

The application and its tests can run in any language. Story Player itself runs on Ruby 3.2 or newer. Choose the integration by what you want to review.

## Drive a browser journey live

Start the application with its own tools. For example, use the development server for a JavaScript app, `mix phx.server` for Phoenix, or the project's Cargo command for a Rust web service. Point a separate Ruby Playwright script at the local application URL. The process that owns the browser page also owns the Story Player checkpoints.

```ruby
require "playwright"
require "story_player"

Playwright.create(playwright_cli_executable_path: ENV.fetch("PLAYWRIGHT_CLI")) do |playwright|
  playwright.chromium.launch(headless: ENV["HEADFUL"] != "1") do |browser|
    page = browser.new_page
    page.goto(ENV.fetch("APP_URL"))
    StoryPlayer.run(page:, title: ENV.fetch("DEMO_STAGE_TITLE")) do |story|
      story.checkpoint("Start")
      page.get_by_role("button", name: "Review order").click
      story.checkpoint("Review the order", final: true)
      raise "Order is missing" unless page.get_by_text("Order ready").visible?
    end
  end
end
```

Use the project's actual button and result names. Keep the matching Playwright executable and browser installation available to the Ruby script. Run `story-player live "Review order" -- ruby demo.rb` in the bundle containing Story Player and the Playwright Ruby client. Use `record` in place of `live` for a headless capture. The application does not load the gem.

## Review images from an existing runner

If a JavaScript browser test, Elixir feature test, Rust program, or CLI harness already saves PNGs, keep that runner in charge of the test. Use a short Ruby script to assemble selected images into a labeled offline story. The assembler needs no browser, Rails, or test framework.

```ruby
require "fileutils"
require "story_player"

class FrameSource
  attr_writer :source

  def screenshot(path:)
    FileUtils.copy_file(@source, path)
  end
end

page = FrameSource.new
StoryPlayer.run(page:, title: "Check the report", mode: :record) do |story|
  [["Report requested", "request.png"], ["Report ready", "report.png"]].each do |label, image|
    page.source = image
    story.checkpoint(label)
  end
end
```

Run the assembler from the directory containing the images. Open the resulting story with `story-player play "Check the report"` or share its complete recording directory for offline review. The example archives a successful assembly; it does not determine the native runner's verdict. Keep the runner's own exit status and assertions as the CI result. Use test data and check the images before sharing them.

## Run a command without playback

To install from an authorized checkout without Bundler, build and install locally from the Story Player checkout:

```sh
mkdir -p tmp
gem build story_player.gemspec --output tmp/story_player.gem
gem install --local tmp/story_player.gem
```

Then run commands from the host project:

```sh
story-player run "Inspect configuration" -- ./bin/my-cli config show
story-player run "Elixir tests" -- mix test
story-player run "JavaScript tests" -- npm test
story-player run "Rust tests" -- cargo test
```

`run` passes through arguments and the launched program's exit status. It does not record standard output, emulate a terminal, or add checkpoints. `live` and `record` select a mode for an integration that reads it; wrapping an unmodified command does not create a recording. For a terminal application, use an existing terminal harness to produce PNGs if you want an offline story. Terminal input replay and live notes on terminal output are not supported.
