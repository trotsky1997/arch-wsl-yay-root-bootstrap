# Arch WSL yay root bootstrap

Bootstrap `yay` on an Arch Linux WSL install that is intentionally used as
`root`, without creating a persistent normal user.

Arch's `makepkg` refuses to run as `root`. This script keeps the interactive
surface root-friendly while running AUR build steps through the system `nobody`
account.

## Install

Run as root on Arch Linux:

```bash
./scripts/bootstrap-yay-root.sh
```

The script will:

- install `base-devel`, `git`, and `go`
- clone the `yay` AUR package into `/tmp/yay-bootstrap`
- build `yay` as `nobody`
- install the generated package with `pacman -U`
- install wrappers under `/usr/local/bin`
- configure root's `yay` to build in `/tmp/yay-root-build`

## Usage

After bootstrap:

```bash
yay -S <aur-package>
```

The installed wrappers are:

- `/usr/local/bin/yay`: clears broken local proxy variables unless `YAY_KEEP_PROXY=1`
- `/usr/local/bin/aur-git-no-proxy`: clears proxy variables for AUR git access
- `/usr/local/bin/aur-makepkg-as-nobody`: runs `makepkg` as `nobody` when invoked as root

## Options

Environment variables:

- `AUR_URL`: defaults to `https://aur.archlinux.org`
- `YAY_BUILD_ROOT`: defaults to `/tmp/yay-root-build`
- `YAY_BOOTSTRAP_DIR`: defaults to `/tmp/yay-bootstrap`
- `INSTALL_BIN`: defaults to `/usr/local/bin`
- `YAY_KEEP_PROXY=1`: keep existing proxy variables
- `YAY_INSTALL_DEBUG=1`: also install the `yay-debug` package

## Caveat

`yay` still prints `Avoid running yay as root/sudo.` That warning is expected.
The important part is that `makepkg` itself runs as `nobody`.
