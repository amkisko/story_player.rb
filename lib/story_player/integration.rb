# frozen_string_literal: true

require "story_player"

module StoryPlayer
  module Integration
    def demo_checkpoint!(label, **options)
      Thread.current[:story_player_run]&.checkpoint(label, **options)
    end

    def story_player_complete!(outcome)
      Thread.current[:story_player_run]&.complete(outcome)
    end

    def with_demo_stage(title:, page: -> { self.page }, automatic: false, mode: StoryPlayer.mode, **options)
      return yield unless mode

      if automatic
        require "story_player/capybara"
        Capybara.install!
      end
      previous = Thread.current[:story_player_run]
      stage = Run.new(page:, title:, mode:, automatic:, **options)
      begin
        Thread.current[:story_player_run] = stage
        yielded = begin
          yield stage
        rescue
          stage.complete(:failed)
          raise
        end
        stage.complete((yielded == false) ? :failed : :passed)
        yielded
      ensure
        Thread.current[:story_player_run] = previous
        stage.close
      end
    end
  end
end
