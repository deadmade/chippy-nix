# Review: chippy-1-1-9-vendor-hash

branch: master ← origin/master (174d17d), 4 files (`flake.nix`, `flake.lock`, `pkgs/default.nix`, `.github/workflows/update-flake-inputs.yml`), +45 −22, 0 commits + uncommitted. Called by /fix; run record in `docs/features/chippy-1-1-9-vendor-hash/flow.md`. `docs/features/evaluate-flake-parts/` is out of scope.

Verdict: ready (0 to fix before merge, 5 worth doing); every finding confirmed by a second, independent agent
Lenses: combined (the reviewing agent could not start agents): correctness (neutral brief: the built-in review needs agents), lean, tests, docs, security (fallback brief), risk, naming-pattern, naming-meaning.
Checks (author's run, 174d17d + uncommitted tree, not repeated): `nix flake check -L` on x86_64-linux, `actionlint` with shellcheck, `nix fmt -- --ci`, all green.

## Findings

Picks: 2, 3, 5
Fixed 2026-12-31: 2, 3 (5: commit message)

| #   | severity | where | finding | evidence | fix (recommended) | bucket |
| --- | -------- | ----- | ------- | -------- | ----------------- | ------ |
| 1   | med | `flake.nix:14` (boxflinger V-1.0.13), `checks/boxflinger.chp:5` | Already broken before this change: any script that calls Boxflinger's `BFKittyDrawImage` or `BFKittyDrawImageAuto` aborts, because they call `HttpBase64Encode`, which Chippy 1.1.6 removed. | confirmed. Boxflinger `src/primitives/kitty.chh:33,94`; `changelog/V-1.1.6.txt:24`. Scripts calling each function, run with this tree's Chippy 1.1.9 and with HEAD's 1.1.7: all four runs exit 1 with "Runtime Error: 'HttpBase64Encode' is not defined". The check only loads the library. V-1.0.13 is the latest release, and Boxflinger's default branch still has the call. depthfinder and dfn-mounter bundle both functions but never call them (grepped), so those programs are not hit. The audit of 2026-12-04 (`chippy-1-1-7-patch-0002`, finding 2) says "The flake's own programs don't use any of these"; that misses the packaged Boxflinger library. | Not in this change. Report it to ideumi/boxflinger, or patch the package: load `libbase64.chh` and call `Base64Encode`. Tried on a copy of the library: both functions then run and exit 0 on 1.1.7 and 1.1.9. | worth doing |
| 2   | low | `.github/workflows/update-flake-inputs.yml:172` | The failure issue now says "A stale `vendorHash` is updated automatically", but when a release breaks a patch and also changes `go.sum`, the nightly never reaches the hash and commits nothing, so whoever regenerates the patches and bumps by hand must also set the hash and is told they need not. | confirmed. nixpkgs `pkgs/build-support/go/module.nix:120` passes `patches` to the go-modules derivation. Built in a scratch copy with the old hash and a broken hunk in patch 0002: fails in `patchPhase` ("Hunk #2 FAILED"), the log has no `specified:` line, and the workflow's `update_vendor_hash` leaves the file unchanged. With the patches intact, the same copy reports the mismatch. Low, because Nix reports the right hash on the next hand build. | Replace the sentence: "If you bump by hand and `go.sum` changed, also set `vendorHash` in `pkgs/default.nix` to the hash Nix reports." | worth doing |
| 3   | low | `README.md:135-136` | The README still lists "`vendorHash` changed. Set it to the hash Nix reports" as a usual cause of a failed nightly bump, but a stale hash alone no longer fails the nightly: it repairs it itself. | confirmed. `README.md:132-136` against `update-flake-inputs.yml:78-95`. Also deferred, not decided, in flow.md's Parking lot (`flow.md:96`). | "**`vendorHash` changed.** The workflow updates it itself; when bumping by hand, set it to the hash Nix reports in `pkgs/default.nix`." | worth doing |
| 4   | low | `.github/workflows/update-flake-inputs.yml:78-104` | No repeatable test covers the repair loop: a later edit that breaks the hash parsing passes every check and shows only when a nightly bump fails. | confirmed. Ran the function on the log of CI run 52958839563 with HEAD's `pkgs/default.nix`: it gives exactly this tree's file. With `got: +` at :82 changed to `gott: +` it updates nothing. `check.yml` runs only `nix fmt -- --ci` (nixfmt) and `nix flake check -L`, and no file in `checks/` reads the workflow. | Leave it: a failure is loud (red job, issue) and commits nothing, and option B was approved knowing only a nightly run fully proves it (`flow.md:76-79`). If a test is wanted, move the function to a script in `.github/` and check it against a saved log excerpt. | worth doing |
| 5   | low | `flake.nix:10` | The bump passes upstream's 1.1.8 and 1.1.9 breaking changes to users' scripts, and landing it by hand leaves issue #9 open, because the nightly closes the issue only in a run where it bumps the input itself. | confirmed. Upstream `changelog/V-1.1.8.txt` and `V-1.1.9.txt`, "FYI Breaking". A script calling `TlsOpen("127.0.0.1", 1, true)` runs on 1.1.7 and exits 1 on 1.1.9 ("Too many args passed into 'TlsOpen'. Expected 2, got 3"). `update-flake-inputs.yml:122` needs `should_update == 'true'`, and `update-flake-input.sh:97-98` skips when the tags match; issue #9 is open. The sources of Boxflinger, depthfinder and dfn-mounter contain no `Tls*` function or `HttpDownloadToFile` (grepped). | No code: in the commit message write "Fixes #9" and name the changes: libtls and libhttp require TLS 1.3 by default (`TLSMINVERSION = TLS12` restores the old behaviour), `TlsOpen` lost its verify argument (`TLSVERIFY`), `HttpDownloadToFile` returns err on non-2xx, new libhttp header and 1xx limits, parser depth limit. | worth doing |

Dropped: 0 without a case.

Settled: a release that needs a second hash update stays red — `docs/features/chippy-1-1-9-vendor-hash/flow.md:92` (Rulings, "the nightly repairs each cause at most once").

Checked and clean by the lens agent, not re-checked by the verifier unless noted: `flake.lock` pins the commit of tag V-1.1.9 (3a49e32; the verifier confirmed it with `git ls-remote`) and the head of nixos-unstable (0a961f2). The replacement hash is limited to base64 characters, so the build log can't inject into `sed`. An automatically accepted hash still can't bring in modules that `go.sum` rejects: the main build runs without `-mod=vendor` under `proxyVendor` (`module.nix:163-168`; read, not run).

## Tasks

## Rulings

## Parking lot

## Deviations

## Skipped

- Built-in `code-review`: needs agents; the neutral brief ran.
- `security-review` skill: not used; the fallback brief ran.
- naming-domain: the repo has no glossary and the run no spec.
- pstack `interrogate`: not run by the calling flow.

## Run verdict
