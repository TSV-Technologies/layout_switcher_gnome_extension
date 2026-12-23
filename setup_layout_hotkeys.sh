#!/usr/bin/env bash
#
# setup_layout_hotkeys.sh
#
# Sets up dedicated keyboard layout hotkeys for the Layout Switcher
# GNOME Shell extension. Default hotkeys:
#
#   Super + Left  Shift -> us
#   Super + Right Shift -> ru
#
# The layout switches when the keys are released, and only if no other key
# was pressed in between. So shortcuts that start with the same keys
# (e.g. Super+Shift+Left) keep working.
#
# How it works: GNOME cannot tell the left Shift from the right one in a
# shortcut, so keyd remaps each hotkey to a unique key chord, and a GNOME
# custom shortcut binds that chord to a Layout Switcher D-Bus call:
#
#   Super+Left Shift --keyd--> Ctrl+Alt+Shift+F11 --GNOME--> SetLayout "us"
#
# The script is idempotent: running it again only changes what differs
# from the expected state.
#
# ============================================================================
#  CUSTOMIZING HOTKEYS
# ============================================================================
#
# Edit the HOTKEYS list below. Each line is one hotkey:
#
#     "<key>+<key>  <layout>"
#
#   <key>+<key>  Exactly two modifier keys joined with "+", no spaces.
#   <layout>     Input source ID, exactly as ListLayouts returns it
#                (e.g. us, ru, ua, de, us+dvorak).
#
# Key names (case does not matter):
#
#   Either key     Left key only    Right key only
#   ----------     -------------    --------------
#   super          leftsuper        rightsuper
#   shift          leftshift        rightshift
#   ctrl           leftctrl         rightctrl
#   alt            leftalt          rightalt
#
#   "super" means: the left OR the right Super key, whichever you press.
#
# Examples:
#
#   "super+leftshift   us"    Any Super + Left Shift   -> us
#   "leftctrl+leftshift de"   Left Ctrl + Left Shift   -> de
#   "alt+rightshift    ua"    Any Alt + Right Shift    -> ua
#   "rightalt+rightctrl us+dvorak"
#
# Rules (the script checks them and stops with an error if one is broken):
#   - 1 to 6 hotkeys.
#   - Each hotkey has two different keys ("shift+leftshift" is invalid:
#     both can mean the Left Shift key).
#   - Two hotkeys must not share a key combination. "super+shift" and
#     "super+leftshift" conflict: Super + Left Shift would match both.
#   - The key chords used internally (Ctrl+Alt+Shift+F7...F12) must not be
#     taken by another GNOME shortcut.
#
# Pressing order does not matter: Super then Shift, or Shift then Super.
#
# To apply changes, run the script again. Hotkeys removed from the list are
# also removed from GNOME settings.
# ============================================================================

HOTKEYS=(
    "super+leftshift   us"
    "super+rightshift   ru"
)

set -uo pipefail

# --- Internal settings ---

# Layout Switcher D-Bus endpoint
BUS_NAME='org.gnome.Shell.Extensions.LayoutSwitcher'
OBJECT_PATH='/org/gnome/Shell/Extensions/LayoutSwitcher'
GDBUS_BASE="gdbus call --session --dest ${BUS_NAME} --object-path ${OBJECT_PATH} --method ${BUS_NAME}"

KEYD_CONF='/etc/keyd/default.conf'

SCHEMA_LIST="org.gnome.settings-daemon.plugins.media-keys"
SCHEMA_KEY="org.gnome.settings-daemon.plugins.media-keys.custom-keybinding"

# All GNOME custom shortcut slots created by this script start with this path.
# It is used to find and remove our old slots, including those from earlier
# versions (layout-switcher-us/, layout-switcher-ru/).
SLOT_PREFIX='/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/layout-switcher-'

# --- Output helpers ---
info()  { printf '\033[1;34m[INFO]\033[0m %s\n' "$1"; }
ok()    { printf '\033[1;32m[OK]\033[0m   %s\n' "$1"; }
warn()  { printf '\033[1;33m[WARN]\033[0m %s\n' "$1"; }
err()   { printf '\033[1;31m[ERROR]\033[0m %s\n' "$1" >&2; }

