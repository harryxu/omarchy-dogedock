pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  required property var trackedWindows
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

  Process {
    id: probeProcess

    readonly property string candidatePids: JSON.stringify(Array.from(new Set(root.trackedWindows
      .filter(function(window) {
        return window.appImageCandidate && window.pid > 0 && (window.workspaceId >= 1 || window.minimized)
      }).map(function(window) { return window.pid }))).sort())
    property var results: ({})
    property var requested: []

    command: ["/usr/bin/python", decodeURIComponent(String(Qt.resolvedUrl("AppImages.py")).slice("file://".length)), "probe"]
      .concat(requested.map(String))
    stdout: StdioCollector { id: probeOutput }

    function runProbe() {
      if (running) return
      var pids = JSON.parse(candidatePids)
      var current = {}
      var pending = []
      for (var i = 0; i < pids.length; i++) {
        var pid = pids[i]
        if (Object.prototype.hasOwnProperty.call(results, pid)) current[pid] = results[pid]
        else pending.push(pid)
      }
      if (Object.keys(current).length !== Object.keys(results).length) results = current
      if (!pending.length) return
      requested = pending
      running = true
    }

    onCandidatePidsChanged: Qt.callLater(runProbe)
    Component.onCompleted: Qt.callLater(runProbe)
    onExited: function(exitCode) {
      var found = {}
      if (exitCode === 0) {
        try { found = JSON.parse(probeOutput.text) } catch (error) {}
      }
      var current = Object.assign({}, results)
      for (var i = 0; i < requested.length; i++) {
        var pid = requested[i]
        current[pid] = found[pid] || null
      }
      results = current
      Qt.callLater(runProbe)
    }
  }

  Process {
    id: job

    property var parameters: []
    command: ["/usr/bin/python", decodeURIComponent(String(Qt.resolvedUrl("AppImages.py")).slice("file://".length))]
      .concat(parameters)
    stdout: StdioCollector { id: output }
    onExited: function(exitCode) {
      if (parameters[0] === "preview" && exitCode === 0) {
        if (root.targetScreen) root.request = JSON.parse(output.text)
        return
      }
      var title = exitCode === 0 ? qsTr("AppImage launcher created") : qsTr("Could not create AppImage launcher")
      var message = exitCode === 0 ? qsTr("You can now choose Keep in Dock from the app’s menu.")
        : qsTr("Check that the AppImage still exists and that its launcher does not already exist.")
      root.dismiss()
      Quickshell.execDetached(["notify-send", "--app-name=DogeDock", "--", title, message])
    }
  }

  PanelWindow {
    id: dialog

    objectName: "appImageLauncherDialog"
    screen: root.targetScreen
    visible: !!root.request && !!root.targetScreen
    implicitWidth: Math.min(Style.space(460), root.targetScreen?.width ?? Style.space(460))
    implicitHeight: Math.ceil(layout.implicitHeight + card.contentTopInset + card.contentBottomInset)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "dogedock-appimage-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    onBackingWindowVisibleChanged: if (backingWindowVisible) cancelButton.forceActiveFocus()

    HyprlandFocusGrab {
      active: dialog.visible
      windows: [dialog]
      onCleared: root.dismiss()
    }

    BorderSurface {
      id: card

      anchors.fill: parent
      color: Util.alpha(Commons.Color.popups.background, 1)
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
      padding: Style.space(18)
      radius: Style.cornerRadius
      LayoutMirroring.enabled: Commons.I18n.rightToLeft
      LayoutMirroring.childrenInherit: true
      Keys.onEscapePressed: root.dismiss()

      ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.leftMargin: card.contentLeftInset
        anchors.rightMargin: card.contentRightInset
        anchors.topMargin: card.contentTopInset
        anchors.bottomMargin: card.contentBottomInset
        spacing: Style.spacing.md

        RowLayout {
          Layout.fillWidth: true
          spacing: Style.spacing.sm

          Image {
            Layout.preferredWidth: Style.space(40)
            Layout.preferredHeight: Layout.preferredWidth
            source: root.request ? root.iconSource : ""
            sourceSize: Qt.size(Layout.preferredWidth, Layout.preferredHeight)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            visible: status === Image.Ready
          }

          Text {
            Layout.fillWidth: true
            text: qsTr("Create a launcher for %1?").arg(root.request?.name ?? "")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            font.bold: true
          }
        }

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

        RowLayout {
          Layout.alignment: Qt.AlignRight
          spacing: Style.spacing.sm

          Button {
            id: cancelButton

            text: Commons.I18n.t("common.cancel")
            foreground: Commons.Color.popups.text
            bordered: true
            focusable: true
            focus: true
            KeyNavigation.right: createButton
            KeyNavigation.tab: createButton
            onClicked: root.dismiss()
          }

          Button {
            id: createButton

            text: qsTr("Create Launcher")
            foreground: Commons.Color.popups.text
            bordered: true
            focusable: true
            KeyNavigation.left: cancelButton
            KeyNavigation.tab: cancelButton
            onClicked: root.confirm()
          }
        }
      }
    }
  }
}
