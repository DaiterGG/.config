import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Ui

BarIndicator {
  id: root

  readonly property var notificationService: bar?.shell?.firstPartyServiceFor("omarchy.notifications")
  property bool cliDnd: false
  readonly property bool dnd: notificationService ? notificationService.doNotDisturb : cliDnd

  active: dnd
  activeText: "󰂛"
  inactiveText: "󰂛"
  activeTooltipText: I18n.t("bar.allowNotifications")
  inactiveTooltipText: I18n.t("bar.silenceNotifications")

  function refresh() {
    if (!notificationService && !statusProc.running) statusProc.running = true
  }

  Component.onCompleted: refresh()

  Timer {
    interval: 2500
    repeat: true
    running: !root.notificationService
    onTriggered: root.refresh()
  }

  Process {
    id: toggleProc
    command: ["omarchy", "toggle", "notification", "silencing"]
    stderr: StdioCollector { id: toggleError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.warn("Notification silencing toggle failed:", toggleError.text.trim())
      } else {
        root.refresh()
      }
    }
  }

  Process {
    id: statusProc
    command: ["omarchy-shell", "notifications", "isDnd"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.cliDnd = text.trim() === "on"
    }
    stderr: StdioCollector { id: statusError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("Notification silencing status failed:", statusError.text.trim())
    }
  }

  onPressed: function() {
    if (root.notificationService) {
      root.notificationService.setDoNotDisturb(!root.notificationService.doNotDisturb)
    } else if (!toggleProc.running) {
      toggleProc.running = true
    }
  }
}
