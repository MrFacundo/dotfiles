-- Hyprland — Leaf Dark.
-- Keybinds mirror the KDE map in home/.config/kglobalshortcutsrc.
-- Palette: ../../../leafcolors.md
-- Hyprland 0.57 dropped hyprlang configs; this is the Lua format.

---------------------
---- MONITORS -------
---------------------

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

---------------------
---- PROGRAMS -------
---------------------

local terminal    = "ghostty"
local fileManager = "dolphin"
local browser     = "firefox"
local editor      = "code"
local menu        = "walker"
local clipboard   = "walker --provider clipboard"
local lock        = "hyprlock"
local powermenu   = "wlogout"
local scripts     = os.getenv("HOME") .. "/dotfiles/scripts"

---------------------
---- AUTOSTART ------
---------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")
    hl.exec_cmd("systemctl --user start elephant.service")
    hl.exec_cmd("wayle panel start")
    hl.exec_cmd("swaync")
    hl.exec_cmd("systemctl --user start hyprpolkitagent.service")
    hl.exec_cmd("hyprpaper")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
    -- clipboard passthrough when running inside a SPICE guest
    hl.exec_cmd("sh -c 'command -v spice-vdagent >/dev/null && exec spice-vdagent'")
end)

---------------------
---- ENVIRONMENT ----
---------------------

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

---------------------
---- LOOK AND FEEL --
---------------------

hl.config({
    general = {
        gaps_in  = 4,
        gaps_out = 8,

        border_size = 2,

        col = {
            -- sage active, elevated inactive
            active_border   = "rgba(6E9576ff)",
            inactive_border = "rgba(3A383Cff)",
        },

        resize_on_border = true,
        allow_tearing    = false,

        layout = "dwindle",
    },

    decoration = {
        -- replaces kwin-effect-rounded-corners
        rounding       = 8,
        rounding_power = 2,

        active_opacity   = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled      = true,
            range        = 12,
            render_power = 3,
            color        = 0x55000000,
        },

        -- replaces kwin-effects-forceblur
        blur = {
            enabled  = true,
            size     = 6,
            passes   = 3,
            vibrancy = 0.1696,
        },
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
    },

    misc = {
        disable_hyprland_logo     = true,
        disable_splash_rendering  = true,
        force_default_wallpaper   = 0,
    },
})

hl.curve("leaf", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })

hl.animation({ leaf = "windows",     enabled = true, speed = 5, bezier = "leaf" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 5, bezier = "leaf", style = "popin 80%" })
hl.animation({ leaf = "border",      enabled = true, speed = 8, bezier = "leaf" })
hl.animation({ leaf = "fade",        enabled = true, speed = 5, bezier = "leaf" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 4, bezier = "leaf", style = "slide" })

---------------------
---- INPUT ----------
---------------------

hl.config({
    input = {
        -- Alt+Space toggles layout, as in [KDE Keyboard Layout Switcher]
        kb_layout  = "us,pt",
        kb_options = "grp:alt_space_toggle",

        follow_mouse = 1,
        sensitivity  = 0,

        touchpad = {
            natural_scroll       = true,
            disable_while_typing = true,
        },
    },
})

hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})

---------------------
---- KEYBINDINGS ----
---------------------

local mod = "SUPER"

-- launchers (from [services] _launch entries)
hl.bind(mod .. " + Return",      hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + C",           hl.dsp.exec_cmd(editor))
hl.bind(mod .. " + B",           hl.dsp.exec_cmd(browser))
hl.bind(mod .. " + D",           hl.dsp.exec_cmd(fileManager))
hl.bind(mod .. " + SHIFT + Y",   hl.dsp.exec_cmd(terminal .. " -e " .. scripts .. "/run_yazi.sh"))
hl.bind(mod .. " + SHIFT + B",   hl.dsp.exec_cmd(terminal .. " -e " .. scripts .. "/run_bluetui.sh"))
hl.bind(mod .. " + V",           hl.dsp.exec_cmd(terminal .. " -e " .. scripts .. "/run_nvim.sh"))
hl.bind(mod .. " + A",           hl.dsp.exec_cmd(terminal .. " -e " .. scripts .. "/run_translate.sh"))
hl.bind(mod .. " + N",           hl.dsp.exec_cmd(scripts .. "/nextWallpaper.sh"))
hl.bind(mod .. " + M",           hl.dsp.exec_cmd(scripts .. "/music-init.sh"))
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd(terminal .. " -e htop"))

-- runner + clipboard history (KRunner / Klipper)
hl.bind(mod .. " + Space", hl.dsp.exec_cmd(menu))
hl.bind("ALT + C",         hl.dsp.exec_cmd(clipboard))
hl.bind("ALT + Z",         hl.dsp.exec_cmd(clipboard))

