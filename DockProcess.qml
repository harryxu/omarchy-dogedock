pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io

// Runs a Dock helper script or command with spawn-failure checks and safe JSON parsing.
Process {
  id: root

  property string script: ""
  property var args: []
  property string stdinText: ""
  property bool parseJson: true
  property bool started: false

  signal finished(bool ok, var data, string rawOutput)

  readonly property string resolvedScript: root.script
    ? decodeURIComponent(String(Qt.resolvedUrl(root.script)).slice("file://".length)) : ""
  command: root.resolvedScript ? ["/usr/bin/python", root.resolvedScript].concat(root.args) : []
  stdinEnabled: stdinText.length > 0
  stdout: StdioCollector { id: stdoutCollector }

  onStarted: {
    started = true
    if (stdinText.length > 0) {
      write(stdinText)
      stdinEnabled = false
    }
  }

  onRunningChanged: {
    if (running) started = false
    else if (!started) finished(false, null, "")
  }

  onExited: function(exitCode, exitStatus) {
    var text = stdoutCollector.text
    if (exitCode !== 0 || exitStatus !== 0) {
      finished(false, null, text)
      return
    }
    if (!parseJson) {
      finished(true, null, text)
      return
    }
    try {
      finished(true, JSON.parse(text), text)
    } catch (error) {
      finished(false, null, text)
    }
  }
}