# gsettings must run as the desktop user: under sudo it would write to root's
# dconf database instead of the user's GNOME session.
if [[ "${EUID}" -eq 0 ]]; then
    err "Run this script as a regular user, not with sudo (otherwise gsettings will not see your GNOME session)."
    exit 1
fi

for tool in python3 gsettings gdbus; do
    if ! command -v "${tool}" >/dev/null 2>&1; then
        err "Required tool '${tool}' was not found."
        exit 1
    fi
done

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT
GENERATED_CONF="${TMP_DIR}/default.conf"

echo "=== Configuring layout hotkeys (keyd -> GNOME shortcuts -> LayoutSwitcher) ==="
echo

# --- 1. Validate the HOTKEYS list and generate the keyd config ---
# Nothing on the system is changed until this step passes.
#
# Output: one line per hotkey, "<slot>\t<name>\t<layout>\t<binding>".
# The keyd config is written to GENERATED_CONF.
info "Step 1/6: Checking the hotkey configuration for errors and conflicts..."

if ! HOTKEY_TABLE="$(python3 - "${GENERATED_CONF}" "${SLOT_PREFIX}" "${HOTKEYS[@]}" <<'PY'
import ast
import re
import subprocess
import sys

conf_path, slot_prefix, *entries = sys.argv[1:]

# Key name -> (physical keyd keys, label for GNOME Settings)
KEYS = {
    "super":      (["leftmeta", "rightmeta"], "Super"),
    "leftsuper":  (["leftmeta"], "Left Super"),
    "rightsuper": (["rightmeta"], "Right Super"),
    "shift":      (["leftshift", "rightshift"], "Shift"),
    "leftshift":  (["leftshift"], "Left Shift"),
    "rightshift": (["rightshift"], "Right Shift"),
    "ctrl":       (["leftcontrol", "rightcontrol"], "Ctrl"),
    "leftctrl":   (["leftcontrol"], "Left Ctrl"),
    "rightctrl":  (["rightcontrol"], "Right Ctrl"),
    "alt":        (["leftalt", "rightalt"], "Alt"),
    "leftalt":    (["leftalt"], "Left Alt"),
    "rightalt":   (["rightalt"], "Right Alt"),
}

# Physical key -> (keyd modifier letter, keyd built-in modifier layer).
# The order also fixes the order of sections in the generated config.
PHYSICAL = {
    "leftmeta":     ("M", "meta"),
    "rightmeta":    ("M", "meta"),
    "leftshift":    ("S", "shift"),
    "rightshift":   ("S", "shift"),
    "leftcontrol":  ("C", "control"),
    "rightcontrol": ("C", "control"),
    "leftalt":      ("A", "alt"),
    "rightalt":     ("G", "altgr"),
}

# Chords sent by keyd, one per hotkey. F11 and F12 come first to stay
# compatible with earlier versions of this script.
CHORD_KEYS = ["F11", "F12", "F10", "F9", "F8", "F7"]

LAYOUT_RE = re.compile(r"[A-Za-z0-9._:+-]+")

errors = []
hotkeys = []    # (number, layout, label, chord key, set of physical pairs)
pair_owner = {} # physical pair -> hotkey number that uses it


def physical_label(pair):
    names = {"leftmeta": "Left Super", "rightmeta": "Right Super",
             "leftshift": "Left Shift", "rightshift": "Right Shift",
             "leftcontrol": "Left Ctrl", "rightcontrol": "Right Ctrl",
             "leftalt": "Left Alt", "rightalt": "Right Alt"}
    return " + ".join(names[k] for k in sorted(pair, key=list(PHYSICAL).index))


if not entries:
    errors.append("HOTKEYS is empty. Add at least one hotkey.")
if len(entries) > len(CHORD_KEYS):
    errors.append(f"Too many hotkeys: {len(entries)}. The maximum is {len(CHORD_KEYS)}.")

