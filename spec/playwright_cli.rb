# frozen_string_literal: true

module StoryPlayer
  module Spec
    module_function

    def playwright_cli
      configured = ENV["PLAYWRIGHT_CLI"].to_s.strip
      return configured unless configured.empty?

      File.join(File.expand_path("..", __dir__), "node_modules/.bin/playwright").then do |path|
        return path if File.executable?(path)
      end
      raise Errno::ENOENT, "Set PLAYWRIGHT_CLI to the Playwright executable matching playwright-ruby-client"
    end
  end
end
