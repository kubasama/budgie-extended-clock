# Budgie Extended Clock

A clock for Budgie 10.10, in two parts that share settings:

- **Panel applet**: time in the panel, and a menu with a calendar, sun graph,
  sun times, world clocks, alarms and timers. Sections can be switched off and
  reordered.
- **Raven widget**: sun graph and sun times in Raven, and a clock on the
  desktop. Each can be switched off.

<p align="center">
  <img src="docs/screenshots/panel-menu.png" width="370" alt="Panel menu with calendar, sun graph, sun times, world clocks and alarms">&nbsp;&nbsp;&nbsp;&nbsp;<img src="docs/screenshots/panel-menu-12h.png" width="370" alt="Panel menu in 12-hour time with some sections switched off">
</p>
<p align="center">
  <img src="docs/screenshots/desktop-clock.png" width="756" alt="Desktop clock with date, sunrise, sunset, dawn, dusk and day length">
</p>

## Other Budgie / Solus projects

- [Budgie Screenshot Applet (Wayland)](https://github.com/kubasama/budgie-screenshot-applet-wl): take screenshots of a monitor, a window or a selection from the Budgie panel
- [Budgie Classic Alt-Tab Switcher](https://github.com/kubasama/budgie-classic-alttab-switcher): the classic icon-grid Alt+Tab switcher for Budgie on Wayland
- [Software for Solus](https://github.com/kubasama/SolusSoftwareManager): a software manager and updater for Solus, with repository, Flathub and Snap updates in one list

## Features

**Alarms and timers**

- One-off alarms, alarms repeating on chosen weekdays, and countdown timers
- Notification with Snooze and Dismiss, fade-in sound, and media paused while ringing
- Alarms missed during suspend ring on resume, if less than 15 minutes late

**Desktop clock**

- Position, size and on/off per monitor
- Separate fonts and colours for the time and the date
- Click-through, above the wallpaper and below windows

Sun times are calculated locally from latitude and longitude, without network access.

## Install (Solus)

Requires Budgie 10.10 or newer on Wayland. The `.eopkg` is on the
[releases page](https://github.com/kubasama/budgie-extended-clock/releases/latest):

```sh
sudo eopkg it budgie-extended-clock-*.eopkg
budgie-panel --replace & disown
```

Both parts are added in Budgie Desktop Settings:

- **Applet**: the panel's page → **+** → **Extended Clock**
- **Raven widget**: Raven → Widgets → **+** → **Extended Clock**

There are no automatic updates. To uninstall, remove the applet and the widget
in Budgie Desktop Settings, then run `sudo eopkg rm budgie-extended-clock`.

Settings and alarms are stored in `~/.config/budgie-extended-clock/` and are
kept after uninstalling.

## Building from source

Dependencies: `meson` (0.60+), `vala`, `gettext`, and development files for
`gtk+-3.0`, `gtk-layer-shell-0`, `gstreamer-1.0`, `budgie-3.0`,
`budgie-raven-plugin-3.0` and `libpeas-2`. On Solus:

```sh
sudo eopkg it -c system.devel
sudo eopkg it vala meson ninja libgtk-3-devel libgtk-layer-shell-devel budgie-desktop-devel gstreamer-1.0-devel
```

Build and install:

```sh
meson setup build --prefix=/usr
ninja -C build
sudo ninja -C build install
budgie-panel --replace & disown
```

`./packaging/make-eopkg.sh` builds an `.eopkg` instead (requires `solbuild`).

## Packaging

The build can be split into three packages by Meson install tag:

| Package | Tags | Contents |
|---|---|---|
| `budgie-extended-clock-common` | `common,i18n` | `<libdir>/budgie-extended-clock/`, `<libexecdir>/budgie-extended-clock`, gschema, icons, translations |
| `budgie-extended-clock-applet` | `applet` | `<libdir>/budgie-desktop/plugins/budgie-extended-clock/` |
| `budgie-extended-clock-raven` | `raven` | `<libdir>/budgie-desktop/raven-plugins/budgie-extended-clock/` |

```sh
DESTDIR=pkg/applet meson install -C build --tags applet
```

- `-applet` and `-raven` depend on `-common` at exactly the same version (its
  library has no stable ABI), but not on each other.
- Runtime dependencies of `-common` for alarm sounds: GStreamer base plugins
  and `sound-theme-freedesktop`.
- `-Dapplet=false` and `-Draven=false` exclude a part from the build.


## License

GPL-2.0-or-later
