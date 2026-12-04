---
flow: fix
phase: finish
now: "Waiting for you: pick how the branch ends."
---

# Overlay cross-compile of Chippy apps: flow

## Request

- **Cross-compiling depthfinder and dfn-mounter through the overlay doesn't work.** This was already broken before my changes, and I left it alone.

Split off from [chippy-1-1-7-patch-0002](../chippy-1-1-7-patch-0002/flow.md), which left this for a later run.

## Artifacts

- Review: [docs/audits/2026-12-04-review-overlay-cross-compile-chippy-apps.md](../../audits/2026-12-04-review-overlay-cross-compile-chippy-apps.md)
- Lesson: [docs/solutions/cross-compile-through-overlay-needs-binfmt.md](../../solutions/cross-compile-through-overlay-needs-binfmt.md)

## Gates

- Gate 1, cause approved: 2026-12-04
- Gate 2, review-code: report: 2026-12-04 (picks: 1, 2, 3, 4, 5)
- Gate 3, fix: decide: 2026-12-04

## Skipped

- security lens and naming-domain lens (see **Review**). Accepted 2026-12-04.
- A full cross build with the Nix daemon's binfmt off: needs a daemon config change. Evidence instead: ELF types of
  the build tools and running the build-time chippy with binfmt emptied. Accepted 2026-12-04.
- aarch64-linux checks built: only evaluated (`nix flake check --all-systems --no-build`). Accepted 2026-12-04.

## Grounding

- Code path: `pkgs/default.nix` (the overlay). `mkChippyApp` (depthfinder, dfn-mounter) puts `final.chippy` and
  `final.makeWrapper` in `nativeBuildInputs`; `chippy-boxflinger` puts `final.chippy` there; `chippy` puts
  `final.makeBinaryWrapper` there. `chippy`'s Go already comes from `final.buildPackages` (`pkgs/go-toolchain.nix`).
  Unchanged since the packages were added (`git log -- pkgs/default.nix`: c7d00b4 depthfinder, 3d0b97a dfn-mounter).
- nixpkgs only splices (picks the build-platform variant for `nativeBuildInputs`) for arguments that come through
  `callPackage`; an overlay's `final.<pkg>` is the host-platform package (verified: nixpkgs
  `pkgs/top-level/splice.nix:84-126`).
- Blast radius: `flake.nix` builds `packages` as `lib.fix (ours: overlay (pkgs // ours) pkgs)`, so there
  `final.buildPackages` is plain nixpkgs and has no `chippy` (measured: `legacyPackages.x86_64-linux ? chippy` is
  false). `checks/`, `devShells` and `module.nix` read `self.packages`. On a native build `buildPackages.<x>` has the
  same out path as `<x>` (measured for `makeWrapper`, `hello`), so build-platform tools change no native hashes.
- Upstream: not a dependency bug, a nixpkgs cross-compilation convention; no issue search needed.

## Findings

### Reproduction (measured, x86_64-linux → aarch64-linux)

```sh
nix eval --impure --raw --expr '
let f = builtins.getFlake (toString ./.);
    p = import f.inputs.nixpkgs { localSystem = "x86_64-linux"; crossSystem = "aarch64-linux"; overlays = [ f.overlays.default ]; };
in p.depthfinder.drvPath'
```

- `depthfinder`, `dfn-mounter`: `error: makeWrapper/makeShellWrapper must be in nativeBuildInputs`.
- `chippy`, `chippy-boxflinger`, `chippy-nvim`: evaluate.
- `chippy-boxflinger`'s `nativeBuildInputs` is the aarch64 `chippy`
  (`chippy-aarch64-unknown-linux-gnu-1.1.7`), not `buildPackages.chippy`: it runs the target interpreter at build
  time, which works here only because this machine emulates aarch64 through binfmt.
