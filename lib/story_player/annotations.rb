# frozen_string_literal: true

module StoryPlayer
  class Annotations
    def initialize(page:, title:, notes_root: "tmp/demo-stage/annotations", allowed_origins: [],
      surface_attribute: nil, surfaces: [], anchor_attribute: nil)
      @bridge = Bridge.new(page, allowed_origins:)
      @store = NoteStore.new(root: notes_root, title:)
      @title = title.to_s
      @surfaces = surfaces
      @surface_attribute = checked_attribute(surface_attribute)
      @anchor_attribute = checked_attribute(anchor_attribute)
    end

    def start
      styles = File.read(File.join(ASSETS, "annotations.css"))
      overlay = File.read(File.join(ASSETS, "annotations.js"))
      picker = File.read(File.join(ASSETS, "element_picker.js"))
      accessibility = File.read(File.join(ASSETS, "accessibility_path.js"))
      options = {chapter: @title, surfaceAttribute: @surface_attribute, anchorAttribute: @anchor_attribute}
      @bridge.start("void (#{overlay})(call, #{styles.to_json}, #{picker}, #{accessibility}, #{options.to_json});",
        cleanup: 'window[Symbol.for("demoStage.annotations")]?.()', &method(:annotate))
    end

    def close
      @bridge.close
    end

    private

    def checked_attribute(value)
      return value if value.nil? || value.match?(/\Adata-[a-z0-9-]+\z/)

      raise ArgumentError, "Expected a data attribute name"
    end

    def annotate(location, operation, payload)
      return true if operation == "active"

      path = location.path.empty? ? "/" : location.path
      raise ArgumentError, "The annotation page changed" unless payload.is_a?(Hash) && payload["page"] == path

      surface = payload["surface"]
      raise ArgumentError, "Unknown annotation view" unless surface.nil? || @surfaces.include?(surface)

      origin = location.origin unless location.origin == @bridge.primary_origin
      case operation
      when "list" then @store.list(page: path, surface:, origin:)
      when "save" then @store.save(payload, page: path, surface:, origin:)
      else raise ArgumentError, "Unknown annotation action"
      end
    end
  end
end
