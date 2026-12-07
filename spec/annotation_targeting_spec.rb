# frozen_string_literal: true

require "story_player"
require "playwright"
require "tmpdir"
require "yaml"
require_relative "playwright_cli"

RSpec.describe StoryPlayer::Annotations do
  let(:resources) { {} }
  let(:markup) do
    <<~HTML
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <main>
        <section aria-labelledby="billing-title">
          <h2 id="billing-title">Billing</h2>
          <button aria-labelledby="save-label"><svg aria-hidden="true"></svg></button>
        </section>
        <section aria-label="Shipping"><button>Save</button></section>
        <button data-fixture="icon"><svg aria-hidden="true"></svg></button>
        <button>Remove</button><button>Remove</button>
        <span id="save-label" hidden>Save</span>
        <button id="legacy">Existing action</button>
      </main>
    HTML
  end

  around do |example|
    Dir.mktmpdir do |directory|
      Playwright.create(playwright_cli_executable_path: StoryPlayer::Spec.playwright_cli) do |playwright|
        playwright.chromium.launch do |browser|
          page = browser.new_page(viewport: {width: 390, height: 640})
          page.set_default_timeout(2500)
          resources.merge!(page:, directory:, markup:)
          page.route("**/targeting", ->(route, _) {
            route.fulfill(contentType: "text/html", body: resources.fetch(:markup))
          })
          page.goto("http://rails.fi/targeting")
          example.run
        end
      end
    end
  end

  it "stores named landmarks and reattaches an unkeyed control to the correct region after its layout changes", :aggregate_failures do
    page, directory = resources.values_at(:page, :directory)
    described_class.new(page:, title: "Review", notes_root: directory).tap do |annotations|
      annotations.start
      target = page.get_by_role("region", name: "Billing").get_by_role("button", name: "Save")
      dialog = pick(page, target)
      dialog.get_by_text('main › region "Billing" › button "Save"', exact: true).wait_for(state: "visible")
      expect(dialog.get_by_role("button", name: "Targeting warnings").count).to eq(0)
      save(dialog, "Check billing.")

      resources[:markup] = markup.sub('<button aria-labelledby="save-label"><svg aria-hidden="true"></svg></button>',
        '<button>Preview</button><div><button aria-labelledby="save-label">💾</button></div>')
      page.reload
      page.get_by_role("button", name: "1 comment on Save").click
      dialog.get_by_text("Check billing.").wait_for(state: "visible")
      dialog.get_by_role("button", name: "Show element: Save").click
      expect(target.evaluate("element => element === document.activeElement")).to be(true)

      filename = Dir.glob(File.join(directory, "**/*.md")).fetch(0)
      fields = YAML.safe_load(File.read(filename).split("---", 3).fetch(1))
      expect(fields.fetch("element").fetch("accessibility").fetch("path").last).to eq({"role" => "button", "name" => "Save"})
    ensure
      annotations.close
    end
  end

  it "explains weak anchors and keeps an ambiguous note available without moving its pin after reload", :aggregate_failures do
    page, directory = resources.values_at(:page, :directory)
    StoryPlayer.with_annotations(page:, title: "Review", notes_root: directory) do
      dialog = pick(page, page.locator("[data-fixture=icon]"), keyboard: true)
      warning = dialog.get_by_role("button", name: "Targeting warnings")
      warning.wait_for(state: "visible")
      advice = dialog.get_by_text(/aria-label/)
      expect(advice.visible?).to be(false)
      warning.press("Enter")
      advice.wait_for(state: "visible")
      dialog.get_by_text(/Add a stable ID or data-testid/).wait_for(state: "visible")
      warning.press("Space")
      expect(advice.visible?).to be(false)
      dialog.get_by_role("button", name: "Close annotations").click

      dialog = pick(page, page.get_by_role("button", name: "Remove").first)
      warning.click
      dialog.get_by_text(/Give repeated controls distinct/).wait_for(state: "visible")
      save(dialog, "Check this removal.")
      page.get_by_role("button", name: "1 comment on Remove").wait_for(state: "visible")
      page.reload
      page.get_by_role("button", name: "Annotations", exact: true).click
      dialog.get_by_text("Saved comments (1)").click
      expect(dialog.get_by_text("Check this removal.").visible?).to be(true)
      dialog.get_by_text("Element details", exact: true).click
      warning.wait_for(state: "visible")
      expect(dialog.get_by_text(/Give repeated controls distinct/).visible?).to be(false)
      expect(page.get_by_role("button", name: "1 comment on Remove").count).to eq(0)
    end
  end

  it "reports when a saved role and name no longer identify one element", :aggregate_failures do
    page, directory = resources.values_at(:page, :directory)
    StoryPlayer.with_annotations(page:, title: "Review", notes_root: directory) do
      target = page.get_by_role("region", name: "Billing").get_by_role("button", name: "Save")
      dialog = pick(page, target)
      save(dialog, "Check billing.")
      resources[:markup] = markup.sub('aria-labelledby="save-label"><svg aria-hidden="true"></svg></button>',
        'aria-labelledby="save-label"></button><button>Save</button>')
      page.reload

      page.get_by_role("button", name: "Annotations", exact: true).click
      dialog.get_by_text("Saved comments (1)").click
      dialog.get_by_role("button", name: "Show element: Save").click
      warning = dialog.get_by_role("button", name: "Targeting warnings")
      warning.wait_for(state: "visible")
      advice = dialog.get_by_text(/Give repeated controls distinct/)
      expect(advice.visible?).to be(false)
      warning.click
      expect(advice.visible?).to be(true)
      expect(page.get_by_role("button", name: "1 comment on Save").count).to eq(0)
    end
  end

  it "still opens a previously saved CSS-only pin" do
    page, directory = resources.values_at(:page, :directory)
    StoryPlayer::NoteStore.new(root: directory, title: "Review").save(
      {"comment" => "Saved before paths.", "element" => {"selector" => "#legacy", "label" => "Existing action"}},
      page: "/targeting"
    )
    StoryPlayer.with_annotations(page:, title: "Review", notes_root: directory) do
      page.get_by_role("button", name: "1 comment on Existing action").click
      expect(page.get_by_text("Saved before paths.").visible?).to be(true)
    end
  end

  it "names role-less grid cells and gridcell roles from compact visible text", :aggregate_failures do
    page = resources.fetch(:page)
    resources[:markup] = <<~HTML
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>
        .bp5-table-cell { width: 120px; height: 30px; overflow: hidden; }
        .bp5-table-truncated-text { white-space: nowrap; }
      </style>
      <div id="root" data-reactroot="1">
        <main>
          <div class="bp5-table-container" role="presentation">
            <div class="bp5-table">
              <div class="bp5-table-quadrant-scroll-container">
                <div class="bp5-table-body-cells">
                  <div class="bp5-table-cell bp5-table-truncated-cell" title="fixture-a">
                    <div class="bp5-table-truncated-text-wrapper">
                      <div class="bp5-table-truncated-text">fixture-a</div>
                    </div>
                  </div>
                  <div class="bp5-table-cell bp5-table-truncated-cell" title="fixture-b">
                    <div class="bp5-table-truncated-text-wrapper">
                      <div class="bp5-table-truncated-text">fixture-b</div>
                    </div>
                  </div>
                  <div class="bp5-table-cell" role="gridcell">
                    <div class="bp5-table-truncated-text-wrapper">
                      <div class="bp5-table-truncated-text">fixture-c</div>
                    </div>
                  </div>
                  <div class="bp5-table-cell">
                    <label class="bp5-control bp5-checkbox">
                      <input type="checkbox" aria-label="Select item 1">
                      <span class="bp5-control-indicator"></span>
                    </label>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </main>
      </div>
    HTML
    page.reload

    StoryPlayer.with_annotations(page:, title: "Review", notes_root: resources.fetch(:directory)) do
      dialog = pick(page, page.locator(".bp5-table-truncated-text", hasText: "fixture-a"))
      dialog.get_by_text('main › generic "fixture-a"', exact: true).wait_for(state: "visible")

      repick(dialog, page.locator(".bp5-table-truncated-text", hasText: "fixture-b"))
      dialog.get_by_text('main › generic "fixture-b"', exact: true).wait_for(state: "visible")

      repick(dialog, page.locator(".bp5-table-truncated-text", hasText: "fixture-c"))
      dialog.get_by_text('main › gridcell "fixture-c"', exact: true).wait_for(state: "visible")

      repick(dialog, page.get_by_role("checkbox", name: "Select item 1"))
      dialog.get_by_text('main › checkbox "Select item 1"', exact: true).wait_for(state: "visible")
    end
  end

  def pick(page, target, keyboard: false)
    page.get_by_role("button", name: "Annotations", exact: true).click
    dialog = page.get_by_role("dialog", name: "Annotations")
    dialog.get_by_role("button", name: "Select element").click
    keyboard ? target.press("Enter") : target.click
    dialog
  end

  def repick(dialog, target)
    dialog.get_by_role("button", name: "Clear selection").click
    dialog.get_by_role("button", name: "Select element").click
    target.click
  end

  def save(dialog, comment)
    dialog.get_by_role("textbox", name: "Comment").fill(comment)
    dialog.get_by_role("button", name: "Save comment").click
    dialog.get_by_text("Comment saved.", exact: true).wait_for(state: "visible")
  end
end