- `chippy` takes `makeBinaryWrapper` from `final` too. Its cross build looked right (`file -L` on both binaries:
  aarch64), so it was left out of the fix. **Wrong:** that was measured on a host with aarch64 binfmt. Review findings
  #1 and #2 showed its launcher and compiler were aarch64 binaries; fixed after Gate 2.

### Cause

The overlay takes build-time tools (`chippy`, `makeWrapper`, `makeBinaryWrapper`) from `final`, which in a cross
package set are the host-platform packages, because nixpkgs splices only through `callPackage`. The host
`makeWrapper` throws at evaluation (nixpkgs `pkgs/top-level/all-packages.nix:714-719`: `targetPackages.runtimeShell`
is missing outside the build set), which breaks depthfinder and dfn-mounter.

### Fix runs (measured, author's)

- Before the fix: `nix build --no-link .#checks.x86_64-linux.cross-overlay` →
  `error: cross-overlay: Chippy programs must cross-compile with the build platform's chippy`.
- After: the same command builds `cross-overlay.drv`, exit 0.
- Native `packages.x86_64-linux` out paths at HEAD and after: identical, 10 packages.
- `nix fmt -- --ci`: 0 changed, exit 0. `nix flake check`: exit 0 (it printed "running 0 flake checks", so each of
  the 11 `checks.x86_64-linux.*` was also built on its own: all ok).
- Real cross build (x86_64 → aarch64 through the overlay): `depthfinder` and `dfn-mounter` build; their `bin/dfn`
  and `bin/dfn-mounter` wrappers call `chippy-aarch64-unknown-linux-gnu-1.1.7/bin/chippy`. aarch64-linux checks
  not run (`--all-systems` not used).

### Proof (fresh sonnet agent, scratch worktree at stash d960a0c, removed after)

- With the fix: `nix build --no-link "path:$PWD#checks.x86_64-linux.cross-overlay"` exit 0; cross
  `depthfinder.drvPath` evaluates.
- Fix reverted (`pkgs/default.nix` and the `packages` hunk of `flake.nix` back to 1325efe, the check kept): the build
  exits 1 with `error: cross-overlay: Chippy programs must cross-compile with the build platform's chippy`; the cross
  eval exits 1 with `error: makeWrapper/makeShellWrapper must be in nativeBuildInputs`.
- Verdict: proven. Checked by the author afterwards: the `error:` lines in the agent's logs, the worktree list, and
  `git diff d960a0c` on the code (empty).

## Options

### Fix

Picked: A, build-time tools from `final.buildPackages`, flake `packages` via `appendOverlays`, and a `cross-overlay`
eval check.

- **A (recommended).** In `pkgs/default.nix`, take the build-time tools from `final.buildPackages`: `chippy` and
  `makeWrapper` in `mkChippyApp`, `chippy` in `chippy-boxflinger`. In `flake.nix`, build `packages` with
  `pkgs.appendOverlays [ self.overlays.default ]`, so `buildPackages` there has `chippy` too. Native out paths stay
  the same. Regression check: a `cross-overlay` eval check in `checks/default.nix` (cross package set to the other
  supported system; asserts depthfinder, dfn-mounter and chippy-boxflinger evaluate and use
  `buildPackages.chippy`), wired in `flake.nix`. Files: `pkgs/default.nix`, `flake.nix`, `checks/default.nix`.
  Cost: the flake evaluates nixpkgs a second time for `packages` (the comment there says it avoided that).
- **B.** Same overlay change, but keep `lib.fix` in `flake.nix` and hand it `buildPackages = pkgs // ours` by hand.
  No second nixpkgs evaluation, but a hand-made package set that is right only for native builds.
- **C.** Fix only the eval error (`final.buildPackages.makeWrapper`); boxflinger and the apps still run the target
  `chippy` at build time, which fails on a machine without binfmt emulation. Smallest, but half the bug.

## Plan review

## Tasks

