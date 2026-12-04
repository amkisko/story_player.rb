# frozen_string_literal: true

require "story_player"
require "story_player/rspec"
require "playwright"
require "tmpdir"
require_relative "playwright_cli"

RSpec.describe StoryPlayer::Run do
  it "opens the local run history even when the directory name contains URI delimiters" do
    skip "Windows does not allow question marks in filenames" if Gem.win_platform?

    Dir.mktmpdir do |directory|
      root = File.join(directory, "story # review?")
      StoryPlayer::Recording.new(page: nil, title: "Checkout", root:).finish
      Playwright.create(playwright_cli_executable_path: StoryPlayer::Spec.playwright_cli) do |playwright|
        playwright.chromium.launch do |browser|
          page = browser.new_page
          StoryPlayer::History.open(page, root, title: "Checkout")
          history = browser.contexts.last.pages.last
          expect(URI.parse(history.url).query).to be_nil
          history.get_by_role("link", name: "Checkout").wait_for(state: "visible", timeout: 3000)
        end
      end
    end
  end

  it "opens a recording whose copied directory name contains URL delimiters" do
    Dir.mktmpdir do |directory|
      recording = StoryPlayer::Recording.new(page: nil, title: "Checkout", root: directory).finish
      File.rename(recording, "#{recording} # backup 50% café")
      Playwright.create(playwright_cli_executable_path: StoryPlayer::Spec.playwright_cli) do |playwright|
        playwright.chromium.launch do |browser|
          page = browser.new_page
          StoryPlayer::History.open(page, directory, title: "Checkout")
          history = browser.contexts.last.pages.last
          history.get_by_role("link", name: "Checkout").click(timeout: 3000)
          history.get_by_text(/No frames were captured/).wait_for(state: "visible", timeout: 3000)
        end
      end
    end
  end

  it "keeps the failed page and annotations open and archives the failed run", :aggregate_failures do
    Dir.mktmpdir do |directory|
      Playwright.create(playwright_cli_executable_path: StoryPlayer::Spec.playwright_cli) do |playwright|
        playwright.chromium.launch do |browser|
          page = browser.new_page(viewport: {width: 360, height: 520}, colorScheme: "dark")
          page.set_default_timeout(2500)
          page.route("**/review", ->(route, _) { route.fulfill(contentType: "text/html", body: "<button>Inspect failed result</button>") })
          page.goto("http://rails.fi/review")
          run = described_class.new(page:, title: "Checkout", mode: :live, recordings_root: directory,
            notes_root: File.join(directory, "notes"), idle_timeout: 4)
          viewer = Thread.new do # rubocop:disable ThreadSafety/NewThread -- The browser viewer acts while the test waits.
            page.get_by_role("button", name: "Forward").click
            page.get_by_text("Failed", exact: true).wait_for(state: "visible")
            page.get_by_role("button", name: "Inspect failed result").click
            page.get_by_role("button", name: "Annotations").click
            page.get_by_role("textbox", name: "Comment").fill("Inspect this result")
            page.get_by_role("button", name: "Save comment").click
            page.get_by_text("Comment saved.").wait_for(state: "visible")
            page.get_by_role("button", name: "Run history").click
            replay = wait_for_history_tab(browser)
            replay.get_by_role("link", name: "Checkout").click
            replay.get_by_text("Failed", exact: true).wait_for(state: "visible")
            replay.close
            page.get_by_role("button", name: "Close story").press("Enter")
          end
          run.checkpoint("Checkout")
          run.complete(:failed)
          viewer.value

          history = StoryPlayer::Recording.history(directory, title: "Checkout")
          expect(history.map { |entry| entry.fetch("outcome") }).to eq(["failed"])
          expect(Dir.glob(File.join(directory, "notes/**/*.md")).length).to eq(1)
        ensure
          viewer&.join
          run&.close
        end
      end
    end
  end

  it "shows playlist outcomes and lets the viewer select the next story with the keyboard", :aggregate_failures do
    Playwright.create(playwright_cli_executable_path: StoryPlayer::Spec.playwright_cli) do |playwright|
      playwright.chromium.launch do |browser|
        page = browser.new_page(viewport: {width: 320, height: 430}, deviceScaleFactor: 2)
        page.set_default_timeout(2500)
        page.route("**/review", ->(route, _) { route.fulfill(contentType: "text/html", body: "<h1>Result</h1>") })
        page.goto("http://rails.fi/review")
        stage = StoryPlayer::Session.new(page:, title: "Checkout", idle_timeout: 4, annotations: false)
        playlist = {"titles" => ["Checkout", "Review"], "outcomes" => [nil, "failed"], "current" => 0}
        viewer = Thread.new do # rubocop:disable ThreadSafety/NewThread -- The browser viewer acts while the test waits.
          list = page.get_by_role("combobox", name: "Choose a story")
          list.get_by_text("2. Review · failed").wait_for(state: "attached")
          open_story = page.get_by_role("button", name: "Open story")
          pane = page.get_by_role("region", name: "Story Player")
          open_bounds = open_story.bounding_box
          pane_bounds = pane.bounding_box
          expect(open_bounds.fetch("y") + open_bounds.fetch("height"))
            .to be <= pane_bounds.fetch("y") + pane_bounds.fetch("height")
          page.get_by_role("button", name: "Next story").press("Enter")
        end

        selected = stage.review(:passed, playlist:, history: nil)
        viewer.value

        expect(selected).to eq(1)
      ensure
        viewer&.join
        stage&.close
      end
    end
  end

  def wait_for_history_tab(browser)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 3
    loop do
      page = browser.contexts.flat_map(&:pages).find { |candidate| candidate.url.start_with?("file:") }
      return page if page
      raise "Story history did not open" if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep(0.02)
    end
  end
end
