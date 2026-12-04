# frozen_string_literal: true

require "capybara/playwright"
require "json"
require "story_player/integration"
require "tmpdir"
require_relative "playwright_cli"

RSpec.describe "Capybara without Rails" do
  include StoryPlayer::Integration

  it "records a visit and an accessible action through a real browser" do
    session = Capybara::Session.new(:story_player_chromium)
    url = "http://rails.fi/story-player-checkout"
    session.driver.with_playwright_page do |page|
      page.route(url, ->(route, _) { route.fulfill(contentType: "text/html", body: "<button>Review order</button>") })
    end
    Dir.mktmpdir do |directory|
      with_demo_stage(title: "Checkout", page: session, automatic: true, mode: :record, recordings_root: directory) do
        session.visit(url)
        session.click_button("Review order")
      end
      path = StoryPlayer::Recording.latest(directory, title: "Checkout")
      manifest = JSON.parse(File.read(File.join(path, "manifest.json")))
      expect(manifest.fetch("frames").map { |frame| frame.fetch("label") }).to eq(["Visit #{url}", "Click button Review order"])
      expect(manifest.fetch("frames").all? { |frame| File.size?(File.join(path, frame.fetch("file"))) }).to be(true)
    end
  ensure
    session&.reset!
  end

  before do
    Capybara.register_driver(:story_player_chromium) do |app|
      Capybara::Playwright::Driver.new(app, playwright_cli_executable_path: StoryPlayer::Spec.playwright_cli)
    end
  end
end
