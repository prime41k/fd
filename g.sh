#!/bin/bash

# 1. Создаем директорию для конфига, если её нет
echo "Создаю директорию ~/.config/qtile..."
mkdir -p ~/.config/qtile

# 2. Записываем твой конфиг в файл
echo "Записываю config.py..."
cat > ~/.config/qtile/config.py <<'EOF'
import os
from libqtile import bar, layout, widget, hook
from libqtile.config import Key, Group, Screen, Match
from libqtile.lazy import lazy

# MATERIAL DARK PALETTE
BG = "#111318"
SURFACE = "#1c1b22"
SURFACE2 = "#292a31"
ACCENT = "#d0bcff"
TEXT = "#e6e1e9"
MUTED = "#aaa6b4"
RED = "#f2b8b5"

mod = "mod4"
terminal = "xterm"

keys = [
    Key([mod], "Return", lazy.spawn(terminal)),
    Key([mod], "d", lazy.spawn("rofi -show drun")),
    Key([mod], "q", lazy.window.kill()),
    Key([mod], "f", lazy.window.toggle_floating()),
    Key([mod], "m", lazy.window.toggle_fullscreen()),
    Key([mod], "Tab", lazy.next_layout()),
    Key([mod, "shift"], "r", lazy.restart()),
    Key([mod, "shift"], "q", lazy.shutdown()),

    # Window navigation
    Key([mod], "h", lazy.layout.left()),
    Key([mod], "l", lazy.layout.right()),
    Key([mod], "j", lazy.layout.down()),
    Key([mod], "k", lazy.layout.up()),

    # Move windows
    Key([mod, "shift"], "h", lazy.layout.shuffle_left()),
    Key([mod, "shift"], "l", lazy.layout.shuffle_right()),

    # Resize columns
    Key([mod, "control"], "h", lazy.layout.grow_left()),
    Key([mod, "control"], "l", lazy.layout.grow_right()),

    Key([mod], "space", lazy.spawn("rofi -show drun")),
]

groups = [Group(str(i)) for i in range(1, 6)]

for group in groups:
    keys.extend([
        Key([mod], group.name,
            lazy.group[group.name].toscreen()),
        Key([mod, "shift"], group.name,
            lazy.window.togroup(group.name)),
    ])

layouts = [
    layout.Columns(
        border_focus=ACCENT,
        border_normal=SURFACE2,
        border_width=2,
        margin=7,
        num_columns=2,
        insert_position=1,
        fair=False,
    ),
    layout.MonadTall(
        border_focus=ACCENT,
        border_normal=SURFACE2,
        border_width=2,
        margin=7,
    ),
    layout.Max(),
]

floating_layout = layout.Floating(
    float_rules=[
        *layout.Floating.default_float_rules,
        Match(wm_class="pavucontrol"),
        Match(wm_class="nm-connection-editor"),
    ],
    border_focus=ACCENT,
    border_normal=SURFACE2,
    border_width=2,
)

widget_defaults = dict(
    font="Sans",
    fontsize=12,
    foreground=TEXT,
    background=BG,
    padding=7,
)

extension_defaults = widget_defaults.copy()

def make_bar():
    return bar.Bar(
        [
            widget.TextBox(
                text="  ◆",
                foreground=ACCENT,
                fontsize=17,
            ),
            widget.GroupBox(
                fontsize=12,
                margin_y=5,
                margin_x=4,
                padding_y=5,
                padding_x=8,
                borderwidth=0,
                active=TEXT,
                inactive=MUTED,
                highlight_method="block",
                this_current_screen_border=ACCENT,
                this_screen_border=SURFACE2,
                other_current_screen_border=SURFACE2,
                other_screen_border=BG,
                rounded=True,
            ),
            widget.CurrentLayout(
                foreground=ACCENT,
                padding=10,
            ),
            widget.Spacer(),
            widget.WindowName(
                foreground=TEXT,
                max_chars=45,
            ),
            widget.Spacer(),
            widget.Clock(
                format=" %a  %d %b   %H:%M ",
                foreground=ACCENT,
            ),
            widget.Systray(),
        ],
        34,
        background=BG,
        opacity=1,
    )

screens = [
    Screen(
        top=make_bar(),
        wallpaper=None,
    )
]

@hook.subscribe.startup_once
def autostart():
    os.system("picom &")
    os.system("dunst &")

mouse = []

dgroups_key_binder = None
dgroups_app_rules = []
follow_mouse_focus = True
bring_front_click = False
cursor_warp = False
floating = True
auto_fullscreen = True
focus_on_window_activation = "smart"
reconfigure_screens = True
auto_minimize = True
wmname = "LG3D"
EOF

# 3. Проверяем конфиг
echo "Проверяю конфигурацию qtile..."
qtile check

echo "Готово! Если ошибок нет, можно запускать qtile через 'startx'."
