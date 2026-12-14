pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  required property var trackedWindows
  property Component surfaceComponent: null
  property alias results: probeProcess.results
  property ShellScreen targetScreen: null
  property var request: null
  property url iconSource: ""

  function iconFor(item) {
    if (!item) return ""
    for (var i = 0; i < item.windows.length; i++) {
      var appImage = probeProcess.results[item.windows[i].pid]
      if (appImage && appImage.icon) return appImage.icon
    }
    return ""
  }

  function launchableFor(item) {
    if (!item) return null
    for (var i = 0; i < item.windows.length; i++) {
      var appImage = probeProcess.results[item.windows[i].pid]
      if (appImage && appImage.source) return appImage
    }
    return null
  }

  function ask(screen, pid, appId, icon) {
    if (job.running || !screen) return
    root.request = null
    root.targetScreen = screen
    root.iconSource = icon
    job.parameters = ["preview", String(pid), appId]
    job.running = true
  }

  function dismiss() {
    root.request = null
    root.targetScreen = null
    root.iconSource = ""
  }

  function confirm() {
    if (!root.request || job.running) return
    job.parameters = ["create", job.parameters[1], job.parameters[2], JSON.stringify(root.request)]
    root.dismiss()
    job.running = true
  }

  DockProcess {
    id: probeProcess

    // Cache by process and class. A window can acquire its app ID after mapping.
    readonly property string candidates: {
      var byPid = {}
      for (var window of root.trackedWindows) {
        if (!(window.pid > 0 && (window.workspaceId >= 1 || window.minimized))) continue
        if (!window.appImageCandidate && !window.appImageClass) continue
        var previous = byPid[window.pid]
        var appId = window.appImageClass
        if (previous && previous[1] !== appId) appId = ""
        byPid[window.pid] = [window.pid, appId, window.appImageCandidate || !!(previous && previous[2])]
      }
      return JSON.stringify(byPid)
    }
    property var results: ({})
    property var checked: ({})
    property var requested: []

    script: "AppImages.py"
    args: ["probe", JSON.stringify(requested)]

    function runProbe() {
      if (running) return
      var candidatesByPid = JSON.parse(candidates)
      var current = {}
      var pending = []
      for (var pid in candidatesByPid) {
        var request = candidatesByPid[pid]
        if (JSON.stringify(checked[pid]) === JSON.stringify(request)) current[pid] = results[pid]
        else pending.push(request)
      }
      checked = candidatesByPid
      if (Object.keys(current).length !== Object.keys(results).length) results = current
      if (!pending.length) return
      requested = pending
      running = true
    }

    onCandidatesChanged: Qt.callLater(runProbe)
    Component.onCompleted: Qt.callLater(runProbe)
    onFinished: function(ok, found) {
      var data = ok && found ? found : {}
      var current = Object.assign({}, results)
      for (var i = 0; i < requested.length; i++) {
        var pid = requested[i][0]
        current[pid] = data[pid] || null
      }
      results = current
      Qt.callLater(runProbe)
    }
  }

  DockProcess {
    id: job

    property var parameters: []

    script: "AppImages.py"
    args: parameters
    parseJson: parameters[0] === "preview"
    onFinished: function(ok, data) {
      if (parameters[0] === "preview" && ok) {
        if (root.targetScreen) root.request = data
        return
      }
      var title = ok ? qsTr("AppImage launcher created") : qsTr("Could not create AppImage launcher")
      var message = ok ? qsTr("You can now choose Keep in Dock from the app’s menu.")
        : qsTr("Check that the AppImage still exists and that its launcher does not already exist.")
      root.dismiss()
      Quickshell.execDetached(["notify-send", "--app-name=DogeDock", "--", title, message])
    }
  }

  DockConfirmDialog {
    objectName: "appImageLauncherDialog"
    targetScreen: root.targetScreen
    open: !!root.request
    maxWidth: 460
    surfaceComponent: root.surfaceComponent
    surfaceNamespace: "dogedock-appimage-launcher"
    iconSource: root.request ? root.iconSource : ""
    title: qsTr("Create a launcher for %1?").arg(root.request?.name ?? "")
    confirmText: qsTr("Create Launcher")
    onConfirmed: root.confirm()
    onDismissed: root.dismiss()

    bodyComponent: Component {
      ColumnLayout {
        spacing: Style.spacing.md

        Repeater {
          model: root.request ? [
            { label: qsTr("AppImage file"), path: root.request.source },
            { label: qsTr("Launcher file"), path: root.request.destination }
          ] : []

          delegate: ColumnLayout {
            required property var modelData

            Layout.fillWidth: true
            spacing: Style.spacing.xxs

            Text {
              Layout.fillWidth: true
              text: modelData.label
              textFormat: Text.PlainText
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.bold: true
            }

            Text {
              Layout.fillWidth: true
              text: modelData.path
              textFormat: Text.PlainText
              wrapMode: Text.Wrap
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
            }
          }
        }
      }
    }
  }
}
