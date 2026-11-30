pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

ColumnLayout {
  id: page

  readonly property url projectUrl: "https://github.com/harryxu/omarchy-super-switcher"
  readonly property string installCommand: "omarchy plugin add " + projectUrl + ".git --enable"
  readonly property string configDirectory: {
    var configHome = Quickshell.env("XDG_CONFIG_HOME") || ""
    return (configHome.startsWith("/") ? configHome : Quickshell.env("HOME") + "/.config") + "/omarchy/"
  }
  property string state: "checking"
  property bool switcherEnabled: false
  spacing: Style.spacing.lg

  Component.onCompleted: checkInstallation()

  function checkInstallation() {
    state = "checking"
    pluginList.started = false
    pluginList.running = true
  }

  Process {
    id: pluginList

    property bool started: false
    command: ["omarchy", "plugin", "list", "--json"]
    stdout: StdioCollector { id: pluginOutput }

    onStarted: started = true
    onRunningChanged: if (!running && !started) page.state = "error"
    onExited: function(exitCode, exitStatus) {
      if (exitCode !== 0 || exitStatus !== 0) {
        page.state = "error"
        return
      }
      try {
        var plugins = JSON.parse(pluginOutput.text)
        var switcher = plugins.find(function(plugin) { return plugin.id === "harryxu.super-switcher" })
        page.switcherEnabled = !!switcher && switcher.enabled === true
        page.state = switcher ? "installed" : "missing"
      } catch (error) {
        page.state = "error"
      }
    }
  }

  component Label: Text {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    textFormat: Text.PlainText
    wrapMode: Text.Wrap
  }

  component ActionButton: Button {
    Layout.alignment: Qt.AlignLeft
    foreground: Commons.Color.popups.text
    bordered: true
    focusable: true
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: if (enabled) clicked()
  }

  component Setting: ColumnLayout {
    id: field

    required property string label
    required property string fileName
    required property var options
    property bool useWidthSlider: false
    property string description: ""
    property string current: options[0].value
    property string saving: ""
    property string readState: "loading"
    property string errorMessage: ""
    property var normalize: function(raw) { return raw.trim() }
    readonly property bool editable: readState === "ready" && !saving

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.spacing.xs

    function save(selection) {
      if (!editable || selection === current
        || !options.some(function(option) { return option.value === selection })) return
      errorMessage = ""
      saving = selection
      if (useWidthSlider && selection === options[0].value) {
        removePreference.started = false
        removePreference.running = true
      } else {
        preference.setText(selection + "\n")
      }
    }

    function finishSave(success) {
      if (success) {
        current = saving
        preference.reload()
      } else {
        errorMessage = qsTr("Could not save this setting.")
      }
      saving = ""
    }

    FileView {
      id: preference

      path: page.configDirectory + field.fileName
      atomicWrites: true
      watchChanges: true
      printErrors: false

      onFileChanged: reload()
      onLoaded: {
        var value = field.normalize(text())
        field.current = field.options.some(function(option) { return option.value === value })
          ? value : field.options[0].value
        field.readState = "ready"
      }
      onLoadFailed: function(error) {
        if (error === FileViewError.FileNotFound) {
          field.current = field.options[0].value
          field.readState = "ready"
        } else {
          field.readState = "error"
        }
      }
      onSaved: field.finishSave(true)
      onSaveFailed: field.finishSave(false)
    }

    Process {
      id: removePreference

      property bool started: false
      command: ["rm", "-f", "--", preference.path]

      onStarted: started = true
      onRunningChanged: if (!running && !started) field.finishSave(false)
      onExited: function(exitCode, exitStatus) {
        field.finishSave(exitCode === 0 && exitStatus === 0)
      }
    }

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.spacing.xs

      Label {
        text: field.label
        font.bold: true
      }

      Label {
        Layout.fillWidth: false
        visible: field.useWidthSlider
        text: editor.item?.widthText ?? ""
      }
    }

    Loader {
      id: editor

      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.leftMargin: field.useWidthSlider ? Style.spacing.xs : 0
      Layout.rightMargin: Layout.leftMargin
      enabled: field.useWidthSlider ? field.readState === "ready" : field.editable
      sourceComponent: field.useWidthSlider ? widthEditor : choiceEditor
    }

    Component {
      id: choiceEditor

      Dropdown {
        objectName: field.fileName
        label: field.label
        showLabel: false
        Accessible.name: label
        options: field.options
        value: field.current
        onChanged: function(selection) {
          // The themed dropdown assigns its own value before emitting changed.
          value = Qt.binding(function() { return field.current })
          field.save(selection)
        }
      }
    }

    Component {
      id: widthEditor

      PanelSlider {
        id: slider

        readonly property string widthText: field.options[liveValue - minimum]?.label ?? ""

        objectName: field.fileName
        value: field.options.findIndex(function(option) { return option.value === (field.saving || field.current) }) + minimum
        minimum: -1
        maximum: field.options.length + minimum - 1
        step: 1
        integer: true
        tickCount: field.options.length
        trackColor: Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
        fillColor: Commons.Color.accent
        knobColor: Commons.Color.accent
        tickColor: Commons.Color.popups.background
        activeFocusOnTab: true
        Accessible.role: Accessible.Slider
        Accessible.name: field.label
        Accessible.description: widthText
        Accessible.onIncreaseAction: adjust(step)
        Accessible.onDecreaseAction: adjust(-step)
        Keys.onLeftPressed: adjust(-step)
        Keys.onRightPressed: adjust(step)
        Keys.onDownPressed: adjust(-step)
        Keys.onUpPressed: adjust(step)
        onReleased: function(width) {
          var option = field.options[width - minimum]
          if (option) field.save(option.value)
          liveValue = value
        }

        function adjust(delta) {
          released(Math.max(minimum, Math.min(maximum, value + delta)))
        }

        BorderSurface {
          anchors.fill: parent
          visible: slider.activeFocus
          color: "transparent"
          radius: Style.cornerRadius
          borderSpec: Border.controlSpec("focus", Commons.Color.popups.text, Commons.Color.accent)
        }
      }
    }

    Label {
      visible: !!text
      text: field.readState === "error" ? qsTr("Could not read this setting.") : field.errorMessage || field.description
      color: field.readState === "error" || field.errorMessage ? Commons.Color.urgent : Commons.Color.popups.text
      font.pixelSize: Style.font.caption
    }
  }

  Label {
    visible: page.state === "checking" || page.state === "error"
    text: page.state === "checking" ? qsTr("Checking for Super Switcher…") : qsTr("Could not check whether Super Switcher is installed.")
  }

  ActionButton {
    visible: page.state === "error"
    text: qsTr("Retry")
    onClicked: page.checkInstallation()
  }

  Loader {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    active: page.state === "missing" || page.state === "installed"
    sourceComponent: page.state === "missing" ? missingContent : installedContent
  }

  Label {
    id: projectLink

    objectName: "super-switcher-project-link"
    Layout.fillWidth: false
    Layout.maximumWidth: page.width
    visible: page.state === "missing" || page.state === "installed"
    text: qsTr("View on GitHub")
    color: Commons.Color.accent
    font.pixelSize: Style.font.caption
    font.underline: true
    font.bold: activeFocus
    activeFocusOnTab: true
    Accessible.role: Accessible.Link
    Accessible.name: text
    Accessible.onPressAction: openProject()
    Keys.onReturnPressed: openProject()
    Keys.onEnterPressed: openProject()

    function openProject() {
      Qt.openUrlExternally(page.projectUrl)
    }

    HoverHandler { cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: projectLink.openProject() }
  }

  Component {
    id: missingContent

    ColumnLayout {
      spacing: Style.spacing.md

      Label {
        text: qsTr("Super Switcher is not installed.")
      }

      BorderSurface {
        id: commandBox

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        padding: Style.spacing.controlPaddingX
        implicitHeight: contentTopInset + installText.implicitHeight + contentBottomInset
        radius: Style.cornerRadius
        color: Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
        borderSpec: Border.controlSpec("normal", Commons.Color.popups.text, Commons.Color.accent)

        TextEdit {
          id: installText

          x: commandBox.contentLeftInset
          y: commandBox.contentTopInset
          width: Math.max(0, commandBox.width - x - commandBox.contentRightInset)
          text: page.installCommand
          textFormat: TextEdit.PlainText
          readOnly: true
          selectByMouse: true
          wrapMode: TextEdit.Wrap
          color: Commons.Color.popups.text
          font.family: "monospace"
          font.pixelSize: Style.font.body
          Accessible.name: qsTr("Installation command")
        }
      }

      ActionButton {
        property bool copied: false

        text: copied ? qsTr("Copied") : qsTr("Copy command")
        onClicked: {
          installText.selectAll()
          installText.copy()
          installText.deselect()
          copied = true
        }
      }
    }
  }

  Component {
    id: installedContent

    ColumnLayout {
      spacing: Style.spacing.xl

      Label {
        visible: !page.switcherEnabled
        text: qsTr("Super Switcher is disabled. Changes will apply when you enable it.")
      }

      Setting {
        label: qsTr("Background style")
        fileName: "super-switcher-background-mode"
        options: [
          { value: "system", label: qsTr("Follow system") },
          { value: "blur", label: qsTr("Blur") },
          { value: "translucent", label: qsTr("Translucent") }
        ]
        description: current === "blur" ? qsTr("Always blur the background, even when system blur is off.")
          : current === "translucent" ? qsTr("Always use a translucent background.")
          : qsTr("Blur the background when system animations and Hyprland blur are both on.")
      }

      Setting {
        label: qsTr("Outline thickness")
        fileName: "super-switcher-border-width"
        useWidthSlider: true
        options: [{ value: "default", label: qsTr("Default") }].concat(Array.from({ length: 7 }, function(_, width) {
          return { value: String(width), label: qsTr("%1 px").arg(width) }
        }))
        description: qsTr("The first stop restores the default width of 2 px for rounded frosted panels and 1 px otherwise. 0 px hides the outline.")
      }

      Setting {
        label: qsTr("Workspace previews")
        fileName: "super-switcher-preview-mode"
        options: [
          { value: "static", label: qsTr("Still images") },
          { value: "live", label: qsTr("Live previews") }
        ]
        description: qsTr("Live previews update while you browse workspaces.")
      }

      Setting {
        label: qsTr("Shortcut modifiers")
        fileName: "super-switcher-modifiers"
        options: [
          { value: "super alt", label: qsTr("Super: Apps, Alt: Workspaces") },
          { value: "alt super", label: qsTr("Alt: Apps, Super: Workspaces") }
        ]

        normalize: function(raw) {
          return /^(alt|opt|option)\s+super$/i.test(raw.trim()) ? "alt super" : "super alt"
        }
      }
    }
  }
}
