# Review: overlay-cross-compile-chippy-apps

branch: master, uncommitted fix on 1325efe, 3 files, +31 −7 (checks/default.nix, flake.nix, pkgs/default.nix)

Intent: [flow.md](../features/overlay-cross-compile-chippy-apps/flow.md) **Findings** (cause) and **Options** `Picked:` A.
Checks: the author's latest run (nix fmt --ci, nix flake check, each of the 11 x86_64 checks built, native out paths
identical to HEAD) on 1325efe + the uncommitted diff, tree unchanged since.
Lenses: combined (opus): correctness (neutral ponytail brief, the tree has uncommitted work), lean, tests, docs, risk,
naming-pattern, naming-meaning. Interrogate: adversaries on fable, opus, sonnet, haiku. One opus verifier. Workflow
run `wf_f6272b8f-40a`.

## Findings

| #   | severity | where | finding | evidence | fix (recommended) | bucket |
| --- | -------- | ----- | ------- | -------- | ----------------- | ------ |
| 1 | high | `pkgs/default.nix:101` | The build-platform `chippy` the fix puts in `nativeBuildInputs` (`cross.buildPackages.chippy`) is built with the unspliced `final.makeBinaryWrapper`, so its `bin/chippy` launcher is compiled with the x86_64→aarch64 cross cc: an aarch64 ELF around an x86_64 `.chippy-wrapped`. `chippy combine` in depthfinder, dfn-mounter and chippy-boxflinger still needs aarch64 emulation, and `cross-overlay` stays green. | confirmed (adversary-fable, rerun by the verifier and by the author): `od -An -tx1 -j18 -N2` on `jvilnkmx…-chippy-1.1.7/bin/chippy` → `b7 00` (aarch64), `.chippy-wrapped` → `3e 00`; `unshare -Ur --mount sh -c 'mount -t binfmt_misc none /proc/sys/fs/binfmt_misc && …/bin/chippy version'` → `cannot execute binary file: Exec format error`, exit 126. | In `chippy`: `nativeBuildInputs = [ final.buildPackages.makeBinaryWrapper ];` (verifier: native drv unchanged, `cross.buildPackages.chippy` becomes the native chippy). Extend `cross-overlay` to assert `cross.buildPackages.chippy.outPath == packages.chippy.outPath`, which fails today. | fix before merge |
| 2 | med | `pkgs/default.nix:101` | Pre-existing: cross `chippy` itself (the apps' runtime interpreter) is built with the host-set `makeBinaryWrapper`, whose gcc is an aarch64 binary; its cross build works only under binfmt. Flow.md's "chippy cross-builds correctly" was measured on a host with emulation. | confirmed (adversary-fable, adversary-sonnet): cross chippy `nativeBuildInputs` = `go-1.27.4 [x86_64-linux]`, `make-binary-wrapper-hook [aarch64-linux]`; that hook's gcc (`9070vl2l…-gcc-16.2.0-aarch64-unknown-linux-gnu/bin/gcc`, e_machine `b7 00`) → `Exec format error`, exit 126, with an empty binfmt_misc. | Same one line as #1. | fix before merge |
| 3 | med | `checks/default.nix:131` | `buildsWithBuildChippy` and the message "must cross-compile" say it builds; the check only evaluates `drvPath` and reads `nativeBuildInputs`. A green `cross-overlay` reads as "the aarch64 cross build works", which #1 shows it doesn't prove. | confirmed (lenses, naming-meaning): `checks/default.nix:131-137`, no build anywhere; naming.md Meaning → med, fix before merge, never blocking. | Rename to `usesBuildChippy`; reword the message and comment to "evaluate … with the build platform's chippy". | fix before merge |
| 4 | med | `pkgs/default.nix:144` | Regression: with the overlay passed as `crossOverlays` (host stage only), `final.buildPackages` has no `chippy`, so `chippy-boxflinger` now fails with `attribute 'chippy' missing`; at HEAD it evaluated (and ran the aarch64 chippy). depthfinder was broken there at HEAD too. Not a documented way to use the overlay. | confirmed (adversary-opus): HEAD `chippy-boxflinger` → `xj9qmyl2…-chippy-boxflinger-aarch64-unknown-linux-gnu-1.0.13.drv`; fix → `error: attribute 'chippy' missing`. | Leave the code; add one README line that the overlay goes in `overlays` (every stage), not `crossOverlays`. Alternatives: `final.buildPackages.chippy or final.chippy` (evaluates again but runs the target chippy), or a `callPackage` restructure. | worth doing |
| 5 | low | `checks/default.nix:134` | `builtins.tryEval` turns any cross-eval error into the generic check message; with the old overlay the real `makeWrapper/makeShellWrapper must be in nativeBuildInputs` is lost. | confirmed (lenses, adversary-haiku; verifier reran both directions). | `pkg: builtins.seq pkg.drvPath (builtins.elem …)`: still fails on the bug, with the real message. | worth doing |

Dropped: 1 (dfn-mounter in the check duplicates depthfinder: the intent names it, and a failure there would be a real
cross-eval break of a shipped package).

- Gate 2, review-code: report: 2026-12-04

Picks: 1, 2, 3, 4, 5

Fixed 2026-12-04: 1
Fixed 2026-12-04: 2
Fixed 2026-12-04: 3
Fixed 2026-12-04: 4
Fixed 2026-12-04: 5

Fix check (fresh opus agent, PASS on all five): the extended `cross-overlay` fails with its own message when only the
`makeBinaryWrapper` line is reverted, and with the original `makeWrapper` bug reintroduced it now surfaces
`makeWrapper/makeShellWrapper must be in nativeBuildInputs`. `cross.buildPackages.chippy` is the native
`vbpwjpiw…-chippy-1.1.7` (x86_64 launcher, runs with binfmt emptied); cross `chippy` uses the x86_64-hosted aarch64
gcc. Native out paths are unchanged. Not checked: a full cross build with the Nix daemon's binfmt turned off.

## Tasks

Fix 1–5: tracked in [flow.md](../features/overlay-cross-compile-chippy-apps/flow.md) **Tasks**; files clean.

## Rulings

## Parking lot

## Deviations

## Skipped

- security lens: the diff touches no input parsing, auth, network, secrets or dependencies.
- naming-domain lens: no glossary or spec.
- built-in `code-review`: the tree has uncommitted work; the neutral correctness brief ran instead.


## Run verdict

worked as a whole: yes; clean: no (2026-12-04)
