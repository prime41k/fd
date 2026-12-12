#!/usr/bin/env bash
# Personal Niri + DankMaterialShell configuration.
# This script configures an existing installation; it does NOT install either program.
set -Eeuo pipefail

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/niri"
CONFIG_FILE="$CONFIG_DIR/config.kdl"
BACKUP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/niri-config-backups"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
TMP_FILE="$(mktemp "${TMPDIR:-/tmp}/niri-config.XXXXXX.kdl")"
BACKUP_FILE=""

cleanup() { rm -f "$TMP_FILE"; }
trap cleanup EXIT

die() { printf 'ОШИБКА: %s\n' "$*" >&2; exit 1; }
info() { printf '\n\033[1;36m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mПРЕДУПРЕЖДЕНИЕ:\033[0m %s\n' "$*" >&2; }

command -v niri >/dev/null 2>&1 || die "Niri не найден в PATH. Скрипт рассчитан на уже установленный Niri."
command -v dms  >/dev/null 2>&1 || die "Команда dms не найдена в PATH. Сначала проверь установку DankMaterialShell."
command -v bash >/dev/null 2>&1 || die "Требуется bash."
mkdir -p "$CONFIG_DIR" "$BACKUP_DIR"

if [[ -e "$CONFIG_FILE" ]]; then
    BACKUP_FILE="$BACKUP_DIR/config.kdl.$TIMESTAMP.bak"
    cp -a "$CONFIG_FILE" "$BACKUP_FILE"
    info "Старый конфиг сохранён: $BACKUP_FILE"
fi

# Build the DMS includes only for files that really exist.
# This avoids breaking Niri when a particular DMS module is absent.
DMS_INCLUDES=""
DMS_DIR="$CONFIG_DIR/dms"
if [[ -d "$DMS_DIR" ]]; then
    for part in colors layout alttab binds outputs cursor windowrules wpblur; do
        if [[ -f "$DMS_DIR/$part.kdl" ]]; then
            DMS_INCLUDES+="include \"dms/$part.kdl\""$'\n'
        fi
    done
else
    warn "Каталог $DMS_DIR не найден. Конфиг будет работать и без DMS-include; панель DMS запускается отдельно."
fi

cat > "$TMP_FILE" <<'KDL'
// ╔══════════════════════════════════════════════════════════════════════╗
// ║                 PERSONAL NIRI CONFIGURATION                         ║
// ║                 Niri + DankMaterialShell                             ║
// ║                 Laptop profile: 1366x768 / 3 GB RAM                 ║
// ╚══════════════════════════════════════════════════════════════════════╝
//
// Notes:
// - Mod means Super (Windows key) in a normal Niri session.
// - DMS include files are inserted by the setup script only when present.
// - Keep effects restrained: this machine has about 3 GB RAM and an old GPU.
// - Niri reloads its configuration automatically after a successful save.

// ──────────────────────────────────────────────────────────────────────
// ENVIRONMENT
// ──────────────────────────────────────────────────────────────────────

environment {
    XDG_CURRENT_DESKTOP "niri"
    XDG_SESSION_TYPE "wayland"
    QT_QPA_PLATFORM "wayland"
    QT_QPA_PLATFORMTHEME "gtk3"
    ELECTRON_OZONE_PLATFORM_HINT "auto"
    MOZ_ENABLE_WAYLAND "1"
    SDL_VIDEODRIVER "wayland"
}

// Prefer client-side decorations only when applications request them.
prefer-no-csd

// Save screenshots to a predictable directory.
screenshot-path "~/Pictures/Screenshots/Screenshot-%Y-%m-%d_%H-%M-%S.png"

// ──────────────────────────────────────────────────────────────────────
// INPUT
// ──────────────────────────────────────────────────────────────────────

input {
    keyboard {
        xkb {
            layout "us,ru"
            options "grp:alt_shift_toggle"
        }
        repeat-rate 30
        repeat-delay 250
        numlock
    }

    touchpad {
        tap
        dwt
        natural-scroll
        accel-speed 0.15
        accel-profile "adaptive"
        click-method "clickfinger"
        scroll-method "two-finger"
    }

    mouse {
        accel-profile "adaptive"
        accel-speed 0.0
    }

    // Focus follows the pointer only when it enters another window.
    // This is less surprising than aggressive focus stealing.
    focus-follows-mouse max-scroll-amount="0%"
}

