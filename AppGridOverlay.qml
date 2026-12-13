pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Wayland overlay surface adapter for AppGrid and its dragged icon.
Item {
  id: surface

  required property var grid
  readonly property Item panelContentItem: panel.contentItem

  PanelWindow {
    id: panel

    visible: surface.grid.opened && !!surface.grid.targetScreen
    screen: surface.grid.targetScreen
    implicitWidth: surface.grid.cardWidth
    implicitHeight: surface.grid.cardHeight
    anchors { left: true; top: true }
    margins.left: surface.grid.screenOrigin.x
    margins.top: surface.grid.screenOrigin.y
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-dock-apps"
    WlrLayershell.layer: WlrLayer.Overlay
    // On-demand focus lets Hyprland hit-test outside clicks for the grab.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    onVisibleChanged: if (visible) Hyprland.refreshMonitors()
    onDevicePixelRatioChanged: if (visible) Hyprland.refreshMonitors()

    HyprlandFocusGrab {
      active: panel.visible
      windows: [panel]
      onCleared: surface.grid.close()
    }

    Loader {
      anchors.fill: parent
      sourceComponent: surface.grid.panelComponent
    }
  }

  // Keep the drag icon under the pointer even outside the grid. The grid's
  // pressed MouseArea keeps the drag, while this icon-sized window ignores input.
  PanelWindow {
    visible: surface.grid.opened && surface.grid.dragging && !!surface.grid.targetScreen
    screen: surface.grid.targetScreen
    implicitWidth: surface.grid.iconSize
    implicitHeight: surface.grid.iconSize
    anchors { left: true; top: true }
    margins.left: Math.round(surface.grid.dragPoint.x - implicitWidth / 2)
    margins.top: Math.round(surface.grid.dragPoint.y - implicitHeight / 2)
    color: "transparent"
    mask: Region {}
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-dock-apps-drag"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Loader {
      anchors.fill: parent
      sourceComponent: surface.grid.dragComponent
    }
  }
}
