# frozen_string_literal: true

module StoryPlayer
  class Run
    def initialize(page:, title:, mode:, recordings_root: ENV.fetch("DEMO_STAGE_RECORDINGS", "tmp/demo-stage/recordings"),
      automatic: false, explicit: false, inspect_results: true, history: ENV["DEMO_STAGE_HISTORY"] != "0", **options)
      @page = page
      @title = ENV.fetch("DEMO_STAGE_TITLE", title)
      @mode = mode
      @recordings_root = recordings_root
      @options = options
      @automatic = automatic
      @explicit = explicit
      @inspect_results = inspect_results
      @history = history
    end

    def checkpoint(label, **options)
      case @mode
      when :record then recording(resolve_page).checkpoint(label, **options)
      when :live then live_session.checkpoint(label, **options)
      end
    end

    def complete(outcome)
      return if @completed || !@mode

      @completed = true
      if @mode == :live
        complete_live(outcome)
      else
        capture_failure if outcome == :failed && @recording
        recording(nil).finish(outcome:)
      end
    rescue => error
      raise unless outcome == :failed

      warn "Story Player could not finish reporting the failed run (#{error.class})"
    end

    def close
      @session&.close
    ensure
      @recording&.close
    end

    def capybara_action(session, action, target)
      return unless !@completed && @automatic && !(@explicit && @mode == :live) && resolve_page.equal?(session)

      target = target.to_s.split(/[?#]/, 2).first if action == :visit
      label = [action.to_s.tr("_", " ").capitalize, target].compact.join(" ")
      checkpoint(label)
    end

    private

    def complete_live(outcome)
      selection = Playlist::Selection.current
      session = review_session(outcome)
      if session&.reviewable? && @history
        capture_history(outcome.to_s.capitalize, wait_for_load: false)
      end
      archive = publish_history(outcome)
      opener = -> { History.open(@browser, @recordings_root, title: @title) } if archive
      index = session&.review(outcome, playlist: selection&.view, history: opener) if @inspect_results || selection
      selection&.finish(outcome, index) if session
    end

    def review_session(outcome)
      return @session if @session

      browser = StoryPlayer.playwright_page(resolve_page, required: false)
      live_session(browser) if browser && !browser.closed? && Bridge.location(browser.url)
    rescue => error
      raise unless outcome == :failed

      warn "Story Player could not open the failed run for review (#{error.class})"
      nil
    end

    def live_session(browser = nil)
      return @session if @session

      @browser = browser || StoryPlayer.playwright_page(resolve_page)
      capture = method(:capture_history) if @history
      @session = Session.new(page: @browser, title: @title, capture:, **@options)
    end

    def capture_history(label, wait_for_load: true)
      recording(@browser).checkpoint(label, wait_for_load:, timeout: 3000)
    rescue => error
      raise unless error.is_a?(SystemCallError) || error.is_a?(Error) || Bridge.playwright_error?(error)

      warn "Story Player could not capture this view (#{error.class})"
    end

    def publish_history(outcome)
      recording(@browser).finish(outcome:) if @history
    rescue SystemCallError => error
      warn "Story Player could not save this recording (#{error.class})"
      nil
    end

    def capture_failure
      @recording.checkpoint("Failed", wait_for_load: false, timeout: 3000)
    rescue => error
      warn "Story Player could not capture the failed view (#{error.class})"
    end

    def recording(page)
      @recording ||= Recording.new(page:, title: @title, root: @recordings_root)
    end

    def resolve_page
      @page.respond_to?(:call) ? @page.call : @page
    end
  end
end
