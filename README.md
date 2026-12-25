# BlackShell

BlackShell is a monochrome Hyprland desktop configuration with a floating
Waybar, Rofi (with Wofi fallback) launcher, Kitty terminal profile, wallpaper
helper and a native PySide6 settings application. The configuration targets Arch Linux and Ubuntu
24.04 LTS; it is a user-session setup, not a separate desktop environment.

## Install

Clone or download this directory, then run:

```sh
./install.sh --dry-run
./install.sh
```

The installer detects the distribution and version, requests confirmation,
installs available distribution packages with pacman or apt, and backs up each
existing configuration file before replacing it. It does not add third-party
repositories or install AUR packages. Arch AUR helpers are detected, but are
not needed by the supported feature set. Ubuntu packages not present in the
enabled 24.04 repositories are reported rather than silently substituted.

Log into a Hyprland session after installation. Launch **BlackShell Settings**
from the application menu or with `blackshell-settings`. The project supplies
an automatic monitor mode; review `~/.config/hypr/monitors.conf` if your
display needs a custom mode or scale.

## Settings and controls

The application has Overview, Appearance, Animations, Wallpapers, Shortcuts,
Waybar, System and About pages. Preferences are stored in
`~/.config/blackshell/settings.json`; supported Hyprland changes are applied
to the running session and persisted in `~/.config/hypr/conf.d/`. Shortcut
editing accepts key names only, groups the configured bindings by category and
writes a fixed set of supported actions, not arbitrary commands. Volume and
brightness keys invoke the hardware control and display a Mako progress OSD.
Wallpapers may be imported and applied through swww (preferred) or hyprpaper.
Supported local image formats are PNG, JPEG, WebP and BMP.

Hyprland controls the compositor animations and blur; application-level
surfaces that do not support alpha or blur remain opaque. Waybar's GTK CSS
uses alpha transparency, and Hyprland's layer blur is enabled where supported.
Rofi, Kitty and notifications depend on their respective Wayland/compositor
capabilities. Cava is streamed through Waybar's portable `custom` module, avoiding reliance
on Waybar builds that ship an optional native Cava module.

Useful components include `mako`, `cava`, `grim`, `slurp`, `wl-clipboard`, `brightnessctl`,
`playerctl`, `pavucontrol`, `swww` and `fastfetch`. The settings UI reports
hardware details available from the host; GPU vendor-specific tuning is not
forced. NVIDIA systems are detected without assuming a particular driver stack.

## Files and safety

The installer copies the project configs into `~/.config` and the application
into `~/.local/share/blackshell`; it does not overwrite unrelated files.
Backups are stored under `~/.local/state/blackshell/backups/<timestamp>/`.
Installation is repeatable. `./uninstall.sh` removes only recognized
BlackShell-managed configuration files and keeps backups, wallpaper assets,
and user settings.

All desktop controls require a working Hyprland Wayland session. On Ubuntu,
some packages (notably newer compositor or wallpaper components) may not be
available from enabled Ubuntu repositories. The installer lists missing
packages and does not add PPAs. If required components are still unavailable,
it exits with status 2 after installing the configs rather than claiming the
desktop is ready. Install missing components from a source you trust before
starting the session. Hyprland-specific rules are not silently replaced with
an incompatible compositor.

## Branding

Original monochrome SVG marks are in `assets/logo/`. The project is MIT
licensed. See `LICENSE`.
