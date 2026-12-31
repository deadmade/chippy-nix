# Chippy bump fails: "hash mismatch in fixed-output derivation … chippy-…-go-modules.drv", or "reading file:///nix/store/…-go-modules/…zip: no such file or directory"

- **Seen:** 2026-12-31, issue #9 ("Automated update failed: Chippy", 1.1.7 → 1.1.9), `nix flake check` in
  `.github/workflows/update-flake-inputs.yml`.
- **Cause:** upstream changed `go.sum` in 1.1.8, so `vendorHash` in `pkgs/default.nix` no longer matched. For the first
  weeks a missing Go 1.27.5 in nixpkgs hid it, because that stops evaluation before any hash is checked.
- **Fix:** bump the tag, refresh nixpkgs, and set `vendorHash` to the `got:` hash. The nightly's "Build and test" step
  now does this itself and commits `pkgs/default.nix`. It can't when a patch fails too: patches apply inside the
  go-modules derivation, so no hash is computed.
- **Spot it next time:** `git diff <old tag> <new tag> -- go.mod go.sum` in an upstream clone. Don't reproduce with
  `--override-input`: the version still comes from `flake.lock`, so the go-modules store path keeps its old name and
  hash, and Nix reuses the old modules. The build then fails with the "no such file or directory" error above. Change
  the tag in `flake.nix` in a scratch clone and run `nix flake update chippy-src nixpkgs` there instead.
