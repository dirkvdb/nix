-- Hyprland keybindings (no NixOS dependencies).
-- Conditional binds (music, VPN, officework) are added via Nix.
-- Shell-specific binds (launcher, clipboard, OSD) live in the waybar or
-- Noctalia module instead.
local mod         = "SUPER"
local terminal    = "ghostty"
local browser     = "zen-beta"
---- WINDOW MOVE / LAYOUT ----
hl.bind(mod .. " + SHIFT + H", hl.dsp.window.move({ direction = "l" }))
hl.bind(mod .. " + SHIFT + L", hl.dsp.window.move({ direction = "r" }))
hl.bind(mod .. " + SHIFT + K", hl.dsp.window.move({ direction = "u" }))
hl.bind(mod .. " + SHIFT + J", hl.dsp.window.move({ direction = "d" }))
hl.bind(mod .. " + backslash", hl.dsp.layout("togglesplit"))
---- MOUSE BINDS ----
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
hl.bind(mod .. " + ALT + mouse:272", hl.dsp.window.resize(), { mouse = true })
---- SYSTEM / UTILITY ----
hl.bind(mod .. " + ALT + SPACE", hl.dsp.exec_cmd("nixcfg-menu"), { description = "Menu" })
hl.bind(mod .. " + X", hl.dsp.workspace.toggle_special(), { description = "Special workspace" })
---- APP LAUNCHERS -------
hl.bind(mod .. " + RETURN", hl.dsp.exec_cmd(terminal .. ' --working-directory="$(nixcfg-cmd-terminal-cwd)"'), { description = "Terminal" })
hl.bind(mod .. " + S", function()
    hl.dispatch(hl.dsp.focus({ workspace = 1 }))
    local window = hl.get_windows({ class = browser, workspace = 1 })[1]
    if window then
        hl.dispatch(hl.dsp.focus({ window = window }))
    else
        hl.exec_cmd(browser .. " --new-window")
    end
end, { description = "Browser (workspace 1)" })
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd(browser .. " --new-window"), { description = "Browser (new window on current workspace)" })
hl.bind(mod .. " + D", function()
    hl.dispatch(hl.dsp.focus({ workspace = 3 }))
    local class = "dev.zed.Zed"
    local window = hl.get_windows({ class = class, workspace = 3 })[1]
    if window then
        hl.dispatch(hl.dsp.focus({ window = window }))
    elseif hl.get_windows({ class = class })[1] then
        hl.exec_cmd("zeditor --new")
    else
        -- On cold startup, --new can open an extra window alongside the restored session.
        hl.exec_cmd("zeditor")
    end
end, { description = "Dev editor (workspace 3)" })
hl.bind(mod .. " + SHIFT + D", hl.dsp.exec_cmd("zeditor --new"), { description = "Dev editor (new window on current workspace)" })
hl.bind(mod .. " + G", hl.dsp.exec_cmd("gitcomet"), { description = "GitComet" })
hl.bind(mod .. " + T", hl.dsp.exec_cmd(terminal .. " -e btop"), { description = "Activity" })
---- WEB APPS ----
hl.bind(mod .. " + SHIFT + Y", hl.dsp.exec_cmd('nixcfg-launch-or-focus-webapp Youtube "https://youtube.com/"'), { description = "Youtube" })
hl.bind(mod .. " + SHIFT + W", hl.dsp.exec_cmd('nixcfg-launch-or-focus-webapp Whatsapp "https://web.whatsapp.com/"'), { description = "Whatsapp" })
---- WINDOW MANAGEMENT ---
hl.bind(mod .. " + W", hl.dsp.window.close(), { description = "Close active window" })
hl.bind(mod .. " + DELETE", hl.dsp.exec_cmd("hyprctl kill"), { description = "Kill window (click to kill)" })
hl.bind(mod .. " + F", hl.dsp.window.fullscreen({ mode = "maximized" }), { description = "Maximize App Window" })
hl.bind(mod .. " + SHIFT + F", hl.dsp.window.float({ action = "toggle" }), { description = "Toggle floating" })
hl.bind(mod .. " + ALT + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }), { description = "Full width" })
---- OFFICE / SERVICES -------
hl.bind(mod .. " + SHIFT + O", hl.dsp.exec_cmd("systemctl --user start work.target"), { description = "Office applications" })
hl.bind(mod .. " + SHIFT + ALT + O", hl.dsp.exec_cmd("systemctl --user stop work.target"), { description = "Close office applications" })
---- WINDOW RESIZING -----
hl.bind(mod .. " + code:20", hl.dsp.window.resize({ x = -100, y = 0, relative = true }), { description = "Expand window left" })
hl.bind(mod .. " + code:21", hl.dsp.window.resize({ x = 100, y = 0, relative = true }), { description = "Shrink window left" })
hl.bind(mod .. " + SHIFT + code:20", hl.dsp.window.resize({ x = 0, y = -100, relative = true }), { description = "Shrink window up" })
hl.bind(mod .. " + SHIFT + code:21", hl.dsp.window.resize({ x = 0, y = 100, relative = true }), { description = "Expand window down" })
---- FOCUS --------
hl.bind(mod .. " + LEFT", hl.dsp.focus({ direction = "l" }), { description = "Move focus left" })
hl.bind(mod .. " + RIGHT", hl.dsp.focus({ direction = "r" }), { description = "Move focus right" })
hl.bind(mod .. " + UP", hl.dsp.focus({ direction = "u" }), { description = "Move focus up" })
hl.bind(mod .. " + DOWN", hl.dsp.focus({ direction = "d" }), { description = "Move focus down" })
hl.bind(mod .. " + H", hl.dsp.focus({ direction = "l" }), { description = "Move focus left" })
hl.bind(mod .. " + L", hl.dsp.focus({ direction = "r" }), { description = "Move focus right" })
hl.bind(mod .. " + K", hl.dsp.focus({ direction = "u" }), { description = "Move focus up" })
hl.bind(mod .. " + J", hl.dsp.focus({ direction = "d" }), { description = "Move focus down" })

hl.bind("CTRL + ALT + LEFT", hl.dsp.focus({ workspace = "-1" }), { description = "Navigate workspace left" })
hl.bind("CTRL + ALT + RIGHT", hl.dsp.focus({ workspace = "+1" }), { description = "Navigate workspace right" })

---- WORKSPACES -------
for i = 1, 10 do
    local key = "code:" .. (i + 9) -- code:10 = 1, code:11 = 2, ..., code:19 = 10
    hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = i }), { description = "Switch to workspace " .. i })
    hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = "Move window to workspace " .. i })
