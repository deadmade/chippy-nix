# Review: chippy-1-1-7-patch-0002

fix: base cf751d2 (master cbc31c1 + staged cleanup) → working tree, 4 files (flake.nix, flake.lock, patches/0002, patches/0003), +24 −27, uncommitted. Called inline by /fix; run record in `docs/features/chippy-1-1-7-patch-0002/flow.md`.

Verdict: ready (0 to fix before merge, 2 worth doing)
Lenses: combined (small diff, one opus agent): correctness (neutral brief: tree has uncommitted work), lean, tests, docs, security, risk; skipped naming-* (no names added or renamed); pstack `interrogate` offered, skipped by the user.
Checks: `nix flake check -L` on x86_64-linux, all passed (author's run, cbc31c1 + uncommitted tree). Independent forced rebuild (`nix build --rebuild -L .#chippy.goModules` and `.#chippy`, scratch worktree of 2aa7de8): patchPhase applied 0001, 0002, 0003 with no Hunk/FAILED lines, `NIX_EXIT=0` both.

## Findings

| #   | severity | where | finding | evidence | fix (recommended) | bucket |
| --- | -------- | ----- | ------- | -------- | ----------------- | ------ |
| 1   | low | `checks/default.nix:58-74`; `patches/0002-patch-load-function-for-CHIP_LIB_PATH.patch:46-53` | No check exercises load()'s halt path, the code the regenerated hunk 3 had to keep: both load() checks load libraries that fall off the end, so `halted` is never true. A future regeneration that drops `if halted { return res.Halt(value) }` would still pass `nix flake check`. | confirmed: patch :46 `+\tvalue, halted, err := mod.Run(resolvedPath, …)`, :53 ` \tif halted {`; `grep -rn 'halt\|return' checks/*.chp` → nothing; upstream `doc/exit.chpdoc` (V-1.1.7): "a global-scope return in it ends the program". | Add one runCommand check: `CHIP_LIB_PATH` dir with `halt.chh` = `return 3;`, script `load("halt.chh"); Println("not reached");`, assert exit 3 and no "not reached". | worth doing |
| 2   | low | `flake.nix:10` (chippy-src V-1.1.5 → V-1.1.7), reaching `module.nix` and the dev shell | The bump passes upstream's 1.1.6/1.1.7 breaking changes to users' own scripts: `off()` removed, `HttpBase64Encode/Decode` moved to `libbase64.chh` as `Base64Encode/Decode`, `HTTPMAXHEADERS/HTTPMAXBODY` → `HTTPMAXSIZE`, a global-scope `return` (also in a load()ed file) now ends the process. The flake's own programs don't use any of these (grepped). | confirmed: `git show V-1.1.6:changelog/V-1.1.6.txt` and `V-1.1.7:changelog/V-1.1.7.txt`, "FYI Breaking" sections. | No code change: name the breaking items, pointing to upstream's changelog, in the commit/PR text for this bump. | worth doing |

Dropped: 0.

- Gate 2, review-code: report: 2026-12-04
Picks: 1, 2
Fixed 2026-12-04: 1 (check `chippy-load-halt`: fails on a mutant without the halt branch, passes on the real build; fresh fix check PASS, workflow wf_d32b46af-a9e)
Fixed 2026-12-04: 2 (no code: the breaking items go into the commit message at Decide)

Not exercised by any check (reviewer): `combine run`, `combine test`, load()'s not-found message, the halt path, aarch64-linux, the dev shell.

## Tasks

## Rulings

## Parking lot

## Deviations

## Skipped

- naming lenses: the diff adds or renames no names.
- pstack `interrogate`: offered, the user skipped it (2026-12-04).

## Run verdict
