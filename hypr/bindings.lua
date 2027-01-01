-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable only the preinstalled app/webapp bindings, set this in the same
-- place in ~/.config/hypr/hyprland.lua:
--   omarchy_preinstalled_bindings = false

-- Add a new binding. xdg-terminal-exec opens the default terminal.
-- o.bind("SUPER + SHIFT + R", "SSH", "xdg-terminal-exec -e ssh your-server")
function o.workspaces.focus_first_empty()
  local monitor = hl.get_active_monitor()
  if not monitor then return function() end end

  for slot = 1, o.workspaces.slots do
    local workspace = hl.get_workspace(o.workspaces.workspace_id(monitor, slot))
    if not workspace or (workspace.windows or 0) == 0 then
      return o.workspaces.focus(slot, monitor.name)
    end
  end

  return function() end
end

local function focus_first_empty_workspace()
  o.workspaces.focus_first_empty()()
end

o.bind_expressions[focus_first_empty_workspace] = "o.workspaces.focus_first_empty()"
o.bind("SUPER + D", "Empty workspace", focus_first_empty_workspace)
o.bind("MOD3 + code:10", "Dvorak layout", "hyprctl switchxkblayout all 0")
o.bind("MOD3 + code:11", "Russian layout", "hyprctl switchxkblayout all 1")
o.bind("MOD3 + code:12", "QWERTY layout", "hyprctl switchxkblayout all 2")

-- Caps is a shortcut layer that emits the QWERTY Ctrl+key (or Ctrl+Shift+key)
-- for each physical position. Russian lacks Latin key names, so use Dvorak as
-- a Latin-key bridge there, then restore the previous layout.
local qwerty_shortcuts = {
  [24] = "Q", [25] = "W", [26] = "E", [27] = "R", [28] = "T",
  [29] = "Y", [30] = "U", [31] = "I", [32] = "O", [33] = "P",
  [34] = "bracketleft", [35] = "bracketright",
  [38] = "A", [39] = "S", [40] = "D", [41] = "F", [42] = "G",
  [43] = "H", [44] = "J", [45] = "K", [46] = "L",
  [47] = "semicolon", [48] = "apostrophe",
  [49] = "grave", [20] = "minus", [21] = "equal", [51] = "backslash",
  [52] = "Z", [53] = "X", [54] = "C", [55] = "V", [56] = "B",
  [57] = "N", [58] = "M", [59] = "comma", [60] = "period", [61] = "slash",
}

local function send_shortcut_once(mods, key)
  local key_name = type(key) == "number" and "code:" .. key or key
  return function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key_name, state = "down" }))
    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key_name, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

local function main_keyboard_layout_index()
  for _, device in ipairs(hl.get_devices()) do
    if device.type == "keyboard" and device.main then
      return device.active_layout_index
    end
  end
end

local function send_layout_shortcut_once(mods, key)
  return function()
    local previous_layout = main_keyboard_layout_index()
    if previous_layout == nil then
      error("Caps shortcut: couldn't read the active keyboard layout")
    end

    if previous_layout ~= 1 then
      send_shortcut_once(mods, key)()
      return
    end

    hl.dispatch(hl.dsp.exec_cmd("hyprctl switchxkblayout all 0"))

    local function send_when_dvorak(attempt)
      local active_layout = main_keyboard_layout_index()
      if active_layout == 0 then
        hl.timer(function()
          if main_keyboard_layout_index() ~= 0 then
            send_when_dvorak(attempt + 1)
            return
          end

          send_shortcut_once(mods, key)()
          hl.timer(function()
            hl.dispatch(hl.dsp.exec_cmd("hyprctl switchxkblayout all " .. previous_layout))
          end, { timeout = 100, type = "oneshot" })
        end, { timeout = 150, type = "oneshot" })
      elseif attempt >= 10 then
        hl.dispatch(hl.dsp.exec_cmd("hyprctl switchxkblayout all " .. previous_layout))
        error("Caps shortcut: couldn't switch to the Dvorak layout")
      else
        hl.timer(function() send_when_dvorak(attempt + 1) end, { timeout = 10, type = "oneshot" })
      end
    end

    hl.timer(function() send_when_dvorak(1) end, { timeout = 10, type = "oneshot" })
  end
