#!/usr/bin/env bash
# Personal Niri + DankMaterialShell workstation bootstrap for Fedora 45.
# Target: Intel Pentium Dual-Core T3400, NVIDIA GeForce G 103M, ~3 GiB RAM,
# internal panel 1366x768. Designed for one personal laptop, not redistribution.
#
# Safety model:
#   * no automatic NVIDIA driver replacement/removal
#   * no removal of KDE, GNOME, or existing desktop environments
#   * no forced display-manager enablement
#   * backups before touching user config
#   * package transactions are shown by DNF and require confirmation
#   * generated Niri config is validated before replacing the active config
#
# Usage:
#   chmod +x personal-niri-dms-setup.sh
#   ./personal-niri-dms-setup.sh --dry-run
#   ./personal-niri-dms-setup.sh
#
# Options:
#   --dry-run       Print actions without changing the system
#   --yes           Skip interactive confirmations (DNF still handles its own)
#   --no-upgrade    Do not run dnf upgrade
#   --no-dms        Install Niri and tools only
#   --no-tools      Do not install optional user applications
#   --no-config     Install packages but do not install Niri config
#   --report        Collect a hardware and graphics report only
#   --benchmark     Collect a 60-second idle memory/process snapshot
#   --restore       Restore the most recent Niri config backup
#   --help          Show help

set -Eeuo pipefail
IFS=$'\n\t'
umask 077

readonly APP="personal-niri-dms"
readonly VERSION="2.0.0"
readonly REQUIRED_FEDORA=45
readonly DMS_COPR="avengemedia/dms"
readonly NIRI_COPR="yalter/niri"
readonly HOME_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
readonly NIRI_DIR="${HOME_CONFIG}/niri"
readonly NIRI_CONFIG="${NIRI_DIR}/config.kdl"
readonly STATE="${HOME}/.local/state/${APP}"
readonly BACKUPS="${HOME}/.local/share/${APP}/backups"
readonly REPORTS="${HOME}/wayland-lab"
readonly RUN_ID="$(date +%Y%m%d-%H%M%S)"
readonly LOG="${STATE}/logs/${RUN_ID}.log"

DRY_RUN=0
ASSUME_YES=0
DO_UPGRADE=1
INSTALL_DMS=1
INSTALL_TOOLS=1
INSTALL_CONFIG=1
MODE="install"
declare -a EXTRA_PACKAGES=()

mkdir -p "${STATE}/logs" "$BACKUPS" "$REPORTS"
exec > >(tee -a "$LOG") 2>&1

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------

info() { printf '\n\033[1;36m[INFO]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[ OK ]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[WARN]\033[0m %s\n' "$*"; }
err()  { printf '\033[1;31m[FAIL]\033[0m %s\n' "$*" >&2; }
die()  { err "$*"; exit 1; }
rule() { printf '%s\n' '================================================================'; }

on_error() {
    local rc=$?
    err "Команда завершилась с кодом ${rc}; строка ${BASH_LINENO[0]:-?}."
    err "Журнал: ${LOG}"
    exit "$rc"
}
trap on_error ERR

help_text() {
    cat <<'HELP'
Personal Niri + DMS setup for Fedora 45

Usage:
  ./personal-niri-dms-setup.sh [options]

Options:
  --dry-run       Показать действия без изменений
  --yes           Не задавать вопросы скрипта
  --no-upgrade    Пропустить dnf upgrade
  --no-dms        Не устанавливать DankMaterialShell
  --no-tools      Не устанавливать дополнительные приложения
  --no-config     Не устанавливать конфигурацию Niri
  --report        Только собрать отчёт об оборудовании
  --benchmark     Только снять показатели RAM/процессов
  --restore       Восстановить последний backup config.kdl
  --help          Справка

Важное:
  Скрипт предназначен для Fedora 45 x86_64.
  Он не удаляет KDE и не меняет драйвер NVIDIA.
  Для DMS используется COPR avengemedia/dms, как в quick-start Niri.
HELP
}

