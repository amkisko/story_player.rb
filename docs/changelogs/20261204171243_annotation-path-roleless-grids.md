# Name compact role-less grid cells in annotation paths

Intent: stop annotation breadcrumbs from collapsing to `main › generic` when the operator clicks nested text inside a role-less data-grid cell.

## Participants

Andrei Makarov

## Decisions

- Promote picks through interactive, labelled, cell-role, and compact named ancestors.
- Accept bounded visible text and `title` on generic leaves for path display only.
- Add cell roles to content-based naming; leave generic leaves out of semantic matching.
- Use composed path and shadow piercing so open shadow and slotted controls keep named breadcrumbs; leave nested iframe picks on the top frame only.

## Effects

- Breadcrumbs for truncated grid text and `gridcell` leaves include a recognizable name.
- Open shadow buttons/cells, slotted buttons, and Vue/Svelte/Angular-shaped nests get named paths; iframe clicks leave selection active.
- Existing named landmark and warning targeting specs stay green.

## Next

- Source cut for `0.1.2` is prepared in `docs/changelogs/20261207091524_prepare-0-1-2-annotation-paths.md`. Deliver remains `make release`.

## Source

- `docs/issues/20261204171243_annotation-path-roleless-grids.md`
