import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

BarIndicator {
  id: root

  readonly property var idleService: bar?.shell?.firstPartyServiceFor("omarchy.idle")
  property bool cliStayAwake: false

  active: idleService ? idleService.stayAwake : cliStayAwake
  // A mug without a saucer, which drew a line under the cup.
  activeText: ""
  inactiveText: ""
  activeTooltipText: I18n.t("bar.allowIdleLock")
  inactiveTooltipText: I18n.t("bar.stayAwake")

  function refresh() {
    if (!idleService && !statusProc.running) statusProc.running = true
  }

  function toggle() {
    if (root.idleService) {
      root.idleService.setIdleEnabled(root.active)
    } else if (!toggleProc.running) {
      toggleProc.running = true
    }
  }

  Component.onCompleted: refresh()

  Timer {
    interval: 2500
    repeat: true
    running: !root.idleService
    onTriggered: root.refresh()
  }

  Process {
    id: toggleProc
    command: ["omarchy", "toggle", "idle"]
    stderr: StdioCollector { id: toggleError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("Stay Awake toggle failed:", toggleError.text.trim())
      } else {
        root.refresh()
      }
    }
  }

  Process {
    id: statusProc
    command: ["omarchy", "toggle", "idle", "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          root.cliStayAwake = JSON.parse(text).enabled === true
        } catch (error) {
          console.warn("Could not read Stay Awake status:", error)
        }
      }
    }
    stderr: StdioCollector { id: statusError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("Stay Awake status failed:", statusError.text.trim())
    }
  }

  onPressed: function() { root.toggle() }
}