parse_args() {
    while (($#)); do
        case "$1" in
            --dry-run) DRY_RUN=1 ;;
            --yes) ASSUME_YES=1 ;;
            --no-upgrade) DO_UPGRADE=0 ;;
            --no-dms) INSTALL_DMS=0 ;;
            --no-tools) INSTALL_TOOLS=0 ;;
            --no-config) INSTALL_CONFIG=0 ;;
            --report) MODE="report" ;;
            --benchmark) MODE="benchmark" ;;
            --restore) MODE="restore" ;;
            --help|-h) help_text; exit 0 ;;
            *) die "Неизвестный параметр: $1" ;;
        esac
        shift
    done
}

confirm() {
    local prompt="${1:-Продолжить?}"
    (( ASSUME_YES )) && return 0
    [[ -t 0 ]] || die "Нужен терминал. Используй --yes только после просмотра плана."
    local reply
    read -r -p "${prompt} [y/N]: " reply
    [[ "$reply" =~ ^([yYдД])$ ]]
}

run() {
    if (( DRY_RUN )); then
        printf '[DRY-RUN]'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

have() { command -v "$1" >/dev/null 2>&1; }

# ---------------------------------------------------------------------------
# Environment validation
# ---------------------------------------------------------------------------

fedora_release() {
    [[ -r /etc/fedora-release ]] || die "Это не Fedora: /etc/fedora-release отсутствует."
    grep -qi Fedora /etc/fedora-release || die "Этот установщик предназначен для Fedora."
    local ver
    ver="$(rpm -E '%fedora' 2>/dev/null | tr -d '[:space:]')"
    [[ "$ver" =~ ^[0-9]+$ ]] || die "Не удалось определить версию Fedora."
    (( ver >= REQUIRED_FEDORA )) || die "Нужна Fedora ${REQUIRED_FEDORA}+; обнаружена ${ver}."
    printf '%s' "$ver"
}

check_user() {
    [[ "$(id -u)" -ne 0 ]] || die "Запускай от обычного пользователя, не через sudo."
    [[ "$(uname -m)" == "x86_64" ]] || die "Требуется x86_64."
    have sudo || die "Команда sudo не найдена."
    sudo -v
}

check_environment() {
    info "Проверка среды"
    local ver
    ver="$(fedora_release)"
    check_user
    printf 'Fedora: '; cat /etc/fedora-release
    printf 'Fedora numeric: %s\n' "$ver"
    printf 'Kernel: '; uname -r
    printf 'Architecture: '; uname -m
    printf 'User: %s\n' "$(id -un)"
    printf 'Session: %s\n' "${XDG_SESSION_TYPE:-not-running}"
    ok "Базовые проверки пройдены."
}

# ---------------------------------------------------------------------------
# Hardware detection
# ---------------------------------------------------------------------------

detect_cpu() {
    if have lscpu; then
        lscpu | grep -E '^(Architecture|CPU\(s\)|Model name|Thread|Core|Socket|CPU max MHz|Flags):' || true
    fi
    if grep -qm1 'sse4_2' /proc/cpuinfo; then
        ok "CPU reports SSE4.2."
    else
        warn "SSE4.2 не обнаружен. Не ставь сборки, требующие x86-64-v2/v3."
    fi
}

detect_memory() {
    free -h || true
    local mib
    mib="$(awk '/MemTotal:/ {print int($2/1024)}' /proc/meminfo)"
    info "Обнаружено RAM: ${mib} MiB"
    if (( mib < 3500 )); then
        warn "RAM около 3 ГБ: тяжёлые эффекты DMS будут отключены в стартовом профиле."
    fi
    if [[ -r /proc/swaps ]]; then
        echo "Swap:"
        cat /proc/swaps
    fi
}

detect_gpu() {
    if have lspci; then
        lspci -nnk | grep -A6 -Ei 'VGA|3D|Display' || true
    else
        warn "pciutils отсутствует; lspci пока недоступен."
    fi
    echo "DRM nodes:"
    ls -l /dev/dri 2>&1 || true
    echo "Loaded GPU modules:"
    lsmod 2>/dev/null | grep -E 'nouveau|nvidia|i915|drm' || true
    if have glxinfo; then
        echo "OpenGL:"
        glxinfo -B 2>&1 || true
    else
        warn "glxinfo пока не установлен."
    fi
}

hardware_summary() {
    rule
    info "Аппаратная конфигурация"
    detect_cpu
    detect_memory
    detect_gpu
    rule
}

# ---------------------------------------------------------------------------
# Reports
# ---------------------------------------------------------------------------

collect_report() {
    local output="${REPORTS}/niri-hardware-${RUN_ID}.txt"
    info "Собираю полный отчёт: ${output}"
    {
        echo "REPORT=${RUN_ID}"
        date -Is
        echo
        echo "===== OS ====="
        cat /etc/os-release 2>&1 || true
        echo
        echo "===== KERNEL ====="
        uname -a
        echo
        echo "===== CPU ====="
        lscpu 2>&1 || true
        echo
        echo "===== MEMORY ====="
        free -h 2>&1 || true
        cat /proc/meminfo 2>&1 || true
        echo
        echo "===== PCI ====="
        lspci -nnk 2>&1 || true
        echo
        echo "===== DRM ====="
        ls -la /dev/dri 2>&1 || true
        echo
        echo "===== MODULES ====="
        lsmod 2>&1 | grep -E 'nouveau|nvidia|i915|drm' || true
        echo
        echo "===== OPENGL ====="
        glxinfo -B 2>&1 || true
        echo
        echo "===== SESSION ====="
        env | grep -E '^(XDG|WAYLAND|DISPLAY|NIRI|QT_|QML)' | sort || true
        echo
        echo "===== USER SERVICES ====="
        systemctl --user --no-pager --type=service --state=running 2>&1 || true
        echo
        echo "===== RELEVANT PROCESSES ====="
        ps -eo pid,ppid,comm,rss,%mem,%cpu --sort=-rss |
            grep -Ei 'niri|dms|quickshell|waybar|mako|fuzzel|Xwayland|pipewire|wireplumber' || true
        echo
        echo "===== GPU KERNEL MESSAGES ====="
        journalctl -k -b --no-pager 2>/dev/null |
            grep -Ei 'nouveau|nvidia|drm|gpu|firmware' | tail -200 || true
        echo
        echo "===== PACKAGES ====="
        rpm -qa | grep -Ei 'niri|dms|quickshell|mesa|nouveau|nvidia|wayland|pipewire' | sort || true
    } > "$output"
    ok "Отчёт сохранён: ${output}"
}

process_snapshot() {
    printf '%-8s %-24s %12s %12s %8s\n' PID PROCESS PSS_KiB RSS_KiB CPU
    local stat pid comm pss rss cpu
    while read -r pid comm rss cpu; do
        case "$comm" in
            niri|quickshell|dms|dgop|fuzzel|mako|Xwayland|pipewire|wireplumber)
                pss=0
                if [[ -r "/proc/${pid}/smaps_rollup" ]]; then
                    pss="$(awk '/^Pss:/ {print $2}' "/proc/${pid}/smaps_rollup" 2>/dev/null || echo 0)"
                fi
                printf '%-8s %-24s %12s %12s %8s\n' "$pid" "$comm" "${pss:-0}" "$rss" "$cpu"
                ;;
        esac
    done < <(ps -eo pid=,comm=,rss=,pcpu= --sort=-rss)
}

