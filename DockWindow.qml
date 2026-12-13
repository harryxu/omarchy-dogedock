import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "DockBlur.js" as DockBlur
import "PanelBlur.js" as PanelBlur

// Wayland surface adapter for one screen's DockView.
PanelWindow {
  id: window

  property var dock: null
  property bool surfacesReady: false

  // Let Quickshell register the windows with the engine before mapping either surface.
  Component.onCompleted: Qt.callLater(function() { window.surfacesReady = true })

  readonly property string layerNamespace: "omarchy-dock"
  readonly property string position: view.position
  readonly property int defaultBorderWidth: view.defaultBorderWidth
  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1
  // Hyprland mode 1 is maximized. The Dock hides starting at fullscreen mode 2.
  readonly property int fullscreenModeThreshold: 2
  readonly property int fullscreenMode: {
    var mode = 0
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      if (!toplevel.workspace || toplevel.workspace.id !== workspaceId) continue
      var ipc = toplevel.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }
  readonly property point dockOrigin: window.screen ? window.origin() : Qt.point(0, 0)

  // The app grid reports screen-local points. Use the compositor's placement
  // because the Dock can share an edge with other exclusive surfaces.
  function origin() {
    var layers = dock && dock.dockLayers[screen.name]
    var layer = layers && (layers.levels[WlrLayer.Top] || []).find(function(entry) {
      return entry.namespace === window.layerNamespace
    })
    if (layer) return Qt.point(layer.x - screen.x, layer.y - screen.y)

    // Before the layer query returns, estimate the origin from the reserved
    // edges. The reported reservation includes the Dock's own exclusive zone.
    var reserved = monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 0, 0, 0]
    var edge = ["left", "top", "right", "bottom"].indexOf(window.position)
    var offset = function(i) { return Math.max(0, (reserved[i] || 0) - (i === edge ? window.exclusiveZone : 0)) }
    var x = window.position === "right" ? screen.width - offset(2) - window.width : offset(0)
    var y = window.position === "bottom" ? screen.height - offset(3) - window.height : offset(1)
    return Qt.point(x, y)
  }

  function moveExternalDrag(screenX, screenY) {
    view.moveExternalDrag(screenX, screenY)
  }

  function dropExternalDrag(screenX, screenY, key) {
    view.dropExternalDrag(screenX, screenY, key)
  }

  function endExternalDrag() {
    view.endExternalDrag()
  }

  visible: window.surfacesReady && view.present
  color: "transparent"
  WlrLayershell.namespace: window.layerNamespace
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  // Reserve just the plate and its inset. Menus extend into the workspace.
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: view.exclusiveZone
  onPositionChanged: dock?.scheduleDockLayerRefresh()
  onExclusiveZoneChanged: dock?.scheduleDockLayerRefresh()
  onBackingWindowVisibleChanged: if (backingWindowVisible) dock?.scheduleDockLayerRefresh()
  onWidthChanged: dock?.scheduleDockLayerRefresh()
  onHeightChanged: dock?.scheduleDockLayerRefresh()

  anchors {
    top: view.position !== "bottom"
    bottom: view.position !== "top"
    left: view.position !== "right"
    right: view.position !== "left"
  }

  implicitWidth: view.implicitWidth
  implicitHeight: view.implicitHeight

  mask: Region {
    item: view.contentShown ? view.bodyItem : null

    Region { item: view.shown && view.autohide ? view.edgeTriggerItem : null }
    Region { item: view.popup.menuSurface.visible ? view.popup.menuSurface : null }
    Region { item: view.popup.anchoredSurfaceItem.visible ? view.popup.anchoredSurfaceItem : null }
  }

  HyprlandFocusGrab {
    active: view.popup.focusGrabActive
    windows: [window]
    onCleared: view.popup.handleOutsideClick()
  }

  DockView {
    id: view

    anchors.fill: parent
    dock: window.dock
    screen: window.screen
    surfaceVisible: window.visible
    workspaceActive: !!window.workspace
    fullscreenHidden: window.fullscreenMode >= window.fullscreenModeThreshold
    hasWorkspaceWindows: !!window.workspace && window.workspace.toplevels.values.length > 0
    surfaceOrigin: window.dockOrigin
    explicitBackdrop: explicitBackdrop
    systemBackdrop: systemBackdrop
  }

  Component {
    id: explicitBackdrop
    BlurBackdrop { backdropNamespace: PanelBlur.backdropNamespace }
  }

  Component {
    id: systemBackdrop
    BlurBackdrop { backdropNamespace: DockBlur.systemBackdropNamespace }
  }

  component BlurBackdrop: PanelWindow {
    required property string backdropNamespace

    screen: window.screen
    visible: true
    color: "transparent"
    WlrLayershell.namespace: backdropNamespace
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; left: true }
    margins {
      left: Math.round(view.backdropGeometry.dockOrigin.x) + view.backdropGeometry.leftEdge
      top: Math.round(view.backdropGeometry.dockOrigin.y) + view.backdropGeometry.topEdge
    }
    implicitWidth: view.backdropGeometry.width
    implicitHeight: view.backdropGeometry.height
    mask: Region {}
    BackgroundEffect.blurRegion: view.backgroundBlurRegion
    HyprlandWindow.opacity: view.backgroundBlurOpacity
  }
}
