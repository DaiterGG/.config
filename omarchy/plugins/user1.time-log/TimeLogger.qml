import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Hyprland._GlobalShortcuts 0.0
import Quickshell.Io
import Quickshell.Wayland

Item {
  id: root

  property int queuedEntries: 0

  function appendTime() {
    queuedEntries += 1
    startNext()
  }

  function startNext() {
    if (logProcess.running || queuedEntries === 0) return
    queuedEntries -= 1
    logProcess.running = true
  }

  GlobalShortcut {
    appid: "user1.time-log"
    name: "append"
    description: "Append the current time to the local log"
    onPressed: root.appendTime()
  }

  Process {
    id: logProcess
    command: [
      "/bin/sh",
      "-c",
      'state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/time-logger"; mkdir -p "$state_dir" && date --iso-8601=seconds >> "$state_dir/timestamps.log"'
    ]

    onExited: function(exitCode, exitStatus) {
      if (exitCode !== 0)
        console.warn("user1.time-log: failed to append timestamp:", exitCode)
      root.startNext()
    }
  }
}
