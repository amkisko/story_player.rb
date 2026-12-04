# frozen_string_literal: true

module StoryPlayer
  module Playback
    SPEEDS = [0.25, 0.5, 1, 1.5, 2].freeze
    PLAYBACK_SETTINGS = %w[pause speed].freeze
    PAUSED = "Paused. You can use this page."
    FINAL = "Final step. Explore the result, or finish the demo."
    RECOVERING = "Restoring the demo step…"

    private

    def browser_message(_location, operation, data)
      return @view if operation == "state"
      view = @view
      return false unless view && data.is_a?(Hash) && data["gate"] == view[:gate]
      return false if view[:mode] == "recovering"

      value = data["value"]
      accepted = if @mode == :review
        review_command?(operation, value)
      else
        playback_command?(operation, value)
      end
      return false unless accepted

      @commands.push([data["gate"], operation, value], true)
      true
    rescue ThreadError, ClosedQueueError
      false
    end

    def playback_command?(operation, value)
      case operation
      when "seek" then value.is_a?(Integer)
      when "speed" then SPEEDS.include?(value)
      else %w[play pause stop back forward restore finish].include?(operation)
      end
    end

    def wait_for_viewer
      idle_deadline = now + @idle_timeout
      advance_at = now + @step_delay / @speed
      loop do
        raise Error, "The browser closed while waiting for the demo" if @commands.closed?

        remaining = idle_deadline - now
        raise Error, "The demo paused for too long" unless remaining.positive?

        playing = @mode == :playing
        timeout = playing ? [advance_at - now, remaining, 0.2].min : remaining
        gate, command, value = @commands.pop(timeout: [timeout, 0].max)
        if playing && @page.url != @checkpoints.last.url
          @mode = :paused
          publish(PAUSED)
        end
        if command && (gate == @gate || PLAYBACK_SETTINGS.include?(command))
          return if handle(command, value)

          idle_deadline = now + @idle_timeout
          advance_at = now + @step_delay / @speed
        elsif @mode == :playing && now >= advance_at
          return if recover(@checkpoints.length - 1, :playing)
        end
      end
    end

    def handle(command, value)
      last = @checkpoints.length - 1
      case command
      when "play" then return recover(last, :playing) unless @final
      when "finish" then return @final && recover(last, :paused)
      when "forward"
        return recover(last, :paused) if @cursor == last

        recover(@cursor + 1, :paused)
      when "back" then recover([@cursor - 1, 0].max, :paused)
      when "stop" then recover(0, :paused)
      when "restore" then recover(@cursor, :paused)
      when "seek" then recover(value, :paused) if value.between?(0, last)
      when "pause"
        @mode = :paused
        publish(PAUSED)
      when "speed"
        @speed = value
        publish(playback_status)
      end
      false
    end

    def recover(index, mode)
      @mode = :recovering
      publish(RECOVERING)
      restore_checkpoint(@checkpoints.fetch(index))
      @cursor = index
      @mode = mode
      publish(playback_status)
      true
    rescue => error
      raise if @commands.closed?

      warn "Story Player recovery failed (#{error.class})"
      @mode = :paused
      publish("Could not restore this step. Try again, or return to the demo page.")
      false
    end

    def restore_checkpoint(checkpoint)
      @page.goto(checkpoint.url, waitUntil: "domcontentloaded") if @page.url != checkpoint.url
      checkpoint.restore&.call
      if @page.url != checkpoint.url || !@bridge.evaluate("([x, y]) => { window.scrollTo(x, y); return true; }", arg: checkpoint.scroll)
        raise Error, "The checkpoint page did not finish restoring"
      end
    end

    def playback_status
      return FINAL if @final && @cursor == @checkpoints.length - 1

      (@mode == :playing) ? "Playing" : PAUSED
    end

    def publish(status)
      @revision += 1
      count = @checkpoints.length
      @view = {
        title: @title, label: @cursor && @checkpoints.fetch(@cursor).label, cursor: @cursor || -1, count:,
        total: @final ? count : [count + 1, @expected_total.to_i].max, final: @final,
        mode: @mode.to_s, speed: @speed, status:, gate: @gate, revision: @revision,
        outcome: @outcome, playlist: @playlist, history: !!@history
      }.freeze
      @bridge.evaluate('(view) => window[Symbol.for("demoStage.player")]?.render(view)', arg: @view)
    end

    def now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end