benchmark() {
    local output="${REPORTS}/niri-idle-${RUN_ID}.txt"
    info "Оставь рабочий стол без действий на 60 секунд."
    sleep 60
    {
        echo "===== NIRI/DMS IDLE SNAPSHOT ====="
        date -Is
        echo
        echo "===== MEMORY ====="
        free -h
        echo
        echo "===== SWAP ====="
        swapon --show
        echo
        echo "===== LOAD ====="
        uptime
        echo
        echo "===== PROCESSES ====="
        process_snapshot
        echo
        echo "===== TOP RSS ====="
        ps -eo pid,comm,rss,%mem,%cpu --sort=-rss | head -30
        echo
        echo "===== OPENGL ====="
        glxinfo -B 2>&1 || true
    } | tee "$output"
    ok "Снимок сохранён: ${output}"
}

# ---------------------------------------------------------------------------
# DNF / repositories
# ---------------------------------------------------------------------------

dnf_install() {
    (($#)) || return 0
    info "DNF install: $*"
    run sudo dnf install "$@"
}

dnf_refresh_upgrade() {
    (( DO_UPGRADE )) || {
        info "Обновление пропущено (--no-upgrade)."
        return 0
    }
    confirm "Выполнить dnf upgrade --refresh?" || {
        warn "Обновление пропущено."
        return 0
    }
    run sudo dnf upgrade --refresh
}

repo_enabled() {
    local needle="$1"
    sudo dnf repolist --enabled 2>/dev/null | grep -Fqi "$needle"
}

enable_niri_repo() {
    if repo_enabled "yalter-niri"; then
        ok "Репозиторий Niri уже подключён."
        return 0
    fi
    info "Подключаю COPR ${NIRI_COPR}"
    run sudo dnf copr enable "$NIRI_COPR"
}

enable_dms_repo() {
    if repo_enabled "avengemedia-dms"; then
        ok "Репозиторий DMS уже подключён."
        return 0
    fi
    info "Подключаю COPR ${DMS_COPR}"
    run sudo dnf copr enable "$DMS_COPR"
}

package_available() {
    sudo dnf repoquery --available "$1" 2>/dev/null | grep -q .
}

install_niri_package() {
    info "Установка Niri"
    if package_available niri; then
        dnf_install niri
    else
        warn "Пакет niri не найден в текущих включённых репозиториях."
        enable_niri_repo
        dnf_install niri
    fi
    ok "Пакет Niri установлен."
}

install_dms_package() {
    (( INSTALL_DMS )) || {
        info "DMS пропущен (--no-dms)."
        return 0
    }
    info "Установка DankMaterialShell"
    enable_dms_repo
    dnf_install dms
    ok "DMS установлен."
}

install_core_tools() {
    local packages=(
        git
        curl
        wget
        unzip
        zip
        tar
        pciutils
        usbutils
        mesa-demos
        dnf-plugins-core
        polkit
        dbus-tools
        xdg-utils
        xdg-user-dirs
        pipewire
        pipewire-pulseaudio
        wireplumber
        brightnessctl
        playerctl
        pavucontrol
        wl-clipboard
        grim
        slurp
        swaylock
        swayidle
        mako
        fuzzel
        foot
        thunar
        file-roller
        NetworkManager
        NetworkManager-wifi
        google-noto-sans-fonts
        google-noto-emoji-fonts
        dejavu-sans-fonts
    )
    dnf_install "${packages[@]}"
}

install_optional_tools() {
    (( INSTALL_TOOLS )) || {
        info "Дополнительные приложения пропущены (--no-tools)."
        return 0
    }
    local packages=(
        firefox
        mpv
        imv
        grimshot
        pavucontrol
        nwg-look
        qt6ct
    )
    local available=()
    local pkg
    for pkg in "${packages[@]}"; do
        if package_available "$pkg"; then
            available+=("$pkg")
        else
            warn "Не найден пакет ${pkg}; пропускаю."
        fi
    done
    ((${#available[@]})) && dnf_install "${available[@]}"
}

# ---------------------------------------------------------------------------
# Backup / restore
# ---------------------------------------------------------------------------

backup_path() {
    local source="$1"
    [[ -e "$source" ]] || return 0
    local target="${BACKUPS}/${RUN_ID}${source}"
    mkdir -p "$(dirname "$target")"
    cp -a "$source" "$target"
    ok "Backup: ${target}"
}

latest_backup() {
    find "$BACKUPS" -type f -path '*/.config/niri/config.kdl' -printf '%T@ %p\n' 2>/dev/null |
        sort -nr | head -1 | cut -d' ' -f2-
}

restore_config() {
    local backup
    backup="$(latest_backup)"
    [[ -n "$backup" && -f "$backup" ]] || die "Backup config.kdl не найден."
    info "Будет восстановлен: ${backup}"
    confirm "Заменить текущий Niri config?" || die "Отменено."
    mkdir -p "$NIRI_DIR"
    [[ -e "$NIRI_CONFIG" ]] && backup_path "$NIRI_CONFIG"
    cp -a "$backup" "$NIRI_CONFIG"
    ok "Конфигурация восстановлена."
}

# ---------------------------------------------------------------------------
# Niri configuration
# ---------------------------------------------------------------------------

write_niri_config() {
    (( INSTALL_CONFIG )) || {
        info "Создание конфига пропущено (--no-config)."
        return 0
    }

    mkdir -p "$NIRI_DIR"
    if [[ -e "$NIRI_CONFIG" ]]; then
        backup_path "$NIRI_CONFIG"
    fi

    local temporary
    temporary="$(mktemp "${NIRI_DIR}/config.kdl.new.XXXXXX")"

    cat > "$temporary" <<'KDL'
// ============================================================================
// Personal Niri configuration
// Laptop: 1366x768, Intel Pentium T3400, NVIDIA GeForce G 103M, 3 GiB RAM.
// Profile: low overhead, no blur, no shadows, restrained animations.
// Generated by personal-niri-dms-setup.sh
//
// Niri uses KDL. Changes are live-reloaded.
// Validate with: niri validate
// Output name is intentionally NOT hardcoded: internal panels may be eDP-1,
// LVDS-1 or another connector. Discover it with: niri msg outputs
// ============================================================================

// ---------------------------------------------------------------------------
// Input
// ---------------------------------------------------------------------------

input {
    keyboard {
        xkb {
            // Keep the system keyboard layout. Set it with localectl if needed.
            // Example for English + Russian:
            // layout "us,ru"
            // options "grp:alt_shift_toggle"
        }
        repeat-delay 500
        repeat-rate 30
    }

    touchpad {
        tap
        natural-scroll
        dwt
    }

    mouse {
        accel-profile "adaptive"
    }
}

// ---------------------------------------------------------------------------
// Layout
// ---------------------------------------------------------------------------

layout {
    gaps 6
    center-focused-column "never"

    preset-column-widths {
        proportion 0.33333
        proportion 0.5
        proportion 0.66667
    }

    default-column-width {
        proportion 0.5
    }

    focus-ring {
        width 2
        active-color "#89b4fa"
        inactive-color "#45475a"
    }

    border {
        off
    }

    // Shadows and blur are deliberately disabled for this old GPU.
    shadow {
        // on
    }

    struts {
        // DMS manages its own panel layer; do not reserve a guessed height.
    }
}

// ---------------------------------------------------------------------------
// Startup
// ---------------------------------------------------------------------------

// Niri's session handles XDG autostart. DMS is attached to niri.service
// by the installer using systemctl --user add-wants.
// Do not start Waybar: it would duplicate the DMS panel.
// Do not start a second notification daemon if DMS handles notifications.

// ---------------------------------------------------------------------------
// Screenshots and animation
// ---------------------------------------------------------------------------

screenshot-path "~/Pictures/Screenshots/Niri-%Y-%m-%d-%H-%M-%S.png"

animations {
    // Keep Niri's native animations. Disable them completely if GPU rendering
    // is software-only or if animation causes visible stutter.
    // off
    slowdown 1.15
}

hotkey-overlay {
}

// ---------------------------------------------------------------------------
// Window rules
// ---------------------------------------------------------------------------

// Picture-in-picture windows should float.
window-rule {
    match app-id=r#"firefox$"# title=r#"^Picture-in-Picture$"#
    open-floating true
}

// Keep common dialogs floating where apps request transient windows.
window-rule {
    match is-floating true
}

// ---------------------------------------------------------------------------
// Key bindings
// ---------------------------------------------------------------------------

binds {
    // Help overlay.
    Mod+Shift+Slash { show-hotkey-overlay; }

    // Applications.
    Mod+Return hotkey-overlay-title="Terminal" { spawn "foot"; }
    Mod+D hotkey-overlay-title="Application launcher" { spawn "fuzzel"; }
    Mod+E hotkey-overlay-title="File manager" { spawn "thunar"; }
    Mod+B hotkey-overlay-title="Web browser" { spawn "firefox"; }
    Mod+Shift+S hotkey-overlay-title="Screenshot area" { spawn "sh" "-c" "mkdir -p ~/Pictures/Screenshots && grim -g \"$(slurp)\" ~/Pictures/Screenshots/area-$(date +%F-%H%M%S).png"; }

    // DMS control. DMS CLI is installed by the DMS package.
    // If the installed DMS version uses a different command, use its CLI help.
    Mod+Space hotkey-overlay-title="DMS launcher" { spawn "dms" "ipc" "call" "spotlight" "toggle"; }

    // Window lifecycle.
    Mod+Q repeat=false { close-window; }
    Alt+F4 repeat=false { close-window; }
    Mod+Shift+E { quit; }

    // Focus.
    Mod+H { focus-column-left; }
    Mod+J { focus-window-down; }
    Mod+K { focus-window-up; }
    Mod+L { focus-column-right; }
    Mod+Left { focus-column-left; }
    Mod+Down { focus-window-down; }
    Mod+Up { focus-window-up; }
    Mod+Right { focus-column-right; }

    // Move columns and windows.
    Mod+Ctrl+H { move-column-left; }
    Mod+Ctrl+J { move-window-down; }
    Mod+Ctrl+K { move-window-up; }
    Mod+Ctrl+L { move-column-right; }
    Mod+Ctrl+Left { move-column-left; }
    Mod+Ctrl+Down { move-window-down; }
    Mod+Ctrl+Up { move-window-up; }
    Mod+Ctrl+Right { move-column-right; }

    // Focus monitor.
    Mod+Shift+H { focus-monitor-left; }
    Mod+Shift+J { focus-monitor-down; }
    Mod+Shift+K { focus-monitor-up; }
    Mod+Shift+L { focus-monitor-right; }

    // Workspaces.
    Mod+U { focus-workspace-down; }
    Mod+I { focus-workspace-up; }
    Mod+Page_Down { focus-workspace-down; }
    Mod+Page_Up { focus-workspace-up; }

    Mod+1 { focus-workspace 1; }
    Mod+2 { focus-workspace 2; }
    Mod+3 { focus-workspace 3; }
    Mod+4 { focus-workspace 4; }
    Mod+5 { focus-workspace 5; }
    Mod+6 { focus-workspace 6; }
    Mod+7 { focus-workspace 7; }
    Mod+8 { focus-workspace 8; }
    Mod+9 { focus-workspace 9; }

    Mod+Ctrl+1 { move-column-to-workspace 1; }
    Mod+Ctrl+2 { move-column-to-workspace 2; }
    Mod+Ctrl+3 { move-column-to-workspace 3; }
    Mod+Ctrl+4 { move-column-to-workspace 4; }
    Mod+Ctrl+5 { move-column-to-workspace 5; }
    Mod+Ctrl+6 { move-column-to-workspace 6; }
    Mod+Ctrl+7 { move-column-to-workspace 7; }
    Mod+Ctrl+8 { move-column-to-workspace 8; }
    Mod+Ctrl+9 { move-column-to-workspace 9; }

    // Column sizing and layout.
    Mod+R { switch-preset-column-width; }
    Mod+Shift+R { switch-preset-window-height; }
    Mod+F { maximize-column; }
    Mod+Shift+F { fullscreen-window; }
    Mod+C { center-column; }
    Mod+V { toggle-window-floating; }
    Mod+Comma { consume-window-into-column; }
    Mod+Period { expel-window-from-column; }

    // Overview.
    Mod+Tab { toggle-overview; }

    // Lock screen.
    Super+Alt+L { spawn "swaylock"; }

    // Audio keys (PipeWire).
    XF86AudioRaiseVolume allow-when-locked=true { spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05+ -l 1.0"; }
    XF86AudioLowerVolume allow-when-locked=true { spawn-sh "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.05-"; }
    XF86AudioMute allow-when-locked=true { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"; }
    XF86AudioMicMute allow-when-locked=true { spawn-sh "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"; }

    // Media keys.
    XF86AudioPlay allow-when-locked=true { spawn-sh "playerctl play-pause"; }
    XF86AudioPause allow-when-locked=true { spawn-sh "playerctl play-pause"; }
    XF86AudioNext allow-when-locked=true { spawn-sh "playerctl next"; }
    XF86AudioPrev allow-when-locked=true { spawn-sh "playerctl previous"; }
    XF86AudioStop allow-when-locked=true { spawn-sh "playerctl stop"; }

    // Brightness keys.
    XF86MonBrightnessUp allow-when-locked=true { spawn "brightnessctl" "--class=backlight" "set" "+5%"; }
    XF86MonBrightnessDown allow-when-locked=true { spawn "brightnessctl" "--class=backlight" "set" "5%-"; }

    // Touchpad toggle.
    XF86TouchpadToggle repeat=false { toggle-touchpad; }

    // Power off display, then wake with keyboard/mouse.
    Mod+Shift+P { power-off-monitors; }

    // Keyboard shortcut inhibition escape hatch.
    Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }
}
KDL

    chmod 0644 "$temporary"

    if have niri && (( ! DRY_RUN )); then
        if niri validate --config "$temporary"; then
            if [[ -e "$NIRI_CONFIG" ]]; then
                cp -a "$NIRI_CONFIG" "${NIRI_CONFIG}.before-${RUN_ID}"
            fi
            mv "$temporary" "$NIRI_CONFIG"
            ok "Niri config установлен и прошёл niri validate."
        else
            rm -f "$temporary"
            die "niri validate отклонил конфиг. Старый конфиг сохранён."
        fi
    else
        if (( DRY_RUN )); then
            info "DRY-RUN: конфиг подготовлен бы в ${NIRI_CONFIG}; валидация отложена."
            rm -f "$temporary"
        else
            mv "$temporary" "$NIRI_CONFIG"
            warn "Niri пока не найден для валидации; конфиг записан. Проверь: niri validate"
        fi
    fi
}

# ---------------------------------------------------------------------------
# DMS integration
# ---------------------------------------------------------------------------

configure_dms_service() {
    (( INSTALL_DMS )) || return 0
    info "Подключение DMS к пользовательской службе Niri"
    if have systemctl; then
        run systemctl --user add-wants niri.service dms
        ok "Добавлена зависимость niri.service -> dms."
    else
        warn "systemctl недоступен; автозапуск DMS не настроен."
    fi
}

dms_info() {
    cat <<'EOF'

DMS notes:
  * DMS is the desktop shell; Niri remains the compositor.
  * The Niri config does not launch Waybar, so there is no duplicate panel.
  * The official Niri quick-start links dms to niri.service.
  * Use `dms --help` and `dms ipc --help` to inspect the installed CLI.
  * Material You / Material 3 Expressive styling is configured inside DMS.
  * Avoid enabling audio visualizers, animated backgrounds, blur, and
    frequent telemetry refreshes until the GPU renderer and RAM use are known.
EOF
}

# ---------------------------------------------------------------------------
# Post-install checks
# ---------------------------------------------------------------------------

post_install_checks() {
    info "Проверка установленных компонентов"
    for cmd in niri dms foot fuzzel grim slurp wpctl brightnessctl; do
        if have "$cmd"; then
            printf '  [found] %s -> %s\n' "$cmd" "$(command -v "$cmd")"
        else
            printf '  [missing] %s\n' "$cmd"
        fi
    done

    if have niri && (( ! DRY_RUN )); then
        niri --version || true
        niri validate --config "$NIRI_CONFIG" || warn "Niri config требует проверки."
    fi

    if have systemctl; then
        systemctl --user status niri.service --no-pager 2>&1 || true
        systemctl --user status dms.service --no-pager 2>&1 || true
    fi
}

print_final_instructions() {
    cat <<'EOF'

================================================================
ГОТОВО. ПЕРЕД ПЕРВОЙ СЕССИЕЙ
================================================================

1. Перезагрузи ноутбук.
2. На экране входа выбери сессию Niri.
3. Если display manager отсутствует, перейди на TTY и запусти:
       niri-session
4. Проверь графический рендерер:
       glxinfo -B
5. Проверь выходы:
       niri msg outputs
6. Проверь конфиг:
       niri validate
7. Если DMS не запустился:
       systemctl --user status dms
       journalctl --user -u dms -b --no-pager
8. Если DMS CLI отличается от примера:
       dms --help
       dms ipc --help

Горячие клавиши:
  Super+Enter       терминал
  Super+D           запуск приложений
  Super+E           файловый менеджер
  Super+B           Firefox
  Super+Q           закрыть окно
  Super+1..9        рабочие пространства
  Super+H/J/K/L     фокус
  Super+Ctrl+H/J/K/L перемещение окон/колонок
  Super+R           ширина колонки
  Super+V           плавающее окно
  Super+Tab         обзор
  Super+Alt+L       блокировка
  Super+Shift+S     скриншот области
  Super+Shift+E     выход из Niri

Не удаляй KDE. Сначала несколько дней проверь Niri + DMS.
Если `glxinfo -B` показывает llvmpipe, не включай тяжёлые эффекты.
================================================================
EOF
}

# ---------------------------------------------------------------------------
# Main installation flow
# ---------------------------------------------------------------------------

show_plan() {
    rule
    info "План"
    printf 'System: Fedora 45+\n'
    printf 'Compositor: Niri only\n'
    printf 'Shell: DankMaterialShell=%s\n' "$INSTALL_DMS"
    printf 'Optional apps: %s\n' "$INSTALL_TOOLS"
    printf 'Niri config: %s\n' "$INSTALL_CONFIG"
    printf 'Upgrade: %s\n' "$DO_UPGRADE"
    printf 'Dry run: %s\n' "$DRY_RUN"
    printf 'Log: %s\n' "$LOG"
    rule
}

install_flow() {
    check_environment
    hardware_summary
    show_plan
    confirm "Продолжить установку Niri + DMS?" || die "Отменено пользователем."

    dnf_refresh_upgrade
    install_core_tools
    install_niri_package
    install_dms_package
    install_optional_tools

    mkdir -p "${HOME}/Pictures/Screenshots" "${HOME}/wayland-lab"
    run xdg-user-dirs-update || true

    write_niri_config
    configure_dms_service
    dms_info
    post_install_checks
    collect_report
    print_final_instructions
}

main() {
    info "${APP} v${VERSION}"
    case "$MODE" in
        install) install_flow ;;
        report)
            check_environment
            hardware_summary
            collect_report
            ;;
        benchmark)
            check_environment
            benchmark
            ;;
        restore)
            check_environment
            restore_config
            ;;
        *) die "Неизвестный режим: ${MODE}" ;;
    esac
    ok "Завершено. Лог: ${LOG}"
}

parse_args "$@"
main
