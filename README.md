# App Grid

A GNOME-style full-screen app grid for [Omarchy](https://omarchy.org), running
as an omarchy-shell plugin. Paged icons, search, a favourites dash, folders,
drag to reorder, and a workspace overview with live window previews — opened
with a key or a 3-finger swipe up that follows your fingers the whole way.

![The app grid open over the wallpaper, with the workspace cards expanded](preview.png)

Built against Omarchy 4.0.4 (Hyprland 0.56.2, Quickshell 0.3.1) and checked on
Omarchy 4.6.3 (Hyprland 0.57.2, Qt 6.12.1).

## Install

```bash
omarchy plugin add https://github.com/GrendelRTG/omarchy-app-grid.git
omarchy plugin enable matthewjaybarr.app-grid
```

The plugin ID keeps its original `matthewjaybarr.` prefix from before the
GitHub account was renamed; marketplace IDs are permanent, so existing
installs keep working.

Plugins land disabled so you can read the code first; `enable` is the second
step on purpose. Then bind a key — in `~/.config/hypr/bindings.lua`:

```lua
-- SUPER+ALT+SPACE is Omarchy's own apps menu; the system menu stays on
-- SUPER+ESCAPE and SUPER+X either way.
hl.unbind("SUPER + ALT + SPACE")
o.bind("SUPER + ALT + SPACE", "App grid",
  "omarchy-shell shell toggle matthewjaybarr.app-grid '{}'")
```

For the trackpad gesture:

```bash
~/.config/omarchy/plugins/matthewjaybarr.app-grid/gesture.sh on    # off to remove
```

That copies a snippet into `~/.local/state/omarchy/toggles/hypr/`, which
Omarchy sources on every Hyprland reload. Your own `hypr/*.lua` is never
touched. The snippet stands aside while Omari's niri mode is on, since that
binds the same 3-finger slots.

Omarchy 4.6 has 3-finger swipes of its own: up for the AI console, down for the
Omarchy menu. Turning the grid's gesture on replaces those two, and `off` brings
them back. If you have bound a 3-finger up, down or vertical swipe yourself,
yours is kept and `gesture.sh` tells you about the clash. If you installed the
gesture before this fix, run `gesture.sh on` again after updating: the snippet
is a copy, so a plugin update doesn't refresh it.

## Updating

```bash
omarchy plugin update matthewjaybarr.app-grid
```

Coming from 0.6.0 or older, run `omarchy restart shell` once afterwards: on
Omarchy 4.6 the running shell keeps those versions' code in memory. Later
updates load by themselves. If the grid ever doesn't open after one, the same
restart fixes it.

## Without Omarchy: niri

The same grid also runs as a small program of its own, next to whatever bar or
shell you use. It needs [Quickshell](https://quickshell.org) (tested with 0.3.2) and
`gtk-launch` (from GTK 3).

```bash
git clone https://github.com/GrendelRTG/omarchy-app-grid.git ~/.local/share/app-grid
```

Then in `~/.config/niri/config.kdl`:

```kdl
spawn-at-startup "~/.local/share/app-grid/standalone/app-grid" "start"

binds {
    Mod+A hotkey-overlay-title="App grid" { spawn "~/.local/share/app-grid/standalone/app-grid"; }
}
```

The startup line is optional; without it the first key press starts the grid.

What differs from the Omarchy plugin:

- Workspace cards show each window as its app icon, in column order. Quickshell
  can't capture single windows on niri, so there are no live previews.
- No swipe: niri can't bind one. Its own overview keeps its gesture.
- No **Uninstall…** entry, which is Omarchy's own tool.
- With [Noctalia](https://noctalia.dev), the grid uses its wallpaper, and its
  colours if the `gtk4` theme template is on. Otherwise it is plain dark.
- What you arrange is kept in `~/.local/state/app-grid/app-grid.json`.

## Using it

**Search** — just type. Enter launches the top hit, arrows/Tab move, Escape
clears and then closes. Open windows whose title matches come first; picking
one switches to it.

**Open apps** — a dot under an icon means the app has a window open. Clicking
it switches to that window (the most recently used one) instead of starting a
second copy. Middle-click, `Ctrl`+click or `Ctrl+Enter` always launches a new
one. Prefer the old behaviour? Right-click empty space and pick **Always open
new windows**.

**App actions** — the right-click menu lists the app's own extras from its
`.desktop` file, such as **New Private Window**.

**Paging** — scroll, swipe two fingers, PageUp/PageDown, or click the dots.

**Favourites** — right-click a tile and **Pin to favourites** for a dash along
the bottom, or drag a tile onto the dash. Dash icons drag to reorder, and drag
off to unpin.

**Frequent** — the apps you use most sit in a row above the grid, so the
everyday ones are there the moment it opens. Use fades over a couple of weeks,
so the row follows what you use now without shuffling on every launch.
Favourites and hidden apps stay out of it. Search uses the same record: among
equally good matches, the app you use more comes first. Only launches and
switches made from the grid count. Turn the row off with **Show frequent
apps** in the gear menu; search keeps the ordering.

**Hiding** — **Hide from launcher** drops an app out of the grid. It still
turns up in search, dimmed, so there's always a way back. This is the
plugin's own list; nothing is uninstalled.

**Folders** — drag a tile onto another and hold half a second. The folder
opens into a popup with an editable name; apps leave through their right-click
menu, the whole folder is ungrouped from its own, and a folder that drops
below two apps dissolves itself.

**Reordering** — drag tiles around the grid; hold against an edge to turn the
page. Apps you have never moved keep the library's own ranking and sit after
the arranged ones, which is where a newly installed app belongs.

**Workspaces** — the strip above the grid shows the focused monitor's
workspaces, with the icons of the apps open on each. Click a pill or press
`Ctrl+<n>` to switch, or **drop an app on a pill to open it there**.

Click the chevron at the end of the strip (or `Ctrl+Down`; `Ctrl+Up` folds it)
to open the pills into cards that show each workspace's windows where they sit,
with live previews. Hover a window for its title, click it to jump straight to
it. Drag a window onto another card to move it there; middle-click it (or
hover and click its ×) to close it. Closing asks the app nicely, so one with
unsaved work shows its own save prompt — behind the grid, until you dismiss
the grid. Previews only run while the cards are open; folded, the strip costs
nothing. On slower machines, pick **Still previews** (one picture per window
when the cards appear) or **No previews** (app icons only) from the gear menu.

From the keyboard, press `Up` from the grid's top row to enter the Frequent row
(`Left`/`Right`, `Enter`), and `Up` again to enter the strip: `Left`/`Right`
pick a workspace, `Tab` steps through its windows, `Enter` switches,
`Shift+Left`/`Right` moves the window, `Delete` closes it, `Down` or `Escape` goes
back. Typing still searches.

Everything you arrange lives in
`~/.local/state/omarchy/omarchy-app-grid.json` — favourites, hidden apps,
grid order, folders, how often you use each app, and the preferences above.
Delete it to start over.

> **Uninstall… really uninstalls.** The third entry in the right-click menu
> hands off to Omarchy's own `omarchy-remove-launcher-entry`, which deletes
> user `.desktop` files or runs `omarchy-webapp-remove`, `omarchy-tui-remove`,
> `pacman -Rns` or `flatpak uninstall`. It asks for a second click first. If
> you only want an app out of your way, use **Hide from launcher**.

## Removing it

```bash
~/.config/omarchy/plugins/matthewjaybarr.app-grid/gesture.sh off
omarchy plugin remove matthewjaybarr.app-grid
```

and drop the binding you added.

## Notes

- Icons: Omarchy's icon index keeps the first file `find` returns per name,
  which in hicolor is usually the 16x16 PNG and looks mushy at grid size. The
  grid re-indexes PNGs by pixel size and overrides only the names that
  resolved to one.
- Multi-monitor: the grid opens on the focused monitor, and the workspace strip
  shows that monitor's workspaces. It follows Omarchy's per-monitor numbering,
  so pills read 1-10 on every monitor and Ctrl+3 means that monitor's third
  workspace, as SUPER+3 does.
  - Tested on a laptop panel (scale 1.6) plus one external display (scale
    1.33): opening, strip contents, screen size, Ctrl+digit switching and search.
  - Tested on a headless output left, right and above, at scales 1 and 2:
    opening, strip contents and screen size.
  - Only some interactions were tested on the headless output. Click-to-focus,
    Ctrl+2, and dragging, dropping and cancelling a drag were checked on the left
    at scale 1. A window preview was checked above at scale 2.
  - Other layouts and interactions haven't been verified. Reports welcome.
- Live previews use Wayland screencopy. With four windows previewing, the shell
  sat around 12–15% of one core on the test laptop; folded or closed, 0%.
  With one window open, Still and No previews cost about the same as the
  open grid with no cards (2–3% above closed), against about 9% for Live.
- `omarchy-shell shell call matthewjaybarr.app-grid debugState x` dumps the
  grid's state as JSON (the trailing argument is required). Handy in a bug
  report.

## Releases

Each release is submitted to the Omarchy plugin marketplace for verification.
A fix during review updates the same submission.

| Version | Commit | Submitted | Marketplace submission | Status |
|---|---|---|---|---|
| 0.6.0 | `edd12bf` | 2026-12-28 | [#20056](https://github.com/omacom/omarchy-plugin-marketplace/issues/20056) | Submitted |
| 0.5.5 | `02fd2e6` | 2026-11-25 | [#15924](https://github.com/omacom/omarchy-plugin-marketplace/issues/15924) | Verified 2026-12-03 |
| 0.5.4 | `88c1123` | 2026-11-13 | [#14827](https://github.com/omacom/omarchy-plugin-marketplace/issues/14827) | Verified 2026-11-13 (0.5.1–0.5.4 in one review) |
| 0.5.0 | `e2d3733` | 2026-10-24 | [#12766](https://github.com/omacom/omarchy-plugin-marketplace/issues/12766) | Verified 2026-10-26 |
| 0.4.0 | `a9aafbb` | 2026-10-08 | [#10621](https://github.com/omacom/omarchy-plugin-marketplace/issues/10621) | Verified 2026-10-08 |
| 0.3.0 | `3276033` | 2026-10-03 | [#9782](https://github.com/omacom/omarchy-plugin-marketplace/issues/9782) | Verified 2026-10-03 |

## Hacking on it

```bash
ln -sfn "$PWD" ~/.config/omarchy/plugins/matthewjaybarr.app-grid
omarchy-shell shell rescanPlugins    # the shell's watcher doesn't follow symlinks
omarchy-shell shell reloadPlugins    # on Omarchy 4.6, where a rescan keeps running code
```

`Launcher.qml` is a small wrapper that loads `LauncherView.qml` from a
`?v=<timestamp>` URL. A `keepLoaded` plugin keeps its compiled component when
the shell clears its cache, so without that indirection a reload wouldn't pick
up your edits; changes to `Launcher.qml` itself still need
`omarchy restart shell`.

Two rules keep updates working without a restart (`tests/reload.mjs` checks the
first):

- Write `import QtQuick 6.0`, never a bare `import QtQuick`. Omarchy's
  Quickshell rewrites the bare form while loading and serves that copy from
  memory until it restarts, whatever is on disk.
- Put a new QML file in a new folder. Qt remembers what a folder held when it
  first read it, so a file added to a known one fails to load until a restart.

MIT licensed.
