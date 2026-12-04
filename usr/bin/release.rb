#!/usr/bin/env ruby
# frozen_string_literal: true

require "fileutils"
require "rbconfig"
require_relative "../../lib/story_player/version"
require_relative "../lib/release_version_check"

APPRAISAL_GEMFILES = %w[ruby32 ruby33 ruby34 ruby40].freeze

def execute_command(command)
  green = "\033[0;32m"
  red = "\033[1;31m"
  nc = "\033[0m"

  puts "#{green}#{command}#{nc}"
  shell_command = command.include?("|") ? "set -o pipefail; #{command}" : command
  unless system("bash", "-c", shell_command)
    puts "#{red}Command failed: #{command}#{nc}"
    exit 1
  end
end

def appraisal_for_ruby(ruby_version = RUBY_VERSION)
  "ruby#{ruby_version.split(".").values_at(0, 1).join}"
end

root_dir = File.expand_path("../..", __dir__)
ruby = RbConfig.ruby
version = StoryPlayer::VERSION
appraisal = appraisal_for_ruby
abort "No Appraisal gemfile for Ruby #{RUBY_VERSION} (expected one of #{APPRAISAL_GEMFILES.join(", ")})" unless APPRAISAL_GEMFILES.include?(appraisal)
gemfile_path = "gemfiles/#{appraisal}.gemfile"

# rubocop:disable ThreadSafety/DirChdir -- release script must run from repo root regardless of caller cwd
Dir.chdir(root_dir) do
  FileUtils.mkdir_p("tmp")

  execute_command("bundle install")
  execute_command("bundle exec appraisal generate")
  # Appraisal gemfiles pin distinct MRI lines; install only the one for this interpreter.
  # The CI matrix covers the other Rubies before cut.
  execute_command("BUNDLE_GEMFILE=#{gemfile_path} bundle install")
  ReleaseVersionCheck.require_path_gem_lock_versions!(
    version: version,
    package_name: "story_player",
    lockfiles: APPRAISAL_GEMFILES.map { |name| "gemfiles/#{name}.gemfile.lock" } + ["Gemfile.lock"]
  )
  execute_command("make browser-install")
  execute_command("bundle exec rubocop -a 2>&1 | tee tmp/rubocop.log")
  execute_command("#{ruby} usr/scripts/check-package.rb 2>&1 | tee tmp/package.log")
  execute_command("make audit 2>&1 | tee tmp/audit.log")

  execute_command(
    "BUNDLE_GEMFILE=#{gemfile_path} bash -c '" \
    "if bundle info polyrun >/dev/null 2>&1; then " \
    "bundle exec polyrun parallel-rspec --merge-failures; " \
    "else bundle exec rspec spec; fi' 2>&1 | tee tmp/rspec-#{appraisal}.log"
  )

  puts "Tests passed. Checking git status..."

  git_status = `git status --porcelain --untracked-files=all 2>/dev/null`.strip
  unless git_status.empty?
    puts "\033[1;31mgit working directory not clean, please commit your changes first \033[0m"
    puts "\033[1;33mNote: rubocop -a may have modified files. Review and commit changes before releasing.\033[0m"
    exit 1
  end

  gemspec = "story_player.gemspec"
  gem_name = "story_player"
  gem_file = "#{gem_name}-#{version}.gem"

  changelog_notes = ReleaseVersionCheck.require_changelog_notes!(version: version)
  ReleaseVersionCheck.warn_if_already_released(version: version, package_name: gem_name, registry: :rubygems)

  execute_command("gem build #{gemspec}")

  puts "Ready to release #{gem_file}"
  print "Continue? [Y/n] "
  answer = $stdin.gets.to_s.chomp
  unless answer.empty? || answer.casecmp?("y")
    puts "Exiting"
    exit 1
  end

  notes_path = File.join("tmp", "gh-release-#{version}.md")
  File.write(notes_path, "#{changelog_notes}\n")

  execute_command("gem push #{gem_file}")

  if system("git", "rev-parse", "--verify", "refs/tags/#{version}", out: File::NULL, err: File::NULL)
    puts "git tag #{version} already exists"
  else
    execute_command("git tag #{version}")
  end

  push_command = "git push origin HEAD \"refs/tags/#{version}\""
  puts "\033[0;32m#{push_command}\033[0m"
  push_ok = system("bash", "-c", push_command)
  remote_tag_present = ReleaseVersionCheck.remote_has_tag?(version)
  unless ReleaseVersionCheck.continue_after_tag_push?(push_ok: push_ok, remote_tag_present: remote_tag_present)
    puts "\033[1;31mCommand failed: #{push_command}\033[0m"
    puts "\033[1;31mGitHub-facing tag #{version} is missing on origin fetch remote\033[0m"
    exit 1
  end
  unless push_ok
    puts "\033[1;33mgit push reported failure; tag #{version} is present on the GitHub-facing remote, continuing to gh release\033[0m"
  end

  if ReleaseVersionCheck.github_release_exists?(version)
    puts "GitHub release #{version} already exists"
  else
    execute_command("gh release create #{version} --title #{version} --notes-file #{notes_path}")
  end
end
# rubocop:enable ThreadSafety/DirChdir
