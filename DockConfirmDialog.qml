pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Host overlay confirmation dialog shared across host actions.
Item {
  id: root

  property ShellScreen targetScreen: null
  property bool open: false
  property string surfaceNamespace: ""
  property int maxWidth: 370
  property string title: ""
  property string message: ""
  property url iconSource: ""
  property string cancelText: Commons.I18n.t("common.cancel")
  property string confirmText: ""
  property bool destructive: false
  property Component bodyComponent: null
  property Component surfaceComponent: null

  readonly property Component resolvedSurfaceComponent: surfaceComponent
    || Qt.createComponent(Qt.resolvedUrl("DockOverlaySurface.qml"), Component.PreferSynchronous)
  readonly property var window: surfaceLoader.item
  readonly property Item contentItem: window ? window.contentItem : null

  signal confirmed()
  signal dismissed()

  Loader {
    id: surfaceLoader

    active: root.open && !!root.targetScreen && !!root.resolvedSurfaceComponent
    sourceComponent: root.resolvedSurfaceComponent
    onLoaded: {
      item.targetScreen = Qt.binding(function() { return root.targetScreen })
      item.surfaceNamespace = Qt.binding(function() { return root.surfaceNamespace })
      item.open = Qt.binding(function() { return root.open })
      item.maxWidth = Qt.binding(function() { return root.maxWidth })
      item.cardComponent = cardComponent
      item.dismissed.connect(root.dismissed)
    }
  }

  Component {
    id: cardComponent

    BorderSurface {
      id: card

      implicitHeight: Math.ceil(layout.implicitHeight + contentTopInset + contentBottomInset)
      color: Util.alpha(Commons.Color.popups.background, 1)
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
      padding: Style.space(18)
      radius: Style.cornerRadius
      LayoutMirroring.enabled: Commons.I18n.rightToLeft
      LayoutMirroring.childrenInherit: true
      Keys.onEscapePressed: root.dismissed()

      Connections {
        target: root.window
        function onShown() { cancelButton.forceActiveFocus() }
      }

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
            source: root.iconSource
            sourceSize: Qt.size(Layout.preferredWidth, Layout.preferredHeight)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            visible: root.iconSource.toString().length > 0 && status === Image.Ready
          }

          Text {
            Layout.fillWidth: true
            text: root.title
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            font.bold: true
          }
        }

        Text {
          Layout.fillWidth: true
          visible: root.message.length > 0
          text: root.message
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Loader {
          Layout.fillWidth: true
          active: !!root.bodyComponent
          visible: active
          sourceComponent: root.bodyComponent
        }

        RowLayout {
          Layout.alignment: Qt.AlignRight
          spacing: Style.spacing.sm

          Button {
            id: cancelButton

            text: root.cancelText
            foreground: Commons.Color.popups.text
            bordered: true
            focusable: true
            focus: true
            KeyNavigation.left: confirmButton
            KeyNavigation.right: confirmButton
            KeyNavigation.tab: confirmButton
            onClicked: root.dismissed()
          }

          Button {
            id: confirmButton

            text: root.confirmText
            foreground: root.destructive ? Commons.Color.urgent : Commons.Color.popups.text
            accent: root.destructive ? Commons.Color.urgent : Commons.Color.accent
            bordered: true
            focusable: true
            KeyNavigation.left: cancelButton
            KeyNavigation.right: cancelButton
            KeyNavigation.tab: cancelButton
            onClicked: root.confirmed()
          }
        }
      }
    }
  }
}
