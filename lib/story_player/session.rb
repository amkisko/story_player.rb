# frozen_string_literal: true

require "story_player/playback"
require "story_player/review"

module StoryPlayer
  class Session
    include Playback
    include Review

    Checkpoint = Struct.new(:label, :url, :scroll, :restore)

    def initialize(page:, title:, idle_timeout: 3600, step_delay: 0.7, expected_total: nil,
      annotations: true, allowed_origins: [], capture: nil, **annotation_options)
      @page = page
      @title = title.to_s
      @idle_timeout = idle_timeout
      @step_delay = step_delay
      @expected_total = expected_total
      @capture = capture
      @checkpoints = []
      @commands = SizedQueue.new(16)
      @speed = 1
      @mode = :paused
      @gate = 0
      @revision = 0
      @bridge = Bridge.new(page, allowed_origins:)
      @annotations = Annotations.new(page:, title:, allowed_origins:, **annotation_options) if annotations
    end

    def start
      return if @started

      @closed = -> { @commands.close }
      @page.on("close", @closed)
      @page.on("crash", @closed)
      script = File.read(File.join(ASSETS, "stage.js"))
      style = File.read(File.join(ASSETS, "stage.css"))
      @bridge.start("void (#{script})(call, #{style.to_json});",
        cleanup: 'window[Symbol.for("demoStage.player")]?.close()', &method(:browser_message))
      @annotations&.start
      @started = true
    end

    def checkpoint(label, restore: nil, final: false)
      return if @mode == :recovering

      url, x, y = @bridge.evaluate("() => [location.href, scrollX, scrollY]")
      raise Error, "Open an allowed page before adding a demo step" unless url && @bridge.allows?(url)

      @capture&.call(label)
      @checkpoints << Checkpoint.new(label: label.to_s, url:, scroll: [x, y], restore:)
      @cursor = @checkpoints.length - 1
      @gate += 1
      @final = final
      @mode = :paused if final
      start
      publish(playback_status)
      wait_for_viewer
    end

    def close
      @commands.close
      if @closed
        @page.off("close", @closed)
        @page.off("crash", @closed)
      end
      @annotations&.close
    ensure
      @bridge.close
    end
  end
end
