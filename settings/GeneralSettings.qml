import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

ColumnLayout {
  id: page

  required property var dock
  readonly property var preferences: dock ? dock.preferences : null
  readonly property bool compact: width < Style.space(300)
  spacing: compact ? Style.spacing.md : Style.spacing.lg

  component Label: Text {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    wrapMode: Text.Wrap
  }

  component SettingsSlider: PanelSlider {
    id: slider

    Layout.fillWidth: true
    // Leave room for the enlarged hover knob at both ends.
    Layout.leftMargin: Style.spacing.xs
    Layout.rightMargin: Style.spacing.xs
    integer: true
    trackColor: Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
    fillColor: Commons.Color.accent
    knobColor: Commons.Color.accent
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.onIncreaseAction: adjust(step)
    Accessible.onDecreaseAction: adjust(-step)
    Keys.onLeftPressed: adjust(-step)
    Keys.onRightPressed: adjust(step)
    Keys.onDownPressed: adjust(-step)
    Keys.onUpPressed: adjust(step)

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

  ColumnLayout {
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    spacing: Style.spacing.labelGap

    Label {
      text: qsTr("Dock position")
    }

    Flow {
      id: positionChoices

      readonly property int columns: page.compact ? 2 : 4
      readonly property real buttonWidth: Math.max(0, Math.floor((width - (columns - 1) * spacing) / columns))
      readonly property var options: [
        { value: "top", label: qsTr("Top") },
        { value: "bottom", label: qsTr("Bottom") },
        { value: "left", label: qsTr("Left") },
        { value: "right", label: qsTr("Right") }
      ]

      Layout.fillWidth: true
      Layout.minimumWidth: 0
      spacing: Style.spacing.md

      Repeater {
        id: positionButtons

        model: positionChoices.options

        Button {
          required property int index
          required property var modelData

          width: positionChoices.buttonWidth
          text: modelData.label
          foreground: Commons.Color.popups.text
          selected: page.preferences.position === modelData.value
          bordered: true
          focusable: true
          Accessible.role: Accessible.RadioButton
          Accessible.name: text
          Accessible.checkable: true
          Accessible.checked: selected
          Accessible.onPressAction: clicked()
          KeyNavigation.left: positionButtons.itemAt(index - 1)
          KeyNavigation.right: positionButtons.itemAt(index + 1)
          KeyNavigation.up: page.compact ? positionButtons.itemAt(index - positionChoices.columns) : KeyNavigation.left
          KeyNavigation.down: page.compact ? positionButtons.itemAt(index + positionChoices.columns) : KeyNavigation.right
          onClicked: page.preferences.setPosition(modelData.value)
        }
      }
    }
  }

  BorderSurface {
    id: sizeSurface

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    Layout.topMargin: page.compact ? Style.spacing.sm : Style.spacing.xxl
    padding: page.compact ? Style.spacing.md : Style.spacing.xxl
    implicitHeight: sizeFields.implicitHeight + contentTopInset + contentBottomInset
    color: Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent)
    borderSpec: Border.controlSpec("normal", Commons.Color.popups.text, Commons.Color.accent)
    radius: Style.cornerRadius

    ColumnLayout {
      id: sizeFields

      x: sizeSurface.contentLeftInset
      y: sizeSurface.contentTopInset
      width: Math.max(0, sizeSurface.width - x - sizeSurface.contentRightInset)
      spacing: Style.spacing.labelGap

      RowLayout {
        Layout.fillWidth: true
        spacing: Style.spacing.xs

        Label {
          text: qsTr("Dock size")
        }

        Label {
          Layout.fillWidth: false
          text: sizeSlider.liveValue + " / " + sizeSlider.maximum
        }
      }

      SettingsSlider {
        id: sizeSlider

        objectName: "dockSizeLevel"
        value: page.preferences.sizeLevel
        minimum: 1
        maximum: page.preferences.maxSizeLevel
        step: 1
        tickCount: maximum - minimum + 1
        tickColor: Commons.Color.popups.background
        Accessible.name: qsTr("Dock size")
        Accessible.description: qsTr("%1 of %2").arg(liveValue).arg(maximum)
        onMoved: function(level) {
          page.preferences.setPreview("sizeLevel", level)
        }
        onReleased: function(level) {
          page.preferences.setSizeLevel(level)
        }
      }
    }
  }

  Connections {
    target: page.dock.settingsPanel

    function onVisibleChanged() {
      if (page.dock.settingsPanel.visible) return
      sizeSlider.dragging = false
      sizeSlider.liveValue = sizeSlider.value
      transparencySlider.dragging = false
      transparencySlider.liveValue = transparencySlider.value
      borderWidthSlider.dragging = false
      borderWidthSlider.liveValue = borderWidthSlider.value
      if (page.preferences) page.preferences.clearPreviews()
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.xs

    Label {
      id: autoHideLabel

      text: qsTr("Auto-hide Dock")
    }

    ToggleSwitch {
      checked: page.preferences.autohide
      foreground: Commons.Color.popups.text
      activeFocusOnTab: true
      hasCursor: activeFocus
      Accessible.role: Accessible.CheckBox
      Accessible.name: autoHideLabel.text
      Accessible.checkable: true
      Accessible.checked: checked
      Accessible.onPressAction: toggled()
      Keys.onReturnPressed: toggled()
      Keys.onEnterPressed: toggled()
      Keys.onSpacePressed: toggled()
      onToggled: page.preferences.setAutohide(!checked)
    }
  }

  RowLayout {
    Layout.fillWidth: true
    Layout.topMargin: Style.spacing.sm
    spacing: Style.spacing.md

    Text {
      text: qsTr("Appearance")
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      font.bold: true
      Accessible.role: Accessible.Heading
    }

    PanelSeparator {
      // Extend the heading with a low-contrast rule.
      readonly property real appearanceDividerStrength: 0.2

      Layout.fillWidth: true
      foreground: Commons.Color.popups.text
      strength: appearanceDividerStrength
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.xs

    Label {
      id: cornerStyleLabel

      text: qsTr("Corner style")
    }

    Dropdown {
      id: cornerStyleDropdown

      objectName: "dockCornerStyle"
      Layout.fillWidth: false
      Layout.minimumWidth: 0
      Layout.preferredWidth: Style.space(page.compact ? 128 : 152)
      label: cornerStyleLabel.text
      showLabel: false
      options: [
        { value: "square", label: qsTr("Square") },
        { value: "rounded", label: qsTr("Rounded") }
      ]
      value: page.preferences.cornerStyle
      Accessible.role: Accessible.ComboBox
      Accessible.name: label
      onChanged: function(style) {
        // Keep the trigger bound to the saved preference after Dropdown assigns its value.
        cornerStyleDropdown.value = Qt.binding(function() { return page.preferences.cornerStyle })
        page.preferences.setCornerStyle(style)
      }
    }
  }

  RowLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.xs

    Label {
      id: backgroundStyleLabel

      text: qsTr("Background style")
    }

    Dropdown {
      id: backgroundStyleDropdown

      objectName: "dockBackgroundStyle"
      Layout.fillWidth: false
      Layout.minimumWidth: 0
      Layout.preferredWidth: Style.space(page.compact ? 128 : 152)
      label: backgroundStyleLabel.text
      showLabel: false
      options: [
        { value: "translucent", label: qsTr("Translucent") },
        { value: "blur", label: qsTr("Blur") },
        { value: "system", label: qsTr("Follow system") }
      ]
      value: page.preferences.backgroundStyle
      Accessible.role: Accessible.ComboBox
      Accessible.name: label
      onChanged: function(style) {
        backgroundStyleDropdown.value = Qt.binding(function() { return page.preferences.backgroundStyle })
        page.preferences.setBackgroundStyle(style)
      }
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.labelGap

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.spacing.xs

      Label {
        id: transparencyLabel

        text: qsTr("Background transparency")
      }

      Label {
        Layout.fillWidth: false
        text: transparencySlider.percentText
      }
    }

    SettingsSlider {
      id: transparencySlider

      readonly property string percentText: qsTr("%1%").arg(liveValue)

      objectName: "dockBackgroundTransparency"
      value: page.preferences.backgroundTransparency
      minimum: 0
      maximum: 100
      step: 1
      Accessible.name: transparencyLabel.text
      Accessible.description: percentText
      onMoved: function(percent) {
        page.preferences.setPreview("backgroundTransparency", percent)
      }
      onReleased: function(percent) {
        page.preferences.setBackgroundTransparency(percent)
      }
    }
  }

  ColumnLayout {
    Layout.fillWidth: true
    spacing: Style.spacing.labelGap

    RowLayout {
      Layout.fillWidth: true
      spacing: Style.spacing.xs

      Label {
        id: borderWidthLabel

        text: qsTr("Outline thickness")
      }

      Label {
        Layout.fillWidth: false
        text: borderWidthSlider.widthText
      }
    }

    SettingsSlider {
      id: borderWidthSlider

      readonly property string widthText: qsTr("%1 px").arg(liveValue)

      objectName: "dockBorderWidth"
      value: page.preferences.borderWidth >= 0 ? page.preferences.borderWidth
        : page.dock.dockOn(page.dock.settingsPanel.screen)?.defaultBorderWidth ?? 1
      minimum: 0
      maximum: page.preferences.maxBorderWidth
      step: 1
      tickCount: maximum - minimum + 1
      tickColor: Commons.Color.popups.background
      Accessible.name: borderWidthLabel.text
      Accessible.description: widthText
      onMoved: function(width) {
        page.preferences.setPreview("borderWidth", width)
      }
      onReleased: function(width) {
        page.preferences.setBorderWidth(width)
      }
    }
  }

  Component.onDestruction: {
    if (page.preferences) page.preferences.clearPreviews()
  }
}