end

local function close_window_or_ghostty_tab()
  local window = hl.get_active_window()
  if window and (window.class or ""):lower() == "com.mitchellh.ghostty" then
    send_shortcut_once("CTRL SHIFT", "F12")()
  else
    hl.dispatch(hl.dsp.window.close())
  end
end

o.rebind("SUPER + W", "Close tab/window", close_window_or_ghostty_tab)
o.rebind("SUPER + Q", "Close tab/window", close_window_or_ghostty_tab)

for code, key in pairs(qwerty_shortcuts) do
  o.bind("MOD3 + code:" .. code, "Caps: Ctrl+" .. key, send_layout_shortcut_once("CTRL", key))
  o.bind("MOD3 + SHIFT + code:" .. code, "Caps+Shift: Ctrl+Shift+" .. key, send_layout_shortcut_once("CTRL SHIFT", key))
  if key == "Z" then
    o.bind("MOD3 + SUPER + code:" .. code, "Zoom in", function()
      local zoom = hl.get_config("cursor.zoom_factor") or 1
      hl.config({ cursor = { zoom_factor = zoom + 1 } })
    end)
    o.bind("MOD3 + ALT + SUPER + code:" .. code, "Reset zoom", function()
      hl.config({ cursor = { zoom_factor = 1 } })
    end)
  else
    o.bind("MOD3 + SUPER + code:" .. code, "Caps+Super: Ctrl+Super+" .. key, send_layout_shortcut_once("CTRL SUPER", key))
    o.bind("MOD3 + ALT + SUPER + code:" .. code, "Caps+Alt+Super: Ctrl+Alt+Super+" .. key, send_layout_shortcut_once("CTRL ALT SUPER", key))
  end
  o.bind("MOD3 + SUPER + SHIFT + code:" .. code, "Caps+Super+Shift: Ctrl+Super+Shift+" .. key, send_layout_shortcut_once("CTRL SUPER SHIFT", key))
  o.bind("MOD3 + ALT + SUPER + SHIFT + code:" .. code, "Caps+Alt+Super+Shift: Ctrl+Alt+Super+Shift+" .. key, send_layout_shortcut_once("CTRL ALT SUPER SHIFT", key))
end

local show_taskbar = [[bash -c 'omarchy toggle bar off; sleep 2; omarchy toggle bar on']]
local show_menu = hl.dsp.exec_cmd("omarchy-menu toggle root")
local switcherChordUsed = false
local superHeld = { [133] = false, [134] = false }
local switcherChordGeneration = 0
local switcherCommitScheduled = false
local heldKeys = {}
local superTapEligible = false

hl.on("input.keyboard.key", function(...)
  local code, _, state = ...
  if state == 1 then
    heldKeys[code] = true
    if (superHeld[133] or superHeld[134]) and code ~= 133 and code ~= 134 then
      superTapEligible = false
    end
  elseif state == 0 then
    heldKeys[code] = nil
  end
end)

local function reset_switcher_chord(code)
  local wasHeld = superHeld[133] or superHeld[134]
  superHeld[code] = true
  if not wasHeld then
    switcherChordUsed = false
    switcherCommitScheduled = false
    switcherChordGeneration = switcherChordGeneration + 1
    superTapEligible = true
    for heldCode, isHeld in pairs(heldKeys) do
      if isHeld and heldCode ~= 133 and heldCode ~= 134 then
        superTapEligible = false
        break
      end
    end
  end
end

local function close_switcher_after_chord()
  if not switcherChordUsed or superHeld[133] or superHeld[134] then return end
  if switcherCommitScheduled then return end

  switcherCommitScheduled = true
  local generation = switcherChordGeneration
  hl.timer(function()
    if generation ~= switcherChordGeneration then return end
    switcherCommitScheduled = false
    if not switcherChordUsed or superHeld[133] or superHeld[134] then return end

    switcherChordUsed = false
    hl.dispatch(hl.dsp.global("org.lsong.window-switcher:commit"))
    hl.dispatch(hl.dsp.exec_cmd("omarchy-menu close"))
  end, { timeout = 50, type = "oneshot" })
