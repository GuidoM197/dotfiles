-- Hyprland Lua config, migrated from the old hyprland.conf + configs/*.conf + UserConfigs/*.conf
-- (originals are backed up in ~/.config/hypr/backup-conf-pre-lua/)
-- Wiki: https://wiki.hypr.land/configuring/

local home = os.getenv("HOME")
local scriptsDir = home .. "/.config/hypr/scripts/"
local userScripts = home .. "/.config/hypr/UserScripts/"

-------------------
---- MONITORS -----
-------------------
-- (from monitors.conf, nwg-displays)
hl.monitor({ output = "DP-2", mode = "highrr", position = "0x0",    scale = 1 })
hl.monitor({ output = "DP-1", mode = "highrr", position = "2560x0", scale = 1 })
hl.monitor({ output = "",     mode = "highrr", position = "auto",   scale = 1 }) -- fallback

-- (from workspaces.conf)
hl.workspace_rule({ workspace = "1",  monitor = "DP-2", default = true })
hl.workspace_rule({ workspace = "3",  monitor = "DP-2" })
hl.workspace_rule({ workspace = "5",  monitor = "DP-2" })
hl.workspace_rule({ workspace = "7",  monitor = "DP-2" })
hl.workspace_rule({ workspace = "9",  monitor = "DP-2" })
hl.workspace_rule({ workspace = "2",  monitor = "DP-1" })
hl.workspace_rule({ workspace = "4",  monitor = "DP-1" })
hl.workspace_rule({ workspace = "6",  monitor = "DP-1" })
hl.workspace_rule({ workspace = "8",  monitor = "DP-1" })
hl.workspace_rule({ workspace = "10", monitor = "DP-1" })

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------
hl.env("DOTS_VERSION", "2.3.20")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("CLUTTER_BACKEND", "wayland")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("QT_AUTO_SCREEN_SCALE_FACTOR", "1")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_QUICK_CONTROLS_STYLE", "org.hyprland.style")
hl.env("GDK_SCALE", "1")
hl.env("QT_SCALE_FACTOR", "1")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
-- NVIDIA
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
hl.env("NVD_BACKEND", "direct")
hl.env("GSK_RENDERER", "ngl")
hl.env("GBM_BACKEND", "nvidia-drm")
-- user
hl.env("EDITOR", "vim")
hl.env("XCURSOR_SIZE", "24")

-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function()
    hl.exec_cmd(home .. "/.config/hypr/initial-boot.sh")
    hl.exec_cmd("swww-daemon --format xrgb")
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd(scriptsDir .. "Dropterminal.sh ghostty")
    hl.exec_cmd(scriptsDir .. "Polkit.sh")
    hl.exec_cmd("nm-applet --indicator")
    hl.exec_cmd("nm-tray")
    -- hl.exec_cmd("swaync")  -- lo arranca systemd (swaync.service), evita doble instancia
    hl.exec_cmd("waybar")
    hl.exec_cmd("qs -c overview") -- Quickshell Overview
    hl.exec_cmd("hypridle")
    hl.exec_cmd(scriptsDir .. "Hyprsunset.sh init")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("blueman-applet")
    hl.exec_cmd(scriptsDir .. "KeybindsLayoutInit.sh")
    hl.exec_cmd(scriptsDir .. "ChangeLayout.sh init")
    -- user
    hl.exec_cmd("REPLAY_OUTPUT_DIR=/mnt/1tb/Clips REPLAY_MONITOR=DP-2 REPLAY_QUALITY=18000 replay-clip autostart")
end)

-----------------------
---- LOOK AND FEEL ----
-----------------------
-- wallust writes colors in the old .conf format ($colorN = rgb(RRGGBB)); read them from there
local function wallust_color(name, fallback)
    local f = io.open(home .. "/.config/hypr/wallust/wallust-hyprland.conf", "r")
    if not f then return fallback end
    local txt = f:read("*a")
    f:close()
    local c = txt:match("%$" .. name .. "%s*=%s*(rgba?%([%x]+%))")
    return c or fallback
end

hl.config({
    general = {
        border_size = 0,
        gaps_in = 2,
        gaps_out = 14,
        col = {
            active_border = "rgba(00000000)",
            inactive_border = "rgba(00000000)",
        },
        resize_on_border = true,
        layout = "dwindle",
    },

    decoration = {
        rounding = 10,
        active_opacity = 1.0,
        inactive_opacity = 0.95,
        fullscreen_opacity = 1.0,
        dim_inactive = true,
        dim_strength = 0.1,
        dim_special = 0.8,
        shadow = {
            enabled = true,
            range = 3,
            render_power = 1,
            color = "rgba(00000099)",
            color_inactive = "rgba(00000066)",
        },
        blur = {
            enabled = true,
            size = 6,
            passes = 3,
            new_optimizations = true,
            xray = true,
            ignore_opacity = true,
            special = true,
            popups = true,
        },
    },

    group = {
        col = { border_active = wallust_color("color15", "rgb(A18E98)") },
        groupbar = { col = { active = wallust_color("color0", "rgb(4F443A)") } },
    },

    animations = { enabled = true },

    dwindle = { preserve_split = true, special_scale_factor = 0.8 },
    master = { new_status = "master", new_on_top = true, mfact = 0.5 },
})

-- Animations (UserAnimations.conf)
hl.curve("wind",      { type = "bezier", points = { { 0.05, 0.9 },  { 0.1, 1.05 } } })
hl.curve("winIn",     { type = "bezier", points = { { 0.1, 1.1 },   { 0.1, 1.1 } } })
hl.curve("winOut",    { type = "bezier", points = { { 0.3, -0.3 },  { 0, 1 } } })
hl.curve("liner",     { type = "bezier", points = { { 1, 1 },       { 1, 1 } } })
hl.curve("overshot",  { type = "bezier", points = { { 0.05, 0.9 },  { 0.1, 1.05 } } })
hl.curve("smoothOut", { type = "bezier", points = { { 0.5, 0 },     { 0.99, 0.99 } } })
hl.curve("smoothIn",  { type = "bezier", points = { { 0.5, -0.5 },  { 0.68, 1.5 } } })

hl.animation({ leaf = "windows",       enabled = true, speed = 6,   bezier = "wind",      style = "slide" })
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 5,   bezier = "winIn",     style = "slide" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 3,   bezier = "smoothOut", style = "slide" })
hl.animation({ leaf = "windowsMove",   enabled = true, speed = 5,   bezier = "wind",      style = "slide" })
hl.animation({ leaf = "border",        enabled = true, speed = 1,   bezier = "liner" })
hl.animation({ leaf = "borderangle",   enabled = true, speed = 100, bezier = "liner",     style = "loop" })
hl.animation({ leaf = "fade",          enabled = true, speed = 3,   bezier = "smoothOut" })
hl.animation({ leaf = "workspaces",    enabled = true, speed = 5,   bezier = "overshot" })
hl.animation({ leaf = "workspacesIn",  enabled = true, speed = 5,   bezier = "winIn",     style = "slide" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 5,   bezier = "winOut",    style = "slide" })

---------------
---- INPUT ----
---------------
hl.config({
    input = {
        kb_layout = "us,latam",
        kb_variant = ",",
        kb_model = "",
        kb_options = "",
        kb_rules = "",
        repeat_rate = 50,
        repeat_delay = 300,
        sensitivity = 0,
        numlock_by_default = true,
        left_handed = false,
        follow_mouse = 1,
        float_switch_override_focus = false,
        touchpad = {
            disable_while_typing = true,
            natural_scroll = true,
            clickfinger_behavior = false,
            middle_button_emulation = false,
            tap_to_click = true,
            drag_lock = false,
        },
        touchdevice = { enabled = true },
        tablet = { transform = 0, left_handed = false },
    },

    gestures = {
        workspace_swipe_distance = 500,
        workspace_swipe_invert = true,
        workspace_swipe_min_speed_to_force = 30,
        workspace_swipe_cancel_ratio = 0.5,
        workspace_swipe_create_new = true,
        workspace_swipe_forever = true,
    },

    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        vrr = 2,
        mouse_move_enables_dpms = true,
        enable_swallow = false,
        swallow_regex = "^(kitty)$",
        focus_on_activate = false,
        initial_workspace_tracking = 0,
        middle_click_paste = false,
        enable_anr_dialog = true,
        anr_missed_pings = 15,
        allow_session_lock_restore = true,
        on_focus_under_fullscreen = 1,
    },

    binds = {
        workspace_back_and_forth = true,
        allow_workspace_cycles = true,
        pass_mouse_when_bound = false,
    },

    xwayland = { enabled = true, force_zero_scaling = true },
    render = { direct_scanout = 0 },

    cursor = {
        sync_gsettings_theme = true,
        no_hardware_cursors = 1, -- fixes SIGABRT crash on RX 6900 XT (renderHWCursorBuffer + sdma3 reset)
        enable_hyprcursor = true,
        warp_on_change_workspace = 2,
        no_warps = true,
    },
})

hl.device({ name = "asue1209:00-04f3:319f-touchpad", enabled = true })

-- Gestures
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

local keybinds = require("keybinds")
hl.gesture({ fingers = 4, direction = "up",   action = function() keybinds.zoom(1.5) end })
hl.gesture({ fingers = 4, direction = "down", action = function() keybinds.zoom(1 / 1.5) end })
hl.gesture({ fingers = 3, direction = "up",   action = function() hl.exec_cmd(scriptsDir .. "OverviewToggle.sh") end })

---------------------------
---- WINDOW / LAYER RULES --
---------------------------
require("rules")
