# Cross-compiling Chippy apps through the overlay: "makeWrapper/makeShellWrapper must be in nativeBuildInputs", or Exec format error without binfmt

- **Seen:** 2026-12-04, `import nixpkgs { localSystem = "x86_64-linux"; crossSystem = "aarch64-linux"; overlays = [ chippy-nix.overlays.default ]; }`:
  `depthfinder.drvPath` / `dfn-mounter.drvPath` → `error: makeWrapper/makeShellWrapper must be in nativeBuildInputs`.
- **Cause:** an overlay's `final.<pkg>` isn't spliced (only `callPackage` arguments are), so `final.chippy`,
  `final.makeWrapper` and `final.makeBinaryWrapper` in `nativeBuildInputs` (`pkgs/default.nix`) were the
  target-platform packages. The target `makeWrapper` throws at evaluation; the target `chippy` and the target
  `makeBinaryWrapper`'s gcc are aarch64 binaries that only run under binfmt. Taking them from `final.buildPackages`
  needs `buildPackages` to contain the overlay, so `flake.nix` builds `packages` with `appendOverlays` instead of a
  `lib.fix` over plain nixpkgs (which has no `chippy` in `buildPackages`). `crossOverlays` still can't work: it only
  reaches the host stage.
- **Fix:** `final.buildPackages.{chippy,makeWrapper,makeBinaryWrapper}` in `nativeBuildInputs`, `appendOverlays` in
  `flake.nix`, and the eval-only `cross-overlay` check in `checks/default.nix` (asserts the build-time `chippy` is the
  native one and each package lists the build-platform tools). Native out paths stayed identical.
- **Spot it next time:** this machine registers aarch64 and riscv64 binfmt (`/proc/sys/fs/binfmt_misc`), so a wrong
  cross build still succeeds and `file` on its output looks right. Check the ELF type of every tool the build runs
  (`od -An -tx1 -j18 -N2 <file>`: `b7 00` aarch64, `3e 00` x86_64), and run it with emulation removed:
  `unshare -Ur --mount sh -c 'mount -t binfmt_misc none /proc/sys/fs/binfmt_misc && <tool> …'`.
