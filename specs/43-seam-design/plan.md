# Plan

## Class

Documentation only: no product behaviour, no model change. Hosted CI is the gate.

## Files

- `docs/design/seam.md` and `docs/design/seam.speech.json`: the seam page and its curated speech.
- `docs/diagrams/seam.mmd`, `docs/diagrams/seam.png`, `docs/diagrams/manifest.json`,
  `docs/diagrams/manifest.rendered.json`: the page's diagram.
- `docs/design/decisions.md` and `docs/design/decisions.speech.json`: a seam section, a claims row, unproved items.
- `mkdocs.yml`: navigation entry.
- `docs/audio/`: narration clips for the new and changed sections, with the configuration on `main`.
- `.github/workflows/ci.yml`: the rendered-pages check also requires the seam page.

## Dependencies

The page names CDDL rules of `contracts/seam/v1/seam.cddl` (#46) and links to it on `main`; it merges after #46.
