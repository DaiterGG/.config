-- Extra autostart processes.
-- o.launch_on_start("my-service")
o.exec_on_start("systemctl --user restart new-window-workspaces.service")

-- Give the workspace listener a moment to connect before the first windows
-- appear, so their placement rules are applied. new-window-workspaces.py puts
-- the first Ghostty window on workspace 1 and Firefox on workspace 2; Dolphin
-- windows use workspace 3 (or workspace 2 while Ghostty and Firefox are combined).
o.exec_on_start("sleep 1 && " .. o.launch("ghostty"))
o.exec_on_start("sleep 1 && " .. o.launch("firefox"))
o.exec_on_start("sleep 1 && " .. o.launch("dolphin"))
