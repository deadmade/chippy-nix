---
flow: fix
phase: done
now: "Done: kept on master; push it to close issue #9."
---

# Chippy 1.1.9 vendorHash: flow

## Request

Hey, could we pls fix https://github.com/deadmade/chippy-nix/issues/9

## Artifacts

- Issue: https://github.com/deadmade/chippy-nix/issues/9 ("Automated update failed: Chippy", open; latest failure 2026-12-31: 1.1.7 -> 1.1.9)
- Latest failing run: https://github.com/deadmade/chippy-nix/actions/runs/52958839563

## Gates

- Gate 1, cause approved: 2026-12-31
- Gate 2, /review-code's findings: 2026-12-31, Picks: 2, 3, 5
- Gate 3, decisions approved: 2026-12-31

## Skipped

- naming-domain lens: no glossary, no spec. Accepted 2026-12-31.
- The built-in code review: the review agent could not start agents. Accepted 2026-12-31.

- Own branch / worktree: the user wants fixes built on `master` in this repo (memory `stay-on-master`, 2026-12-04). Accepted 2026-12-31.

## Grounding

- Code path: `pkgs/default.nix` `chippy` -> `buildGoModule`; `vendorHash` pins the `-go-modules` fixed-output derivation (`proxyVendor = true`). Version comes from `flake.lock`; Go is picked from upstream `go.mod` by `pkgs/go-toolchain.nix`.
- Upstream V-1.1.7..V-1.1.9 (verified, git diff): `go.mod` raises `go` 1.27.4 -> 1.27.5, adds `golang.org/x/crypto`, bumps `x/sys`, `x/term`, `x/text`; `go.sum` changes to match. All three patches apply in order to V-1.1.9 (measured, `git apply`).
- Upstream breaking changes (verified, changelogs): libtls enforces TLS 1.3 by default (1.1.8, also affects libhttp; `TLSMINVERSION = TLS12` restores); `TlsOpen` lost its verify argument (1.1.9, use `TLSVERIFY`); `HttpDownloadToFile` returns err on non-2xx; libhttp header and 1xx limits; parser depth limit 100000.
- Blast radius: chippy is a build input of `chippy-boxflinger`, `depthfinder`, `dfn-mounter`, the dev shell, the NixOS module and all checks. The nixpkgs refresh touches every package.
- The nightly commits only `flake.nix flake.lock` and has no step that edits `vendorHash`, so it cannot land a release whose `go.sum` changed.
- Local master was 4 commits behind origin/master; fast-forwarded to 174d17d before the build (the workflow file differed).

## Findings

### Reproduction (measured, 2026-12-31, scratch worktree of origin/master 174d17d)

`chippy-src` tag set to V-1.1.9, `nix flake update chippy-src`, `nix build .#chippy`:

```
error: Chippy requires Go >= 1.27.5; refresh nixpkgs to provide a compatible go_1_27 toolchain
```

After `nix flake update nixpkgs` (c555305 -> 0a961f2, 2026-12-29), `nix build .#chippy.goModules`:

```
error: hash mismatch in fixed-output derivation '/nix/store/avmacfg0...-chippy-1.1.9-go-modules.drv':
         specified: sha256-ahScY7vHz6ArYu6tPybQBw8i53mRfaKzJpvMxNFm2DE=
            got:    sha256-DhRhAqmftICxiJ8GK7xtic2oj7PQuFIHXBSe71wJeO0=
```

Same derivation and hashes as CI run 52958839563.

### Cause

`vendorHash` in `pkgs/default.nix` still pins the Go modules of 1.1.7, while 1.1.8 changed `go.sum`. Until recently a second cause hid it: nixpkgs had no Go 1.27.5 (runs 49148353221, 50789772788 and 51039425795 fail on that, before the hash is reached).

Hypothesis test (measured, scratch, since removed): with the new hash, `nix flake check -L` exits 0, "all checks passed!" (x86_64-linux; aarch64-linux not built).

### Task 1 runs (measured, author's, 2026-12-31)

The workflow's "Build and test" step, extracted from the YAML and run with real Nix in throwaway clones of 174d17d bumped to V-1.1.9:

- Old step: EXIT=1, Go 1.27.5 missing, nixpkgs refreshed, then the vendorHash mismatch (same hashes as CI).
- New step, same start: EXIT=0; nixpkgs refreshed, hash updated, "all checks passed!".
- New step, nixpkgs already fresh: EXIT=0; only the hash updated.
- New step, patch 0002 broken on purpose: EXIT=1 after one nixpkgs refresh, hash untouched.

