#!/usr/bin/env bash
# Validate the version-one seam corpus against contracts/seam/v1/seam.cddl.
# Usage: ./tools/check-cddl.sh [--root DIR] [--write]
set -euo pipefail
cd "$(dirname "$0")/.."
exec nix shell --impure --quiet --expr '
  let
    p = (builtins.getFlake "github:NixOS/nixpkgs/13043924aaa7375ce482ebe2494338e058282925")
          .legacyPackages.${builtins.currentSystem};
  in p.buildEnv {
    name = "seam-check-env";
    paths = [ (p.python3.withPackages (ps: [ ps.cbor2 ])) p.cddl p.rubyPackages.base64 ];
  }' --command python3 -I tools/check_cddl.py "$@"
