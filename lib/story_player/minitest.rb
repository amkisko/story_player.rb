# frozen_string_literal: true

require "story_player/integration"
require "minitest/test"

module StoryPlayer
  module Minitest
    include Integration

    def self.included(base)
      base.prepend(Lifecycle)
    end

    module Lifecycle
      def before_teardown
        outcome = if skipped?
          :skipped
        else
          passed? ? :passed : :failed
        end
        story_player_complete!(outcome)
        super
      end

      def run
        return super unless StoryPlayer.mode

        result = nil
        with_demo_stage(title: "#{self.class}##{name}", page: -> { demo_stage_page }, **demo_stage_options) do
          result = super
          result.passed?
        end
        result
      end
    end

    def demo_stage_page
      page
    end

    def demo_stage_options
      {}
    end
  end
end
