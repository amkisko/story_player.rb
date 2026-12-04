# frozen_string_literal: true

require "bundler"
require "open3"
require "tmpdir"

RSpec.describe "Story Player in a minimal Ruby project" do
  it "records, opens history, saves notes and reads playlists without browser or test framework gems" do
    source = <<~'RUBY'
      require "story_player"

      raise "An optional adapter was loaded" if %w[rails rspec-core minitest playwright-ruby-client polyrun].any? { Gem.loaded_specs.key?(_1) }
      page = Object.new
      def page.screenshot(path:) = File.write(path, "frame")
      StoryPlayer.run(page:, title: "Check", mode: :record) { |run| run.checkpoint("Step") }
      recordings = "tmp/demo-stage/recordings"
      raise "Recording missing" unless StoryPlayer::Recording.history(recordings).first.fetch("chapter") == "Check"
      raise "History missing" unless File.file?(StoryPlayer::History.write(recordings))
      notes = StoryPlayer::NoteStore.new(root: "notes", title: "Check")
      notes.save({"comment" => "Remember this"}, page: "/")
      raise "Note missing" unless notes.list(page: "/").first.fetch("comment") == "Remember this"
      File.write("stories.yml", "- title: Review\n  command: [ruby, --version]\n")
      StoryPlayer::Playlist.load("stories.yml")
      page.define_singleton_method(:url) { "https://rails.fi/" }
      raise "Missing browser origin" unless StoryPlayer::Bridge.new(page).primary_origin == "https://rails.fi"
      def page.closed? = false
      def page.evaluate(*) = raise(IOError, "Browser unavailable")
      begin
        StoryPlayer::Bridge.new(page).evaluate("window.location.href")
        raise "Browser failure was swallowed"
      rescue IOError => error
        raise unless error.message == "Browser unavailable"
      end
    RUBY

    Dir.mktmpdir do |directory|
      File.write(File.join(directory, "Gemfile"), <<~GEMFILE)
        source "https://rubygems.org"
        gem "story_player", path: #{File.expand_path("..", __dir__).inspect}
      GEMFILE
      output, status = Bundler.with_unbundled_env do
        Open3.capture2e("bundle", "exec", "ruby", "-e", source, chdir: directory)
      end
      expect(status.success?).to be(true), output
    end
  end
end
