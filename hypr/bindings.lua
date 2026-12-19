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

local show_taskbar = hl.dsp.exec_cmd("bash -c 'omarchy toggle bar off; sleep 2; omarchy toggle bar on'")
hl.bind("Super_L", show_taskbar, { release = true, non_consuming = true, description = "Show taskbar" })
hl.bind("Super_R", show_taskbar, { release = true, non_consuming = true, description = "Show taskbar" })

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

o.rebind("SUPER + SPACE", "Omarchy menu", { menu = "root" })

-- Discord push-to-talk (Wayland global shortcut). Change the key to your
-- preferred PTT key; this bind makes the portal shortcut "approved" on Hyprland.
o.bind("T", "Discord push-to-talk", hl.dsp.global("discord:discord-push-to-talk"), { non_consuming = true })

-- Headset gesture: three pause/play presses in one second disconnect the
-- WH-CH710N and pause auto-reconnect. Only its AVRCP input device counts.
local headset_pause = {
  device = { inclusive = true, list = { "wh-ch710n-(avrcp)" } },
  locked = true,
}
o.bind("XF86AudioPause", "Headset: 3 presses disconnect", "/home/user1/.config/omarchy/scripts/bluetooth-headphones-pause-gesture.sh", headset_pause)
o.bind("XF86AudioPlay", "Headset: 3 presses disconnect", "/home/user1/.config/omarchy/scripts/bluetooth-headphones-pause-gesture.sh", headset_pause)

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "omarchy.emojis" })
