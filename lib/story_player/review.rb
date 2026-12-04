# frozen_string_literal: true

module StoryPlayer
  module Review
    def reviewable?
      !@page.closed? && @bridge.trusted_page?
    end

    def review(outcome, playlist:, history:)
      return if @page.closed?

      @outcome = outcome.to_s
      @playlist = playlist
      @history = history
      @gate += 1
      @mode = :review
      start
      publish(review_message)

      until @commands.closed?
        gate, command, value = @commands.pop(timeout: @idle_timeout)
        break unless command
        next unless gate == @gate

        case command
        when "close-story" then break
        when "select-story" then return value
        when "history" then show_history
        end
      end
      nil
    end

    private

    def review_message
      if @outcome == "failed"
        "Failure details appear on exit."
      else
        "Inspect the page or leave a note."
      end
    end

    def review_command?(operation, value)
      case operation
      when "close-story" then true
      when "history" then !!@history
      when "select-story" then @playlist && value.is_a?(Integer) && value.between?(0, @playlist.fetch("titles").length - 1)
      else false
      end
    end

    def show_history
      @history.call
    rescue
      publish("Could not open run history. Try again.")
    end
  end
end
