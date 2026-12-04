# frozen_string_literal: true

require "story_player/integration"
require "rspec/core"

module StoryPlayer
  module RSpec
    def self.install!(filter = {demo: true}, automatic: false, page: nil, title: nil, options: nil, mode: -> { StoryPlayer.mode })
      ::RSpec.configure do |config|
        config.include Integration, filter

        config.prepend_after(:each, filter) do |example|
          outcome = if example.exception
            :failed
          elsif example.skipped? || example.pending?
            :skipped
          else
            :passed
          end
          story_player_complete!(outcome)
        end

        config.around(filter) do |example|
          if (active_mode = mode.call)
            name = title ? title.call(example) : example.full_description
            settings = options ? options.call(example) : {}
            source = page ? -> { instance_exec(&page) } : -> { self.page }
            with_demo_stage(title: name, page: source, automatic:, mode: active_mode, **settings) do
              example.run
              example.exception.nil?
            end
          else
            example.run
          end
        end
      end
    end
  end
end
