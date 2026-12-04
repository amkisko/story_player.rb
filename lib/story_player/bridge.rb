# frozen_string_literal: true

require "json"
require "securerandom"
require "uri"

module StoryPlayer
  class Bridge
    attr_reader :primary_origin

    def self.location(url)
      uri = URI.parse(url)
      uri if uri.is_a?(URI::HTTP) && uri.host
    rescue URI::InvalidURIError
      nil
    end

    def self.playwright_error?(error)
      defined?(::Playwright::Error) && error.is_a?(::Playwright::Error)
    end

    def initialize(page, allowed_origins: [])
      @page = page
      @primary_origin = self.class.location(page.url)&.origin
      raise Error, "Open an HTTP or HTTPS page before starting the stage" unless @primary_origin

      @origins = [@primary_origin, *allowed_origins.map { |address| self.class.location(address)&.normalize&.origin }]
      raise ArgumentError, "Expected HTTP or HTTPS origins" if @origins.include?(nil)

      @origins.uniq!
      @name = "demoStage_#{SecureRandom.hex(12)}"
    end

    def start(bootstrap, cleanup:, &handler)
      @active = true
      @cleanup = cleanup
      @binding = @page.expose_binding(@name, ->(source, operation, argument = nil) do
        frame = source.fetch(:frame)
        location = self.class.location(frame.url)
        next false unless @active && frame.parent_frame.nil? && @origins.include?(location&.origin)

        handler.call(location, operation, argument)
      end)
      source = <<~JS
        (() => {
          if (window !== window.top || !#{@origins.to_json}.includes(location.origin)) return;
          const call = (...args) => window[#{@name.to_json}](...args);
          #{bootstrap}
        })();
      JS
      @script = @page.add_init_script(script: source)
      evaluate(source)
    end

    def trusted_page?
      allows?(@page.url)
    end

    def allows?(url)
      @origins.include?(self.class.location(url)&.origin)
    end

    def evaluate(source, **options)
      @page.evaluate(source, **options) if trusted_page? && !@page.closed?
    rescue => error
      return if recoverable_playwright_error?(error)

      raise
    end

    def close
      @active = false
      return if @page.closed?

      dispose(@script)
      dispose(@binding)
      evaluate(@cleanup) if @cleanup
    rescue => error
      return if self.class.playwright_error?(error) && @page.closed?

      raise
    end

    private

    def recoverable_playwright_error?(error)
      self.class.playwright_error?(error) &&
        (@page.closed? || error.message.match?(/Execution context was destroyed|Cannot find context with specified id/i))
    end

    # Playwright Ruby 1.65+ returns Disposable handles from expose_binding and
    # add_init_script. Older clients return a Proc or nil with no dispose API.
    def dispose(handle)
      handle.dispose if handle.respond_to?(:dispose)
    end
  end
end
