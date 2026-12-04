# frozen_string_literal: true

require "story_player/integration"

module StoryPlayer
  module Polyrun
    def self.install!(group, title:, page: nil, **options)
      unless group.respond_to?(:around)
        raise Error, "StoryPlayer::Polyrun requires Polyrun Quick around hooks (Polyrun >= 3)"
      end

      group.around do |example|
        extend Integration

        source = page ? -> { instance_exec(&page) } : -> { self.page }
        with_demo_stage(title:, page: source, **options) do
          example.call
          true
        end
      end
    end
  end
end
