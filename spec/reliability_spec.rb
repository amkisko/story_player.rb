# frozen_string_literal: true

require "story_player"
require "json"
require "tmpdir"

RSpec.describe "Story failure reporting" do
  subject(:integration) { Object.new.extend(StoryPlayer::Integration) }

  before { require "story_player/integration" }

  it "keeps the original assertion when failure reporting itself cannot write" do
    Dir.mktmpdir do |directory|
      blocked = File.join(directory, "recordings")
      File.write(blocked, "")
      expect do
        StoryPlayer.run(page: nil, title: "Check", mode: :record, recordings_root: blocked) do
          raise "Original failure"
        end
      end.to raise_error(RuntimeError, "Original failure")
    end
  end

  it "keeps runner failures intact when screenshot storage is unavailable" do
    Dir.mktmpdir do |directory|
      blocked = File.join(directory, "recordings")
      File.write(blocked, "")
      expect do
        integration.with_demo_stage(page: nil, title: "Check", mode: :record, recordings_root: blocked) do
          raise "Runner failure"
        end
      end.to raise_error(RuntimeError, "Runner failure")
    end
  end

  it "keeps the original assertion when the live page cannot be resolved after failure" do
    page = -> { raise "The browser fixture was not initialized" }
    Dir.mktmpdir do |directory|
      expect do
        StoryPlayer.run(page:, title: "Check", mode: :live, recordings_root: directory) do
          raise "Original failure"
        end
      end.to raise_error(RuntimeError, "Original failure")
      expect(StoryPlayer::Recording.history(directory).map { |entry| entry.fetch("outcome") }).to eq(["failed"])
    end
  end

  it "does not list a missing screenshot as a frame" do
    page = Object.new
    page.define_singleton_method(:save_screenshot) { |_path| false }
    Dir.mktmpdir do |directory|
      expect do
        StoryPlayer.run(page:, title: "Check", mode: :record, recordings_root: directory) { |run| run.checkpoint("Step") }
      end.to raise_error(StoryPlayer::Error, /could not save a screenshot/i)
      entry = StoryPlayer::Recording.latest(directory, title: "Check")
      expect(JSON.parse(File.read(File.join(entry, "manifest.json"))).fetch("frames")).to be_empty
    end
  end

  it "discards a partial screenshot when a retry captures nothing" do
    page = Object.new
    attempts = 0
    page.define_singleton_method(:save_screenshot) do |path|
      attempts += 1
      if attempts == 1
        File.binwrite(path, "Incomplete image")
        raise "Screenshot interrupted"
      end
      false
    end
    Dir.mktmpdir do |directory|
      expect do
        StoryPlayer.run(page:, title: "Check", mode: :record, recordings_root: directory) { |run| run.checkpoint("Step") }
      end.to raise_error(RuntimeError, "Screenshot interrupted")
      entry = StoryPlayer::Recording.latest(directory, title: "Check")
      expect(JSON.parse(File.read(File.join(entry, "manifest.json"))).fetch("frames")).to be_empty
      expect(Dir.glob("*.png", base: entry)).to be_empty
    end
  end
end
