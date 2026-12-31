# chippy-nix

Nix flake packaging for [Chippy](https://github.com/ideumi/chippy), the `chippy` interpreter, its standard library, and related tooling.

## Packages

On `x86_64-linux` and `aarch64-linux`:

| Package             | Contents                                                       |
| ------------------- | -------------------------------------------------------------- |
| `chippy` (default)  | The `chippy` interpreter with its standard library and docs    |
| `chippy-boxflinger` | The Boxflinger terminal UI library (`lib/chippy/libboxflinger.chh`) |
| `chippy-nvim`       | Vim/Neovim syntax highlighting (`syntax/`, `ftdetect/`)        |
| `depthfinder`       | The `dfn` terminal file manager                                |
| `dfn-mounter`       | The `dfn-mounter` TUI disk mounter                             |

The pre-rename names `chiplang`, `chiplang-nvim`, `chiplang-boxflinger` and
`boxflinger` still work as aliases.

## Library search path

`chippy` searches for libraries passed to `load()` and `chippy combine` in:

1. the current directory (or the path as given),
2. each directory in `CHIP_LIB_PATH` (colon-separated),
3. its own standard library,
4. for `chippy combine` only, the `Paths` listed in the project's `combine.chp`.

So the standard library always works, and additional libraries such as
Boxflinger only need to be added to `CHIP_LIB_PATH`:

```bash
export CHIP_LIB_PATH=$(nix build --no-link --print-out-paths github:deadmade/chippy-nix#chippy-boxflinger)/lib/chippy
```

`chippy doc <topic>` reads the documentation shipped with the package.

## Quick start

```bash
nix run github:deadmade/chippy-nix -- script.chp
nix run github:deadmade/chippy-nix#depthfinder
```

## Use in your flake

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    chippy-nix.url = "github:deadmade/chippy-nix";
  };

  outputs = { nixpkgs, chippy-nix, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      chippy = chippy-nix.packages.x86_64-linux;
    in
    {
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = [ chippy.chippy ];
        CHIP_LIB_PATH = "${chippy.chippy-boxflinger}/lib/chippy";
      };
    };
}
```

`overlays.default` adds the same packages to your nixpkgs instead, built with
your nixpkgs. Chippy requires a recent Go: if your nixpkgs lacks the version
Chippy's `go.mod` asks for, evaluation fails with the required version.
To cross-compile, pass the overlay in `overlays`, not `crossOverlays`: the
build runs `chippy` from the build platform's package set.

## NixOS module

```nix
{
  imports = [ chippy-nix.nixosModules.default ];

  programs.chippy = {
    enable = true;
    boxflinger.enable = true;
  };
}
```

| Option                                | Default             | Effect                                                         |
| ------------------------------------- | ------------------- | -------------------------------------------------------------- |
| `programs.chippy.enable`              | `false`             | Install `chippy` and set `CHIP_LIB_PATH`                       |
| `programs.chippy.package`             | this flake's chippy | Interpreter to install                                         |
| `programs.chippy.extraLibraryPath`    | `null`              | Extra directory appended to `CHIP_LIB_PATH`                    |
| `programs.chippy.boxflinger.enable`   | `false`             | Add Boxflinger to `CHIP_LIB_PATH` (needs `enable`)             |
| `programs.chippy.boxflinger.package`  | this flake's        | Boxflinger package to use                                      |
| `programs.chippy.dfn-mounter.enable`  | `false`             | Install `dfn-mounter` (works without `enable`)                 |
| `programs.chippy.dfn-mounter.package` | this flake's        | dfn-mounter package to install                                 |

`dfn-mounter` needs the udisks2 daemon: set `services.udisks2.enable = true;`.
The module warns if it is missing.

The former `programs.chiplang.*` options still work and emit a deprecation
warning pointing at `programs.chippy.*`.

## Editor support

Add `chippy-nvim` as a plugin in your Vim or Neovim configuration.

## Development

```bash
nix develop        # chippy, Go, gopls, dfn, dfn-mounter, treefmt; Boxflinger on CHIP_LIB_PATH
nix fmt            # format all Nix files
nix flake check    # build every package and run all checks
```

CI runs `nix fmt -- --ci` and `nix flake check` on pushes to `master` and on every pull request.

Layout:

- `pkgs/default.nix` — the overlay that defines every package
- `pkgs/go-toolchain.nix` — picks a Go toolchain that satisfies Chippy's `go.mod`
- `patches/` — patches that make Chippy search `CHIP_LIB_PATH`
- `module.nix` — the NixOS module
- `checks/` — `nix flake check` tests

### Updating upstream versions

Each upstream project is pinned by the release tag in its `flake.nix` input URL.
That tag is the only place a version is written: package versions are read from
`flake.lock`. To bump one by hand, change the tag and run
`nix flake update <input>`.

A nightly workflow (`.github/workflows/update-flake-inputs.yml`) does this
automatically and opens an issue when a bump fails. The usual causes:

- **A patch no longer applies.** Regenerate it against a checkout of the new tag.
- **`vendorHash` changed.** The workflow updates it itself. When bumping by
  hand, set it to the hash Nix reports in `pkgs/default.nix`.
- **Go is too old.** The workflow already retries with a refreshed nixpkgs; if
  that still fails, wait for nixpkgs to ship the required Go.