-- session (ksmserver)
hl.bind(mod .. " + X",         hl.dsp.exec_cmd(lock))
hl.bind(mod .. " + Escape",    hl.dsp.exec_cmd(powermenu))
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("systemctl suspend"))

-- windows (kwin)
hl.bind(mod .. " + W",            hl.dsp.window.close())
hl.bind(mod .. " + CTRL + Escape", hl.dsp.window.kill())
hl.bind(mod .. " + F",            hl.dsp.window.fullscreen({ action = "toggle" }))
hl.bind(mod .. " + SHIFT + F",    hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + P",            hl.dsp.window.pseudo())
hl.bind(mod .. " + J",            hl.dsp.layout("togglesplit"))
hl.bind("ALT + Tab",              hl.dsp.window.cycle_next())
-- `next = false` is inferred: Hyprland validates config keys and rule fields,
-- but not dispatcher arguments, so a wrong name here fails silently.
hl.bind("ALT + SHIFT + Tab",      hl.dsp.window.cycle_next({ next = false }))

-- focus (Meta+Alt+arrows)
hl.bind(mod .. " + ALT + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + ALT + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + ALT + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + ALT + down",  hl.dsp.focus({ direction = "down" }))

-- move window (Meta+Shift+arrows, replacing quick-tile)
hl.bind(mod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))

-- workspaces 1-4, as the four KDE desktops
for i = 1, 4 do
    hl.bind(mod .. " + " .. i,           hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. i,   hl.dsp.window.move({ workspace = i }))
end
hl.bind(mod .. " + CTRL + down",         hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + CTRL + up",           hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mod .. " + CTRL + SHIFT + down", hl.dsp.window.move({ workspace = "e+1" }))
hl.bind(mod .. " + CTRL + SHIFT + up",   hl.dsp.window.move({ workspace = "e-1" }))

-- mouse
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))

-- screenshot (Spectacle: region on Print)
hl.bind("Print",               hl.dsp.exec_cmd("hyprshot -m region"))
hl.bind("SHIFT + Print",       hl.dsp.exec_cmd("hyprshot -m output"))
hl.bind(mod .. " + Print",     hl.dsp.exec_cmd("hyprshot -m window"))

-- volume (kmix: Shift+F2/F3/F4 and Meta+Shift+I/O)
local vol_up   = "wpctl set-volume -l 1.4 @DEFAULT_AUDIO_SINK@ 5%+"
local vol_down = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"
local vol_mute = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"

hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(vol_up),   { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(vol_down), { locked = true, repeating = true })
hl.bind("SHIFT + F3",           hl.dsp.exec_cmd(vol_up),   { locked = true, repeating = true })
hl.bind("SHIFT + F2",           hl.dsp.exec_cmd(vol_down), { locked = true, repeating = true })
hl.bind(mod .. " + SHIFT + O",  hl.dsp.exec_cmd(vol_up),   { locked = true, repeating = true })
hl.bind(mod .. " + SHIFT + I",  hl.dsp.exec_cmd(vol_down), { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd(vol_mute), { locked = true })
hl.bind("SHIFT + F4",           hl.dsp.exec_cmd(vol_mute), { locked = true })
hl.bind("XF86AudioMicMute",     hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })

-- media (mediacontrol: Shift+F1, Meta+Shift+P)
hl.bind("XF86AudioPlay",       hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("SHIFT + F1",          hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind(mod .. " + SHIFT + P", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext",       hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev",       hl.dsp.exec_cmd("playerctl previous"),   { locked = true })

-- brightness (powerdevil)
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"), { locked = true, repeating = true })

-- notifications (plasma applet)
hl.bind(mod .. " + SHIFT + N", hl.dsp.exec_cmd("swaync-client -t -sw"))

---------------------
---- RULES ----------
---------------------

hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})

hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

hl.window_rule({
    name  = "float-dialogs",
    match = { class = "^(pavucontrol|nm-connection-editor|blueman-manager)$" },

    float = true,
})

-- Namespaces as `hyprctl layers` reports them: walker is exact, the wayle bar
-- is suffixed with the monitor name.
hl.layer_rule({
    name  = "blur-walker",
    match = { namespace = "^walker$" },

    blur = true,
})

hl.layer_rule({
    name  = "blur-wayle-bar",
    match = { namespace = "^wayle-bar-" },

    blur = true,
})

hl.layer_rule({
    name  = "blur-swaync",
    match = { namespace = "^swaync-(control-center|notification-window)$" },

    blur = true,
})

---------------------
---- LOCAL ----------
---------------------

-- Per-machine monitor and scale lines. Untracked; absent is fine.
-- require() is not used: package.path does not include ~/.config/hypr.
pcall(dofile, os.getenv("HOME") .. "/.config/hypr/local.lua")
