# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tempfile"
require "tmpdir"
require "time"

module StoryPlayer
  class Recording
    def self.latest(root, title: nil)
      pointer = File.join(root, title ? key(title) : "latest")
      name = begin
        File.read(pointer).strip if File.file?(pointer)
      rescue Errno::ENOENT, Errno::EISDIR
        nil
      end
      if name&.start_with?("recording-") && !name.include?("\0") && File.basename(name) == name
        path = File.join(root, name)
        return path if File.file?(File.join(path, "index.html"))
      end

      entry = history(root, title: title && title.to_s).first
      return File.join(root, entry.fetch("id")) if entry

      raise Error, "No demo recording is available"
    end

    def self.history(root, title: nil)
      entries = Dir.glob("recording-*", base: root, sort: false).filter_map do |id|
        path = File.join(root, id, "manifest.json")
        source = File.read(path, encoding: Encoding::UTF_8)
        next unless source.valid_encoding?

        manifest = JSON.parse(source)
        next unless manifest.is_a?(Hash) && manifest["chapter"].is_a?(String)
        next if title && manifest["chapter"] != title

        next unless File.file?(File.join(root, id, "index.html"))

        {
          "id" => id, "chapter" => manifest.fetch("chapter"),
          "outcome" => manifest["outcome"].to_s.empty? ? "unknown" : manifest["outcome"].to_s,
          "recordedAt" => manifest["recordedAt"].is_a?(String) ? manifest["recordedAt"] : File.mtime(path).utc.iso8601
        }
      rescue JSON::ParserError, Errno::ENOENT, Errno::ENOTDIR, Errno::EISDIR
        next
      end
      entries.sort_by { |entry| [entry.fetch("recordedAt"), entry.fetch("id")] }.reverse
    end

    def self.key(title)
      "chapter-#{Digest::SHA256.hexdigest(title.to_s)[0, 20]}"
    end

    def initialize(page:, title:, root:)
      @page = page
      @browser = StoryPlayer.playwright_page(page, required: false)
      @title = title.to_s
      @root = File.expand_path(root)
      @frames = []
    end

    def checkpoint(label, wait_for_load: true, timeout: nil, **)
      prepare_directory
      name = format("%04d.png", @frames.length + 1)
      path = File.join(@directory, name)
      if @browser
        @browser.wait_for_load_state(state: "load", timeout:) if wait_for_load
        @browser.screenshot(path:, timeout:, style: "#demo-stage-player, #demo-stage-annotations { visibility: hidden !important }")
      elsif @page.respond_to?(:save_screenshot)
        @page.save_screenshot(path)
      else
        @page.screenshot(path:)
      end
      raise Error, "Story Player could not save a screenshot" unless File.size?(path)

      @frames << {"file" => name, "label" => label.to_s}
    rescue
      FileUtils.rm_f(path) if path
      raise
    end

    def finish(outcome: :passed)
      return @directory if @complete
      prepare_directory

      manifest = {
        "chapter" => @title, "frames" => @frames, "startPaused" => true, "defaultSpeed" => 1,
        "outcome" => outcome.to_s, "recordedAt" => Time.now.utc.iso8601(6)
      }
      serialized = JSON.generate(manifest)
      template = File.read(File.join(ASSETS, "offline_player.html"))
      File.write(File.join(@directory, "index.html"), template.sub("__DEMO_MANIFEST__") { serialized.gsub("<", "\\u003c") })
      write_manifest(serialized)
      @complete = true
      point(self.class.key(@title))
      point("latest")
      @directory
    end

    def close
      FileUtils.remove_entry(@directory) if @directory && !@complete
    end

    private

    def prepare_directory
      return if @directory

      FileUtils.mkdir_p(@root, mode: 0o700)
      @directory = Dir.mktmpdir("recording-", @root)
    end

    def write_manifest(manifest)
      Tempfile.create(".manifest-", @directory) do |file|
        file.puts(manifest)
        file.close
        File.rename(file.path, File.join(@directory, "manifest.json"))
      end
    end

    def point(name)
      Tempfile.create(".pointer-", @root) do |file|
        file.puts(File.basename(@directory))
        file.close
        File.rename(file.path, File.join(@root, name))
      end
    end
  end
end
