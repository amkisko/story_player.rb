# frozen_string_literal: true

require "story_player"
require "json"
require "tmpdir"

RSpec.describe StoryPlayer do
  it "lets the viewer move to the next story after a failure and go back to replay it", :aggregate_failures do
    Dir.mktmpdir do |directory|
      driver = File.join(directory, "story.rb")
      events = File.join(directory, "events.jsonl")
      File.write(driver, <<~RUBY_FIXTURE)
        require "json"
        name, events = ARGV
        playlist = JSON.parse(ENV.fetch("DEMO_STAGE_PLAYLIST"))
        visits = File.exist?(events) ? File.readlines(events).length : 0
        File.open(events, "a") { |file| file.puts(JSON.generate([name, playlist.fetch("outcomes")])) }
        outcome, selection = case visits
        when 0 then ["failed", 1]
        when 1 then ["passed", 0]
        else ["passed", nil]
        end
        File.write(ENV.fetch("DEMO_STAGE_SELECTION"), JSON.generate({outcome: outcome, index: selection}))
        exit(outcome == "passed" ? 0 : 1)
      RUBY_FIXTURE
      stories = ["First", "Second"].map do |name|
        {"title" => name, "command" => [RbConfig.ruby, driver, name, events]}
      end
      result = described_class::Playlist.new(stories).run

      expect(result).to eq(0)
      expect(File.readlines(events).map { |line| JSON.parse(line) }).to eq([
        ["First", [nil, nil]], ["Second", ["failed", nil]], ["First", ["failed", "passed"]]
      ])
    end
  end
end
