#!/usr/bin/env bash
#
# setup_layout_hotkeys.sh
#
# Sets up dedicated hotkeys for the Layout Switcher GNOME Shell extension:
#   Super + Left  Shift -> US (English)
#   Super + Right Shift -> RU (Russian)
#
# Either Super key works, so the hotkeys also work on laptops that have only
# one Super key. The layout switches when the keys are released, so other
# Super+Shift shortcuts (e.g. Super+Shift+Left) keep working.
#
# GNOME cannot tell the left Shift from the right one in a shortcut, so keyd
# remaps each combination to a unique key chord, and GNOME custom shortcuts
# bind those chords to Layout Switcher D-Bus calls:
#
#   Super+Left  Shift --keyd--> Ctrl+Alt+Shift+F11 --GNOME--> SetLayout "us"
#   Super+Right Shift --keyd--> Ctrl+Alt+Shift+F12 --GNOME--> SetLayout "ru"
#
# The script is idempotent: running it again only changes what differs
# from the expected state.

set -uo pipefail

# --- Settings ---

# Layout Switcher D-Bus endpoint
BUS_NAME='org.gnome.Shell.Extensions.LayoutSwitcher'
OBJECT_PATH='/org/gnome/Shell/Extensions/LayoutSwitcher'

GDBUS_BASE="gdbus call --session --dest ${BUS_NAME} --object-path ${OBJECT_PATH} --method ${BUS_NAME}"

# Commands stored in GNOME custom shortcuts
CMD_US="${GDBUS_BASE}.SetLayout \"us\""
CMD_RU="${GDBUS_BASE}.SetLayout \"ru\""

# Key chords produced by keyd (see EXPECTED_KEYD_CONF below)
BINDING_US='<Primary><Alt><Shift>F11'   # Super + Left  Shift
BINDING_RU='<Primary><Alt><Shift>F12'   # Super + Right Shift

# Names shown in Settings -> Keyboard -> Custom Shortcuts
NAME_US='Layout Switcher: US (Super+Left Shift)'
NAME_RU='Layout Switcher: RU (Super+Right Shift)'

# dconf paths of our custom shortcut slots. The paths are kept the same as in
# earlier versions of this script, so re-running it updates existing slots
# instead of creating duplicates with conflicting bindings.
SLOT_US='/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/layout-switcher-us/'
SLOT_RU='/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/layout-switcher-ru/'

KEYD_CONF='/etc/keyd/default.conf'

# Both Super keys share one layer, and each Shift key gets its own layer.
# Every layer still acts as a normal modifier (":M" = Super, ":S" = Shift).
#
# overload(<layer>, <chord>) makes the second key of the pair work as usual
# while it is held, and emits the chord only when it is tapped (pressed and
# released with no other key in between). So:
#   Super + Shift (tap)       -> switches the layout
#   Super + Shift + <key>     -> works as a normal GNOME shortcut, e.g. Super+Shift+Left
#
# The chord is defined in both directions, so it does not matter whether
# Super or Shift is pressed first. "shift" and "meta" are keyd's built-in
# modifier layers.
EXPECTED_KEYD_CONF='[ids]
*

[main]
leftmeta = layer(anysuper)
rightmeta = layer(anysuper)
leftshift = layer(lshift)
rightshift = layer(rshift)

# Super held, then Shift tapped
[anysuper:M]
leftshift = overload(shift, C-A-S-f11)
rightshift = overload(shift, C-A-S-f12)

# Left Shift held, then Super tapped -> Ctrl + Alt + Shift + F11 (US)
[lshift:S]
leftmeta = overload(meta, C-A-S-f11)
rightmeta = overload(meta, C-A-S-f11)

# Right Shift held, then Super tapped -> Ctrl + Alt + Shift + F12 (RU)
[rshift:S]
leftmeta = overload(meta, C-A-S-f12)
rightmeta = overload(meta, C-A-S-f12)'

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

echo "=== Configuring layout switching (Super+Left/Right Shift -> keyd -> LayoutSwitcher) ==="
echo

