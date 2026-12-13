pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// Wayland overlay surface adapter for TrashConfirmation.
PanelWindow {
  id: surface

  required property ShellScreen targetScreen
  required property bool open
  required property int maxWidth
  required property Component cardComponent

  signal dismissed()
  signal shown()

  screen: targetScreen
  visible: open && !!targetScreen
  implicitWidth: Math.min(Style.space(maxWidth), targetScreen ? targetScreen.width : Style.space(maxWidth))
  implicitHeight: cardLoader.item ? Math.ceil(cardLoader.item.implicitHeight) : 0
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "dogedock-trash-confirmation"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
  onVisibleChanged: if (visible) shown()

  HyprlandFocusGrab {
    active: surface.visible
    windows: [surface]
    onCleared: surface.dismissed()
  }

  Loader {
    id: cardLoader

    anchors.fill: parent
    sourceComponent: surface.cardComponent
  }
}
