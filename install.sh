#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
BACKUP_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/blackshell/backups"
STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP_DIR="$BACKUP_ROOT/$STAMP"
MANIFEST="${XDG_STATE_HOME:-$HOME/.local/state}/blackshell/installed-files.tsv"
DRY_RUN=0
YES=0
INSTALL_INCOMPLETE=0

usage() {
  cat <<'EOF'
Usage: ./install.sh [--dry-run] [-y|--yes]

Installs BlackShell user configuration on Arch Linux or Ubuntu 24.04.
Existing files are backed up before they are changed. --dry-run performs
distribution checks and prints the actions without installing anything.
EOF
}

log() { printf '[BlackShell] %s\n' "$*"; }
warn() { printf '[BlackShell] WARNING: %s\n' "$*" >&2; }
die() { printf '[BlackShell] ERROR: %s\n' "$*" >&2; exit 1; }

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    -y|--yes) YES=1 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $arg" ;;
  esac
done

[[ "$EUID" -ne 0 ]] || die "Run this installer as your regular user, not as root."
[[ -r /etc/os-release ]] || die "Cannot identify this operating system (/etc/os-release missing)."
# shellcheck disable=SC1091
source /etc/os-release
DISTRO_ID="${ID,,}"
DISTRO_VERSION="${VERSION_ID:-unknown}"

case "$DISTRO_ID" in
  arch|endeavouros|manjaro) PACKAGE_FAMILY=arch ;;
  ubuntu)
    [[ "$DISTRO_VERSION" == 24.04* ]] || die "Ubuntu 24.04 is supported; detected Ubuntu $DISTRO_VERSION."
    PACKAGE_FAMILY=ubuntu
    ;;
  *) die "Unsupported distribution: $PRETTY_NAME. Supported: Arch Linux and Ubuntu 24.04 LTS." ;;
esac

log "Detected $PRETTY_NAME (version $DISTRO_VERSION)."
command -v sudo >/dev/null 2>&1 || die "sudo is required to install system packages."

run() {
  if (( DRY_RUN )); then
    printf '[dry-run]'; printf ' %q' "$@"; printf '\n'
  else
    "$@"
  fi
}

install_arch_packages() {
  command -v pacman >/dev/null 2>&1 || die "pacman is required for Arch package installation."
  local packages=(hyprland waybar kitty rofi-wayland wofi fastfetch zsh git python python-pip mako cava hyprpaper ttf-inter ttf-jetbrains-mono
    pyside6 qt6-wayland grim slurp wl-clipboard brightnessctl playerctl
    network-manager-applet pavucontrol swww polkit-gnome libnotify wireplumber)
  log "Installing Arch repository packages with pacman."
  run sudo pacman -S --needed --noconfirm "${packages[@]}"
  if command -v paru >/dev/null 2>&1; then
    log "AUR helper detected: paru. No AUR packages are required."
  elif command -v yay >/dev/null 2>&1; then
    log "AUR helper detected: yay. No AUR packages are required."
  else
    log "No AUR helper detected. BlackShell does not require AUR packages."
  fi
}

