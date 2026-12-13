import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "DockModel.js" as DockModel

Scope {
  id: root

  // UI callers share this instance for live preferences and persistence.
  readonly property bool ready: userDockConfig !== undefined && defaultDockConfig !== undefined
    && privateConfig !== undefined
  readonly property var defaultExtensions: [
    { id: "trash", enabled: true },
    { id: "folders", enabled: true, settings: { directories: [Quickshell.env("HOME") + "/Downloads"] } }
  ]
  readonly property var rawExtensions: privateConfig ? privateConfig.extensions : undefined
  readonly property var configuredExtensions: privateConfig
    ? (privateConfig.extensions === undefined ? defaultExtensions : privateConfig.extensions) : undefined
  readonly property var pinnedIds: pendingPins || DockModel.pinnedIds(dockConfig, defaultDockConfig)
  readonly property string position: DockModel.normalizePosition(dockConfig.position)
  readonly property bool vertical: DockModel.isVertical(position)
  readonly property string visibility: ["always", "first-app", "hidden", "off"].includes(dockConfig.visibility)
    ? dockConfig.visibility : (dockConfig.autohide === true ? "hidden" : "always")
  readonly property bool autohide: visibility === "hidden" || visibility === "first-app"
  readonly property int maxSizeLevel: DockModel.MAX_SIZE_LEVEL
  readonly property int sizeLevel: Object.prototype.hasOwnProperty.call(pendingFields, "sizeLevel")
    ? pendingFields.sizeLevel : savedSizeLevel
  readonly property int displayedSizeLevel: Object.prototype.hasOwnProperty.call(previewFields, "sizeLevel")
    ? previewFields.sizeLevel : sizeLevel
  readonly property string cornerStyle: privateConfig?.cornerStyle === "square" ? "square" : "rounded"
  readonly property string backgroundStyle: DockModel.normalizeBackgroundStyle(privateConfig?.backgroundStyle)
  readonly property int maxBorderWidth: DockModel.MAX_BORDER_WIDTH
  readonly property int borderWidth: Object.prototype.hasOwnProperty.call(pendingFields, "borderWidth")
    ? pendingFields.borderWidth : savedBorderWidth
  readonly property int displayedBorderWidth: Object.prototype.hasOwnProperty.call(previewFields, "borderWidth")
    ? previewFields.borderWidth : borderWidth
  readonly property int backgroundTransparency: Object.prototype.hasOwnProperty.call(pendingFields, "backgroundTransparency")
    ? pendingFields.backgroundTransparency : savedBackgroundTransparency
  readonly property int displayedBackgroundTransparency: Object.prototype.hasOwnProperty.call(previewFields, "backgroundTransparency")
    ? previewFields.backgroundTransparency : backgroundTransparency

  function setPosition(position) {
    dockPreferenceWriter.enqueue(["omarchy-dock", "position", position])
  }

  function setAutohide(enabled) {
    // Omarchy 4.6 replaced autohide with visibility. Probe the read command
    // before choosing a writer so a failed write never triggers a second one.
    var script = 'if omarchy-dock visibility >/dev/null 2>&1; then\n'
      + '  exec omarchy-dock visibility "$1"\n'
      + 'fi\n'
      + 'exec omarchy-dock autohide "$2"'
    dockPreferenceWriter.enqueue(["bash", "-c", script, "dogedock-visibility", enabled ? "hidden" : "always", enabled ? "on" : "off"])
  }

  function setPinnedIds(pins) {
    root.pendingPins = pins
    Util.execDetached("omarchy-dock pinned " + pins.map(function(id) { return Util.shellQuote(id) }).join(" "))
  }

  function unpin(id) {
    root.pendingPins = root.pinnedIds.filter(function(pinnedId) { return pinnedId !== id })
    Util.execDetached("omarchy-dock unpin " + Util.shellQuote(id))
  }

  function setSizeLevel(level) {
    writeOptimisticField("sizeLevel", level, root.sizeLevel)
  }

  function setCornerStyle(style) {
    if (style !== "square" && style !== "rounded") return
    writePrivateSettings(".cornerStyle = $style", ["--arg", "style", style], function(exitCode) {
      if (exitCode === 0) privateSettingsFile.reload()
    })
  }

  function setBackgroundTransparency(percent) {
    writeOptimisticField("backgroundTransparency", percent, root.backgroundTransparency)
  }

  function setBackgroundStyle(style) {
    if (DockModel.normalizeBackgroundStyle(style) !== style) return
    writePrivateSettings(".backgroundStyle = $style", ["--arg", "style", style], function(exitCode) {
      if (exitCode === 0) privateSettingsFile.reload()
    })
  }

  function setBorderWidth(width) {
    writeOptimisticField("borderWidth", width, root.borderWidth)
  }

  function setPreview(key, value) {
    if (!isValidField(key, value)) return
    if (Object.prototype.hasOwnProperty.call(root.previewFields, key) && root.previewFields[key] === value) return
    var next = Object.assign({}, root.previewFields)
    next[key] = value
    root.previewFields = next
  }

  function clearPreview(key) {
    if (!Object.prototype.hasOwnProperty.call(root.previewFields, key)) return
    var next = Object.assign({}, root.previewFields)
    delete next[key]
    root.previewFields = next
  }

  function clearPreviews() {
    if (Object.keys(root.previewFields).length === 0) return
    root.previewFields = ({})
  }

  // A user plugin receives a scoped Shell API. Read the same preference files
  // as the built-in Dock so its settings and the omarchy dock commands agree.
  property var userDockConfig
  property var defaultDockConfig
  property var privateConfig
  readonly property string privateConfigDirectory: {
    var configHome = Quickshell.env("XDG_CONFIG_HOME") || ""
    return (configHome.startsWith("/") ? configHome : Quickshell.env("HOME") + "/.config")
      + "/harryxu.dogedock"
  }
  readonly property string privateConfigPath: privateConfigDirectory + "/settings.json"
  property bool privateConfigDirectoryReady: false
  readonly property var dockConfig: userDockConfig || defaultDockConfig || ({})
  property var pendingPins: null

  onDockConfigChanged: pendingPins = null

  function parseDockConfig(text) {
    try {
      var config = JSON.parse(text)
      if (Util.isPlainObject(config) && config.version === 1)
        return Util.isPlainObject(config.dock) ? config.dock : ({})
    } catch (error) {}
    return null
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.userDockConfig = root.parseDockConfig(text())
    onLoadFailed: root.userDockConfig = null
  }

  FileView {
    path: (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy") + "/config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.defaultDockConfig = root.parseDockConfig(text()) || ({})
    onLoadFailed: root.defaultDockConfig = ({})
  }

  Process {
    // FileView can watch a missing file once its parent directory exists.
    command: ["mkdir", "-p", "-m", "700", "--", root.privateConfigDirectory]
    running: true
    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("DogeDock: could not prepare settings directory")
      root.privateConfigDirectoryReady = true
    }
  }

  FileView {
    id: privateSettingsFile
    path: root.privateConfigDirectoryReady ? root.privateConfigPath : ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var config
      try {
        config = JSON.parse(text())
      } catch (error) {}
      var valid = Util.isPlainObject(config)
      if (valid) root.privateConfig = config
      else {
        console.warn("DogeDock: settings.json must contain a JSON object")
        if (!root.privateConfig) root.privateConfig = ({})
      }
      root.finishPrivateSettingsLoad(valid)
    }
    onLoadFailed: function(error) {
      if (error === FileViewError.FileNotFound || !root.privateConfig) root.privateConfig = ({})
      root.finishPrivateSettingsLoad(false)
    }
  }

  readonly property int savedSizeLevel: DockModel.normalizeSizeLevel(privateConfig ? privateConfig.sizeLevel : undefined)
  readonly property int savedBackgroundTransparency: {
    var saved = privateConfig ? privateConfig.backgroundTransparency : undefined
    return DockModel.isBackgroundTransparency(saved) ? saved : DockModel.DEFAULT_BACKGROUND_TRANSPARENCY
  }
  readonly property int savedBorderWidth: {
    var saved = privateConfig ? privateConfig.borderWidth : undefined
    return DockModel.isBorderWidth(saved) ? saved : -1
  }
  property var pendingFields: ({})
  property var previewFields: ({})
  property var fieldWriteState: ({})
  property var pendingExtensionReload: null

  function isValidField(key, value) {
    if (key === "sizeLevel") return DockModel.isSizeLevel(value)
    if (key === "backgroundTransparency") return DockModel.isBackgroundTransparency(value)
    if (key === "borderWidth") return DockModel.isBorderWidth(value)
    return false
  }

  function clearPendingField(key) {
    if (!Object.prototype.hasOwnProperty.call(root.pendingFields, key)) return
    var next = Object.assign({}, root.pendingFields)
    delete next[key]
    root.pendingFields = next
  }

  function writeOptimisticField(key, value, currentValue) {
    if (!isValidField(key, value)) return
    clearPreview(key)
    if (value === currentValue) return
    var next = Object.assign({}, root.pendingFields)
    next[key] = value
    root.pendingFields = next
    var state = root.fieldWriteState[key]
    if (!state) {
      state = { writes: 0, reload: false }
      root.fieldWriteState[key] = state
    }
    state.writes++
    writePrivateSettings("." + key + " = $value", ["--argjson", "value", String(value)], function(exitCode) {
      state.writes--
      if (state.writes !== 0) return
      if (exitCode !== 0) root.clearPendingField(key)
      state.reload = true
      privateSettingsFile.reload()
    })
  }

  function finishPrivateSettingsLoad(success) {
    if (root.pendingExtensionReload) {
      var callback = root.pendingExtensionReload
      root.pendingExtensionReload = null
      callback(success)
    }
    var cleared = false
    var next = null
    var keys = Object.keys(root.fieldWriteState)
    for (var i = 0; i < keys.length; i++) {
      var key = keys[i]
      var state = root.fieldWriteState[key]
      if (!state || !state.reload || state.writes !== 0) continue
      state.reload = false
      if (Object.prototype.hasOwnProperty.call(root.pendingFields, key)) {
        if (!next) next = Object.assign({}, root.pendingFields)
        delete next[key]
        cleared = true
      }
    }
    if (cleared) root.pendingFields = next
  }

  function saveExtensions(nextExtensions, callback) {
    writePrivateSettings(".extensions = $extensions", ["--argjson", "extensions", JSON.stringify(nextExtensions)], function(exitCode) {
      if (exitCode !== 0) {
        if (callback) callback(false)
        return
      }
      root.pendingExtensionReload = callback || null
      privateSettingsFile.reload()
    })
  }

  function writePrivateSettings(filter, args, callback) {
    // Lock the read and rewrite together and stage the file beside the destination.
    var script = [
      'config="$1"; filter="$2"; shift 2',
      'umask 077',
      'mkdir -p -- "${config%/*}"',
      'exec 9>"$config.lock"',
      'flock -x 9',
      'if [[ -e $config || -L $config ]]; then exec 8<"$config"; else exec 8<<<"{}"; fi',
      'temp=$(mktemp -- "$config.XXXXXX")',
      'trap \'rm -f -- "$temp"\' EXIT',
      'jq -s -e "$@" \'(if length == 1 and (.[0] | type == "object") then .[0] else error("expected one settings object") end) | \'"$filter" <&8 > "$temp"',
      'mv -T -- "$temp" "$config"'
    ].join("\n")
    dockPreferenceWriter.enqueue(["bash", "-ec", script, "dogedock-settings", root.privateConfigPath, filter].concat(args), callback)
  }

  Process {
    id: dockPreferenceWriter

    // Finish each settings write before starting the next.
    property var pending: []
    property var completed: null

    function enqueue(args, callback) {
      pending.push({ args: args, callback: callback })
      if (!running) writeNext()
    }

    function writeNext() {
      if (running || pending.length === 0) return
      var write = pending.shift()
      completed = write.callback
      command = write.args
      running = true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) console.warn("DogeDock: could not save Dock settings")
      if (completed) completed(exitCode)
      Qt.callLater(writeNext)
    }
  }
}