Working tree: `nix flake check -L` EXIT=0, "all checks passed!"; `actionlint` EXIT=0; `nix fmt -- --ci` 0 changed.

### Proof (fresh agent, scratch worktrees of fa32fc0, 2026-12-31; workflow wf_1d09d13c-b09)

- With the fix: `nix flake check -L` EXIT=0; `nix build --rebuild` of `.#chippy.goModules` and `.#chippy` EXIT=0.
- Before (hash and workflow restored to the base, pins kept): EXIT=1, one failed build, the vendorHash mismatch.
- Workflow step from 174d17d bumped to V-1.1.9: before EXIT=1 on the mismatch; after EXIT=0 with the same `vendorHash` and nixpkgs revision as this tree.

## Options

### Fix

Picked: B — bump to 1.1.9 with the new hash, and the nightly refreshes `vendorHash` itself (approved at Gate 1).

- **A (recommended): bump and new hash.** Pin `chippy-src` to V-1.1.9, refresh `nixpkgs`, set the new `vendorHash`. Files: `flake.nix`, `flake.lock`, `pkgs/default.nix`.
- **B: A, plus the nightly refreshes `vendorHash` itself.** The build step reads the reported hash, writes it, retries, and commits `pkgs/default.nix` too. Extra file: `.github/workflows/update-flake-inputs.yml`. Can only be fully proven by a real nightly run.

Regression check: `nix flake check -L` with the new pins; red with the old hash, green with the new one.

## Plan review

## Tasks

Task 1: base bdf8f8cb012f79931a40b51de9a528400f22fd55. Files: `flake.nix`, `flake.lock`, `pkgs/default.nix`, `.github/workflows/update-flake-inputs.yml`. Result: files clean.

Fix 2: base a6f251c2720b29b390808c9256e3b49290793bbb. Files: `.github/workflows/update-flake-inputs.yml`. Result: files clean.
Fix 3: base a6f251c2720b29b390808c9256e3b49290793bbb. Files: `README.md`. Result: files clean.
Fix 5: no code; the commit message carries it.

## Rulings

- 2026-12-31, Task 1: the proof keeps the V-1.1.9 and nixpkgs pins and reverts only the hash and the workflow — the bump triggers the bug, the hash and the workflow are the fix — if wrong, the proof fails with another error than issue #9. confirmed 2026-12-31
- 2026-12-31, Task 1: the nightly repairs each cause at most once, hash first when Nix reports the mismatch, else nixpkgs — a hash mismatch does not need new nixpkgs — if wrong, a release that needs a second hash update stays red and is reported. confirmed 2026-12-31

## Parking lot

- `README.md:136`: hand-set `vendorHash` advice; done as Fix 3.
- Boxflinger V-1.0.13 `BFKittyDrawImage` and `BFKittyDrawImageAuto` call `HttpBase64Encode`, removed in Chippy 1.1.6 (review finding 1, already broken before this change): report it upstream or patch the package. — follow-up (confirmed 2026-12-31)
- No repeatable test for the nightly repair loop (review finding 4). — dropped (confirmed 2026-12-31)

## Deviations

## Walkthrough

| goal | plan task | file:line | test |
| ---- | --------- | --------- | ---- |
| Chippy 1.1.9 builds | Task 1 | `flake.nix:10`, `flake.lock`, `pkgs/default.nix:93` | `nix flake check -L` |
| The nightly refreshes a stale `vendorHash` and commits it | Task 1 | `.github/workflows/update-flake-inputs.yml:67-110,117` | the step run in throwaway clones |

## Review

- Verdict: ready (0 to fix before merge, 5 worth doing, all confirmed by a fresh verifier). Audit: `docs/audits/2026-12-31-review-chippy-1-1-9-vendor-hash.md`. No claims left unchecked by the docs lens.
- Fixed 2 and 3 (fresh fix check: PASS, PASS; workflow wf_f9ef6824-cf5); 5 is carried by the commit message.
- interrogate (fable, opus, sonnet, haiku; run after the review, at the user's pick): no finding breaks the intent. Opus and sonnet found none. Dropped 2: fable's (a failing builder that prints the exact mismatch text gets `vendorHash` rewritten; rerun: rc=1, nothing committed) and haiku's (the refresh warning always names Go drift; wording from before this change, still ends red).

## Learned

- `docs/solutions/stale-vendorhash-on-chippy-bump.md`: the cause, and why `--override-input` hides a stale `vendorHash`.

## Run verdict

- Worked as a whole: yes; clean: yes. By Decide's rules, 2026-12-31.