for number, entry in enumerate(entries, start=1):
    where = f'Hotkey #{number} ("{entry}")'
    parts = entry.split()
    if len(parts) != 2:
        errors.append(f"{where}: expected \"<key>+<key> <layout>\", for example \"super+leftshift us\".")
        continue

    combo, layout = parts
    tokens = combo.lower().split("+")
    if len(tokens) != 2:
        errors.append(f"{where}: a hotkey must have exactly two keys joined with \"+\".")
        continue

    unknown = [t for t in tokens if t not in KEYS]
    if unknown:
        errors.append(f"{where}: unknown key name(s): {', '.join(unknown)}. "
                      f"Allowed: {', '.join(KEYS)}.")
        continue

    if not LAYOUT_RE.fullmatch(layout):
        errors.append(f"{where}: invalid layout ID \"{layout}\".")
        continue

    first, second = (set(KEYS[t][0]) for t in tokens)
    if first & second:
        errors.append(f"{where}: both keys can be the same physical key. "
                      f"Use two different keys, e.g. \"super+leftshift\".")
        continue

    # A hotkey with "super" matches both Super keys, so expand it into every
    # physical key pair it covers. Overlapping pairs mean a conflict.
    pairs = {frozenset((a, b)) for a in first for b in second}
    clashes = sorted({pair_owner[p] for p in pairs if p in pair_owner})
    if clashes:
        shared = [physical_label(p) for p in pairs if p in pair_owner]
        errors.append(f"{where}: conflicts with hotkey #{', #'.join(map(str, clashes))}: "
                      f"both react to {', '.join(sorted(shared))}.")
        continue

    for p in pairs:
        pair_owner[p] = number
    if len(hotkeys) == len(CHORD_KEYS):
        continue  # "Too many hotkeys" is already reported above
    label = "+".join(KEYS[t][1] for t in tokens)
    hotkeys.append((number, layout, label, CHORD_KEYS[len(hotkeys)], pairs))

# --- Conflicts with existing GNOME shortcuts ---
# Normalize accelerators so that <Control><Shift><Alt>f11 and
# <Primary><Alt><Shift>F11 compare as equal.
MODIFIERS = {"primary": "ctrl", "control": "ctrl", "ctrl": "ctrl",
             "alt": "alt", "mod1": "alt", "shift": "shift",
             "super": "super", "mod4": "super"}


def normalize(accel):
    match = re.fullmatch(r"((?:<[^>]+>)*)([^<>]+)", accel.strip())
    if not match:
        return None
    mods = frozenset(MODIFIERS.get(m.lower(), m.lower())
                     for m in re.findall(r"<([^>]+)>", match.group(1)))
    return mods, match.group(2).lower()


def gsettings(*args):
    result = subprocess.run(["gsettings", *args], capture_output=True, text=True)
    return result.stdout if result.returncode == 0 else None


ours = {normalize(f"<Primary><Alt><Shift>{h[3]}"): h for h in hotkeys}

# Built-in GNOME shortcuts
for schema in ("org.gnome.desktop.wm.keybindings", "org.gnome.shell.keybindings",
               "org.gnome.mutter.keybindings", "org.gnome.mutter.wayland.keybindings",
               "org.gnome.settings-daemon.plugins.media-keys"):
    for line in (gsettings("list-recursively", schema) or "").splitlines():
        _, key, value = (line.split(" ", 2) + ["", ""])[:3]
        for accel in re.findall(r"'([^']*)'", value):
            hotkey = ours.get(normalize(accel))
            if hotkey:
                errors.append(f"Hotkey #{hotkey[0]}: its internal chord Ctrl+Alt+Shift+{hotkey[3]} "
                              f"is already used by GNOME shortcut {schema} {key}.")

# Other custom shortcuts (ours are skipped: they are rewritten anyway)
raw = (gsettings("get", "org.gnome.settings-daemon.plugins.media-keys", "custom-keybindings") or "@as []").strip()
slots = [] if raw.startswith("@as") else ast.literal_eval(raw)
for slot in slots:
    if slot.startswith(slot_prefix):
        continue
    schema = f"org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:{slot}"
    binding = (gsettings("get", schema, "binding") or "").strip().strip("'")
    hotkey = ours.get(normalize(binding))
    if hotkey:
        name = (gsettings("get", schema, "name") or "").strip().strip("'")
        errors.append(f"Hotkey #{hotkey[0]}: its internal chord Ctrl+Alt+Shift+{hotkey[3]} "
                      f"is already used by custom shortcut \"{name}\".")

