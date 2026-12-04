pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

ColumnLayout {
  id: page

  required property var extension
  property string selected: ""
  property var drafts: Object.create(null)
  property string feedback: ""

  readonly property var keyboard: extension.keyboards.find(keyboard => keyboard.name === selected)
  readonly property var overrides: keyboard ? (drafts[selected] || keyboard.overrides) : ({})
  readonly property bool busy: !!extension.operation
  readonly property var choices: [
    { value: "caps", label: "Caps Lock" },
    { value: "control", label: "Control" },
    { value: "alt", label: "Alt" },
    { value: "super", label: "Super" }
  ]
  readonly property color foreground: Commons.Color.popups.text
  readonly property string status: extension.error || (extension.operation === "save" ? "saving"
    : extension.operation === "list" ? "loading" : !keyboard ? "noKeyboard" : feedback)
  readonly property var statusMessages: ({
    loading: "Reading keyboards…",
    saving: "Applying mappings…",
    saved: "Mappings applied.",
    noKeyboard: "No keyboard detected. Connect a keyboard and refresh the list.",
    disconnectedDrafts: "Unsaved changes for disconnected keyboards were cleared.",
    loadError: "Could not read the keyboard settings. Refresh the list to try again.",
    saveError: "Could not apply the mappings. Check your Hyprland configuration and refresh the keyboard list."
  })

  spacing: Style.spacing.lg

  Component.onCompleted: {
    selectAvailableKeyboard()
    extension.refresh()
  }

  Connections {
    target: page.extension

    function onLoaded() {
      var connected = Object.create(null)
      for (var keyboard of page.extension.keyboards) {
        if (page.drafts[keyboard.name]) connected[keyboard.name] = page.drafts[keyboard.name]
      }
      if (Object.keys(connected).length !== Object.keys(page.drafts).length)
        page.feedback = "disconnectedDrafts"
      page.drafts = connected
      page.selectAvailableKeyboard()
    }

    function onSaved() {
      page.drafts = Object.create(null)
      page.feedback = "saved"
    }
  }

  function selectAvailableKeyboard() {
    if (!keyboard) selected = extension.keyboards[0]?.name ?? ""
  }

  function sourceLabel(choice) {
    var apple = keyboard?.apple === true
    if (choice.value === "alt" && apple) return "Option"
    if (choice.value === "super") return apple ? "Command" : "Win"
    return choice.label
  }

  function change(role, target) {
    var next = Object.assign({}, overrides)
    if (keyboard.defaults[role] === target) delete next[role]
    else next[role] = target
    updateDraft(next)
  }

  function updateDraft(next) {
    var updated = Object.assign(Object.create(null), drafts)
    if (choices.every(choice => next[choice.value] === keyboard.overrides[choice.value])) delete updated[selected]
    else updated[selected] = next
    drafts = updated
    extension.error = ""
    feedback = ""
  }

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: !!page.extension.setup
    spacing: Style.spacing.sm

    FieldLabel {
      text: qsTr("Add this line after your keyboard settings in %1. Save the file, then refresh the keyboard list.")
        .arg(page.extension.setup?.path ?? "")
    }

    BorderSurface {
      id: loadLineBox

      Layout.fillWidth: true
      Layout.minimumWidth: 0
      padding: Style.spacing.controlPaddingX
      implicitHeight: contentTopInset + loadLine.implicitHeight + contentBottomInset
      radius: Style.cornerRadius
      color: Style.normalFillFor(page.foreground, Commons.Color.accent)
      borderSpec: Border.controlSpec("normal", page.foreground, Commons.Color.accent)

      TextEdit {
        id: loadLine

        x: loadLineBox.contentLeftInset
        y: loadLineBox.contentTopInset
        width: Math.max(0, loadLineBox.width - x - loadLineBox.contentRightInset)
        readOnly: true
        selectByMouse: true
        wrapMode: TextEdit.Wrap
        textFormat: TextEdit.PlainText
        text: page.extension.setup?.line ?? ""
        color: page.foreground
        font.family: "monospace"
        font.pixelSize: Style.font.body
        Accessible.name: qsTr("Modifier Keys load line")
      }
    }

    Button {
      property bool copied: false

      text: copied ? qsTr("Copied") : qsTr("Copy load line")
      foreground: page.foreground
      bordered: true
      focusable: true
      onVisibleChanged: if (!visible) copied = false
      onClicked: {
        loadLine.selectAll()
        loadLine.copy()
        loadLine.deselect()
        copied = true
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.controlGap

    FieldLabel { text: keyboardSelector.label }

    Selector {
      id: keyboardSelector

      Layout.fillWidth: true
      Layout.minimumWidth: 0
      Layout.preferredWidth: Style.space(240)
      label: "Keyboard"
      options: page.extension.keyboards.map(keyboard => ({ value: keyboard.name, label: keyboard.label }))
      selectedValue: page.selected
      enabled: options.length > 0 && !page.busy
      onPicked: name => page.selected = name
    }

    Button {
      Layout.preferredHeight: keyboardSelector.implicitHeight
      iconText: "\uf021"
      foreground: page.foreground
      bordered: true
      focusable: true
      enabled: !page.busy
      Accessible.name: refreshTip.text
      onClicked: {
        page.feedback = ""
        page.extension.refresh()
      }

      HoverHandler { id: refreshHover }

      PanelToolTip {
        id: refreshTip

        visible: refreshHover.hovered
        text: "Refresh keyboards"
      }
    }
  }

  BorderSurface {
    id: mappingCard

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    visible: !!page.keyboard
    enabled: !page.busy
    padding: Style.spacing.popupPadding
    color: Style.normalFillFor(page.foreground, Commons.Color.accent)
    radius: Style.cornerRadius
    implicitHeight: mappings.implicitHeight + contentTopInset + contentBottomInset

    ColumnLayout {
      id: mappings

      x: mappingCard.contentLeftInset
      y: mappingCard.contentTopInset
      width: Math.max(0, mappingCard.width - x - mappingCard.contentRightInset)
      spacing: Style.spacing.xs

      Repeater {
        model: page.choices

        ColumnLayout {
          id: row

          required property int index
          required property var modelData
          readonly property string role: modelData.value
          Layout.fillWidth: true
          spacing: Style.spacing.xs

          PanelSeparator {
            Layout.fillWidth: true
            foreground: page.foreground
            visible: row.index > 0
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: Style.spacing.controlGap

            FieldLabel { text: page.sourceLabel(row.modelData) }

            Selector {
              Layout.preferredWidth: Style.space(160)
              Layout.minimumWidth: 0
              Layout.maximumWidth: mappings.width * 0.58
              label: page.sourceLabel(row.modelData)
              options: page.choices
              selectedValue: page.keyboard
                ? (page.overrides[row.role] || page.keyboard.defaults[row.role] || "System mapping")
                : ""
              onPicked: target => page.change(row.role, target)
            }
          }
        }
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.controlGap

    Button {
      text: "Restore Defaults"
      foreground: page.foreground
      bordered: true
      focusable: true
      enabled: !!page.keyboard && Object.keys(page.overrides).length > 0 && !page.busy
      onClicked: page.updateDraft({})
    }

    Item { Layout.fillWidth: true }

    Button {
      text: "Apply"
      foreground: page.foreground
      selected: true
      bordered: true
      focusable: true
      enabled: !page.busy && !page.extension.setup && Object.keys(page.drafts).length > 0
      onClicked: page.extension.save(page.drafts)
    }
  }

  FieldLabel {
    text: page.statusMessages[page.status] ?? ""
    visible: !!text
  }

  component Selector: Dropdown {
    id: dropdown

    required property string selectedValue
    signal picked(string choice)

    showLabel: false
    value: selectedValue
    Accessible.role: Accessible.ComboBox
    Accessible.name: label
    onChanged: choice => {
      dropdown.value = Qt.binding(() => dropdown.selectedValue)
      dropdown.picked(choice)
    }
  }

  component FieldLabel: Text {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    textFormat: Text.PlainText
    color: page.foreground
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    wrapMode: Text.Wrap
  }
}
