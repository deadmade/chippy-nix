# Nightly update fails: "Hunk #N FAILED" in chippy patchPhase, or "Chippy requires Go >= …"

- **Seen:** 2026-12-04, issue #7 ("Automated update failed: Chippy", 1.1.5 → 1.1.7), `nix flake check` in
  `.github/workflows/update-flake-inputs.yml`: `patching file internal/builtins/load.go` / `Hunk #3 FAILED at 51.`
- **Cause:** upstream restructured files the CHIP_LIB_PATH series edits. 1.1.6 changed `mod.Run` to return
  `(value, halted, err)` in `internal/builtins/load.go` (0002 hunk 3), and 1.1.7 split `cmd/chippy/combine.go` into
  `cmd/chippy/combine/` with `resolvePath` in `graph.go` (all of 0003). CI only shows the first patch that fails: 0003
  was broken too. Separately, upstream raised `go` in `go.mod` to 1.27.4, which the pinned nixpkgs lacked
  (`pkgs/go-toolchain.nix` throws at evaluation).
- **Fix:** regenerate the broken patches from a clone at the new tag, applying the series in order and redoing the
  rejected hunks by hand. Bump `chippy-src` and run `nix flake update nixpkgs` in the same change, because patches made
  for the new tag no longer apply to the old one. `vendorHash` stayed the same because `go.sum` didn't change. The
  `chippy-load-halt` check guards the halt branch 0002 must keep.
- **Spot it next time:** before regenerating anything, dry-run the whole series against the new tag:
  `for p in patches/*.patch; do patch -p1 --dry-run < "$p"; done` in a clone at that tag. To reproduce without
  touching the repo, run `nix build .#chippy --no-write-lock-file --override-input chippy-src 'git+https://codeberg.org/ideumi/chippy?ref=refs/tags/<tag>' --override-input nixpkgs github:NixOS/nixpkgs/nixos-unstable`.
  A "passing" `nix flake check` that says `running 0 flake checks` only evaluated cached outputs. To re-run
  patchPhase, use `nix build --rebuild .#chippy`.