install_ubuntu_packages() {
  command -v apt-get >/dev/null 2>&1 && command -v apt-cache >/dev/null 2>&1 || die "apt-get and apt-cache are required for Ubuntu package installation."
  local packages=(hyprland waybar kitty rofi-wayland wofi fastfetch zsh git python3 mako-notifier fonts-inter fonts-jetbrains-mono
    python3-pyside6.qtwidgets python3-pyside6.qtwayland grim slurp wl-clipboard
    brightnessctl playerctl network-manager-gnome pavucontrol swww policykit-1-gnome cava hyprpaper libnotify-bin wireplumber)
  local installable=() unavailable=()
  log "Refreshing Ubuntu 24.04 package metadata."
  run sudo apt-get update
  for package in "${packages[@]}"; do
    if (( DRY_RUN )); then
      installable+=("$package")
    elif apt-cache show "$package" >/dev/null 2>&1; then
      installable+=("$package")
    else
      unavailable+=("$package")
    fi
  done
  if ((${#installable[@]})); then
    run sudo apt-get install -y --no-install-recommends "${installable[@]}"
  fi
  if ((${#unavailable[@]})); then
    warn "These packages are not present in the enabled Ubuntu repositories: ${unavailable[*]}"
    warn "Install these from a trusted source before using their features; no third-party repository was added."
  fi
  if ! (( DRY_RUN )) && ! python3 -c 'import PySide6' >/dev/null 2>&1; then
    warn "The graphical settings app needs PySide6, which is not importable by this Python interpreter."
    warn "Install the distro PySide6 package or use a user-managed Python environment; BlackShell will not modify Python environments automatically."
  fi
}

backup_target() {
  local target="$1"
  [[ -e "$target" || -L "$target" ]] || return 0
  [[ ! -L "$target" ]] || die "Refusing to overwrite a symbolic link: $target"
  if (( DRY_RUN )); then
    log "Would back up existing configuration: $target"
    return 0
  fi
  mkdir -p "$BACKUP_DIR"
  local relative="${target#"$HOME"/}"
  local destination="$BACKUP_DIR/$relative"
  mkdir -p "$(dirname "$destination")"
  cp -a -- "$target" "$destination"
  log "Backed up $target to $destination"
}

record_managed() {
  local target="$1" source="$2"
  if (( ! DRY_RUN )); then
    mkdir -p "$(dirname "$MANIFEST")"
    printf '%s\t%s\n' "$target" "$source" >> "$MANIFEST"
  fi
}

install_file() {
  local source="$1" target="$2"
  [[ ! -L "$target" ]] || die "Refusing to overwrite a symbolic link: $target"
  if [[ -e "$target" ]] && cmp -s -- "$source" "$target"; then
    log "Unchanged: $target"
    return 0
  fi
  backup_target "$target"
  if (( DRY_RUN )); then
    log "Would install $source -> $target"
    return 0
  fi
  mkdir -p "$(dirname "$target")"
  install -m 0644 -- "$source" "$target"
  record_managed "$target" "$source"
}

install_template() {
  local source="$1" target="$2" directory temporary
  [[ ! -L "$target" ]] || die "Refusing to overwrite a symbolic link: $target"
  if [[ -e "$target" ]] && cmp -s -- "$target" <(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).read_text().replace("@HOME@", sys.argv[2]), end="")' "$source" "$HOME"); then
    log "Unchanged: $target"
    return 0
  fi
  backup_target "$target"
  if (( DRY_RUN )); then
    log "Would install rendered template $source -> $target"
    return 0
  fi
  directory="$(dirname "$target")"
  mkdir -p "$directory"
  temporary="$(mktemp "$directory/.blackshell.XXXXXX")"
  python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).read_text().replace("@HOME@", sys.argv[2]), end="")' "$source" "$HOME" > "$temporary"
  install -m 0644 -- "$temporary" "$target"
  rm -- "$temporary"
  record_managed "$target" "$source"
}

install_tree() {
  local source_dir="$1" target_dir="$2" source target
  [[ -d "$source_dir" ]] || return 0
  while IFS= read -r -d '' source; do
    target="$target_dir/${source#"$source_dir"/}"
    install_file "$source" "$target"
  done < <(find "$source_dir" -type f -print0)
}

if (( ! YES && ! DRY_RUN )); then
  printf 'Install BlackShell for %s? Existing files will be backed up under %s\n' "$PRETTY_NAME" "$BACKUP_ROOT"
  read -r -p '[y/N] ' answer
  [[ "${answer,,}" == y || "${answer,,}" == yes ]] || { log "Cancelled."; exit 0; }
fi

if [[ "$PACKAGE_FAMILY" == arch ]]; then
  install_arch_packages
else
  install_ubuntu_packages
fi

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
install_tree "$ROOT/hypr" "$CONFIG_HOME/hypr"
install_tree "$ROOT/waybar" "$CONFIG_HOME/waybar"
install_tree "$ROOT/kitty" "$CONFIG_HOME/kitty"
install_tree "$ROOT/rofi" "$CONFIG_HOME/rofi"
install_tree "$ROOT/wofi" "$CONFIG_HOME/wofi"
install_tree "$ROOT/mako" "$CONFIG_HOME/mako"
install_tree "$ROOT/cava" "$CONFIG_HOME/cava"
install_tree "$ROOT/fastfetch" "$CONFIG_HOME/fastfetch"

if (( ! DRY_RUN )); then
  mkdir -p "$CONFIG_HOME/hypr/conf.d" "$CONFIG_HOME/hypr/wallpapers" \
    "$CONFIG_HOME/blackshell" "$HOME/.local/bin" "$HOME/.local/share/blackshell/wallpapers"
  install_file "$ROOT/settings/application/blackshell-settings" "$HOME/.local/bin/blackshell-settings"
  chmod 0755 "$HOME/.local/bin/blackshell-settings"
  install_file "$ROOT/settings/application/app.py" "$HOME/.local/share/blackshell/app.py"
  install_file "$ROOT/settings/application/defaults.json" "$HOME/.local/share/blackshell/defaults.json"
  install_file "$ROOT/waybar/config.json" "$HOME/.local/share/blackshell/waybar-default-config.json"
  install_file "$ROOT/waybar/style.css" "$HOME/.local/share/blackshell/waybar-default-style.css"
  install_file "$ROOT/scripts/set-wallpaper" "$HOME/.local/bin/blackshell-wallpaper"
  chmod 0755 "$HOME/.local/bin/blackshell-wallpaper"
  install_file "$ROOT/scripts/power-menu" "$HOME/.local/bin/blackshell-power-menu"
  chmod 0755 "$HOME/.local/bin/blackshell-power-menu"
  install_file "$ROOT/scripts/launcher" "$HOME/.local/bin/blackshell-launcher"
  chmod 0755 "$HOME/.local/bin/blackshell-launcher"
  install_file "$ROOT/scripts/start-polkit-agent" "$HOME/.local/bin/blackshell-polkit-agent"
  chmod 0755 "$HOME/.local/bin/blackshell-polkit-agent"
  install_file "$ROOT/scripts/cava-waybar" "$HOME/.local/bin/blackshell-cava"
  chmod 0755 "$HOME/.local/bin/blackshell-cava"
  install_file "$ROOT/scripts/osd-control" "$HOME/.local/bin/blackshell-osd"
  chmod 0755 "$HOME/.local/bin/blackshell-osd"
  install_tree "$ROOT/assets/wallpapers" "$HOME/.local/share/blackshell/wallpapers"
  install_template "$ROOT/assets/icons/blackshell.desktop" "$HOME/.local/share/applications/blackshell-settings.desktop"
  install_file "$ROOT/assets/logo/blackshell-icon.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/blackshell.svg"
  install_file "$ROOT/assets/logo/blackshell-icon.png" "$HOME/.local/share/icons/hicolor/512x512/apps/blackshell.png"
fi

if command -v nvidia-smi >/dev/null 2>&1; then
  log "NVIDIA GPU detected. No driver-specific environment overrides were applied."
else
  log "No NVIDIA utility detected; using compositor defaults."
fi

if (( ! DRY_RUN )); then
  log "Verifying installed files."
  for file in "$CONFIG_HOME/hypr/hyprland.conf" "$CONFIG_HOME/waybar/config.json" \
    "$HOME/.local/bin/blackshell-settings"; do
    [[ -s "$file" ]] || die "Verification failed: $file is missing or empty."
  done
  missing=()
  for command_name in Hyprland waybar kitty mako; do
    command_to_check="$command_name"
    [[ "$command_name" != Hyprland ]] || command_to_check=Hyprland
    command -v "$command_to_check" >/dev/null 2>&1 || missing+=("$command_name")
  done
  if ! command -v rofi >/dev/null 2>&1 && ! command -v wofi >/dev/null 2>&1; then
    missing+=("Rofi or Wofi (application launcher)")
  fi
  if ! python3 -c 'import PySide6' >/dev/null 2>&1; then
    missing+=("PySide6 (BlackShell Settings)")
  fi
  if ! command -v swww >/dev/null 2>&1 && ! command -v hyprpaper >/dev/null 2>&1; then
    missing+=("swww or hyprpaper (wallpaper service)")
  fi
  if ((${#missing[@]})); then
    INSTALL_INCOMPLETE=1
    warn "Installation is configured, but these required components are unavailable: ${missing[*]}"
    warn "Install them from a supported source before starting the corresponding desktop features."
    if ! command -v Hyprland >/dev/null 2>&1; then
      warn "No Hyprland package was installed. BlackShell's compositor rules require Hyprland; the installer will not substitute an incompatible compositor."
    fi
  fi
fi

if (( INSTALL_INCOMPLETE )); then
  log "Configuration files were installed, but the desktop is incomplete until the missing components above are available."
else
  log "Installation complete. Start a Hyprland session and run 'blackshell-settings'."
fi
log "Backups, when needed, are stored in: $BACKUP_ROOT"
(( INSTALL_INCOMPLETE == 0 )) || exit 2
