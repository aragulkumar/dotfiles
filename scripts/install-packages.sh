#!/usr/bin/env bash
# Install every package this setup uses: packages/pacman.txt, packages/aur.txt,
# and the CPU microcode and NVIDIA driver that match this machine.
#
# Usage: scripts/install-packages.sh [--yes] [--dry-run]
#   --yes      skip confirmations, including yay's review of AUR build files
#   --dry-run  show what would be installed, change nothing
#
# Exit status: 0 all installed, 3 only some AUR packages failed, 1 anything else.
set -euo pipefail
REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"

DRY_RUN=0
CONFIRM=()
for arg in "$@"; do
  case "$arg" in
    -y|--yes) CONFIRM=(--noconfirm) ;;
    -n|--dry-run) DRY_RUN=1 ;;
    -h|--help) sed -n '2,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

if [ "$(id -u)" -eq 0 ]; then
  echo "error: run this as your normal user; it asks for sudo when needed." >&2
  exit 1
fi

read_list() { sed -E 's/#.*//; s/[[:space:]]+//g; /^$/d' "$REPO_DIR/packages/$1"; }

has_nvidia_gpu() {
  local dev
  for dev in /sys/bus/pci/devices/*; do
    [ -r "$dev/vendor" ] || continue
    [[ "$(<"$dev/vendor")" == 0x10de && "$(<"$dev/class")" == 0x03* ]] && return 0
  done
  return 1
}

hardware_packages() {
  case "$(awk -F': *' '/^vendor_id/ { print $2; exit }' /proc/cpuinfo)" in
    GenuineIntel) echo intel-ucode ;;
    AuthenticAMD) echo amd-ucode ;;
  esac
  has_nvidia_gpu || return 0
  # nvidia-open covers the GTX 16 / RTX 20 series and newer.
  if pacman -Qq linux >/dev/null 2>&1; then echo nvidia-open
  elif pacman -Qq linux-lts >/dev/null 2>&1; then echo nvidia-open-lts
  else echo nvidia-open-dkms; fi
  printf '%s\n' nvidia-utils libva-nvidia-driver egl-wayland
}

mapfile -t REPO_PKGS < <(read_list pacman.txt)
mapfile -t AUR_PKGS < <(read_list aur.txt)
mapfile -t HW_PKGS < <(hardware_packages)

echo "official packages: ${#REPO_PKGS[@]}, AUR packages: ${#AUR_PKGS[@]}"
echo "for this machine:  ${HW_PKGS[*]:-nothing extra}"
if [[ " ${HW_PKGS[*]} " == *" nvidia-open-dkms "* ]]; then
  echo "note: also install the headers for your kernel, e.g. linux-zen-headers"
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo "official: ${REPO_PKGS[*]}"
  echo "AUR:      ${AUR_PKGS[*]}"
  exit 0
fi

sudo pacman -Syu --needed "${CONFIRM[@]}" "${REPO_PKGS[@]}" "${HW_PKGS[@]}"

if ! command -v yay >/dev/null 2>&1; then
  echo "building yay (AUR helper)"
  build="$(mktemp -d)"
  trap 'rm -rf "$build"' EXIT
  git clone -q --depth=1 https://aur.archlinux.org/yay.git "$build/yay"
  (cd "$build/yay" && makepkg -sri "${CONFIRM[@]}")
fi

yay -S --needed "${CONFIRM[@]}" "${AUR_PKGS[@]}" || true

# One broken build stops yay's whole batch, so retry whatever is missing one by one.
failed=()
for pkg in "${AUR_PKGS[@]}"; do
  pacman -Qq "$pkg" >/dev/null 2>&1 && continue
  yay -S --needed "${CONFIRM[@]}" "$pkg" || true
  pacman -Qq "$pkg" >/dev/null 2>&1 || failed+=("$pkg")
done

if [ "${#failed[@]}" -gt 0 ]; then
  echo "warning: these AUR packages did not install: ${failed[*]}" >&2
  echo "         try again later with: yay -S ${failed[*]}" >&2
  exit 3
fi
echo "all packages installed"
