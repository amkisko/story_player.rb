# frozen_string_literal: true

require_relative "lib/story_player/version"

Gem::Specification.new do |spec|
  spec.name = "story_player"
  spec.version = StoryPlayer::VERSION
  spec.authors = ["Andrei Makarov"]
  spec.email = ["contact@kiskolabs.com"]

  spec.summary = "Interactive test playback and browser annotations"
  spec.description = "Play browser tests as interactive stories, annotate pages, and review recorded runs."
  spec.homepage = "https://github.com/amkisko/story_player.rb"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => "#{spec.homepage}/tree/main",
    "changelog_uri" => "#{spec.homepage}/blob/main/CHANGELOG.md",
    "bug_tracker_uri" => "#{spec.homepage}/issues",
    "documentation_uri" => "#{spec.homepage}#readme",
    "allowed_push_host" => "https://rubygems.org",
    "rubygems_mfa_required" => "true"
  }

  spec.require_paths = ["lib"]
  spec.bindir = "exe"
  spec.executables = ["story-player"]
  spec.extra_rdoc_files = %w[
    README.md
    CHANGELOG.md
    LICENSE
    CONTRIBUTING.md
    CODE_OF_CONDUCT.md
    SECURITY.md
    docs/host-integration.md
  ]
  spec.files = spec.extra_rdoc_files +
    %w[GOVERNANCE.md story_player.gemspec] +
    spec.executables.map { |name| File.join(spec.bindir, name) } +
    Dir.glob(["lib/**/*.rb", "lib/story_player/assets/*.{css,html,js}"], base: __dir__)

  spec.add_development_dependency "standard", "~> 1.52"
  spec.add_development_dependency "standard-custom", "~> 1.0"
  spec.add_development_dependency "standard-performance", "~> 1.8"
  spec.add_development_dependency "standard-rspec", "~> 0.3"
  spec.add_development_dependency "rubocop-rspec", "~> 3.8"
  spec.add_development_dependency "rubocop-thread_safety", "~> 0.7"
end
