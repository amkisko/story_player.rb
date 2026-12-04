# frozen_string_literal: true

require "cgi"
require "tempfile"
require "uri"

module StoryPlayer
  class History
    def self.write(root, title: nil)
      entries = Recording.history(root, title:)
      raise Error, "No story recordings are available" if entries.empty?

      filename = title ? "history-#{Recording.key(title)}.html" : "history.html"
      path = File.expand_path(filename, root)
      rows = entries.map do |entry|
        <<~HTML
          <li><a href="#{CGI.escapeURIComponent(entry.fetch("id"))}/index.html">#{CGI.escapeHTML(entry.fetch("chapter"))}</a>
          <span>#{CGI.escapeHTML(entry.fetch("outcome").capitalize)}</span>
          <time>#{CGI.escapeHTML(entry.fetch("recordedAt"))}</time></li>
        HTML
      end.join
      Tempfile.create(".history-", root) do |file|
        file.write(<<~HTML)
          <!doctype html><html lang="en"><meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <title>Story Player · Run history</title>
          <style>
            :root{color-scheme:light dark}
            body{max-width:48rem;margin:2rem auto;padding:0 1rem;font:1rem/1.45 system-ui}
            ul{list-style:none;padding:0}
            li{display:flex;gap:.5rem 1rem;flex-wrap:wrap;padding:.75rem 0;border-bottom:1px solid GrayText}
            a{flex:1 1 12rem;overflow-wrap:anywhere}
            time{font-variant-numeric:tabular-nums}
            :focus-visible{outline:2px solid Highlight;outline-offset:3px}
          </style><h1>Run history</h1><ul>#{rows}</ul>
        HTML
        file.close
        File.rename(file.path, path)
      end
      path
    end

    def self.open(page, root, title:)
      path = write(root, title:)
      browser = page.context.browser
      tab = browser ? browser.new_page : page.context.new_page
      path = "/#{path}" unless path.start_with?("/")
      tab.goto("file://#{URI::DEFAULT_PARSER.escape(path, /[^A-Za-z0-9._~\/:-]/)}")
    end
  end
end
