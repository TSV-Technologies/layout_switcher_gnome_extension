#!/usr/bin/env bash
set -u

# --- Settings ---
CMD_RU='gdbus call --session --dest org.gnome.Shell.Extensions.LayoutSwitcher --object-path /org/gnome/Shell/Extensions/LayoutSwitcher --method org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout "ru"'
CMD_US='gdbus call --session --dest org.gnome.Shell.Extensions.LayoutSwitcher --object-path /org/gnome/Shell/Extensions/LayoutSwitcher --method org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout "us"'

BINDING_RU='<Primary><Alt><Shift>F11'
BINDING_US='<Primary><Alt><Shift>F12'

NAME_RU='Layout Switcher: RU (Left Super+Shift)'
NAME_US='Layout Switcher: US (Right Super+Shift)'

SLOT_RU='/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/layout-switcher-ru/'
SLOT_US='/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/layout-switcher-us/'

KEYD_CONF='/etc/keyd/default.conf'
EXPECTED_KEYD_CONF='[ids]
*

[main]
leftmeta = layer(lmeta)
rightmeta = layer(rmeta)
leftshift = layer(lshift)
rightshift = layer(rshift)

# Left Super + Shift -> Ctrl + Alt + Shift + F11
[lmeta:M]
leftshift = C-A-S-f11

[lshift:S]
leftmeta = C-A-S-f11

# Right Super + Shift -> Ctrl + Alt + Shift + F12
[rmeta:M]
rightshift = C-A-S-f12

[rshift:S]
rightmeta = C-A-S-f12'

# --- Output helper functions ---
info()  { printf '\033[1;34m[INFO]\033[0m %s\n' "$1"; }
ok()    { printf '\033[1;32m[OK]\033[0m   %s\n' "$1"; }
warn()  { printf '\033[1;33m[WARN]\033[0m %s\n' "$1"; }
err()   { printf '\033[1;31m[ERROR]\033[0m %s\n' "$1" >&2; }

# --- Ensure script is not run as root ---
if [[ "${EUID}" -eq 0 ]]; then
    err "Run this script as a regular user, not with sudo (otherwise gsettings will not see your GNOME session)."
    exit 1
fi

echo "=== Configuring and verifying layout switching (Super+Shift -> keyd -> LayoutSwitcher) ==="
echo

# 1. Verify gdbus commands
info "Step 1/5: Checking LayoutSwitcher availability over D-Bus..."
if ! command -v gdbus >/dev/null 2>&1; then
    err "The gdbus utility was not found. Install the libglib2.0-bin package."
    exit 1
fi

if eval "${CMD_RU}" >/dev/null 2>&1 && eval "${CMD_US}" >/dev/null 2>&1; then
    ok "Both gdbus commands (ru and us) executed without errors."
else
    err "Failed to call LayoutSwitcher over gdbus. Make sure the extension is enabled (gnome-extensions list --enabled)."
    warn "The script will continue configuring keyd and shortcuts."
fi

# 2. Check and install keyd
info "Step 2/5: Checking keyd installation..."
if command -v keyd.rvaiya >/dev/null 2>&1 || command -v keyd >/dev/null 2>&1; then
    KEYD_BIN="$(command -v keyd.rvaiya || command -v keyd)"
    ok "keyd is already installed (${KEYD_BIN})."
else
    warn "keyd not found. Installing via apt..."
    if sudo apt update && sudo apt install -y keyd; then
        ok "keyd installed successfully."
    else
        err "Failed to install the keyd package."
        exit 1
    fi
fi

# 3. Check and update /etc/keyd/default.conf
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

# 4. Check and start keyd service
info "Step 4/5: Checking keyd service..."
if ! systemctl is-enabled --quiet keyd 2>/dev/null; then
    info "Enabling keyd service on boot..."
    sudo systemctl enable keyd >/dev/null 2>&1 || { err "Failed to enable keyd on boot."; exit 1; }
fi

if [[ "${NEED_KEYD_RESTART}" -eq 1 ]] || ! systemctl is-active --quiet keyd; then
    info "Restarting keyd service..."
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

# 5. Check and configure GNOME custom shortcuts via gsettings
info "Step 5/5: Checking GNOME custom keyboard shortcuts..."
if ! command -v gsettings >/dev/null 2>&1; then
    err "The gsettings utility was not found."
    exit 1
fi

SCHEMA_LIST="org.gnome.settings-daemon.plugins.media-keys"
SCHEMA_KEY="org.gnome.settings-daemon.plugins.media-keys.custom-keybinding"

# Register our slots in the global custom-keybindings list (preserving existing ones)
if command -v python3 >/dev/null 2>&1; then
    CURRENT_LIST="$(gsettings get "${SCHEMA_LIST}" custom-keybindings)"
    NEW_LIST="$(python3 - "${CURRENT_LIST}" "${SLOT_RU}" "${SLOT_US}" <<'PY'
import ast, sys
raw, slot_ru, slot_us = sys.argv[1], sys.argv[2], sys.argv[3]
raw = raw.strip()
if raw.startswith("@as "):
    items = []
else:
    items = list(ast.literal_eval(raw))
changed = False
for s in (slot_ru, slot_us):
    if s not in items:
        items.append(s)
        changed = True
if changed:
    print(items)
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

# Helper function to check and update a single slot
configure_slot() {
    local slot="$1"
    local expected_name="$2"
    local expected_cmd="$3"
    local expected_binding="$4"
    local changed=0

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

configure_slot "${SLOT_RU}" "${NAME_RU}" "${CMD_RU}" "${BINDING_RU}" || exit 1
configure_slot "${SLOT_US}" "${NAME_US}" "${CMD_US}" "${BINDING_US}" || exit 1

echo
ok "Done! All checks and configurations completed successfully."
echo "   • Left   Super + Shift -> RU (${BINDING_RU})"
echo "   • Right  Super + Shift -> US (${BINDING_US})"