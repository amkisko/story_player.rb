# frozen_string_literal: true

require "json"
require "rbconfig"
require "rubygems/package"
require "time"
require "tmpdir"

MAX_GEM_BYTES = 48 * 1024
root = File.expand_path("../..", __dir__)
ruby = RbConfig.ruby

Dir.mktmpdir("story-player-package-") do |directory|
  path = File.join(directory, "story_player.gem")
  started_at = Time.now.utc.iso8601(6)
  start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  abort "Could not build the gem" unless system(ruby, "-S", "gem", "build", "story_player.gemspec", "--output", path, chdir: root)
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  sample = {
    started_at:, finished_at: Time.now.utc.iso8601(6), repository: ENV.fetch("GITHUB_REPOSITORY", "story_player"),
    run: ENV.fetch("GITHUB_RUN_ID", "local-#{Process.pid}-#{started_at}"), workflow: ENV.fetch("GITHUB_WORKFLOW", "Makefile"),
    job: ENV.fetch("GITHUB_JOB", "package"), step: "Build and test gem", runner: RUBY_PLATFORM, ruby: RUBY_VERSION
  }
  puts JSON.generate(**sample, metric: "gem_build_seconds", value: elapsed)
  size = File.size(path)
  puts JSON.generate(**sample, metric: "compressed_gem_bytes", value: size, limit: MAX_GEM_BYTES)
  abort "Gem exceeds the #{MAX_GEM_BYTES}-byte size limit" if size > MAX_GEM_BYTES

  spec = Gem::Package.new(path).spec
  abort "Optional adapters became runtime dependencies" unless spec.runtime_dependencies.empty?
  abort "Gem push host is not RubyGems" unless spec.metadata["allowed_push_host"] == "https://rubygems.org"
  abort "Gem license is missing" if spec.license.to_s.empty?
  abort "Gem homepage is missing" if spec.homepage.to_s.empty?
  gem_home = File.join(directory, "gems")
  env = {"GEM_HOME" => gem_home, "GEM_PATH" => gem_home, "BUNDLE_GEMFILE" => nil, "RUBYOPT" => nil}
  abort "Could not install the package" unless system(env, ruby, "-S", "gem", "install", "--local", "--no-document", path, chdir: directory)
  abort "The installed command did not run" unless system(env, ruby, File.join(gem_home, "bin/story-player"), "--help", chdir: directory)
  abort "The package cannot record and read history" unless system(env, ruby, "-e", <<~'RUBY', chdir: directory)
    require "fileutils"
    require "json"
    require "story_player"
    abort unless StoryPlayer::VERSION == Gem.loaded_specs.fetch("story_player").version.to_s
    class FrameSource
      attr_accessor :source
      def screenshot(path:) = FileUtils.copy_file(source, path)
    end
    page = FrameSource.new
    image = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOQSFgAAAGsARm0XquzAAAAAElFTkSuQmCC".unpack1("m0")
    File.binwrite("request.png", image)
    page.source = "request.png"
    StoryPlayer.run(page:, title: "Test", mode: :record) { |run| run.checkpoint("Step") }
    File.unlink(page.source)
    recordings = "tmp/demo-stage/recordings"
    abort unless StoryPlayer::Recording.history(recordings).first.fetch("chapter") == "Test"
    recording = StoryPlayer::Recording.latest(recordings, title: "Test")
    frame = JSON.parse(File.read(File.join(recording, "manifest.json"))).fetch("frames").first
    abort unless frame.fetch("label") == "Step" && File.binread(File.join(recording, frame.fetch("file"))) == image
    abort unless File.file?(StoryPlayer::History.write(recordings))
  RUBY
end