// ──────────────────────────────────────────────────────────────────────
// WORKSPACES
// ──────────────────────────────────────────────────────────────────────

workspace "1"
workspace "2"
workspace "3"
workspace "4"
workspace "5"
workspace "6"
workspace "7"
workspace "8"
workspace "9"

// ──────────────────────────────────────────────────────────────────────
// LAYOUT
// ──────────────────────────────────────────────────────────────────────

layout {
    // Comfortable but not wasteful on a 1366x768 display.
    gaps 8

    center-focused-column "never"

    // Column proportions for common laptop workloads.
    preset-column-widths {
        proportion 0.333
        proportion 0.500
        proportion 0.667
        proportion 1.000
    }

    default-column-width { proportion 0.500; }

    // Small, restrained borders. DMS can override colors via its own files.
    border {
        width 2
        active-color "#89b4fa"
        inactive-color "#45475a"
        urgent-color "#f38ba8"
    }

    focus-ring {
        off
    }

    shadow {
        off
    }

    struts {
        // DMS manages its own panel layer; do not reserve arbitrary space here.
    }
}

// ──────────────────────────────────────────────────────────────────────
// ANIMATIONS — deliberately restrained for old hardware
// ──────────────────────────────────────────────────────────────────────

animations {
    slowdown 1.0

    workspace-switch {
        spring damping-ratio=1.0 stiffness=420 epsilon=0.001
    }
    window-open {
        duration-ms 120
        curve "ease-out"
    }
    window-close {
        duration-ms 100
        curve "ease-out"
    }
    horizontal-view-movement {
        spring damping-ratio=1.0 stiffness=420 epsilon=0.001
    }
    window-movement {
        spring damping-ratio=1.0 stiffness=420 epsilon=0.001
    }
    window-resize {
        spring damping-ratio=1.0 stiffness=420 epsilon=0.001
    }
    config-notification-open-close {
        duration-ms 120
        curve "ease-out"
    }
    screenshot-ui-open {
        duration-ms 100
        curve "ease-out"
    }
    overview-open-close {
        duration-ms 140
        curve "ease-out"
    }
}

// ──────────────────────────────────────────────────────────────────────
// WINDOW RULES
// ──────────────────────────────────────────────────────────────────────

// Dialogs and utility windows should float when their app marks them as dialogs.
window-rule {
    match is-dialog=true
    open-floating true
}

// Picture-in-picture windows should not consume a full tiling column.
window-rule {
    match title="^Picture-in-Picture$"
    open-floating true
}

// Keep common small utility windows floating.
window-rule {
    match app-id="^(pavucontrol|nm-connection-editor|blueman-manager)$"
    open-floating true
}

// File chooser dialogs should remain usable and not be maximized.
window-rule {
    match title="^(Open|Save|Save As|Select Files|Select Folder)$"
    open-floating true
}

// ──────────────────────────────────────────────────────────────────────
// STARTUP
// ──────────────────────────────────────────────────────────────────────

// Start DMS if it is not already running. `dms run` is the documented CLI.
// The guard prevents a duplicate shell if the session manager already started it.
spawn-sh-at-startup "pgrep -x quickshell >/dev/null 2>&1 || dms run"

// Create screenshot directory.
spawn-sh-at-startup "mkdir -p \"$HOME/Pictures/Screenshots\""

// ──────────────────────────────────────────────────────────────────────
// KEYBINDINGS
// ──────────────────────────────────────────────────────────────────────

