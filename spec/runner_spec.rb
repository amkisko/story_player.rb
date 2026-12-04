# frozen_string_literal: true

require "story_player"
require "story_player/polyrun"
require "bundler"
require "fileutils"
require "json"
require "open3"
require "tmpdir"

RSpec.describe StoryPlayer do
  let(:directory) { Dir.mktmpdir }

  around do |example|
    File.write(File.join(directory, "browser.rb"), <<~RUBY_FIXTURE)
      class FixturePage
        def screenshot(path:)
          File.write(path, "Captured by the browser adapter")
        end
      end
    RUBY_FIXTURE
    example.run
  ensure
    FileUtils.remove_entry(directory)
  end

  it "runs an opted-in non-Rails RSpec example and publishes its recording" do
    fixture = <<~RUBY_FIXTURE
      require "story_player/rspec"
      require_relative "../browser"

      StoryPlayer::RSpec.install!(page: -> { FixturePage.new })
      RSpec.describe "Review", demo: true do
        it("captures a step") { demo_checkpoint!("Rspec step") }
      end

      RSpec.describe "Unrelated" do
        it("runs normally") { expect(respond_to?(:demo_checkpoint!)).to be(false) }
      end
    RUBY_FIXTURE
    expect(recorded_labels("rspec", "spec/review_spec.rb", ["rspec", "--options", File::NULL], fixture)).to eq(["Rspec step"])
  end

  it "runs an opted-in Minitest example and publishes its recording" do
    fixture = <<~RUBY_FIXTURE
      require "minitest/autorun"
      require "story_player/minitest"
      require_relative "../browser"

      class ReviewTest < Minitest::Test
        include StoryPlayer::Minitest

        def demo_stage_page = FixturePage.new

        def test_review
          demo_checkpoint!("Minitest step")
          assert true
        end
      end
    RUBY_FIXTURE
    expect(recorded_labels("minitest", "test/review_test.rb", ["ruby"], fixture)).to eq(["Minitest step"])
  end

  it "runs a Polyrun Quick example through its own around hook" do
    skip "Polyrun Quick is not installed for this Ruby" unless Gem.loaded_specs.key?("polyrun")

    fixture = <<~RUBY_FIXTURE
      require "story_player/polyrun"
      require_relative "../browser"

      describe "Review" do
        StoryPlayer::Polyrun.install!(self, title: "Review", page: -> { FixturePage.new })
        it("captures a step") { demo_checkpoint!("Polyrun step") }
      end
    RUBY_FIXTURE
    expect(recorded_labels("polyrun", "test/review_test.rb", ["polyrun", "quick"], fixture)).to eq(["Polyrun step"])
  end

  it "explains why the Quick adapter cannot run on an older Polyrun" do
    expect { StoryPlayer::Polyrun.install!(Object.new, title: "Review") }
      .to raise_error(StoryPlayer::Error, /around hooks/)
  end

  it "publishes a failed RSpec example and preserves the failing process status", :aggregate_failures do
    fixture = <<~RUBY_FIXTURE
      require "story_player/rspec"
      require_relative "../browser"

      StoryPlayer::RSpec.install!(page: -> { FixturePage.new })
      RSpec.describe "Review", demo: true do
        it "fails after opening the result" do
          demo_checkpoint!("Opened result")
          expect(1).to eq(2)
        end
      end
    RUBY_FIXTURE

    manifest, status = run_recording("failed", "spec/review_spec.rb", ["rspec", "--options", File::NULL], fixture)
    expect(status.exitstatus).to eq(1)
    expect(manifest.fetch("outcome")).to eq("failed")
    expect(manifest.fetch("frames").map { |frame| frame.fetch("label") }).to eq(["Opened result", "Failed"])
  end

  it "keeps a failed run in history even when it never reached a checkpoint", :aggregate_failures do
    fixture = <<~RUBY_FIXTURE
      require "story_player/rspec"
      require_relative "../browser"

      StoryPlayer::RSpec.install!(page: -> { FixturePage.new })
      RSpec.describe "Review", demo: true do
        it("fails during setup") { raise "Setup failed before the first browser step" }
      end
    RUBY_FIXTURE

    manifest, status = run_recording("setup", "spec/review_spec.rb", ["rspec", "--options", File::NULL], fixture)
    expect(status.exitstatus).to eq(1)
    expect(manifest.fetch("outcome")).to eq("failed")
    expect(manifest.fetch("frames")).to be_empty
  end

  def recorded_labels(runner, path, command, source)
    manifest, status = run_recording(runner, path, command, source)
    raise "The #{runner} recording failed" unless status.success?

    manifest.fetch("frames").map { |frame| frame.fetch("label") }
  end

  def run_recording(runner, path, command, source)
    Dir.mkdir(File.join(directory, File.dirname(path)))
    File.write(File.join(directory, path), source)
    environment = {
      "BUNDLE_GEMFILE" => Bundler.default_gemfile.expand_path.to_s,
      "DEMO_STAGE_RECORDINGS" => File.join(directory, "recordings")
    }
    output, status = Open3.capture2e(environment, "bundle", "exec", "story-player", "record", runner, "--",
      *command, path, chdir: directory)
    begin
      recording = described_class::Recording.latest(environment.fetch("DEMO_STAGE_RECORDINGS"), title: runner)
    rescue StoryPlayer::Error
      raise output
    end
    [JSON.parse(File.read(File.join(recording, "manifest.json"))), status]
  end
end
