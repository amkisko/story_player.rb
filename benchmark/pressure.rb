# frozen_string_literal: true

require "json"
require "fileutils"
require "tmpdir"

STAGES = %i[record history save_note list_notes].freeze

def percentile(samples)
  samples.sort.fetch((samples.size * 0.95).ceil - 1)
end

def report(stages, start_clock, start_cpu)
  {
    p95_us: stages.transform_values { |samples| percentile(samples).round },
    wall_ms: ((clock - start_clock) / 1000.0).round(2),
    cpu_ms: ((cpu - start_cpu) * 1000).round(2)
  }
end

def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC, :microsecond)
def cpu = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)

def measure(samples)
  start = clock
  result = yield
  samples << clock - start
  result
end

if ARGV == ["--self-test"]
  expected = STAGES.zip([19, 38, 57, 76]).to_h
  artificial = expected.transform_values { |p95| (1..20).map { |step| step * p95 / 19 } }
  measured = report(artificial, clock - 100_000, cpu)
  abort "Stage and aggregate meters disagree: #{measured}" unless measured.fetch(:p95_us) == expected &&
    measured.fetch(:wall_ms).between?(100, 110)
  puts JSON.generate(measured)
  exit
end

require "story_player"

load_size = Integer(ARGV.fetch(0))
abort "Use a positive load" unless load_size.positive?
samples = STAGES.to_h { |stage| [stage, []] }
page = Object.new
def page.screenshot(path:) = File.binwrite(path, "synthetic frame")
start_clock = clock
start_cpu = cpu

Dir.mktmpdir("story-player-pressure-") do |root|
  recordings = File.join(root, "recordings")
  notes = StoryPlayer::NoteStore.new(root: File.join(root, "notes"), title: "Pressure")
  location = "/review"
  load_size.times do |index|
    measure(samples.fetch(:record)) do
      recording = StoryPlayer::Recording.new(page:, title: "Story #{index % 10}", root: recordings)
      12.times { |frame| recording.checkpoint("Step #{frame} on the test fixture") }
      recording.finish
    end
    measure(samples.fetch(:save_note)) do
      notes.save({"comment" => "Comment #{index}"}, page: location)
    end
  end
  12.times do
    measure(samples.fetch(:history)) { StoryPlayer::History.write(recordings) }
    found = measure(samples.fetch(:list_notes)) { notes.list(page: location) }
    abort "Lost notes" unless found.size == load_size
  end
  metrics = report(samples, start_clock, start_cpu)
  files = Dir.glob("**/*", base: root).map { |path| File.join(root, path) }.select { |path| File.file?(path) }
  archive = StoryPlayer::Recording.history(recordings)
  abort "Lost recordings" unless archive.size == load_size
  puts JSON.generate(metrics.merge(
    load: load_size, stored_bytes: files.sum { |path| File.size(path) }
  ))
end