binds {
    // Help and session
    Mod+Shift+Slash { show-hotkey-overlay; }
    Mod+Shift+E { quit; }
    Ctrl+Alt+Delete { quit; }
    Mod+Shift+P { power-off-monitors; }

    // Applications
    Mod+Return hotkey-overlay-title="Terminal" { spawn-sh "konsole || kgx || foot || xterm"; }
    Mod+E hotkey-overlay-title="File manager" { spawn-sh "dolphin || thunar || nautilus"; }
    Mod+B hotkey-overlay-title="Web browser" { spawn "firefox"; }
    Mod+Shift+T hotkey-overlay-title="System monitor" { spawn "gnome-system-monitor"; }

    // DMS launcher, notifications, settings and power menu.
    Mod+Space hotkey-overlay-title="DMS application launcher" {
        spawn "dms" "ipc" "call" "spotlight" "toggle";
    }
    Mod+N hotkey-overlay-title="DMS notifications" {
        spawn "dms" "ipc" "call" "notifications" "toggle";
    }
    Mod+Comma hotkey-overlay-title="DMS settings" {
        spawn "dms" "ipc" "call" "settings" "toggle";
    }
    Mod+X hotkey-overlay-title="DMS power menu" {
        spawn "dms" "ipc" "call" "powermenu" "toggle";
    }
    Mod+V hotkey-overlay-title="DMS clipboard" {
        spawn "dms" "ipc" "call" "clipboard" "toggle";
    }
    Mod+M hotkey-overlay-title="DMS process list" {
        spawn "dms" "ipc" "call" "processlist" "toggle";
    }
    Super+Alt+L hotkey-overlay-title="Lock screen" allow-when-locked=true {
        spawn "dms" "ipc" "call" "lock" "lock";
    }

    // Window management
    Mod+Q { close-window; }
    Mod+F { maximize-column; }
    Mod+Shift+F { fullscreen-window; }
    Mod+W { toggle-column-tabbed-display; }
    Mod+O { toggle-overview; }
    Mod+R { switch-preset-column-width; }
    Mod+Shift+R { switch-preset-window-height; }
    Mod+C { center-column; }
    Mod+Shift+C { center-window; }
    Mod+Comma { consume-window-into-column; }
    Mod+Period { expel-window-from-column; }

    // Focus navigation
    Mod+Left { focus-column-left; }
    Mod+Down { focus-window-down; }
    Mod+Up { focus-window-up; }
    Mod+Right { focus-column-right; }
    Mod+H { focus-column-left; }
    Mod+J { focus-window-down; }
    Mod+K { focus-window-up; }
    Mod+L { focus-column-right; }

    // Move windows
    Mod+Shift+Left { move-column-left; }
    Mod+Shift+Down { move-window-down; }
    Mod+Shift+Up { move-window-up; }
    Mod+Shift+Right { move-column-right; }
    Mod+Shift+H { move-column-left; }
    Mod+Shift+J { move-window-down; }
    Mod+Shift+K { move-window-up; }
    Mod+Shift+L { move-column-right; }

    // Workspace navigation
    Mod+Page_Down { focus-workspace-down; }
    Mod+Page_Up { focus-workspace-up; }
    Mod+U { focus-workspace-down; }
    Mod+I { focus-workspace-up; }
    Mod+Shift+Page_Down { move-column-to-workspace-down; }
    Mod+Shift+Page_Up { move-column-to-workspace-up; }

    // Move to numbered workspaces
    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
    Mod+4 { focus-workspace 4; }
    Mod+5 { focus-workspace 5; }
    Mod+6 { focus-workspace 6; }
    Mod+7 { focus-workspace 7; }
    Mod+8 { focus-workspace 8; }
    Mod+9 { focus-workspace 9; }

    Mod+Shift+1 { move-column-to-workspace 1; }
    Mod+Shift+2 { move-column-to-workspace 2; }
    Mod+Shift+3 { move-column-to-workspace 3; }
    Mod+Shift+4 { move-column-to-workspace 4; }
    Mod+Shift+5 { move-column-to-workspace 5; }
    Mod+Shift+6 { move-column-to-workspace 6; }
    Mod+Shift+7 { move-column-to-workspace 7; }
    Mod+Shift+8 { move-column-to-workspace 8; }
    Mod+Shift+9 { move-column-to-workspace 9; }

    // Column sizing
    Mod+Minus { set-column-width "-10%"; }
    Mod+Equal { set-column-width "+10%"; }
    Mod+Shift+Minus { set-window-height "-10%"; }
    Mod+Shift+Equal { set-window-height "+10%"; }

    // Screenshots
    Print { screenshot; }
    Mod+Print { screenshot-screen; }
    Mod+Shift+Print { screenshot-window; }

    // Audio controls via PipeWire / WirePlumber.
    XF86AudioRaiseVolume allow-when-locked=true {
        spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+ -l 1.0";
    }
    XF86AudioLowerVolume allow-when-locked=true {
        spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-";
    }
    XF86AudioMute allow-when-locked=true {
        spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
    }
    XF86AudioMicMute allow-when-locked=true {
        spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle";
    }

    // Media keys
    XF86AudioPlay { spawn "playerctl" "play-pause"; }
    XF86AudioNext { spawn "playerctl" "next"; }
    XF86AudioPrev { spawn "playerctl" "previous"; }

    // Brightness. Requires brightnessctl; harmless if not installed.
    XF86MonBrightnessUp allow-when-locked=true {
        spawn "brightnessctl" "set" "5%+";
    }
    XF86MonBrightnessDown allow-when-locked=true {
        spawn "brightnessctl" "set" "5%-";
    }

    // Keyboard shortcut inhibitor escape hatch.
    Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }
}

