# Layout Switcher

**English** | [Русский](README.ru.md)

A GNOME Shell extension that exposes a small D-Bus API for switching keyboard
layouts (input sources) from scripts, custom keyboard shortcuts, or other
applications.

GNOME does not provide a supported way to select a specific input source from the
command line. This extension fills that gap: you can switch to an exact layout
instead of cycling through them.

## Features

- Switch to a specific input source by its ID
- Query the currently active input source
- List all configured input sources
- Works with XKB layouts (`us`, `ua`, `us+dvorak`, …) and IBus engines

## Requirements

- GNOME Shell 50 or 51

## Install from GNOME Extensions

The extension is available on the official GNOME Extensions website:

**[extensions.gnome.org/extension/12025/layout-switcher](https://extensions.gnome.org/extension/12025/layout-switcher/)**

Open the page, turn the switch on, and confirm the installation. You can also install it
from the **Extension Manager** app by searching for "Layout Switcher".

## Quick Installation

Alternatively, run the following command in your terminal to download and install the latest release:

```bash
curl -fsSL https://raw.githubusercontent.com/TSV-Technologies/layout_switcher_gnome_extension/main/install.sh | bash
```

Note: On Wayland, log out and log back in after installation so GNOME Shell can load the extension.

### Quick Test

To quickly verify that the extension is working, run one of the following commands in your terminal to switch the keyboard layout via D-Bus:

```bash
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout "ru"
```

or

```bash
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout "us"
```

## Installation

1. Copy the extension directory to your local extensions folder. The directory
   name must match the UUID:

   ```sh
   cp -r layout-switcher@tsv-tech ~/.local/share/gnome-shell/extensions/
   ```

2. Restart GNOME Shell:
   - **Wayland:** log out and log back in.
   - **X11:** press <kbd>Alt</kbd>+<kbd>F2</kbd>, type `r`, and press <kbd>Enter</kbd>.

3. Enable the extension:

   ```sh
   gnome-extensions enable layout-switcher@tsv-tech
   ```

4. Check that it is running:

   ```sh
   gnome-extensions info layout-switcher@tsv-tech
   ```

## D-Bus API

| Property    | Value                         |
|-------------|-------------------------------|
| Bus         | Session                       |
| Bus name    | `org.gnome.Shell.Extensions.LayoutSwitcher`   |
| Object path | `/org/gnome/Shell/Extensions/LayoutSwitcher`  |
| Interface   | `org.gnome.Shell.Extensions.LayoutSwitcher`   |

### Methods

| Method                     | Arguments      | Returns         | Description                                                        |
|----------------------------|----------------|-----------------|--------------------------------------------------------------------|
| `ListLayouts()`            | —              | `as` (string[]) | IDs of all configured input sources, in the order set in Settings. |
| `GetCurrentLayout()`       | —              | `s` (string)    | ID of the active input source, or an empty string if there is none. |
| `SetLayout(layout)`        | `s` (string)   | `b` (boolean)   | Activates the input source with exactly this ID. Returns `false` if no source matches. |

> **Note:** `SetLayout` matches the ID **exactly**. Run `ListLayouts` first to see
> the IDs available on your system: `us+dvorak` is not the same as `us`.

## Usage examples

### gdbus

List the configured layouts:

```sh
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.ListLayouts
```

```
(['us', 'ua', 'us+dvorak'],)
```

Get the current layout:

```sh
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.GetCurrentLayout
```

```
('us',)
```

Switch to the Ukrainian layout:

```sh
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout "ua"
```

```
(true,)
```

### busctl

`busctl` prints results in a format that is easier to parse:

```sh
busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher \
  org.gnome.Shell.Extensions.LayoutSwitcher SetLayout s "us"
```

```
b true
```

```sh
busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher \
  org.gnome.Shell.Extensions.LayoutSwitcher GetCurrentLayout
```

```
s "us"
```

### dbus-send

```sh
dbus-send --session --print-reply \
  --dest=org.gnome.Shell.Extensions.LayoutSwitcher \
  /org/gnome/Shell/Extensions/LayoutSwitcher \
  org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout string:"ua"
```

### Shell script: toggle between two layouts

```sh
#!/bin/sh
# toggle-layout.sh — switch between two layouts

FIRST="us"
SECOND="ua"

call() {
    busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher \
        org.gnome.Shell.Extensions.LayoutSwitcher "$@"
}

current=$(call GetCurrentLayout | cut -d'"' -f2)

if [ "$current" = "$FIRST" ]; then
    call SetLayout s "$SECOND" > /dev/null
else
    call SetLayout s "$FIRST" > /dev/null
fi
```

### Custom keyboard shortcuts

Bind a key combination to a specific layout in
**Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts**:

| Name             | Command                                                                                                         | Shortcut                       |
|------------------|-----------------------------------------------------------------------------------------------------------------|--------------------------------|
| English layout   | `busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher org.gnome.Shell.Extensions.LayoutSwitcher SetLayout s us` | <kbd>Super</kbd>+<kbd>1</kbd> |
| Ukrainian layout | `busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher org.gnome.Shell.Extensions.LayoutSwitcher SetLayout s ua` | <kbd>Super</kbd>+<kbd>2</kbd> |

### Automatic hotkey setup: `setup_layout_hotkeys.sh`

The repository includes a script that sets up dedicated layout hotkeys. Default hotkeys:

| Keys                                          | Layout |
|-----------------------------------------------|--------|
| Any <kbd>Super</kbd> + Left <kbd>Shift</kbd>  | `us`   |
| Any <kbd>Super</kbd> + Right <kbd>Shift</kbd> | `ru`   |

Either <kbd>Super</kbd> key works, so the hotkeys also work on laptops with only one <kbd>Super</kbd> key.
You can change the keys and layouts, and add up to 6 hotkeys: see [Customizing hotkeys](#customizing-hotkeys).

GNOME cannot tell the left <kbd>Shift</kbd> from the right one in a shortcut, so the script
uses [keyd](https://github.com/rvaiya/keyd) to remap the combinations:

1. Checks the hotkey list for errors and conflicts. If it finds any, it stops **before changing anything**.
2. Checks that the extension responds over D-Bus and that the layouts are configured.
3. Installs `keyd` via `apt` if it is missing.
4. Writes `/etc/keyd/default.conf`, which turns each hotkey into its own key chord
   (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>F11</kbd>, <kbd>F12</kbd>, …). An existing config is backed up first.
5. Enables and restarts the `keyd` service.
6. Adds a GNOME custom shortcut for each hotkey that calls `SetLayout`.
   Your other custom shortcuts are kept.

The script can be run again safely: it only changes what differs from the expected state.

Run it directly from the repository:

```bash
curl -fsSL https://raw.githubusercontent.com/TSV-Technologies/layout_switcher_gnome_extension/main/setup_layout_hotkeys.sh | bash
```

Or download it, review it, and run it:

```bash
curl -fsSLO https://raw.githubusercontent.com/TSV-Technologies/layout_switcher_gnome_extension/main/setup_layout_hotkeys.sh
less setup_layout_hotkeys.sh
bash setup_layout_hotkeys.sh
```

> **Requirements and notes:**
> - Run it as a regular user, **not** with `sudo`. The script asks for your password when it needs root access.
> - `apt` is used to install `keyd`, so automatic installation works on Debian, Ubuntu and their derivatives.
>   On other distributions, install `keyd` manually first.
> - The layouts used in the hotkeys must be added in **Settings → Keyboard → Input Sources**.
> - The script **replaces** `/etc/keyd/default.conf`. If you already use keyd, check the backup
>   (`/etc/keyd/default.conf.bak.*`) and merge your rules back.
> - The layout switches when you **release** the keys, and only if no other key was pressed.
>   GNOME shortcuts such as <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>←</kbd> (move a window to another monitor) keep working.

### Customizing hotkeys

#### 1. Download the script

To change the hotkeys, download the script instead of running it directly from the repository:

```bash
curl -fsSLO https://raw.githubusercontent.com/TSV-Technologies/layout_switcher_gnome_extension/main/setup_layout_hotkeys.sh
```

#### 2. Find the IDs of your layouts

```bash
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.ListLayouts
```

```
(['us', 'ru', 'ua'],)
```

Use these values exactly as shown: `us`, `ru`, `ua`.

#### 3. Edit the hotkey list

Open the script in any text editor and find the `HOTKEYS` list near the top:

```bash
HOTKEYS=(
    "super+leftshift   us"
    "super+rightshift  ru"
)
```

Each line is one hotkey, written as `"<key>+<key>  <layout>"`:

- **two keys** joined with `+`, without spaces;
- **one or more spaces**;
- **the layout ID** from step 2.

Available key names (case does not matter):

| Key   | Either key (left or right) | Left key only | Right key only |
|-------|----------------------------|---------------|----------------|
| Super | `super`                    | `leftsuper`   | `rightsuper`   |
| Shift | `shift`                    | `leftshift`   | `rightshift`   |
| Ctrl  | `ctrl`                     | `leftctrl`    | `rightctrl`    |
| Alt   | `alt`                      | `leftalt`     | `rightalt`     |

Use `super`, `shift`, `ctrl` or `alt` when it does not matter which side is pressed.
Use the `left…` and `right…` names when it does.

#### 4. Run the script

```bash
bash setup_layout_hotkeys.sh
```

The new hotkeys work right away. Hotkeys you removed from the list are also removed from GNOME.

#### Examples

Any <kbd>Ctrl</kbd> + left or right <kbd>Shift</kbd>, for keyboards where <kbd>Super</kbd> is inconvenient:

```bash
HOTKEYS=(
    "ctrl+leftshift   us"
    "ctrl+rightshift  ru"
)
```

Three layouts:

```bash
HOTKEYS=(
    "super+leftshift   us"
    "super+rightshift  ru"
    "super+rightalt    ua"
)
```

Any <kbd>Alt</kbd> + any <kbd>Shift</kbd> switches to English, and Right <kbd>Ctrl</kbd> + Right <kbd>Shift</kbd> to German:

```bash
HOTKEYS=(
    "alt+shift              us"
    "rightctrl+rightshift   de"
)
```

#### Rules and conflict checks

The script checks the list before changing anything. If a rule is broken, it prints what is wrong
and stops. Your system stays as it was.

| Rule | Example of an error |
|------|---------------------|
| 1 to 6 hotkeys | 7 lines in `HOTKEYS` |
| Exactly two keys per hotkey | `"super+alt+shift us"` |
| Only names from the table above | `"super+capslock us"` |
| The two keys must be different | `"shift+leftshift us"`: both can mean Left <kbd>Shift</kbd> |
| Two hotkeys must not share a key combination | `"super+shift us"` and `"super+leftshift ru"`: <kbd>Super</kbd>+Left <kbd>Shift</kbd> matches both |
| The internal chord must not be used by another GNOME shortcut | Another shortcut already uses <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>F11</kbd> |

Example of the output when there is a conflict:

```
  - Hotkey #2 ("super+leftshift ru"): conflicts with hotkey #1: both react to Left Super + Left Shift, Right Super + Left Shift.
[ERROR] The hotkey configuration has errors (see above). Fix the HOTKEYS list at the top of the script and run it again.
```

The script only **warns**, without stopping, when:

- a layout from the list is not added in **Settings → Keyboard → Input Sources**;
- GNOME has XKB layout switching options (`grp:…`) that may react to the same keys.
  Remove them in **GNOME Tweaks → Keyboard → Additional Layout Options**.

#### Removing the hotkeys

1. Delete the "Layout Switcher: …" entries in **Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts**.
2. Restore your previous keyd config or remove ours, then restart keyd:

   ```bash
   sudo rm /etc/keyd/default.conf
   sudo systemctl restart keyd
   ```

### Python

```python
from gi.repository import Gio, GLib

proxy = Gio.DBusProxy.new_for_bus_sync(
    Gio.BusType.SESSION,
    Gio.DBusProxyFlags.NONE,
    None,
    "org.gnome.Shell.Extensions.LayoutSwitcher",
    "/org/gnome/Shell/Extensions/LayoutSwitcher",
    "org.gnome.Shell.Extensions.LayoutSwitcher",
    None,
)

print(proxy.call_sync("ListLayouts", None, Gio.DBusCallFlags.NONE, -1, None).unpack()[0])

ok = proxy.call_sync(
    "SetLayout", GLib.Variant("(s)", ("ua",)), Gio.DBusCallFlags.NONE, -1, None
).unpack()[0]
print("Switched" if ok else "Layout not found")
```

## Troubleshooting

**`The name org.gnome.Shell.Extensions.LayoutSwitcher was not provided by any .service files`**
The extension is not running. Check `gnome-extensions info layout-switcher@tsv-tech`
and make sure its state is `ACTIVE`.

**`SetLayout` returns `false`**
No configured input source has that exact ID. Run `ListLayouts` and use one of the
returned values. To add a layout, go to **Settings → Keyboard → Input Sources**.

**Viewing errors**

```sh
journalctl -f -o cat /usr/bin/gnome-shell
```

## Project structure

```
layout-switcher@tsv-tech/
├── extension.js              # Entry point: enable() / disable()
├── layoutSwitcherService.js  # D-Bus service and input source logic
└── metadata.json
```

Repository helper scripts:

```
install.sh                    # Installs the latest release from GitHub
setup_layout_hotkeys.sh       # Sets up Super+Left/Right Shift hotkeys via keyd
```

## Security note

The API is available on the **session** bus, so any process running as your user
can switch layouts. It cannot read keystrokes or change any other settings.
