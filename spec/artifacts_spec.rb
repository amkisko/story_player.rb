# frozen_string_literal: true

require "json"
require "story_player"
require "tmpdir"

RSpec.describe "Local review artifacts" do
  around do |example|
    Dir.mktmpdir do |root|
      @root = root
      example.run
    end
  end

  it "ignores a damaged recording and keeps the remaining history usable" do
    create_recording("Kept")
    create_recording("Damaged")
    damaged = StoryPlayer::Recording.latest(@root, title: "Damaged")
    File.binwrite(File.join(damaged, "manifest.json"), "{\"chapter\":\"\xff\"}")

    directory_manifest = File.join(create_recording("Incomplete"), "manifest.json")
    File.unlink(directory_manifest)
    Dir.mkdir(directory_manifest)

    expect(StoryPlayer::Recording.history(@root).map { |entry| entry.fetch("chapter") }).to eq(["Kept"])
  end

  it "plays the latest remaining recording when the last one has been removed" do
    original = create_recording("Kept")
    removed = create_recording("Kept")
    FileUtils.remove_entry(removed)

    expect(StoryPlayer::Recording.latest(@root)).to eq(original)
    expect(StoryPlayer::Recording.latest(@root, title: "Kept")).to eq(original)
  end

  it "does not reuse mutable annotation data across reads or across independent writers" do
    first = StoryPlayer::NoteStore.new(root: @root, title: "Review")
    second = StoryPlayer::NoteStore.new(root: @root, title: "Review")
    first.save({"comment" => "First"}, page: "/")
    first.list(page: "/").first.fetch("comment").replace("Edited without saving")
    second.save({"comment" => "Second"}, page: "/")
    expect(first.list(page: "/").map { |entry| entry.fetch("comment") }).to eq(%w[Second First])
  end

  it "reads complete note bodies including line breaks and literal separators" do
    store = StoryPlayer::NoteStore.new(root: @root, title: "Review")
    comment = "First\n\n---\n\nSecond\n"
    store.save({"comment" => comment}, page: "/")
    expect(store.list(page: "/").first.fetch("comment")).to eq(comment)
  end

  it "reads old YAML notes alongside notes from this version" do
    store = StoryPlayer::NoteStore.new(root: @root, title: "Review")
    store.save({"comment" => "New"}, page: "/")
    directory = File.dirname(Dir.glob(File.join(@root, "**", "*.md")).fetch(0))
    File.write(File.join(directory, "20000101.md"), <<~MARKDOWN)
      ---
      created_at: '2000-01-01T00:00:00Z'
      element:
        label: 'Save: café'
        selector: '#save'
      ---

      Old
    MARKDOWN
    expect(store.list(page: "/")).to match([
      a_hash_including("comment" => "New"),
      a_hash_including("comment" => "Old", "element" => {"label" => "Save: café", "selector" => "#save"})
    ])
  end

  it "keeps valid notes readable when another file has damaged text" do
    store = StoryPlayer::NoteStore.new(root: @root, title: "Review")
    store.save({"comment" => "Kept"}, page: "/")
    directory = File.dirname(Dir.glob(File.join(@root, "**", "*.md")).fetch(0))
    File.binwrite(File.join(directory, "20000101.md"), "---\n{\"created_at\":\"2000-01-01T00:00:00Z\"}\n---\n\n\xff\n")
    expect(store.list(page: "/").map { |note| note.fetch("comment") }).to eq(["Kept"])
  end

  it "keeps valid notes readable when a directory has a note extension" do
    store = StoryPlayer::NoteStore.new(root: @root, title: "Review")
    store.save({"comment" => "Kept"}, page: "/")
    directory = File.dirname(Dir.glob(File.join(@root, "**", "*.md")).fetch(0))
    Dir.mkdir(File.join(directory, "20000101.md"))

    expect(store.list(page: "/").map { |note| note.fetch("comment") }).to eq(["Kept"])
  end

  def create_recording(title)
    StoryPlayer::Recording.new(page: nil, title:, root: @root).finish
  end
end
