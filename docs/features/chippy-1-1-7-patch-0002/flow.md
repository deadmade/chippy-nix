---
flow: fix
phase: done
now: "Done: kept on master. Push it yourself, then close issue #7 by hand."
---

# Chippy 1.1.7 patch 0002: flow

## Request

- **The nightly update keeps failing** (issue #7) until patch `0002` is regenerated for Chippy 1.1.7, which upstream changed. I didn't bump versions as part of a cleanup; I can do that next.
- **Cross-compiling depthfinder and dfn-mounter through the overlay doesn't work.** This was already broken before my changes, and I left it alone.

This run takes the first bullet (the user's pick, 2026-12-04). Cross-compiling is a separate, later run.

## Artifacts

- Issue: https://github.com/deadmade/chippy-nix/issues/7 ("Automated update failed: Chippy", open, last failure 2026-12-04: 1.1.5 -> 1.1.7)

## Gates

- Gate 1, cause approved: 2026-12-04 (after the user asked whether 1.1.7 still needs the patches; it does, verified: upstream `load()` reads only cwd-relative/absolute paths, combine only its `Paths` list, no env var anywhere)
- Gate 2, review-code: report: 2026-12-04, Picks: 1, 2

## Skipped

- pstack `interrogate`: offered at review, the user skipped it (2026-12-04). Accepted 2026-12-04.
- Own branch / worktree: the user asked to stay on `master` (2026-12-04, "just stay on master pls!"). The fix is built on master, on top of the user's staged, uncommitted cleanup. Accepted 2026-12-04.

## Grounding

- Code path: `pkgs/default.nix` `chippy` → `buildGoModule` applies `patches/0001..0003` in `patchPhase` (also in the `-go-modules` FOD, which is where CI failed). Version is read from `flake.lock` (`versionOf`). Go toolchain picked from upstream `go.mod` by `pkgs/go-toolchain.nix`, which throws when nixpkgs lacks it.
- Patches: 0001 adds `internal/utils/pathresolver.go` (`ResolveLibraryPath`, `GetAllSearchPaths`); 0002 makes `internal/builtins/load.go` `loadFunction` use it; 0003 makes combine's `resolvePath` use it (in 1.1.5, `cmd/chippy/combine.go`).
- Upstream V-1.1.5..V-1.1.7 (verified, `git diff` in a clone of codeberg.org/ideumi/chippy):
  - `internal/builtins/load.go`: `mod.Run` now returns `(value, halted, err)` plus a `res.Halt(value)` branch (1.1.6 exit-semantics refactor, e5a340f). This is the line 0002's hunk 3 edits.
  - `cmd/chippy/combine.go` split into package `cmd/chippy/combine/` (10ebce5). `resolvePath` and the "not found in search paths" error now live in `cmd/chippy/combine/graph.go:115-157`. `combine`, the new `combine run` and `combine test` all resolve through `buildDependencyGraph` → `resolvePath` (`combine.go:117`, `run.go:82`), so one patch there covers all three.
  - `go.mod`: Go directive raised to 1.27.4 (b08696a); `go.sum` unchanged.
- Blast radius: `chippy` is a build input of `chippy-boxflinger`, `depthfinder`, `dfn-mounter` (all run `chippy combine`), the dev shell, the NixOS module and every check. A nixpkgs refresh touches every package. 1.1.6 also removed the `off` builtin and changed exit semantics, which could break the three Chippy programs at build time; `nix flake check` builds them all.
- History: last chippy bump cbc31c1 (1.1.5, also fixed Go toolchain selection). Issue #7 has failed nightly since 1.1.4 attempts, now 1.1.5 → 1.1.7.

## Findings

### Reproduction (measured, 2026-12-04)

```
nix build .#chippy --no-link --no-write-lock-file \
  --override-input chippy-src 'git+https://codeberg.org/ideumi/chippy?ref=refs/tags/V-1.1.7' \
  --override-input nixpkgs github:NixOS/nixpkgs/nixos-unstable -L
```

```
chippy> applying patch …-0002-patch-load-function-for-CHIP_LIB_PATH.patch
chippy> patching file internal/builtins/load.go
chippy> Hunk #3 FAILED at 51.
chippy> 1 out of 3 hunks FAILED -- saving rejects to file internal/builtins/load.go.rej
error: Cannot build '…-chippy-1.1.5.drv'.
```

Same as the 2026-12-04 nightly (run 47269917437, after its nixpkgs-refresh retry). Without `--override-input nixpkgs`, evaluation stops earlier: `error: Chippy requires Go >= 1.27.4; refresh nixpkgs to provide a compatible go_1_27 toolchain` (measured; CI's first attempt shows the same).

Dry run of the series in an upstream clone (measured): all three apply to V-1.1.5; on V-1.1.7, 0001 applies, 0002 fails hunk 3 of 3, **0003 fails 3 of 3** (its file no longer exists). The request names only 0002; CI stops at 0002 and never reaches 0003.

### Cause

Upstream 1.1.6/1.1.7 changed both files the series patches: `load.go`'s `mod.Run` call (0002 hunk 3 context) and the move of combine into `cmd/chippy/combine/graph.go` (all of 0003). Separately, the pinned nixpkgs has no Go ≥ 1.27.4, so the bump also needs a nixpkgs refresh (the workflow does that on its retry; a manual bump must too).

### Regression check fails first (measured, 2026-12-04)

After the pin bump only (`flake.nix` → V-1.1.7, `nix flake update chippy-src nixpkgs`: nixpkgs 0bb2eed → c555305, 2026-12-01), old patches, `nix flake check -L`:

```
error: build of '/nix/store/7660bv2m…-chippy-1.1.7-go-modules.drv^*' failed
       > applying patch …-0002-patch-load-function-for-CHIP_LIB_PATH.patch
       > patching file internal/builtins/load.go
       > Hunk #3 FAILED at 51.
       > 1 out of 3 hunks FAILED -- saving rejects to file internal/builtins/load.go.rej
```

Patches regenerated in an upstream clone at V-1.1.7 (0001 applied, 0002 hunks 1–2 applied, hunk 3 redone on `value, halted, err := mod.Run(...)`; 0003 retargeted to `cmd/chippy/combine/graph.go`), `git diff` output with the original description lines.

### Check passes after the fix (measured, author's run, 2026-12-04)

`nix flake check -L` on master's working tree (base cf751d2 + fix): `all checks passed!` (x86_64-linux; aarch64-linux omitted as incompatible). `chippy-1.1.7-go-modules` built with the existing `vendorHash`. `chippy-boxflinger-load> Boxflinger loaded`; dfn-mounter's combine listed `/nix/store/…-chippy-1.1.7/lib/chippy/libmath.chh` etc. (resolved through CHIP_LIB_PATH, patch 0003).

### Proof (fresh agent, scratch worktree of 2aa7de8 = `git stash create` with the fix, 2026-12-04; workflow wf_64110f7a-db9)

- With the fix: `nix flake check -L` → `NIX_EXIT=0`, `all checks passed!`. Caveat: `running 0 flake checks` — the fixed `chippy-1.1.7.drv` (d6mkn8h6…) and the check outputs were already valid in the store from the author's run, so patchPhase was not re-run here. Same drv hash as the author's build, so it is the same build, not an independent rebuild.
- Before the fix (patches 0002/0003 restored to cf751d2, pins kept at V-1.1.7): `NIX_EXIT=1`, `chippy> Hunk #3 FAILED at 51.` / `1 out of 3 hunks FAILED` in patchPhase applying 0002 — the stated cause. 0003 not reached (0002 fails first); its old version failing 3/3 hunks on V-1.1.7 was measured in Phase 1 by dry run.
- Worktree removed (`git worktree list` shows only the main checkout).
- Forced rebuild (fresh agent, scratch worktree of 2aa7de8, workflow wf_f15d81cf-607): `nix build --rebuild -L .#chippy.goModules` and `.#chippy` both re-ran patchPhase, applied 0001/0002/0003 with no Hunk/FAILED lines, `NIX_EXIT=0`. Proof complete for the with-fix side.

## Options

### Fix

Picked: A — regenerate 0002 and 0003 against V-1.1.7, pin `chippy-src` to V-1.1.7, refresh `nixpkgs`, `vendorHash` only if needed; regression check `nix flake check -L` (approved with A at Gate 1).

- **A (recommended): regenerate 0002 and 0003 against V-1.1.7 and bump in the same change.** Regenerate both from a real upstream checkout at V-1.1.7: 0002 keeps its three hunks on the new `value, halted, err := mod.Run(...)` line; 0003 is retargeted from `cmd/chippy/combine.go` to `cmd/chippy/combine/graph.go` (same edit: `resolvePath` → `utils.ResolveLibraryPath`, error lists `utils.GetAllSearchPaths`). Pin `chippy-src` to `V-1.1.7` and refresh `nixpkgs` (for Go 1.27.4). Update `vendorHash` only if the build reports a mismatch. The bump has to come with the change, because 1.1.7 patches no longer apply to the pinned 1.1.5. Files: `patches/0002-…`, `patches/0003-…`, `flake.nix`, `flake.lock`, `pkgs/default.nix` (vendorHash, only if needed). Touches everything downstream of chippy and nixpkgs.
- **B: same as A, plus a dedicated combine/CHIP_LIB_PATH check in `checks/`.** Not needed: depthfinder's `combine.chp` loads `libprint.chh`, `libquery.chh` and others that sit in neither its `Paths` nor `External`, so its build already fails unless 0003 works (verified: its source and combine.chp). This adds a file for coverage that already exists.
- **C: wait for the nightly.** It can't succeed: the pipeline doesn't regenerate patches.

**Regression check (instead of a unit test; the patches have no Go test harness here):** `nix flake check -L` with the bumped pins. Before the fix (the new pins with the old patches), it fails at `patchPhase` (measured above). After the fix, it has to pass. `chippy-boxflinger-load` covers 0002 (`load()` via CHIP_LIB_PATH), and the `depthfinder` and `dfn-mounter` builds cover 0003 (`combine` via CHIP_LIB_PATH).

## Plan review

## Tasks

Task 1: base cf751d23a7a8e1f7aa633f3ed6282d33ff5f9f14 (`git stash create` on master at cbc31c1; includes the user's staged cleanup), untracked at start: `docs/features/chippy-1-1-7-patch-0002/flow.md`. Files: `patches/0002-patch-load-function-for-CHIP_LIB_PATH.patch`, `patches/0003-patch-combine-command-for-CHIP_LIB_PATH.patch`, `flake.nix`, `flake.lock`, `pkgs/default.nix` (vendorHash only). Result: files clean (changed: flake.nix, flake.lock, patches/0002, patches/0003; pkgs/default.nix untouched, vendorHash unchanged).

Fix 1: base e311f446d262eee9860598b6e81d381f3112851e (`git stash create` after Task 1), untracked at start: flow.md, the audit file. Files: `checks/default.nix`. Result: files clean (only `checks/default.nix` changed). Check fails first: with load()'s `return res.Halt(value)` replaced by `_ = value` (scratchpad `mutant.nix`), `chippy-load-halt` printed `not reached` and failed (`builder failed with exit code 1`); with the real chippy it builds (exit 0).
Fix 2: no code; upstream's breaking changes go into the commit message at Decide.

## Rulings

- 2026-12-04, Task 1: Phase 5's "before the fix" restores only the two patches to the base, keeping the V-1.1.7/nixpkgs pins — the pins are the bug's trigger (the nightly's bump), the patches are the fix; restoring the pins too would just rebuild 1.1.5 and pass — if wrong, the proof shows a different failure than issue #7's. confirmed 2026-12-04

## Parking lot

- `pkgs/default.nix` (`mkChippyApp`, `chippy-boxflinger`): cross-compiling depthfinder and dfn-mounter through the overlay doesn't work; the user's second bullet, for its own /flows:fix run. — follow-up (confirmed 2026-12-04)
- `.github/workflows/update-flake-inputs.yml:99`: issue #7 won't close itself after this manual bump. The close step runs only when `should_update == 'true'`, and the next nightly sees "Already up to date". Close #7 by hand, or let the close step also run when the input is already up to date. (/learn) — do now: close #7 by hand after push; workflow change a follow-up (confirmed 2026-12-04)
- `.github/update-flake-input.sh` (a check): dry-run the whole patch series against the new tag and report every patch that fails, not just the first. Past mistake: issue #7 showed only 0002, but 0003 was broken as well. Shown by `patch -p1 --dry-run` on V-1.1.7: 0002 fails 1 of 3 hunks and 0003 fails 3 of 3. (/learn) — follow-up (confirmed 2026-12-04)

## Deviations

## Walkthrough

| goal | plan task | file:line | test |
| ---- | --------- | --------- | ---- |
| 0002 applies to V-1.1.7 (load() via CHIP_LIB_PATH) | Task 1 | `patches/0002-patch-load-function-for-CHIP_LIB_PATH.patch:42` (hunk 3 on `value, halted, err := mod.Run`) | `nix flake check`: `chippy-boxflinger-load`, `chippy-smoke` |
| 0003 applies to V-1.1.7 (combine via CHIP_LIB_PATH) | Task 1 | `patches/0003-patch-combine-command-for-CHIP_LIB_PATH.patch:3` (retargeted to `cmd/chippy/combine/graph.go`) | `nix flake check`: `depthfinder`, `dfn-mounter` builds |
| Chippy pinned to 1.1.7 with a Go ≥ 1.27.4 toolchain | Task 1 | `flake.nix:10`, `flake.lock` (chippy-src, nixpkgs) | `nix flake check`: `go-toolchain`, chippy build |

## Review

- Scope: the fix diff only, `git diff cf751d2 -- flake.nix flake.lock patches/` (4 files, +24 −27); the user's staged cleanup is out of scope. Small diff, so one combined lens agent (opus): correctness (neutral brief, uncommitted tree), lean, tests, docs, security, risk; naming skipped (no new names). pstack `interrogate` offered, user skipped it (2026-12-04). Checks: the author's latest run, `nix flake check -L`, all passed, on HEAD cbc31c1 + uncommitted tree (base cf751d2 + fix).

- Report: `docs/audits/2026-12-04-review-chippy-1-1-7-patch-0002.md`. Verdict: ready (0 to fix before merge, 2 worth doing, 0 dropped).
- Picks 1, 2. Fixed: 1 (new check `chippy-load-halt` in `checks/default.nix`, fresh fix check PASS), 2 (breaking items in the commit message). Latest run: `nix flake check -L` → `NIX_EXIT=0`, all checks passed (10 checks incl. chippy-load-halt), HEAD cbc31c1 + uncommitted tree, after /learn.

## Learned

- `docs/solutions/chippy-patch-series-breaks-on-upstream-bump.md`: the root cause, the series dry run, reproducing with `--override-input`, and cached `running 0 flake checks` vs `nix build --rebuild`.
- Memory `stay-on-master.md`: the user wants fixes built on master in this repo, with no branch or worktree.
- Parked: two Parking-lot lines (issue #7 won't close itself; dry-run the whole series in the update script).

## Run verdict

- 2026-12-04: worked as a whole: yes; clean: yes.
