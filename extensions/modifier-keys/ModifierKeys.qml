pragma ComponentBehavior: Bound

import QtQml
import Quickshell.Io

QtObject {
  id: root

  readonly property var icons: []
  readonly property Component settingsPanel: ModifierKeysSettings { extension: root }
  readonly property string helper: decodeURIComponent(String(Qt.resolvedUrl("ModifierKeys.py")).slice("file://".length))

  property var keyboards: []
  property var setup: null
  property string operation: ""
  property string error: ""
  property var pendingChanges: null

  signal loaded()
  signal saved()

  function refresh() {
    run("list")
  }

  function save(changes) {
    if (!operation && !setup && Object.keys(changes).length) run("save", changes)
  }

  function run(action, changes) {
    if (operation) return
    error = ""
    operation = action
    pendingChanges = changes || null
    worker.command = ["/usr/bin/python", helper, action]
    if (pendingChanges) worker.command = worker.command.concat(JSON.stringify(pendingChanges))
    worker.started = false
    worker.running = true
  }

  function finish(ok) {
    var action = operation
    var changes = pendingChanges
    operation = ""
    pendingChanges = null
    if (!action) return
    if (ok && action === "save") {
      keyboards = keyboards.map(keyboard => changes[keyboard.name]
        ? Object.assign({}, keyboard, { overrides: changes[keyboard.name] }) : keyboard)
      saved()
      return
    }
    if (ok) {
      try {
        var result = JSON.parse(output.text)
        keyboards = result.keyboards
        setup = result.setup
        loaded()
        return
      } catch (exception) {
        console.warn("DogeDock Modifier Keys: " + exception)
      }
    }
    if (diagnostics.text.trim()) console.warn("DogeDock Modifier Keys: " + diagnostics.text.trim())
    error = action === "save" ? "saveError" : "loadError"
  }

  property Process keyboardWorker: Process {
    id: worker

    property bool started: false
    stdout: StdioCollector { id: output }
    stderr: StdioCollector { id: diagnostics }
    onStarted: started = true
    onRunningChanged: if (!running && !started) root.finish(false)
    onExited: function(code, status) { root.finish(code === 0 && status === 0) }
  }
}
