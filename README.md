# Window Lens

![Window Lens showing a Xournal++ note's title in the bar and its details card](preview.png)

An Omarchy bar widget that shows the focused window's title, but only for the
apps you choose, with the trailing " - AppName" trimmed. Click it for a card
with the full title, app class, workspace, and the full path of the file the
window is showing, with buttons to copy the path or open its folder.

### When nothing listed is focused

![The Window Lens eye icon in the Omarchy bar, ringed and enlarged](docs/idle-eye.png)

When the focused window isn't one of your listed apps (or nothing is focused),
Window Lens shrinks to a small, dimmed eye next to your workspaces, so it stays
out of the way but is always there to click. **Click** it for details on
whatever window is focused, including a switch to start showing that app's
title. **Right-click** it to open the Apps tab and pick apps. Don't want the
eye? Turn it off in the Apps tab.

## Install

```bash
omarchy plugin add https://github.com/elwoodradley/omarchy-window-lens.git --enable
```

It lands at the left end of the bar. Move it with
`omarchy bar move io.github.elwoodradley.window-lens --section right` (or any section).

## Remove

```bash
omarchy plugin remove io.github.elwoodradley.window-lens
```

This turns the widget off and deletes the plugin folder. Nothing else on the system is changed.

## Requirements

All of these ship with Omarchy: `hyprctl` (Hyprland), `python3` (standard library only),
`wl-copy` (wl-clipboard) for the copy buttons, and `xdg-open` (xdg-utils) for Open folder.
The plugin makes no network requests.

## Choosing apps

Right-click the widget (or click it and open the **Apps** tab) to:

- turn on any app you have open with one click,
- add an app by name (part of its class is enough, capitals don't matter),
- remove apps from the list,
- show titles for every app,
- hide the small eye icon shown when no listed app is focused.

On the **Details** tab, "Show title for <app>" adds or removes the focused app.
Changes are saved to the widget's entry in `~/.config/omarchy/shell.json`
(`apps`, `allApps`, `showIdleIcon`, `stripSuffix`, `maxWidth`), so editing that
file by hand still works.

If the icon is turned off, open the card with `omarchy-shell window-lens toggle`
(bind it to a key if you like).

## How the file path is found

A window only reports its title, so `bin/resolve-path.py` matches the title's
file name against, in order: files the app process has open (`/proc/<pid>/fd`),
files it was launched with (`/proc/<pid>/cmdline`), and the app's entries in
`~/.local/share/recently-used.xbel`. It only reads local data, runs nothing,
and makes no network requests. If nothing matches, the card shows the app's
working folder instead.

Window titles and copied text are passed to `resolve-path.py` and `wl-copy`
over stdin, never as command-line arguments, so they don't appear in
`/proc/<pid>/cmdline` where other local accounts could read them.

## Clicks

Left-click opens the card on Details, right-click on Apps. In the card: Esc
closes, Tab switches tabs, `c` copies the path, `o` opens the folder. No click
closes a window.

## Tests

`node tests/model.test.js`
