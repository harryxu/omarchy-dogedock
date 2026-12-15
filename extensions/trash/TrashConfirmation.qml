pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

QtObject {
  id: dialog

  property ShellScreen targetScreen: null
  property Component surfaceComponent: null
  readonly property Component resolvedSurfaceComponent: surfaceComponent
    || Qt.createComponent(Qt.resolvedUrl("TrashOverlaySurface.qml"), Component.PreferSynchronous)
  readonly property bool visible: !!targetScreen
  readonly property ShellScreen screen: targetScreen
  readonly property int maxWidth: 370
  readonly property int implicitWidth: Math.min(Style.space(maxWidth), targetScreen ? targetScreen.width : Style.space(maxWidth))
  readonly property int implicitHeight: window ? window.implicitHeight : 0
  readonly property Item contentItem: window ? window.contentItem : null

  signal accepted(bool dontAskAgain)

  function dismiss() { targetScreen = null }

  property var window: null

  onVisibleChanged: {
    if (!visible) {
      if (window) window.destroy()
      window = null
      return
    }

    // Supply required properties at construction, then show once the card can receive focus.
    window = resolvedSurfaceComponent.createObject(dialog, {
      targetScreen: Qt.binding(function() { return dialog.targetScreen }),
      open: false,
      maxWidth: dialog.maxWidth,
      cardComponent: dialog.cardComponent
    })
    if (!window) {
      dialog.dismiss()
      return
    }
    window.dismissed.connect(dialog.dismiss)
    window.open = true
  }

  property Component cardComponent: Component {
    BorderSurface {
      id: card

      implicitHeight: Math.ceil(layout.implicitHeight + contentTopInset + contentBottomInset)
      color: Util.alpha(Commons.Color.popups.background, 1)
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
      padding: Style.space(18)
      radius: Style.cornerRadius
      LayoutMirroring.enabled: Commons.I18n.rightToLeft
      LayoutMirroring.childrenInherit: true

      Keys.onEscapePressed: dialog.dismiss()

      Connections {
        target: dialog.window
        function onShown() {
          dontAskAgainToggle.checked = false
          cancelButton.forceActiveFocus()
        }
      }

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
          text: qsTr("Empty Trash?")
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.title
          font.bold: true
        }

        Text {
          Layout.fillWidth: true
          text: qsTr("All items in the Trash will be permanently deleted.")
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        GridLayout {
          Layout.fillWidth: true
          Layout.minimumWidth: 0
          columns: width >= dontAskAgainToggle.implicitWidth + actions.implicitWidth + columnSpacing ? 2 : 1
          columnSpacing: Style.spacing.md
          rowSpacing: Style.spacing.xs

          Item {
            id: dontAskAgainToggle

            readonly property string label: qsTr("Don't ask again")
            property bool checked: false
            signal clicked()

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            implicitWidth: toggleContent.implicitWidth
            implicitHeight: Math.max(Style.spacing.controlHeight, toggleContent.implicitHeight)
            activeFocusOnTab: true
            Accessible.role: Accessible.CheckBox
            Accessible.name: label
            Accessible.checkable: true
            Accessible.checked: checked
            Accessible.onPressAction: clicked()
            KeyNavigation.right: cancelButton
            KeyNavigation.down: cancelButton
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
            Keys.onSpacePressed: clicked()
            onClicked: checked = !checked

            RowLayout {
              id: toggleContent

              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.spacing.xs

              ToggleSwitch {
                checked: dontAskAgainToggle.checked
                interactive: false
                cursorRing: true
                cursorPad: Style.spacing.xxs
                hasCursor: dontAskAgainToggle.activeFocus || toggleMouse.containsMouse
                trackHeight: Style.space(12)
                foreground: Commons.Color.popups.text
              }

              Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                text: dontAskAgainToggle.label
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }

            MouseArea {
              id: toggleMouse

              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: dontAskAgainToggle.clicked()
            }
          }

          RowLayout {
            id: actions

            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            spacing: Style.spacing.sm

            Button {
              id: cancelButton

              text: Commons.I18n.t("common.cancel")
              focus: true
              foreground: Commons.Color.popups.text
              bordered: true
              focusable: true
              KeyNavigation.left: dontAskAgainToggle
              KeyNavigation.right: emptyButton
              KeyNavigation.up: dontAskAgainToggle
              onClicked: dialog.dismiss()
            }

            Button {
              id: emptyButton

              text: qsTr("Empty Trash")
              foreground: Commons.Color.urgent
              accent: Commons.Color.urgent
              bordered: true
              focusable: true
              KeyNavigation.left: cancelButton
              KeyNavigation.right: cancelButton
              KeyNavigation.up: dontAskAgainToggle
              onClicked: {
                if (!dialog.visible) return
                var dontAskAgain = dontAskAgainToggle.checked
                dialog.dismiss()
                dialog.accepted(dontAskAgain)
              }
            }
          }
        }
      }
    }
  }
}
