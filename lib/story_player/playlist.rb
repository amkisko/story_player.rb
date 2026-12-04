# frozen_string_literal: true

require "fileutils"
require "json"
require "tmpdir"
require "yaml"

module StoryPlayer
  class Playlist
    OUTCOMES = %w[passed failed skipped].freeze
    Story = Data.define(:title, :label, :command, :env)

    class Selection
      def self.current
        return unless ENV["DEMO_STAGE_PLAYLIST"] && ENV["DEMO_STAGE_SELECTION"]

        new(JSON.parse(ENV.fetch("DEMO_STAGE_PLAYLIST")), ENV.fetch("DEMO_STAGE_SELECTION"))
      end

      attr_reader :view

      def initialize(view, filename)
        @view = view
        @filename = filename
      end

      def finish(outcome, index)
        File.write(@filename, JSON.generate(outcome: outcome, index: index))
      end
    end

    def self.load(path)
      new(YAML.safe_load_file(path))
    rescue Psych::Exception, SystemCallError => error
      raise Error, "Could not read playlist: #{error.message}"
    end

    def initialize(stories, directory: Dir.pwd)
      raise Error, "A playlist needs at least one story" unless stories.is_a?(Array) && !stories.empty?

      @stories = stories.map { |story| parse(story) }
      @directory = directory
    end

    def run
      outcomes = Array.new(@stories.length)
      titles = @stories.map(&:label)
      index = 0
      Dir.mktmpdir("demo-stage-playlist-") do |directory|
        while index
          story = @stories.fetch(index)
          response = File.join(directory, "selection.json")
          FileUtils.rm_f(response)
          env = story.env.merge(
            "DEMO_STAGE_MODE" => "live", "DEMO_STAGE_TITLE" => story.title, "HEADFUL" => "1",
            "DEMO_STAGE_PLAYLIST" => JSON.generate(titles:, outcomes:, current: index),
            "DEMO_STAGE_SELECTION" => response
          )
          success = system(env, [story.command.first, story.command.first], *story.command.drop(1), chdir: @directory)
          return 128 + $?.termsig if $?.signaled?

          selection = read_selection(response)
          outcomes[index] = success ? (selection&.fetch("outcome") || "passed") : "failed"
          $stdout.puts "#{story.label} · #{outcomes[index].capitalize}"
          index = selection ? selection["index"] : ((index + 1) if index + 1 < titles.length)
        end
      end
      outcomes.include?("failed") ? 1 : 0
    end

    private

    def parse(story)
      raise Error, "Each playlist entry needs a title and command" unless story.is_a?(Hash)

      title = story["title"]
      label = story.fetch("label", title)
      command = story["command"]
      env = story.fetch("env", {})
      unless title.is_a?(String) && !title.empty? && label.is_a?(String) && command.is_a?(Array) && !command.empty? &&
          command.all? { |argument| argument.is_a?(String) } && !command.first.empty? &&
          env.is_a?(Hash) && env.all? { |key, value| key.is_a?(String) && value.is_a?(String) }
        raise Error, "Each story needs a title, a command argument list, and optional string environment values"
      end

      Story.new(title, label, command, env)
    end

    def read_selection(path)
      return unless File.file?(path)

      response = JSON.parse(File.read(path))
      return unless response.is_a?(Hash) && OUTCOMES.include?(response["outcome"])

      index = response["index"]
      response if index.nil? || (index.is_a?(Integer) && index.between?(0, @stories.length - 1))
    rescue JSON::ParserError
      nil
    end
  end
end
