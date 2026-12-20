import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

BarIndicator {
  id: root

  readonly property var nightlightService: bar?.shell?.firstPartyServiceFor("omarchy.nightlight")
  property bool cliEnabled: false

  active: nightlightService ? nightlightService.enabled : cliEnabled
  activeText: "󰔎"
  inactiveText: "󰔎"
  activeTooltipText: I18n.t("bar.dayLight")
  inactiveTooltipText: I18n.t("bar.nightLight")

  function refresh() {
    if (!nightlightService && !statusProc.running) statusProc.running = true
  }

  function toggle() {
    if (root.nightlightService) {
      root.nightlightService.setNightlight(!root.active)
    } else if (!toggleProc.running) {
      toggleProc.running = true
    }
  }

  Component.onCompleted: refresh()

  Timer {
    interval: 2500
    repeat: true
    running: !root.nightlightService
    onTriggered: root.refresh()
  }

  Process {
    id: toggleProc
    command: ["omarchy", "toggle", "nightlight"]
    stderr: StdioCollector { id: toggleError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("Night Light toggle failed:", toggleError.text.trim())
      } else {
        root.refresh()
      }
    }
  }

  Process {
    id: statusProc
    command: ["omarchy", "toggle", "nightlight", "--status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          root.cliEnabled = JSON.parse(text).enabled === true
        } catch (error) {
          console.warn("Could not read Night Light status:", error)
        }
      }
    }
    stderr: StdioCollector { id: statusError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("Night Light status failed:", statusError.text.trim())
    }
  }

  onPressed: function() { root.toggle() }
}
