# Plan

## Class

Data format, documentation and a check: no product behaviour, no model change. Hosted CI is the gate.

## Layout

- `contracts/seam/v1/seam.cddl`: the format, one file.
- `contracts/seam/v1/examples/valid/` and `contracts/seam/v1/examples/invalid/`: binary CBOR examples, each
  with a readable rendering beside it.
- `contracts/seam/v1/examples/manifest.json`: every example, the CDDL rule it is checked against, whether it
  must be accepted or rejected, and for an invalid example the valid example it changes, what it changes and
  why a decoder must reject it.
- `contracts/seam/v1/README.md`: the layout, the operations and their objects, how to run the check, how
  other repositories pin the corpus.
- `tools/check-cddl.sh`: validates every example against its rule with a CDDL validator from the nixpkgs
  revision CI already pins; fails on any accepted invalid example, any rejected valid example, any example
  missing from the manifest or any manifest entry without a file, and any rendering that does not match its
  binary.
- `.github/workflows/ci.yml` and `justfile`: run the check.

The `contracts/` directory sits outside `docs/`, so the documentation gate does not read the README as a
page. The path is versioned so that a later format version is added beside it, never in place.

## Validator

The nixpkgs `cddl` Ruby tool at the pinned revision fails to start (missing `base64`). `pycddl`, at the same
revision, validates CBOR against a schema and reports the failing location.

## Slices

1. Planning record.
2. Format, corpus, check, CI wiring.