# --- 1. Check that the extension is reachable over D-Bus ---
# ListLayouts is read-only, so the check does not change the current layout.
info "Step 1/5: Checking LayoutSwitcher availability over D-Bus..."
if ! command -v gdbus >/dev/null 2>&1; then
    err "The gdbus utility was not found. Install the libglib2.0-bin package."
    exit 1
fi

if LAYOUTS="$(eval "${GDBUS_BASE}.ListLayouts" 2>/dev/null)"; then
    ok "LayoutSwitcher responds over D-Bus. Configured layouts: ${LAYOUTS}"

    # gdbus prints the list as (['us', 'ru'],), so look for the quoted ID
    for layout in us ru; do
        if [[ "${LAYOUTS}" != *"'${layout}'"* ]]; then
            warn "Layout '${layout}' is not configured. Add it in Settings -> Keyboard -> Input Sources."
        fi
    done
else
    err "Failed to call LayoutSwitcher over D-Bus. Make sure the extension is enabled (gnome-extensions list --enabled)."
    warn "The script will continue configuring keyd and shortcuts."
fi

# --- 2. Install keyd if needed ---
# Debian/Ubuntu ship the binary as keyd.rvaiya, upstream builds as keyd.
info "Step 2/5: Checking keyd installation..."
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

# --- 3. Write the keyd configuration ---
# An existing config that differs is backed up before being replaced.
info "Step 3/5: Checking configuration ${KEYD_CONF}..."
NEED_KEYD_RESTART=0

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

# --- 4. Enable and (re)start the keyd service ---
# keyd only reads its config on start, so restart it after the config changes.
info "Step 4/5: Checking keyd service..."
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

# --- 5. Configure GNOME custom shortcuts ---
info "Step 5/5: Checking GNOME custom keyboard shortcuts..."
if ! command -v gsettings >/dev/null 2>&1; then
    err "The gsettings utility was not found."
    exit 1
fi

SCHEMA_LIST="org.gnome.settings-daemon.plugins.media-keys"
SCHEMA_KEY="org.gnome.settings-daemon.plugins.media-keys.custom-keybinding"

# GNOME only uses slots listed in custom-keybindings. Append ours to that list
# without touching the user's other shortcuts. Python parses the list because
# it is a GVariant string such as ['/a/', '/b/'] or "@as []" when empty.
if command -v python3 >/dev/null 2>&1; then
    CURRENT_LIST="$(gsettings get "${SCHEMA_LIST}" custom-keybindings)"
    NEW_LIST="$(python3 - "${CURRENT_LIST}" "${SLOT_US}" "${SLOT_RU}" <<'PY'
import ast, sys
raw, *slots = sys.argv[1:]
raw = raw.strip()
items = [] if raw.startswith("@as ") else list(ast.literal_eval(raw))
missing = [s for s in slots if s not in items]
# Print the new list only if something was added; empty output means "no change"
if missing:
    print(items + missing)
PY
)"
    if [[ -n "${NEW_LIST}" ]]; then
        if gsettings set "${SCHEMA_LIST}" custom-keybindings "${NEW_LIST}"; then
            ok "custom-keybindings slots added to the GNOME list."
        else
            err "Failed to update the custom-keybindings list in gsettings."
            exit 1
        fi
    else
        ok "custom-keybindings slots are already registered in the GNOME list."
    fi
else
    err "python3 is required to safely update the keyboard shortcuts list."
    exit 1
fi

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
        ok "Updated shortcut: ${expected_name} (${expected_binding})."
    else
        ok "Shortcut is already configured properly: ${expected_name} (${expected_binding})."
    fi
}

configure_slot "${SLOT_US}" "${NAME_US}" "${CMD_US}" "${BINDING_US}" || exit 1
configure_slot "${SLOT_RU}" "${NAME_RU}" "${CMD_RU}" "${BINDING_RU}" || exit 1

echo
ok "Done! All checks and configurations completed successfully."
echo "   • Super + Left  Shift -> US (${BINDING_US})"
echo "   • Super + Right Shift -> RU (${BINDING_RU})"