if errors:
    for message in errors:
        print(f"  - {message}", file=sys.stderr)
    sys.exit(1)

# --- Generate the keyd config ---
# Every physical key used by a hotkey gets its own layer that still acts as a
# normal modifier. Inside it, the partner key uses overload(): held, it works
# as a normal modifier (so Super+Shift+Left still works); tapped, it sends
# the chord. Both directions are defined, so pressing order does not matter.
layers = {key: [] for key in PHYSICAL}
for number, layout, label, chord, pairs in hotkeys:
    for pair in pairs:
        a, b = sorted(pair, key=list(PHYSICAL).index)
        layers[a].append(f"{b} = overload({PHYSICAL[b][1]}, C-A-S-{chord.lower()})")
        layers[b].append(f"{a} = overload({PHYSICAL[a][1]}, C-A-S-{chord.lower()})")
used = [key for key in PHYSICAL if layers[key]]

lines = ["# Generated by setup_layout_hotkeys.sh. Manual changes are overwritten on the next run.", "#"]
lines += [f"# {label} -> {layout} (Ctrl+Alt+Shift+{chord})" for _, layout, label, chord, _ in hotkeys]
lines += ["", "[ids]", "*", "", "[main]"]
lines += [f"{key} = layer(hk_{key})" for key in used]
for key in used:
    lines += ["", f"[hk_{key}:{PHYSICAL[key][0]}]"] + sorted(layers[key])

with open(conf_path, "w") as conf:
    conf.write("\n".join(lines) + "\n")

for number, layout, label, chord, _ in hotkeys:
    print(f"{slot_prefix}hotkey{number}/\tLayout Switcher: {layout} ({label})\t{layout}\t<Primary><Alt><Shift>{chord}")
PY
)"; then
    err "The hotkey configuration has errors (see above). Fix the HOTKEYS list at the top of the script and run it again."
    exit 1
fi

mapfile -t HOTKEY_ROWS <<< "${HOTKEY_TABLE}"
for row in "${HOTKEY_ROWS[@]}"; do
    IFS=$'\t' read -r _ name _ _ <<< "${row}"
    ok "${name#Layout Switcher: }"
done

# GNOME can also switch layouts through XKB options such as grp:alt_shift_toggle.
# They work independently of this script and may react to the same keys.
XKB_OPTIONS="$(gsettings get org.gnome.desktop.input-sources xkb-options 2>/dev/null)"
if [[ "${XKB_OPTIONS}" == *"grp:"* ]]; then
    warn "XKB layout switching options are set: ${XKB_OPTIONS}"
    warn "They may switch layouts on the same keys. Remove them in GNOME Tweaks -> Keyboard -> Additional Layout Options."
fi

# --- 2. Check that the extension is reachable over D-Bus ---
# ListLayouts is read-only, so the check does not change the current layout.
info "Step 2/6: Checking LayoutSwitcher availability over D-Bus..."
if LAYOUTS="$(eval "${GDBUS_BASE}.ListLayouts" 2>/dev/null)"; then
    ok "LayoutSwitcher responds over D-Bus. Configured layouts: ${LAYOUTS}"

    # gdbus prints the list as (['us', 'ru'],), so look for the quoted ID
    for row in "${HOTKEY_ROWS[@]}"; do
        IFS=$'\t' read -r _ _ layout _ <<< "${row}"
        if [[ "${LAYOUTS}" != *"'${layout}'"* ]]; then
            warn "Layout '${layout}' is not configured. Add it in Settings -> Keyboard -> Input Sources."
        fi
    done
else
    err "Failed to call LayoutSwitcher over D-Bus. Make sure the extension is enabled (gnome-extensions list --enabled)."
    warn "The script will continue configuring keyd and shortcuts."
