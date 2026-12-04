# frozen_string_literal: true

require "capybara"
require "story_player"

module StoryPlayer
  module Capybara
    module Actions
      %i[visit click_button click_link click_on fill_in].each do |action|
        define_method(action) do |*arguments, **keywords, &block|
          result = super(*arguments, **keywords, &block)
          run = Thread.current[:story_player_run]
          run&.capybara_action(self, action, arguments.first || keywords[:id])
          result
        end
      end
    end

    def self.install!
      ::Capybara::Session.prepend(Actions)
    end
  end
end