Task 1: base 1325efeeac069521e61418cceb49ef4e46d71960, untracked at start:
docs/features/evaluate-flake-parts/evaluation.md, docs/features/evaluate-flake-parts/prior-art.md,
docs/features/overlay-cross-compile-chippy-apps/flow.md; files clean (checks/default.nix, flake.nix, pkgs/default.nix)

Fix 1, Fix 2, Fix 3, Fix 5: base 66c6c57c0fe89d9d3d03c66eefbf1ec3ef77be70, untracked at start: the audit file,
docs/features/evaluate-flake-parts/*, this flow.md; Files: pkgs/default.nix, checks/default.nix (1 and 2 share one
line; 3 and 5 rewrite the same check)
Fix 4: base 66c6c57c0fe89d9d3d03c66eefbf1ec3ef77be70; Files: README.md

## Rulings

- 2026-12-04, Task 1: built on master, no branch — the user's standing preference overrides the flow's "never on
  the default branch" rule — the fix shares master with unrelated work. Confirmed.

## Parking lot

- `pkgs/default.nix`: define each package through `final.callPackage` so nixpkgs splices build tools itself; drops
  the explicit `buildPackages` and would make `crossOverlays` work (review finding #4's alternative). Follow-up.

## Deviations

## Walkthrough

| goal | plan task | file:line | test |
| ---- | --------- | --------- | ---- |
| depthfinder and dfn-mounter cross-evaluate and use the build platform's chippy and makeWrapper | Task 1 | `pkgs/default.nix:45-49` | `checks/default.nix:125` (`cross-overlay`) |
| chippy-boxflinger runs the build platform's chippy | Task 1 | `pkgs/default.nix:144` | `checks/default.nix:125` (`cross-overlay`) |
| the flake's own `packages` keep working once the overlay reads `buildPackages.chippy` | Task 1 | `flake.nix:42-46` | all `checks.x86_64-linux.*`; native out paths identical to HEAD |
| the check gets the overlay | Task 1 | `flake.nix:78` | `cross-overlay` |
| the build-time chippy and the cross chippy's wrapper compiler run on the build platform (review #1, #2) | Fix 1, 2 | `pkgs/default.nix:101` | `cross-overlay` (native-chippy and makeBinaryWrapper asserts) |
| the check says what it checks and shows the real error (review #3, #5) | Fix 3, 5 | `checks/default.nix:132-149` | `cross-overlay` |
| `crossOverlays` is documented as unsupported (review #4) | Fix 4 | `README.md:71-72` | none (prose) |

## Review

- Scope: uncommitted fix against 1325efe, 3 files, +31 −7 (small diff: one combined lens agent on opus).
- Lenses run: correctness (neutral ponytail brief; the built-in review needs a clean tree), lean, tests, docs, risk,
  naming-pattern, naming-meaning. Skipped: security (no input, auth, network, secrets or dependency touched),
  naming-domain (no glossary or spec).
- Interrogate: picked by the user (2026-12-04); adversaries on fable, opus, sonnet and haiku, each in its own scratch
  worktree. One fresh opus verifier over every candidate. Workflow run `wf_f6272b8f-40a`.
- Report: [docs/audits/2026-12-04-review-overlay-cross-compile-chippy-apps.md](../../audits/2026-12-04-review-overlay-cross-compile-chippy-apps.md).
  Verdict: 3 to fix before merge (#1 the build-platform chippy's launcher is aarch64, #2 cross chippy built with an
  aarch64 gcc, #3 the check's name says it builds), 2 worth doing. The Findings entry "chippy cross-builds correctly"
  was wrong: measured on a host with aarch64 binfmt (#2).

## Learned

- Solutions note: [docs/solutions/cross-compile-through-overlay-needs-binfmt.md](../../solutions/cross-compile-through-overlay-needs-binfmt.md)
  (cause, fix, and how binfmt on this machine hides a wrong cross build).
- Nothing for CLAUDE.md (the repo has none; the `cross-overlay` check enforces the rule), the glossary or memory.

## Run verdict

worked as a whole: yes; clean: no (2026-12-04)
