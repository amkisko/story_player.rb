# Annotation path collapses on role-less grid cells

## Participants

Andrei Makarov

## Decisions

- Treat unnamed spreadsheet and dense-grid clicks as a gem targeting bug, not host-only ARIA work.
- Prefer a better pick target: interactive controls, labelled or test-id anchors, cell-like roles, then the deepest compact named ancestor; never promote landmark shells as the leaf.
- Allow short visible names and `title` on `generic` / `paragraph` for annotation path display; keep `matching` rejecting `generic` leaves so semantic reattach stays honest.
- Name `cell`, `gridcell`, `columnheader`, and `rowheader` from compact contents.
- Resolve picks through `event.composedPath`, pierce open shadow roots for landmark paths, and read slotted assigned nodes for names.
- Keep annotation bootstrap on the top frame only; clicks inside nested iframes must not complete a selection.
- Prove paths with synthetic fixtures (Blueprint-shaped grid, Vue/Svelte/Angular markup, open/closed shadow, slot, iframe) instead of shipping those libraries into the gem.

## Effects

- `accessibility_path.js` exposes `target`, names compact generics and cell roles, pierces shadow for ancestors, and names slotted content.
- `element_picker.js` uses `composedPath` for candidates and falls back to the host for CSS selectors inside shadow trees.
- Specs: `spec/annotation_targeting_spec.rb`, `spec/annotation_surface_targeting_spec.rb`.
- Observed: `env -u PLAYWRIGHT_BROWSERS_PATH bundle exec rspec spec/annotation_targeting_spec.rb spec/annotation_surface_targeting_spec.rb` → 8 examples, 0 failures.

## Next

- Source cut for `0.1.2` is prepared. Deliver with `make release` after that cut is committed. See `docs/changelogs/20261207091524_prepare-0-1-2-annotation-paths.md`.
- Host apps may still add cell `data-testid` or ARIA names when operators need stable pins across reload without position keys.
- Same-origin iframe injection remains out of scope until a dedicated bridge design exists.

## Source

- Assets: `lib/story_player/assets/accessibility_path.js`, `lib/story_player/assets/element_picker.js`
- Specs: `spec/annotation_targeting_spec.rb`, `spec/annotation_surface_targeting_spec.rb`
- Public grid a11y gap context: https://github.com/palantir/blueprint/issues/6224
