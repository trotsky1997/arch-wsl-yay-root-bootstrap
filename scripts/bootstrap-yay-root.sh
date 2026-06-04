#!/usr/bin/env bash
set -euo pipefail

aur_url="${AUR_URL:-https://aur.archlinux.org}"
build_root="${YAY_BUILD_ROOT:-/tmp/yay-root-build}"
bootstrap_dir="${YAY_BOOTSTRAP_DIR:-/tmp/yay-bootstrap}"
install_bin="${INSTALL_BIN:-/usr/local/bin}"
keep_debug="${YAY_INSTALL_DEBUG:-0}"
keep_proxy="${YAY_KEEP_PROXY:-0}"

die() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "missing command: $1"
}

as_root() {
  [[ ${EUID:-$(id -u)} -eq 0 ]] || die "run as root"
}

is_arch() {
  [[ -r /etc/os-release ]] && grep -q '^ID=arch$' /etc/os-release
}

write_executable() {
  local path="$1"
  local tmp
  tmp="$(mktemp)"
  trap 'rm -f "$tmp"' RETURN
  cat >"$tmp"
  install -m 0755 "$tmp" "$path"
}

install_packages() {
  pacman -S --needed --noconfirm base-devel git go
}

install_wrappers() {
  mkdir -p "$install_bin"

  write_executable "$install_bin/aur-git-no-proxy" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

exec /usr/bin/env \
  -u http_proxy \
  -u https_proxy \
  -u HTTP_PROXY \
  -u HTTPS_PROXY \
  -u all_proxy \
  -u ALL_PROXY \
  /usr/bin/git "$@"
EOF

  write_executable "$install_bin/aur-makepkg-as-nobody" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
  workdir=$(pwd -P)
  if [[ ! -f "$workdir/PKGBUILD" ]]; then
    printf 'aur-makepkg-as-nobody: no PKGBUILD in %s\n' "$workdir" >&2
    exit 2
  fi

  chown -R nobody:nobody "$workdir"
  exec /usr/bin/runuser -u nobody -- /usr/bin/env \
    HOME="$workdir" \
    XDG_CACHE_HOME="$workdir/.cache" \
    http_proxy= \
    https_proxy= \
    HTTP_PROXY= \
    HTTPS_PROXY= \
    all_proxy= \
    ALL_PROXY= \
    /usr/bin/makepkg "$@"
fi

exec /usr/bin/makepkg "$@"
EOF

  write_executable "$install_bin/yay" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

if [[ "${YAY_KEEP_PROXY:-0}" == "1" ]]; then
  exec /usr/bin/yay "$@"
fi

exec /usr/bin/env \
  -u http_proxy \
  -u https_proxy \
  -u HTTP_PROXY \
  -u HTTPS_PROXY \
  -u all_proxy \
  -u ALL_PROXY \
  /usr/bin/yay "$@"
EOF
}

build_and_install_yay() {
  need_cmd runuser
  getent passwd nobody >/dev/null || die "system user 'nobody' not found"

  rm -rf "$bootstrap_dir"
  mkdir -p "$bootstrap_dir"

  env_proxy_args=()
  if [[ "$keep_proxy" != "1" ]]; then
    env_proxy_args=(-u http_proxy -u https_proxy -u HTTP_PROXY -u HTTPS_PROXY -u all_proxy -u ALL_PROXY)
  fi

  env "${env_proxy_args[@]}" git clone "$aur_url/yay.git" "$bootstrap_dir"
  chown -R nobody:nobody "$bootstrap_dir"

  runuser -u nobody -- /usr/bin/env \
    HOME="$bootstrap_dir" \
    XDG_CACHE_HOME="$bootstrap_dir/.cache" \
    http_proxy= \
    https_proxy= \
    HTTP_PROXY= \
    HTTPS_PROXY= \
    all_proxy= \
    ALL_PROXY= \
    bash -lc 'cd "$1" && makepkg -s --noconfirm' _ "$bootstrap_dir"

  local packages=("$bootstrap_dir"/yay-[0-9]*-*.pkg.tar.zst)
  [[ -e "${packages[0]}" ]] || die "yay package was not built"

  if [[ "$keep_debug" == "1" ]]; then
    local debug_packages=("$bootstrap_dir"/yay-debug-[0-9]*-*.pkg.tar.zst)
    [[ -e "${debug_packages[0]}" ]] || die "yay-debug package was not built"
    packages+=("${debug_packages[@]}")
  fi

  pacman -U --noconfirm "${packages[@]}"
}

configure_yay() {
  mkdir -p "$build_root" /root/.config/yay

  "$install_bin/yay" -Y --save \
    --aururl "$aur_url" \
    --makepkg "$install_bin/aur-makepkg-as-nobody" \
    --git "$install_bin/aur-git-no-proxy" \
    --builddir "$build_root" \
    --answerclean All \
    --answerdiff None \
    --answeredit None \
    --removemake \
    --cleanafter
}

smoke_test() {
  "$install_bin/yay" --version
  "$install_bin/yay" -Ss --aur yay-bin >/dev/null
}

main() {
  as_root
  is_arch || die "this script is intended for Arch Linux"

  need_cmd pacman
  need_cmd grep
  need_cmd install
  need_cmd mktemp

  install_packages
  build_and_install_yay
  install_wrappers
  configure_yay
  smoke_test

  printf '\nyay is installed and configured for root-only Arch/WSL use.\n'
  printf 'Use: yay -S <aur-package>\n'
}

main "$@"
