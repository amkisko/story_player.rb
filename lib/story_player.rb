# frozen_string_literal: true

require "story_player/version"

module StoryPlayer
  class Error < StandardError; end

  ASSETS = File.join(__dir__, "story_player/assets").freeze

  autoload :Bridge, "story_player/bridge"
  autoload :Annotations, "story_player/annotations"
  autoload :NoteStore, "story_player/note_store"
  autoload :Session, "story_player/session"
  autoload :Recording, "story_player/recording"
  autoload :Playlist, "story_player/playlist"
  autoload :History, "story_player/history"
  autoload :Run, "story_player/run"

  def self.mode
    case ENV["DEMO_STAGE_MODE"]
    when "live" then :live
    when "record" then :record
    end
  end

  def self.run(page:, title:, mode: self.mode, **options)
    stage = Run.new(page:, title:, mode:, **options)
    result = begin
      yield stage
    rescue
      stage.complete(:failed)
      raise
    end
    stage.complete(:passed)
    result
  ensure
    stage&.close
  end

  def self.with_annotations(page:, title:, **options)
    annotations = Annotations.new(page: playwright_page(page), title:, **options)
    annotations.start
    yield annotations
  ensure
    annotations&.close
  end

  def self.playwright_page(page, required: true)
    return page if page.respond_to?(:expose_binding)
    if page.respond_to?(:driver) && page.driver.respond_to?(:with_playwright_page)
      return page.driver.with_playwright_page { |browser_page| browser_page }
    end

    if required
      raise Error, "Live demos need a Playwright page or a Capybara session using capybara-playwright-driver"
    end
  end
end