end

---- GROUPS -------
hl.bind(mod .. " + SHIFT + G", hl.dsp.group.toggle(), { description = "Toggle window grouping" })
hl.bind(mod .. " + ALT + G", hl.dsp.window.move({ out_of_group = true }), { description = "Move active window out of group" })
-- hl.bind(mod .. " + ALT + LEFT", hl.dsp.window.move({ into_group = "l" }), { description = "Move window to group on left" })
-- hl.bind(mod .. " + ALT + RIGHT", hl.dsp.window.move({ into_group = "r" }), { description = "Move window to group on right" })
hl.bind(mod .. " + ALT + UP", hl.dsp.window.move({ into_group = "u" }), { description = "Move window to group on top" })
hl.bind(mod .. " + ALT + DOWN", hl.dsp.window.move({ into_group = "d" }), { description = "Move window to group on bottom" })
hl.bind(mod .. " + ALT + H", hl.dsp.group.next(), { description = "Next window in group" })
hl.bind(mod .. " + ALT + L", hl.dsp.group.prev(), { description = "Previous window in group" })
---- SCREENSHOTS --------
hl.bind(mod .. " + ALT + 3", hl.dsp.exec_cmd("nixcfg-cmd-screenshot-window"), { description = "Screenshot of selected window" })
hl.bind(mod .. " + ALT + 4", hl.dsp.exec_cmd("kiri --capture area --once --then edit"), { description = "Screenshot of region" })
hl.bind(mod .. " + ALT + 2", hl.dsp.exec_cmd("kiri --capture fullscreen --once --then edit"), { description = "Screenshot of all displays" })
hl.bind(mod .. " + ALT + 5", hl.dsp.exec_cmd("nixcfg-cmd-screenrecord"), { description = "Record screen region" })
hl.bind(mod .. " + ALT + 6", hl.dsp.exec_cmd("pkill hyprpicker || hyprpicker -a"), { description = "Color picker" })
---- WORKSPACE OVERVIEW ----
hl.bind(mod .. " + TAB", require("workspace-overview"), { description = "Overview" })