// ──────────────────────────────────────────────────────────────────────
// END OF PERSONAL CONFIGURATION
// ──────────────────────────────────────────────────────────────────────
KDL

# Put DMS-generated includes immediately before the custom config content.
# This lets the personal binds below override conflicting DMS defaults.
if [[ -n "$DMS_INCLUDES" ]]; then
    {
        printf '%s\n' "// ── DankMaterialShell generated integration ──"
        printf '%s' "$DMS_INCLUDES"
        printf '\n'
        cat "$TMP_FILE"
    } > "$TMP_FILE.with-dms"
    mv "$TMP_FILE.with-dms" "$TMP_FILE"
fi

info "Проверяю новый KDL-конфиг командой niri validate..."
if ! NIRI_CONFIG="$TMP_FILE" niri validate; then
    warn "Niri отклонил новый конфиг. Текущий конфиг не будет заменён."
    [[ -n "$BACKUP_FILE" ]] && printf 'Резервная копия: %s\n' "$BACKUP_FILE"
    exit 2
fi

install -m 0644 "$TMP_FILE" "$CONFIG_FILE"

info "Проверяю установленный конфиг ещё раз..."
if ! niri validate; then
    warn "Проверка после установки не прошла. Восстанавливаю предыдущий конфиг."
    if [[ -n "$BACKUP_FILE" ]]; then
        cp -a "$BACKUP_FILE" "$CONFIG_FILE"
    else
        rm -f "$CONFIG_FILE"
    fi
    exit 3
fi

info "Готово. Niri обычно применяет конфиг автоматически."
printf 'Конфиг: %s\n' "$CONFIG_FILE"
[[ -n "$BACKUP_FILE" ]] && printf 'Backup: %s\n' "$BACKUP_FILE"

if command -v systemctl >/dev/null 2>&1; then
    if systemctl --user is-active --quiet dms.service 2>/dev/null; then
        printf 'DMS service: уже запущен.\n'
    else
        printf 'DMS service: не обнаружен как активный user-service; Niri startup rule запускает `dms run`.\n'
    fi
fi

printf '\nГорячие клавиши:\n'
printf '  Super+Enter — терминал (kgx, если установлен)\n'
printf '  Super+Space — DMS launcher\n'
printf '  Super+N — уведомления DMS\n'
printf '  Super+, — настройки DMS\n'
printf '  Super+X — меню питания DMS\n'
printf '  Super+1..9 — рабочие столы\n'
printf '  Super+Shift+1..9 — перенести окно на рабочий стол\n'
printf '  Super+стрелки или H/J/K/L — навигация\n'
printf '\nЕсли какая-то программа не установлена, замени её команду в config.kdl на свою.\n'