fi

# --- 3. Install keyd if needed ---
# Debian/Ubuntu ship the binary as keyd.rvaiya, upstream builds as keyd.
info "Step 3/6: Checking keyd installation..."
if KEYD_BIN="$(command -v keyd.rvaiya || command -v keyd)"; then
    ok "keyd is already installed (${KEYD_BIN})."
elif command -v apt >/dev/null 2>&1; then
    warn "keyd not found. Installing via apt..."
    if sudo apt update && sudo apt install -y keyd; then
        ok "keyd installed successfully."
    else
        err "Failed to install the keyd package."
        exit 1
    fi
else
    err "keyd not found and apt is not available. Install keyd manually: https://github.com/rvaiya/keyd"
    exit 1
fi

# --- 4. Write the keyd configuration ---
# An existing config that differs is backed up before being replaced.
info "Step 4/6: Checking configuration ${KEYD_CONF}..."
NEED_KEYD_RESTART=0
EXPECTED_KEYD_CONF="$(cat "${GENERATED_CONF}")"

CURRENT_CONF=""
if [[ -f "${KEYD_CONF}" ]]; then
    CURRENT_CONF="$(cat "${KEYD_CONF}")"
fi

if [[ "${CURRENT_CONF}" == "${EXPECTED_KEYD_CONF}" ]]; then
    ok "Configuration ${KEYD_CONF} already matches the expected state."
else
    if [[ -f "${KEYD_CONF}" ]]; then
        BACKUP="${KEYD_CONF}.bak.$(date +%Y%m%d_%H%M%S)"
        warn "Configuration differs or is outdated. Creating backup: ${BACKUP}"
        sudo cp "${KEYD_CONF}" "${BACKUP}" || { err "Failed to create backup of ${KEYD_CONF}."; exit 1; }
    else
        info "File ${KEYD_CONF} is missing. Creating a new one..."
        sudo mkdir -p "$(dirname "${KEYD_CONF}")"
    fi

    if printf '%s\n' "${EXPECTED_KEYD_CONF}" | sudo tee "${KEYD_CONF}" >/dev/null; then
        ok "Configuration ${KEYD_CONF} written successfully."
        NEED_KEYD_RESTART=1
    else
        err "Error writing to ${KEYD_CONF}."
        exit 1
    fi
fi

# --- 5. Enable and (re)start the keyd service ---
# keyd only reads its config on start, so restart it after the config changes.
info "Step 5/6: Checking keyd service..."
if ! systemctl is-enabled --quiet keyd 2>/dev/null; then
    info "Enabling keyd service on boot..."
    sudo systemctl enable keyd >/dev/null 2>&1 || { err "Failed to enable keyd on boot."; exit 1; }
fi

if [[ "${NEED_KEYD_RESTART}" -eq 1 ]] || ! systemctl is-active --quiet keyd; then
    info "Restarting keyd service..."
    # Clear a previous failed state so systemd does not refuse the restart
    sudo systemctl reset-failed keyd 2>/dev/null || true
    if sudo systemctl restart keyd; then
        sleep 0.5
        if systemctl is-active --quiet keyd; then
            ok "The keyd service is up and running (active)."
        else
            err "The keyd service failed to start. Recent journal entries:"
            sudo journalctl -u keyd -n 15 --no-pager >&2
            exit 1
        fi
    else
        err "Error restarting the keyd service."
        sudo journalctl -u keyd -n 15 --no-pager >&2
        exit 1
    fi
else
    ok "The keyd service is already active and running with the up-to-date config."
fi

# --- 6. Configure GNOME custom shortcuts ---
info "Step 6/6: Checking GNOME custom keyboard shortcuts..."

# GNOME only uses slots listed in custom-keybindings. Rebuild that list:
# keep the user's own slots, put ours at the end, and drop our slots that are
# no longer in HOTKEYS. The list is a GVariant string such as ['/a/', '/b/'],
# or "@as []" when empty.
#
# Output: first line is the new list (empty if unchanged), then one removed
# slot per line.
DESIRED_SLOTS=()
for row in "${HOTKEY_ROWS[@]}"; do
    IFS=$'\t' read -r slot _ _ _ <<< "${row}"
    DESIRED_SLOTS+=("${slot}")
