# User settings

The settings application stores preferences at
`${XDG_CONFIG_HOME:-~/.config}/blackshell/settings.json`. Hyprland runtime
overrides are generated in `hypr/conf.d/black-shell-settings.conf`; shortcuts
are written to `hypr/keybindings.conf`; Waybar settings are saved in
`waybar/config.json` and `waybar/style.css`.

The installer backs up an existing target before replacing it and is safe to
run again. Personal wallpaper files and settings data are not removed by the
uninstaller.
