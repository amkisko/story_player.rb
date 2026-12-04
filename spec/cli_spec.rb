# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tmpdir"

RSpec.describe "story-player command runner" do
  let(:executable) { File.expand_path("../exe/story-player", __dir__) }

  it "passes arguments and the story title to an external command and keeps its exit status" do
    source = 'puts ENV.fetch("DEMO_STAGE_TITLE"), *ARGV; exit 23'
    output, status = Open3.capture2e(RbConfig.ruby, executable, "run", "Review", "--",
      RbConfig.ruby, "-e", source, "--", "two words", "a;b")

    expect([status.exitstatus, output.lines.map(&:chomp)]).to eq([23, ["Review", "two words", "a;b"]])
  end

  it "reports a missing command with a process-launch failure status" do
    Dir.mktmpdir do |directory|
      missing = File.join(directory, "missing-command")
      output, status = Open3.capture2e(RbConfig.ruby, executable, "record", "Review", "--", missing)

      expect(status.exitstatus).to eq(127), output
      expect(output.lines.map(&:chomp)).to eq(["Command not found: #{missing}"])
    end
  end
end