done

CURRENT_LIST="$(gsettings get "${SCHEMA_LIST}" custom-keybindings)"
LIST_UPDATE="$(python3 - "${CURRENT_LIST}" "${SLOT_PREFIX}" "${DESIRED_SLOTS[@]}" <<'PY'
import ast, sys
raw, prefix, *desired = sys.argv[1:]
raw = raw.strip()
items = [] if raw.startswith("@as") else list(ast.literal_eval(raw))
removed = [s for s in items if s.startswith(prefix) and s not in desired]
new = [s for s in items if not s.startswith(prefix)] + desired
print(new if new != items else "")
for slot in removed:
    print(slot)
PY
)"

NEW_LIST="$(head -n 1 <<< "${LIST_UPDATE}")"
mapfile -t REMOVED_SLOTS < <(tail -n +2 <<< "${LIST_UPDATE}")

if [[ -n "${NEW_LIST}" ]]; then
    if gsettings set "${SCHEMA_LIST}" custom-keybindings "${NEW_LIST}"; then
        ok "Custom shortcut list updated."
    else
        err "Failed to update the custom-keybindings list in gsettings."
        exit 1
    fi
else
    ok "Custom shortcut list is already up to date."
fi

# Clear the stored values of removed slots so no stale data is left in dconf
for slot in "${REMOVED_SLOTS[@]}"; do
    [[ -z "${slot}" ]] && continue
    for key in name command binding; do
        gsettings reset "${SCHEMA_KEY}:${slot}" "${key}"
    done
    ok "Removed old shortcut slot: ${slot}"
done

# Bring one shortcut slot to the expected name, command and binding.
# Only keys that differ are written, so the output shows what actually changed.
configure_slot() {
    local slot="$1"
    local expected_name="$2"
    local expected_cmd="$3"
    local expected_binding="$4"
    local changed=0

    # gsettings get wraps strings in single quotes; strip them for comparison
    local cur_name cur_cmd cur_binding
    cur_name="$(gsettings get "${SCHEMA_KEY}:${slot}" name 2>/dev/null | sed "s/^'//;s/'$//")"
    cur_cmd="$(gsettings get "${SCHEMA_KEY}:${slot}" command 2>/dev/null | sed "s/^'//;s/'$//")"
    cur_binding="$(gsettings get "${SCHEMA_KEY}:${slot}" binding 2>/dev/null | sed "s/^'//;s/'$//")"

    if [[ "${cur_name}" != "${expected_name}" ]]; then
        gsettings set "${SCHEMA_KEY}:${slot}" name "${expected_name}" && changed=1 || { err "Failed to set name for ${slot}"; return 1; }
    fi
    if [[ "${cur_cmd}" != "${expected_cmd}" ]]; then
        gsettings set "${SCHEMA_KEY}:${slot}" command "${expected_cmd}" && changed=1 || { err "Failed to set command for ${slot}"; return 1; }
    fi
    if [[ "${cur_binding}" != "${expected_binding}" ]]; then
        gsettings set "${SCHEMA_KEY}:${slot}" binding "${expected_binding}" && changed=1 || { err "Failed to set binding for ${slot}"; return 1; }
    fi

    if [[ "${changed}" -eq 1 ]]; then
        ok "Updated shortcut: ${expected_name}."
    else
        ok "Shortcut is already configured properly: ${expected_name}."
    fi
}

for row in "${HOTKEY_ROWS[@]}"; do
    IFS=$'\t' read -r slot name layout binding <<< "${row}"
    configure_slot "${slot}" "${name}" "${GDBUS_BASE}.SetLayout \"${layout}\"" "${binding}" || exit 1
done

echo
ok "Done! All checks and configurations completed successfully."
for row in "${HOTKEY_ROWS[@]}"; do
    IFS=$'\t' read -r _ name _ _ <<< "${row}"
    echo "   • ${name#Layout Switcher: }"
done
