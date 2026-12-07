# frozen_string_literal: true

require "story_player"
require "playwright"
require "tmpdir"
require_relative "playwright_cli"

RSpec.describe "Annotation surface targeting" do
  let(:resources) { {} }

  around do |example|
    Dir.mktmpdir do |directory|
      Playwright.create(playwright_cli_executable_path: StoryPlayer::Spec.playwright_cli) do |playwright|
        playwright.chromium.launch do |browser|
          page = browser.new_page(viewport: {width: 390, height: 640})
          page.set_default_timeout(2500)
          resources.merge!(page:, directory:, markup: "<main></main>", frame: "<main></main>")
          page.route("**/targeting", ->(route, _) {
            route.fulfill(contentType: "text/html", body: resources.fetch(:markup))
          })
          page.route("**/frame-inner", ->(route, _) {
            route.fulfill(contentType: "text/html", body: resources.fetch(:frame))
          })
          page.goto("http://rails.fi/targeting")
          example.run
        end
      end
    end
  end

  it "names open shadow, slotted, and closed-shadow hosts under main", :aggregate_failures do
    page = resources.fetch(:page)
    resources[:markup] = <<~HTML
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>
        .cell, .truncate { width: 120px; height: 30px; }
        fixture-closed { display: inline-block; width: 120px; height: 30px; }
      </style>
      <main>
        <div id="open-host"></div>
        <div id="slot-host"></div>
        <div id="closed-host"></div>
      </main>
      <script>
        class FixtureOpen extends HTMLElement {
          connectedCallback() {
            const root = this.attachShadow({ mode: "open" })
            root.innerHTML = `
              <button type="button">fixture-shadow</button>
              <div class="cell"><div class="truncate">fixture-shadow-cell</div></div>
            `
          }
        }
        class FixtureSlot extends HTMLElement {
          connectedCallback() {
            const root = this.attachShadow({ mode: "open" })
            root.innerHTML = `<button type="button"><slot></slot></button>`
          }
        }
        class FixtureClosed extends HTMLElement {
          connectedCallback() {
            const root = this.attachShadow({ mode: "closed" })
            root.innerHTML = `<button type="button">fixture-closed-inner</button>`
            this.setAttribute("aria-label", "fixture-closed-host")
          }
        }
        customElements.define("fixture-open", FixtureOpen)
        customElements.define("fixture-slot", FixtureSlot)
        customElements.define("fixture-closed", FixtureClosed)
        document.getElementById("open-host").append(document.createElement("fixture-open"))
        const slotted = document.createElement("fixture-slot")
        slotted.textContent = "fixture-slot"
        document.getElementById("slot-host").append(slotted)
        document.getElementById("closed-host").append(document.createElement("fixture-closed"))
      </script>
    HTML
    page.reload

    StoryPlayer.with_annotations(page:, title: "Review", notes_root: resources.fetch(:directory)) do
      dialog = pick(page, page.locator("fixture-open").get_by_role("button", name: "fixture-shadow"))
      dialog.get_by_text('main › button "fixture-shadow"', exact: true).wait_for(state: "visible")

      repick(dialog, page.locator("fixture-open").locator(".truncate"))
      dialog.get_by_text('main › generic "fixture-shadow-cell"', exact: true).wait_for(state: "visible")

      repick(dialog, page.get_by_role("button", name: "fixture-slot"))
      dialog.get_by_text('main › button "fixture-slot"', exact: true).wait_for(state: "visible")

      repick(dialog, page.locator("fixture-closed"))
      dialog.get_by_text('main › generic "fixture-closed-host"', exact: true).wait_for(state: "visible")
    end
  end

  it "names Vue, Svelte, and Angular-shaped nested cells", :aggregate_failures do
    page = resources.fetch(:page)
    resources[:markup] = <<~HTML
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <style>
        .cell, .truncate, [class^=s-] { width: 120px; height: 30px; display: block; }
      </style>
      <main>
        <div data-v-7ba3c21d class="panel">
          <div data-v-7ba3c21d class="cell">
            <span data-v-7ba3c21d class="truncate">fixture-vue</span>
          </div>
          <button data-v-7ba3c21d type="button">fixture-vue-save</button>
        </div>
        <div class="s-1a2b3c4d cell">
          <div class="s-1a2b3c4d truncate">fixture-svelte</div>
        </div>
        <app-grid>
          <div class="cell"><span class="truncate">fixture-angular</span></div>
          <button type="button" ng-reflect-name="save">fixture-angular-save</button>
        </app-grid>
      </main>
    HTML
    page.reload

    StoryPlayer.with_annotations(page:, title: "Review", notes_root: resources.fetch(:directory)) do
      dialog = pick(page, page.locator("[data-v-7ba3c21d].truncate"))
      dialog.get_by_text('main › generic "fixture-vue"', exact: true).wait_for(state: "visible")

      repick(dialog, page.get_by_role("button", name: "fixture-vue-save"))
      dialog.get_by_text('main › button "fixture-vue-save"', exact: true).wait_for(state: "visible")

      repick(dialog, page.locator(".s-1a2b3c4d.truncate"))
      dialog.get_by_text('main › generic "fixture-svelte"', exact: true).wait_for(state: "visible")

      repick(dialog, page.locator("app-grid .truncate"))
      dialog.get_by_text('main › generic "fixture-angular"', exact: true).wait_for(state: "visible")

      repick(dialog, page.get_by_role("button", name: "fixture-angular-save"))
      dialog.get_by_text('main › button "fixture-angular-save"', exact: true).wait_for(state: "visible")
    end
  end

  it "keeps selection open when the click lands inside a nested iframe", :aggregate_failures do
    page = resources.fetch(:page)
    resources[:frame] = <<~HTML
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <main><button type="button">fixture-frame</button></main>
    HTML
    resources[:markup] = <<~HTML
      <meta name="viewport" content="width=device-width, initial-scale=1">
      <main>
        <button type="button">fixture-top</button>
        <iframe title="fixture-frame" src="/frame-inner" width="360" height="120"></iframe>
      </main>
    HTML
    page.reload
    page.frame_locator("iframe[title=fixture-frame]").get_by_role("button", name: "fixture-frame").wait_for(state: "visible")

    StoryPlayer.with_annotations(page:, title: "Review", notes_root: resources.fetch(:directory)) do
      page.get_by_role("button", name: "Annotations", exact: true).click
      dialog = page.get_by_role("dialog", name: "Annotations")
      dialog.get_by_role("button", name: "Select element").click
      page.frame_locator("iframe[title=fixture-frame]").get_by_role("button", name: "fixture-frame").click
      page.get_by_role("button", name: "Cancel selection").wait_for(state: "visible")
      page.get_by_role("button", name: "Cancel selection").click

      dialog = page.get_by_role("dialog", name: "Annotations")
      dialog.get_by_role("button", name: "Select element").click
      page.get_by_role("button", name: "fixture-top").click
      dialog.get_by_text('main › button "fixture-top"', exact: true).wait_for(state: "visible")
    end
  end

  def pick(page, target)
    page.get_by_role("button", name: "Annotations", exact: true).click
    dialog = page.get_by_role("dialog", name: "Annotations")
    dialog.get_by_role("button", name: "Select element").click
    target.click
    dialog
  end

  def repick(dialog, target)
    dialog.get_by_role("button", name: "Clear selection").click
    dialog.get_by_role("button", name: "Select element").click
    target.click
  end
end
