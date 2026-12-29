# Budgie Extended Clock

A clock for Budgie 10.10 in two parts that share settings:

- **Extended Clock** panel applet: the time in the panel, and a menu with a
  calendar, a sun graph (the sky over the hours around now), today's sun
  times, world clocks, and your alarms and timers. Every section can be
  switched off, reordered, and has its own options.
- **Extended Clock** Raven widget: the sun graph and today's sun times in
  Raven, and a clock on your desktop with sunrise, sunset, dawn, dusk, golden
  hour and day length. Show it in Raven, on the desktop, or both.

Use either, or both. In English, French, German, Italian, Polish and Spanish.

<p align="center">
  <img src="docs/screenshots/panel-menu.png" width="370" alt="Panel menu with calendar, sun graph, sun times, world clocks and alarms">&nbsp;&nbsp;&nbsp;&nbsp;<img src="docs/screenshots/panel-menu-12h.png" width="370" alt="Panel menu in 12-hour time with some sections switched off">
</p>
<p align="center">
  <img src="docs/screenshots/desktop-clock.png" width="756" alt="Desktop clock with date, sunrise, sunset, dawn, dusk and day length">
</p>

## Check out my other Budgie / Solus projects

- [Budgie Screenshot Applet (Wayland)](https://github.com/kubasama/budgie-screenshot-applet-wl): take screenshots of a monitor, a window or a selection from the Budgie panel
- [Budgie Classic Alt-Tab Switcher](https://github.com/kubasama/budgie-classic-alttab-switcher): the classic icon-grid Alt+Tab switcher, brought back for Budgie on Wayland
- [Software for Solus](https://github.com/kubasama/SolusSoftwareManager): a software manager and updater for Solus, with repository, Flathub and Snap updates in one list

## Alarms and timers

- One-off alarms, or repeating on chosen weekdays
- Countdown timers (5/10/15/30 min presets or any length), with their own sound
- Added from the popover with **New alarm** / **New timer**; type the time as 7:30, 0730 or 7:30pm
- When one rings: a notification with Snooze and Dismiss (also in the popover),
  a looping sound that fades in, and any playing media paused, then resumed
  afterwards
- Alarms ring even while budgie-panel restarts; one that came due during
  suspend still rings on resume if it was less than 15 minutes ago

## Desktop clock

- Add the widget in Raven and the clock appears; remove it and it goes away
- **Show in Raven** and **Show on the desktop** switch each place on or off
- Per-monitor on/off, position (drag it on a preview) and size
- Separate fonts and colours for the time and the date
- Click-through; sits above the wallpaper and below windows

Sun times are worked out locally from your latitude and longitude. No network needed.

## Requirements

Budgie 10.10 or newer on Wayland (labwc or another compositor with
wlr-layer-shell, for the desktop clock).

Build dependencies: `meson` (0.60+), `vala`, `gettext`, and development files for `gtk+-3.0`,
`gtk-layer-shell-0`, `gstreamer-1.0`, `budgie-3.0`, `budgie-raven-plugin-3.0`
and `libpeas-2`.

On Solus:

```sh
sudo eopkg it -c system.devel
sudo eopkg it vala meson ninja libgtk-3-devel libgtk-layer-shell-devel budgie-desktop-devel gstreamer-1.0-devel
```

The alarm sound is picked from the sounds already on your system (freedesktop
sound theme; "Alarm clock elapsed" by default), or any audio file.

## Install (Solus)

Download the `.eopkg` from the [latest release](https://github.com/kubasama/budgie-extended-clock/releases/latest) and install it:

```sh
sudo eopkg it budgie-extended-clock-*.eopkg
budgie-panel --replace & disown
```

Then:

- **Panel**: Budgie Desktop Settings → your panel → **+** → **Extended Clock**
- **Desktop**: Budgie Desktop Settings → Raven → Widgets → **+** → **Extended Clock**

Updates aren't automatic: check the Releases page for new versions.

To remove it, take the applet and the widget off first, then:

```sh
sudo eopkg rm budgie-extended-clock
```

Your settings and alarms stay in `~/.config/budgie-extended-clock/`; delete
that folder too for a clean slate.

## Building from source

```sh
git clone https://github.com/kubasama/budgie-extended-clock.git
cd budgie-extended-clock
meson setup build --prefix=/usr
ninja -C build
sudo ninja -C build install
budgie-panel --replace & disown
```

To uninstall a source build: `/usr/libexec/budgie-extended-clock --quit`,
then `sudo ninja -C build uninstall` in the source folder.

To build an `.eopkg` instead:

```sh
sudo eopkg it solbuild && sudo solbuild init    # one time
./packaging/make-eopkg.sh
```

## Packaging

One source, three packages. Build it once with everything on, then install
each part by its Meson tag (or split the files by path):

| Package | `meson install --tags` | Files |
|---|---|---|
| `budgie-extended-clock-common` | `common,i18n` | `<libdir>/budgie-extended-clock/`, `<libexecdir>/budgie-extended-clock`, the gschema, icons, translations |
| `budgie-extended-clock-applet` | `applet` | `<libdir>/budgie-desktop/plugins/budgie-extended-clock/` |
| `budgie-extended-clock-raven` | `raven` | `<libdir>/budgie-desktop/raven-plugins/budgie-extended-clock/` |

```sh
meson setup build --prefix=/usr
ninja -C build
DESTDIR=pkg/common meson install -C build --tags common,i18n
DESTDIR=pkg/applet meson install -C build --tags applet
DESTDIR=pkg/raven  meson install -C build --tags raven
```

- The applet and the widget each need `-common`, at **exactly the same
  version**: its library is private and has no stable ABI. They don't need
  each other.
- `-common` also needs GStreamer's base plugins and a sound theme
  (`sound-theme-freedesktop`) for alarms.
- To ship only one of them, `-Dapplet=false` or `-Draven=false` leaves the
  other out of the build, along with its Budgie dependency.

## Translating

Copy `po/budgie-extended-clock.pot` to `po/<lang>.po`, translate it, add the
language code to `po/LINGUAS` and open a pull request. The current
translations are a first pass, so corrections from native speakers are welcome.
After changing strings, run `ninja -C build budgie-extended-clock-update-po`.

## Settings

- Applet: Budgie Desktop Settings → your panel → Extended Clock
  (the same clock options as Budgie's own clock, popover sections, sun times,
  alarm sound and behaviour)
- Raven widget and desktop clock: Budgie Desktop Settings → Raven → Widgets →
  Extended Clock (where to show it, location and sun times on the first tab;
  then the desktop clock's own options, fonts and colours, monitors)

Settings live in `~/.config/budgie-extended-clock/config.ini`, alarms in
`alarms.ini` next to it. Both are plain INI files; edits by hand apply live.
Settings from Budgie Sun Clock are picked up automatically the first time.

## How it fits together

| Part | Where it runs | What it does |
|---|---|---|
| `src/core` | everywhere | settings, alarms, sun maths, timing, D-Bus contract (no GTK) |
| `src/ui` | everywhere | sun graph, sun rows, icons, layout, bound settings grid, shared widget helpers |
| `src/service` | `budgie-extended-clock` process | desktop clock windows, rings alarms |
| `src/raven` | budgie-panel | Extended Clock Raven widget and its settings |
| `src/applet` | budgie-panel | panel clock, popover, applet settings |

The applet and the widget start the service; it quits by itself when the
desktop clock is off and no alarm is set.

## License

GPL-2.0-or-later
