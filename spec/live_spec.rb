# frozen_string_literal: true

require "story_player"
require "json"
require "playwright"
require "tmpdir"
require_relative "playwright_cli"

RSpec.describe StoryPlayer do
  let(:initial_url) { "http://rails.fi/stage/start" }
  let(:offstage_url) { "http://rails.fi/stage/other" }
  let(:resources) { {} }
  let(:html) do
    <<~HTML
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <label>Estimate <input id="estimate" value="7"></label>
      <a href="/stage/other">Explore</a>
      <button onclick="this.textContent = 'Activated'">Product action</button>
    HTML
  end

  around do |example|
    Dir.mktmpdir do |directory|
      Playwright.create(playwright_cli_executable_path: StoryPlayer::Spec.playwright_cli) do |playwright|
        playwright.chromium.launch do |browser|
          page = browser.new_page(viewport: {width: 375, height: 490})
          resources.merge!(page:, directory:)
          page.set_default_timeout(3500)
          page.route("**/stage/**", ->(route, _) { route.fulfill(contentType: "text/html", body: html) })
          page.goto(initial_url)
          example.run
        end
      end
    end
  end

  it "recovers the test location and form after the viewer navigates and types", :aggregate_failures do
    page, directory = resources.values_at(:page, :directory)
    input = page.get_by_role("textbox", name: "Estimate")
    stage = described_class::Session.new(page:, title: "Editing an estimate", notes_root: directory, idle_timeout: 5)
    page.evaluate(<<~JS)
      () => document.querySelector("input").addEventListener("keydown", event => {
        if (event.key === "ArrowRight" && !event.defaultPrevented) sessionStorage.arrowReachedProduct = "yes";
      })
    JS
    viewer = lambda do
      play = page.get_by_role("button", name: "Play", exact: true)
      play.wait_for(state: "visible")
      input.press("ArrowRight")
      page.get_by_role("button", name: "Product action").click
      page.get_by_role("button", name: "Activated").wait_for(state: "visible")
      page.get_by_role("link", name: "Explore").click
      page.wait_for_url(offstage_url)
      input.fill("99")
      play.click
    end

    with_viewer(viewer) do
      stage.checkpoint("Estimate", restore: -> { input.fill("12") })
    end

    expect(page.url).to eq(initial_url)
    expect(input.input_value).to eq("12")
    expect(page.evaluate("sessionStorage.arrowReachedProduct")).to eq("yes")
  ensure
    stage&.close
  end

  it "keeps the run paused when recovery fails and retries on the next explicit step" do
    page, directory = resources.values_at(:page, :directory)
    attempts = 0
    stage = described_class::Session.new(page:, title: "Retry recovery", notes_root: directory, idle_timeout: 5)
    viewer = lambda do
      forward = page.get_by_role("button", name: "Forward")
      forward.click
      page.get_by_text(/Could not restore this step/).wait_for(state: "visible")
      forward.click
    end

    with_viewer(viewer) do
      stage.checkpoint("Estimate", restore: -> {
        attempts += 1
        raise "Loading failed" if attempts == 1
      })
    end

    expect(attempts).to eq(2)
  ensure
    stage&.close
  end

  it "seeks through visited steps with the keyboard and plays from the waiting test step" do
    page = resources.fetch(:page)
    stage = described_class::Session.new(page:, title: "Timeline", idle_timeout: 5, annotations: false)
    viewer = lambda do
      forward = page.get_by_role("button", name: "Forward")
      forward.click
      page.get_by_text(/Step 2.*Result/).wait_for(state: "visible")
      forward.press("ArrowLeft")
      page.wait_for_url(initial_url)
      page.get_by_text(/Step 1.*Start/).wait_for(state: "visible")
      page.get_by_role("button", name: "Play", exact: true).click
    end

    with_viewer(viewer) do
      stage.checkpoint("Start")
      page.goto(offstage_url)
      stage.checkpoint("Result")
    end

    expect(page.url).to eq(offstage_url)
  ensure
    stage&.close
  end

  it "keeps a Pause pressed between two automated steps" do
    page = resources.fetch(:page)
    stage = described_class::Session.new(page:, title: "Pause", idle_timeout: 5, annotations: false)
    paused = Queue.new
    viewer = lambda do
      play = page.get_by_role("button", name: "Play", exact: true)
      play.click
      page.get_by_role("button", name: "Pause").click
      paused << true
      page.get_by_text(/Step 2.*Result/).wait_for(state: "visible")
      page.wait_for_function(<<~JS)
        () => !document.querySelector("#demo-stage-player").shadowRoot.querySelector('[aria-label="Play"]').disabled
      JS
      page.get_by_role("button", name: "Forward").click
    end

    with_viewer(viewer) do
      stage.checkpoint("Start")
      raise "Viewer did not pause" unless paused.pop(timeout: 4)

      stage.checkpoint("Result")
    end

    expect(page.get_by_role("button", name: "Play", exact: true).enabled?).to be(true)
  ensure
    stage&.close
  end

  it "starts another live story after navigation with older browser clients" do
    page = resources.fetch(:page)
    %i[expose_binding add_init_script].each do |method_name|
      original = page.method(method_name)
      page.define_singleton_method(method_name) do |*arguments, **keywords|
        original.call(*arguments, **keywords)
        nil
      end
    end
    forward = page.get_by_role("button", name: "Forward")
    first = described_class::Session.new(page:, title: "First story", idle_timeout: 3, annotations: false)
    with_viewer(-> { forward.click(timeout: 2000) }) { first.checkpoint("First view") }
    first.close

    page.goto(offstage_url)
    second = described_class::Session.new(page:, title: "Second story", idle_timeout: 3, annotations: false)
    with_viewer(-> { forward.click(timeout: 2000) }) { second.checkpoint("Second view") }
    expect(page.get_by_text("Second story", exact: true).visible?).to be(true)
  ensure
    second&.close
    first&.close
  end

  it "pins a note without activating the selected control and reopens it after reload", :aggregate_failures do
    page, directory = resources.values_at(:page, :directory)
    described_class.with_annotations(page:, title: "Review", notes_root: directory) do
      page.get_by_role("button", name: "Annotations", exact: true).click
      page.get_by_role("button", name: "Select element").click
      target = page.get_by_role("button", name: "Product action")
      target.click
      expect(target.text_content).to eq("Product action")

      dialog = page.get_by_role("dialog", name: "Annotations")
      dialog.get_by_role("textbox", name: "Comment").fill("Check this action.")
      dialog.get_by_role("button", name: "Save comment").click
      dialog.get_by_text("Comment saved.", exact: true).wait_for(state: "visible")
      page.reload
      page.get_by_role("button", name: "1 comment on Product action").click
      dialog.get_by_text("Check this action.", exact: true).wait_for(state: "visible")
      expect(dialog.get_by_text("Check this action.", exact: true).visible?).to be(true)
    end
    expect(Dir.glob(File.join(directory, "**/*.md")).size).to eq(1)
    expect(page.get_by_role("button", name: "Annotations", exact: true).count).to eq(0)
  end

  it "writes a portable screenshot recording and lets the viewer seek", :aggregate_failures do
    page, directory = resources.values_at(:page, :directory)
    described_class.run(page:, title: "Recorded review", mode: :record, recordings_root: directory) do |stage|
      stage.checkpoint("<strong>Start</strong>")
      page.goto(offstage_url)
      stage.checkpoint("End")
    end

    recording = described_class::Recording.latest(directory)
    manifest = JSON.parse(File.read(File.join(recording, "manifest.json")))
    frames = manifest.fetch("frames")
    expect(frames.map { |frame| frame.fetch("label") }).to eq(["<strong>Start</strong>", "End"])
    expect(frames.all? { |frame| File.size(File.join(recording, frame.fetch("file"))).positive? }).to be(true)
    page.goto("file://#{File.join(recording, "index.html")}")
    expect(page.get_by_text("<strong>Start</strong>", exact: false).visible?).to be(true)
    page.get_by_role("combobox", name: "Go to a frame").select_option(label: "Frame 2")
    expect(page.get_by_text("End", exact: false).visible?).to be(true)
  end

  def with_viewer(actions)
    viewer = Thread.new(&actions) # rubocop:disable ThreadSafety/NewThread -- The browser viewer acts while the test waits at a gate.
    yield
    viewer.value
  ensure
    viewer&.join
  end
end
