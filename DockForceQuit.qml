pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  required property var trackedWindows
  required property var pinnedKeys
  readonly property string label: "Force Quit"
  property var remembered: Object.create(null)
  property var pendingRemember: Object.create(null)
  property var request: null
  property ShellScreen targetScreen: null
  onTargetScreenChanged: if (!targetScreen) root.request = null

  readonly property var owners: {
    var byPid = Object.create(null)
    for (var window of root.trackedWindows) {
      var pid = window.pid
      if (!Number.isSafeInteger(pid) || pid <= 1 || pid === Quickshell.processId) continue
      // A process with any ambiguous window cannot be assigned to one app.
      var key = window.forceQuitEligible ? window.key : null
      byPid[pid] = byPid[pid] === undefined || byPid[pid] === key ? key : null
    }
    return byPid
  }

  // Stable across focus and title changes. Read process identities only when
  // the set of window-owning processes for pinned apps changes.
  readonly property string pinnedOwners: JSON.stringify(Object.entries(owners).filter(function(pair) {
    return root.pinnedKeys.includes(pair[1])
  }))

  onOwnersChanged: {
    for (var pid of Object.keys(root.remembered)) {
      if (pid in root.owners && root.owners[pid] !== root.remembered[pid].key) delete root.remembered[pid]
    }
  }

  onPinnedKeysChanged: {
    for (var pid of Object.keys(root.remembered)) {
      if (!root.pinnedKeys.includes(root.remembered[pid].key)) delete root.remembered[pid]
    }
  }

  onPinnedOwnersChanged: Qt.callLater(rememberPinnedOwners)
  Component.onCompleted: Qt.callLater(rememberPinnedOwners)

  function rememberPinnedOwners() {
    var pairs = JSON.parse(root.pinnedOwners)
    var targets = Object.create(null)
    var keysByPid = Object.create(null)
    for (var i = 0; i < pairs.length; i++) {
      var pid = String(pairs[i][0])
      var key = pairs[i][1]
      if (root.remembered[pid]?.key === key || root.pendingRemember[pid] === key) continue
      root.pendingRemember[pid] = key
      targets[pid] = null
      keysByPid[pid] = key
    }
    if (Object.keys(targets).length === 0) return
    job.createObject(root, {
      mode: "inspect", targets: targets, done: function(ok, output) {
        for (var pid of Object.keys(keysByPid)) {
          if (root.pendingRemember[pid] === keysByPid[pid]) delete root.pendingRemember[pid]
        }
        if (!ok || !output) return
        var resolved = []
        try { resolved = JSON.parse(output) } catch (error) {}
        for (var j = 0; j < resolved.length; j++) {
          var foundPid = String(resolved[j][0])
          var start = resolved[j][1]
          var expectedKey = keysByPid[foundPid]
          if (expectedKey && root.owners[foundPid] === expectedKey && root.pinnedKeys.includes(expectedKey))
            root.remembered[foundPid] = { key: expectedKey, start: start }
        }
      }
    })
  }

  function isEligibleTarget(key, target) {
    var pid = target[0]
    if (pid in root.owners) return root.owners[pid] === key
    var remembered = root.remembered[pid]
    return !!remembered && remembered.key === key && remembered.start === target[1]
  }

  function inspect(item, callback) {
    var candidates = Object.create(null)
    for (var pid of Object.keys(root.remembered)) {
      if (root.remembered[pid].key === item.key && !(pid in root.owners)) candidates[pid] = root.remembered[pid].start
    }
    for (var window of item.windows) {
      if (root.owners[window.pid] === item.key) candidates[window.pid] = null
    }
    if (Object.keys(candidates).length === 0) {
      callback([])
      return
    }
    job.createObject(root, {
      mode: "inspect", targets: candidates, done: function(ok, output) {
        var targets = ok && output ? JSON.parse(output) : []
        if (ok) {
          var live = new Set(targets.map(function(target) { return String(target[0]) }))
          for (var pid of Object.keys(candidates)) {
            if (candidates[pid] && !live.has(pid) && root.remembered[pid]?.start === candidates[pid]) delete root.remembered[pid]
          }
        }
        callback(targets.filter(function(target) { return root.isEligibleTarget(item.key, target) }))
      }
    })
  }

  function ask(screen, pending) {
    if (!screen) return
    var targets = pending.targets.filter(function(target) { return root.isEligibleTarget(pending.key, target) })
    if (!targets.length) return
    root.request = { key: pending.key, name: pending.name, targets: targets }
    root.targetScreen = screen
  }

  function dismiss() {
    root.request = null
    root.targetScreen = null
  }

  function confirm() {
    var pending = root.request
    root.dismiss()
    if (!pending) return
    var targets = Object.create(null)
    for (var target of pending.targets) {
      if (root.isEligibleTarget(pending.key, target)) targets[target[0]] = target[1]
    }
    if (Object.keys(targets).length === 0) return
    job.createObject(root, {
      mode: "kill", targets: targets, done: function(ok) {
        if (ok) return
        Quickshell.execDetached(["notify-send", "--app-name=DogeDock", "--", "Could not force quit %1".arg(pending.name)])
      }
    })
  }

  Component {
    id: job

    Process {
      required property string mode
      required property var targets
      required property var done

      command: ["/usr/bin/python", decodeURIComponent(String(Qt.resolvedUrl("ForceQuit.py")).slice("file://".length)), mode, JSON.stringify(targets)]
      running: true
      stdout: StdioCollector { id: output }
      onExited: function(exitCode) {
        destroy()
        done(exitCode === 0, output.text)
      }
    }
  }

  PanelWindow {
    id: dialog

    screen: root.targetScreen
    visible: !!root.request && !!root.targetScreen
    implicitWidth: Math.min(Style.space(370), root.targetScreen?.width ?? Style.space(370))
    implicitHeight: Math.ceil(layout.implicitHeight + card.contentTopInset + card.contentBottomInset)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "dogedock-force-quit"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    onBackingWindowVisibleChanged: if (backingWindowVisible) cancelButton.forceActiveFocus()

    BorderSurface {
      id: card

      anchors.fill: parent
      color: Util.alpha(Commons.Color.popups.background, 1)
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
      padding: Style.space(18)
      radius: Style.cornerRadius
      Keys.onEscapePressed: root.dismiss()

      ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.leftMargin: card.contentLeftInset
        anchors.rightMargin: card.contentRightInset
        anchors.topMargin: card.contentTopInset
        anchors.bottomMargin: card.contentBottomInset
        spacing: Style.spacing.md

        Text {
          Layout.fillWidth: true
          text: "Force quit %1?".arg(root.request?.name ?? "")
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }

        Text {
          Layout.fillWidth: true
          text: "The app will close immediately. Unsaved changes may be lost."
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        RowLayout {
          Layout.alignment: Qt.AlignRight
          spacing: Style.spacing.sm

          Button {
            id: cancelButton

            text: "Cancel"
            foreground: Commons.Color.popups.text
            bordered: true
            focusable: true
            focus: true
            KeyNavigation.left: forceButton
            KeyNavigation.right: forceButton
            KeyNavigation.tab: forceButton
            onClicked: root.dismiss()
          }

          Button {
            id: forceButton

            text: root.label
            foreground: Commons.Color.urgent
            accent: Commons.Color.urgent
            bordered: true
            focusable: true
            KeyNavigation.left: cancelButton
            KeyNavigation.right: cancelButton
            KeyNavigation.tab: cancelButton
            onClicked: root.confirm()
          }
        }
      }
    }
  }
}
