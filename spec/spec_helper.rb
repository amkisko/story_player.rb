# frozen_string_literal: true

if Gem.loaded_specs.key?("polyrun") && (ENV["POLYRUN_FAILURE_FRAGMENTS"] || ENV["POLYRUN_COVERAGE"])
  require "polyrun/rspec_support"

  Polyrun::RSpecSupport.install_failure_fragments!
  if Polyrun::Coverage::Collector.polyrun_coverage_env_enabled?
    Polyrun::Coverage::Collector.start!(root: File.expand_path("..", __dir__), track_files: "lib/**/*.rb")
  end
end