end

local function show_menu_on_super_release(code)
  superHeld[code] = false
  if superHeld[133] or superHeld[134] then return end

  if switcherChordUsed then
    close_switcher_after_chord()
  elseif superTapEligible then
    hl.dispatch(show_menu)
  end
  superTapEligible = false
end

local function cycle_switcher(direction)
  if not (superHeld[133] or superHeld[134]) then
    return
  end

  switcherChordUsed = true
  hl.dispatch(hl.dsp.global("org.lsong.window-switcher:" .. direction))
end

hl.unbind("SUPER + TAB")
hl.unbind("SUPER + SHIFT + TAB")
hl.bind("SUPER + TAB", function() cycle_switcher("next") end, {
  repeating = true,
  transparent = true,
  description = "Switcher next window",
})
hl.bind("SUPER + SHIFT + TAB", function() cycle_switcher("previous") end, {
  repeating = true,
  transparent = true,
  description = "Switcher previous window",
})

for _, code in ipairs({ 133, 134 }) do
  local superCode = code
  hl.bind("code:" .. superCode, function() reset_switcher_chord(superCode) end, {
    ignore_mods = true,
    non_consuming = true,
    transparent = true,
  })
  hl.bind("code:" .. superCode, function() show_menu_on_super_release(superCode) end, {
    release = true,
    ignore_mods = true,
    non_consuming = true,
    transparent = true,
    description = "Omarchy menu",
  })
end

local function finish_switcher_on_tab_release()
  close_switcher_after_chord()
end

hl.bind("code:23", finish_switcher_on_tab_release, {
  release = true,
  ignore_mods = true,
  non_consuming = true,
  transparent = true,
  description = "Switcher commit after Tab release",
})

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

o.rebind("SUPER + SPACE", "Show taskbar", show_taskbar)
-- Blank the laptop panel on lid close without locking or suspending.
o.rebind("switch:on:Lid Switch", nil, [[hyprctl dispatch "hl.dsp.dpms({ action = 'disable', monitor = '$(omarchy-hyprland-monitor-laptop)' })"]], { locked = true })

-- Discord push-to-talk (Wayland global shortcut). Change the key to your
-- preferred PTT key; this bind makes the portal shortcut "approved" on Hyprland.
o.bind("T", "Discord push-to-talk", hl.dsp.global("discord:discord-push-to-talk"), { non_consuming = true })

o.bind("CTRL + SHIFT + RIGHT", "Log current time", hl.dsp.global("user1.time-log:append"))

-- Input latency probe: no action except timestamping receipt of the keybind
-- through the persistent input-latency-recv FIFO. Driven by
-- ~/.local/bin/input-latency-send; results via ~/.local/bin/input-latency-report.
local input_latency_fifo = "/run/user/1000/input-latency-probe.fifo"
o.bind("CTRL + SHIFT + F12", "Input latency probe", function()
  local f = io.open(input_latency_fifo, "w")
  if f then
    f:write("x")
    f:close()
  end
end)

-- Headset gesture: three pause/play presses in one second disconnect the
-- WH-CH710N and pause auto-reconnect. Only its AVRCP input device counts.
local headset_pause = {
  device = { inclusive = true, list = { "wh-ch710n-(avrcp)" } },
  locked = true,
}
o.bind("XF86AudioPause", "Headset: 3 presses disconnect", "/home/user1/.config/omarchy/scripts/bluetooth-headphones-pause-gesture.sh", headset_pause)
o.bind("XF86AudioPlay", "Headset: 3 presses disconnect", "/home/user1/.config/omarchy/scripts/bluetooth-headphones-pause-gesture.sh", headset_pause)

o.rebind("SUPER + SHIFT + T", "Activity", "ghostty --gtk-single-instance=false --class=org.omarchy.btop -e " .. os.getenv("HOME") .. "/.local/bin/btop")

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "omarchy.emojis" })
