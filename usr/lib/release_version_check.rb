# frozen_string_literal: true

require "json"
require "net/http"
require "shellwords"
require "uri"

module ReleaseVersionCheck
  YELLOW = "\033[1;33m"
  RED = "\033[1;31m"
  NC = "\033[0m"

  module_function

  # origin may have several push URLs; fetch URL is the GitHub-facing check.
  def ls_remote_has_tag?(output, version)
    needle = "refs/tags/#{version}"
    output.to_s.each_line.any? do |line|
      ref = line.split("\t", 2).last&.strip
      ref == needle || ref == "#{needle}^{}"
    end
  end

  def remote_has_tag?(version, remote: "origin")
    command = "git ls-remote --tags #{Shellwords.escape(remote)} #{Shellwords.escape("refs/tags/#{version}")}"
    output = `#{command} 2>/dev/null`
    return false unless $?.success?

    ls_remote_has_tag?(output, version)
  end

  def continue_after_tag_push?(push_ok:, remote_tag_present:)
    push_ok || remote_tag_present
  end

  def github_release_exists?(version)
    system("gh", "release", "view", version.to_s, out: File::NULL, err: File::NULL)
  end

  def warn_if_already_released(version:, package_name:, registry: :rubygems)
    warnings = []
    existing_tags = existing_git_tags(version)
    warnings << "git tag exists (#{existing_tags.join(", ")})" unless existing_tags.empty?
    warnings << "#{registry_label(registry)} has version #{version}" if registry_version_exists?(version, package_name, registry)

    return if warnings.empty?

    puts "#{YELLOW}Warning: version #{version} may already be released (#{warnings.join("; ")}).#{NC}"
  end

  # Fail unless CHANGELOG.md has a release heading for this version.
  # Accepts Keep a Changelog and plain forms:
  #   ## 1.2.3
  #   ## 1.2.3 (2026-10-27)
  #   ## [1.2.3]
  #   ## [1.2.3] - 2026-10-27
  # Rejects Unreleased headings, including "## 1.2.3 (Unreleased)".
  def require_changelog_version!(version:, path: "CHANGELOG.md")
    unless File.file?(path)
      abort "#{RED}release requires #{path} with a ## #{version} heading#{NC}"
    end
    unless changelog_includes_version?(version, path: path)
      abort "#{RED}release requires #{path} to include a version heading for #{version} " \
            "(e.g. ## #{version} or ## [#{version}])#{NC}"
    end
  end

  # Body under the version heading until the next ## heading (heading omitted).
  def changelog_notes_for(version, path: "CHANGELOG.md")
    return nil unless File.file?(path)

    collecting = false
    body = +""
    File.foreach(path, encoding: "UTF-8") do |line|
      if collecting
        break if line.start_with?("## ")

        body << line
        next
      end

      collecting = true if changelog_line_has_version?(line, version)
    end
    return nil unless collecting

    notes = body.strip
    notes.empty? ? nil : "#{notes}\n"
  end

  def require_changelog_notes!(version:, path: "CHANGELOG.md")
    require_changelog_version!(version: version, path: path)
    notes = changelog_notes_for(version, path: path)
    return notes.strip if notes

    abort "#{RED}release requires #{path} notes under ## #{version} " \
          "(non-empty body before the next ## heading)#{NC}"
  end

  # Frozen CI installs fail when a path gemspec version drifts ahead of appraisal locks.
  def require_path_gem_lock_versions!(version:, package_name:, lockfiles:)
    needle = "#{package_name} (#{version})"
    stale = Array(lockfiles).select do |path|
      !File.file?(path) || !File.read(path).include?(needle)
    end
    return if stale.empty?

    abort "#{RED}release requires path gem #{needle} in: #{stale.join(", ")}. " \
          "Run bundle install for each appraisal Ruby and commit the lockfiles.#{NC}"
  end

  def changelog_includes_version?(version, path: "CHANGELOG.md")
    return false unless File.file?(path)

    File.foreach(path, encoding: "UTF-8") do |line|
      next if line.match?(/Unreleased/i)
      return true if changelog_line_has_version?(line, version)
    end
    false
  end

  def changelog_line_has_version?(line, version)
    return false if line.match?(/Unreleased/i)

    rest = line[/^\#\#\s+(.*)/, 1]
    return false unless rest

    rest = rest.strip
    if rest.start_with?("[")
      candidate = rest[/\A\[([^\]]+)\]/, 1]
      candidate == version
    else
      rest == version || rest.start_with?("#{version} ", "#{version}(")
    end
  end

  def existing_git_tags(version)
    [version, "v#{version}"].select do |tag|
      system("git", "rev-parse", "--verify", "refs/tags/#{tag}", out: File::NULL, err: File::NULL)
    end
  end

  def registry_version_exists?(version, package_name, registry)
    case registry
    when :rubygems then rubygems_version_exists?(version, package_name)
    when :hex then hex_version_exists?(version, package_name)
    when :crates_io then crates_io_version_exists?(version, package_name)
    else false
    end
  end

  def registry_label(registry)
    case registry
    when :rubygems then "RubyGems"
    when :hex then "Hex"
    when :crates_io then "crates.io"
    else registry.to_s
    end
  end

  def rubygems_version_exists?(version, gem_name)
    response = http_get("https://rubygems.org/api/v1/versions/#{gem_name}.json")
    return false unless response

    JSON.parse(response).any? { |entry| entry["number"] == version }
  rescue JSON::ParserError
    false
  end

  def hex_version_exists?(version, package_name)
    !http_get("https://hex.pm/api/packages/#{package_name}/releases/#{version}").nil?
  end

  def crates_io_version_exists?(version, crate_name)
    !http_get("https://crates.io/api/v1/crates/#{crate_name}/#{version}").nil?
  end

  def http_get(url)
    uri = URI(url)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 5, read_timeout: 5) do |http|
      request = Net::HTTP::Get.new(uri)
      request["User-Agent"] = "release-version-check"
      http.request(request)
    end

    response.body if response.is_a?(Net::HTTPSuccess)
  rescue
    nil
  end
end
