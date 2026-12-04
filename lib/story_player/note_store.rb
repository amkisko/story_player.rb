# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "securerandom"
require "tempfile"
require "time"
require "yaml"

module StoryPlayer
  class NoteStore
    ANCHOR_STRATEGIES = %w[identifier semantic position].freeze
    ANCHOR_HINTS = %w[name native duplicate identifier hidden].freeze

    def initialize(root:, title:)
      @title = title.to_s
      slug = @title.gsub(/[^a-z0-9-]/i, "-")[0, 60]
      @directory = File.join(root, "#{slug}-#{digest(@title)}")
    end

    def list(page:, surface: nil, origin: nil)
      base = directory(page, surface, origin)
      Dir.glob("*.md", base:).reverse_each.filter_map do |name|
        file = File.join(base, name)
        header, comment = File.read(file).delete_prefix("---\n").split("\n---\n", 2)
        next unless comment

        fields = header.start_with?("{") ? JSON.parse(header) : YAML.safe_load(header)
        next unless fields.is_a?(Hash) && fields["created_at"].is_a?(String)

        fields.slice("created_at", "element").merge("comment" => comment.delete_prefix("\n").delete_suffix("\n"))
      rescue JSON::ParserError, Psych::Exception, Errno::ENOENT, Errno::EISDIR, ArgumentError
        next
      end
    end

    def save(payload, page:, surface: nil, origin: nil)
      comment = payload["comment"]
      raise ArgumentError, "Invalid comment" unless valid_text?(comment, 10_000)

      now = Time.now.utc
      metadata = {
        "page" => page, "surface" => surface, "origin" => origin,
        "created_at" => now.iso8601(6), "demo" => @title
      }.compact
      metadata["element"] = element_reference(payload["element"]) unless payload["element"].nil?

      destination = directory(page, surface, origin)
      FileUtils.mkdir_p(destination, mode: 0o700)
      filename = "#{now.strftime("%Y%m%dT%H%M%S%6NZ")}-#{SecureRandom.hex(6)}.md"
      Tempfile.create(".annotation", destination) do |file|
        file.write("---\n#{JSON.generate(metadata)}\n---\n\n#{comment}\n")
        file.close
        File.rename(file.path, File.join(destination, filename))
      end
      true
    end

    private

    def directory(page, surface, origin)
      File.join(@directory, digest([origin, [page, surface].join("\n")].compact.join("\n")))
    end

    def digest(value)
      Digest::SHA256.hexdigest(value)[0, 16]
    end

    def valid_text?(value, limit)
      value.is_a?(String) && value.length <= limit && !value.strip.empty?
    end

    def element_reference(element)
      raise ArgumentError, "Invalid element" unless element.is_a?(Hash)

      reference = element.slice("label", "selector")
      unless valid_text?(reference["label"], 160) && valid_text?(reference["selector"], 2048)
        raise ArgumentError, "Invalid element"
      end

      reference["accessibility"] = accessibility_reference(element["accessibility"]) if element.key?("accessibility")

      %w[x y].each do |axis|
        next unless element.key?(axis)

        value = element[axis]
        raise ArgumentError, "Invalid position" unless value.is_a?(Numeric) && value.between?(0, 1)

        reference[axis] = value.to_f
      end
      reference
    end

    def accessibility_reference(anchor)
      raise ArgumentError, "Invalid accessibility path" unless anchor.is_a?(Hash)

      path = anchor["path"]
      hints = anchor["hints"]
      strategy = anchor["strategy"]
      unless path.is_a?(Array) && path.length.between?(1, 8) &&
          hints.is_a?(Array) && hints.length <= ANCHOR_HINTS.length && (hints - ANCHOR_HINTS).empty? &&
          ANCHOR_STRATEGIES.include?(strategy)
        raise ArgumentError, "Invalid accessibility path"
      end

      reference = {"path" => path.map { |segment| accessibility_segment(segment) }, "strategy" => strategy, "hints" => hints.uniq}
      if strategy == "position"
        key = anchor["key"]
        raise ArgumentError, "Invalid position key" unless key.is_a?(String) && key.match?(/\A[a-f0-9]{24}\z/)

        reference["key"] = key
      end
      reference
    end

    def accessibility_segment(segment)
      unless segment.is_a?(Hash) && segment["role"].is_a?(String) && segment["role"].match?(/\A[a-z][a-z0-9-]{0,63}\z/) &&
          segment["name"].is_a?(String) && segment["name"].length <= 160
        raise ArgumentError, "Invalid accessibility path segment"
      end

      segment.slice("role", "name")
    end
  end
end
