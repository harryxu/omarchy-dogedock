import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockBlur.js" as DockBlur
import "DockModel.js" as DockModel
import "PanelBlur.js" as PanelBlur

// One screen's dock. It stays mapped across workspace changes and limits
// input to its visible contents and the auto-hide trigger.
PanelWindow {
  id: window
  property bool surfacesReady: false

  // Let Quickshell register the windows with the engine before mapping either surface.
  Component.onCompleted: Qt.callLater(function() { window.surfacesReady = true })
  // Right-to-left languages read this window mirrored.
  Binding { target: window.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
  Binding { target: window.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }


  property var dock: null
  readonly property var preferences: dock ? dock.preferences : null

  readonly property string layerNamespace: "omarchy-dock"
  readonly property string position: preferences ? preferences.position : "bottom"
  readonly property bool vertical: preferences ? preferences.vertical : false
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
  readonly property bool present: !!preferences && preferences.visibility !== "off"
  readonly property bool shown: present && !!workspace && fullscreenMode < fullscreenModeThreshold
  // With auto-hide on, the dock waits off screen until the pointer reaches its
  // edge, and stays while the pointer, a menu, or a drag still needs it.
  readonly property bool autohide: present && (preferences.visibility === "hidden"
    || (preferences.visibility === "first-app" && !!workspace && workspace.toplevels.values.length > 0))
  property bool revealed: false
  readonly property bool actionMenuOpen: menuItem !== null || settingsMenu || menuExtensionKey.length > 0
  readonly property bool menuOpen: actionMenuOpen || !!anchoredView
  readonly property bool settingsOpen: !!dock && dock.settingsPanel.visible && dock.settingsPanel.screen === screen
  readonly property bool tucked: autohide && !(revealed || menuOpen || settingsOpen || dragging || insertIndex >= 0 || fileDrop.active)
  readonly property bool contentShown: shown && !tucked
  readonly property bool explicitBlurBackground: preferences?.backgroundStyle === "blur"
  readonly property bool blurRequested: explicitBlurBackground
    || (preferences?.backgroundStyle === "system" && dock.systemBlurEnabled && !Style.reduceMotion)
  readonly property Region backgroundBlurRegion: blurRequested && contentShown && backgroundOpacity > 0 && backgroundOpacity < 1
    && plateBlur.width > 0 && plateBlur.height > 0
    && plateBlur.x < backdropGeometry.width && plateBlur.y < backdropGeometry.height
    && plateBlur.x + plateBlur.width > 0 && plateBlur.y + plateBlur.height > 0
    ? plateBlur : null
  // Keep fine details blurred until the final portion of the transparency slider.
  readonly property real blurFadeStartOpacity: 0.15
  readonly property real backgroundBlurOpacity: {
    if (!backgroundBlurRegion) return 0
    var clear = Math.max(0, 1 - backgroundOpacity / blurFadeStartOpacity)
    return 1 - clear * clear
  }
  readonly property real backgroundTransparency: {
    var percent = preferences ? preferences.displayedBackgroundTransparency : DockModel.DEFAULT_BACKGROUND_TRANSPARENCY
    return Math.max(0, Math.min(1, percent / 100))
  }
  readonly property real backgroundOpacity: 1 - backgroundTransparency
  readonly property bool frostedBackground: !!backdropLoader.item
  readonly property real backgroundTintOpacity: frostedBackground ? backgroundOpacity * backgroundOpacity : backgroundOpacity
  readonly property int defaultBorderWidth: frostedBackground ? 2 : 1

  // Each size level changes the scale by one tenth, with level 3 at full size.
  readonly property int sizeLevelOffset: 7
  readonly property int sizeScaleDivisor: 10
  readonly property real sizeScale: preferences ? (preferences.displayedSizeLevel + sizeLevelOffset) / sizeScaleDivisor : 1
  readonly property int gap: scaled(Style.spacing.xs)
  readonly property int edgeInset: Style.spacing.md
  readonly property int platePadding: scaled(Style.space(7))
  readonly property int iconSize: scaled(36 * Style.fontScale)
  readonly property int indicatorSize: scaled(Math.max(3, Style.space(4)))
  readonly property int indicatorGap: scaled(Math.max(2, Style.spacing.xs))
  readonly property int iconInset: scaled(Style.spacing.md)
  readonly property int slotSize: iconSize + iconInset * 2
  readonly property int dockDepth: slotSize + platePadding * 2
  readonly property int appSlotsLength: (appRepeater.count + 1) * slotSize
  readonly property int dividerSpace: extensionRepeater.count > 0 ? 2 * gap + 1 : 0
  // Reserve space inward of the Dock for the ordinary menu and extra browse rows.
  readonly property int popupRows: 6
  readonly property int browseExtraRows: 6
  readonly property int popupRoom: Style.spacing.popupRowHeight * popupRows + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap * 2
  readonly property int scrollHintSize: Style.space(16)
  readonly property int browsePopupRoom: popupRoom + Style.spacing.popupRowHeight * browseExtraRows + scrollHintSize * 2
  readonly property int horizontalPopupRoom: screen
    ? Math.min(browsePopupRoom, Math.max(0, screen.height - edgeInset - dockDepth)) : browsePopupRoom

  function scaled(pixels) {
    return Math.round(pixels * window.sizeScale)
  }
  // Icons pop away from the screen edge.
  readonly property int popOrigin: position === "top" ? Item.Top
    : position === "left" ? Item.Left
    : position === "right" ? Item.Right
    : Item.Bottom

  // The app being dragged along the dock, how far the pointer has taken it,
  // and the slot it would land in.
  property int dragIndex: -1
  property int dropIndex: -1
  property real dragOffset: 0
  readonly property bool dragging: dragIndex >= 0
  // Off while a drop resets the slots: they snap to where the reorder puts
  // them rather than sliding back from where they stepped aside. Set before
  // the drag state changes, so the slots never see the reset animated.
  property bool animateShifts: true
  // Icons and the divider shift together to open or close a drop slot.
  readonly property int slotShiftDurationMs: 150
  // Pointer travel can cancel a click. Reordering needs more movement along the Dock.
  readonly property int clickCancelDistance: Style.space(4)
  readonly property int reorderDragDistance: Style.space(6)
  // Highlight file drop targets and lift the icon while its slot is reordered.
  readonly property real dropHighlightOpacity: 0.36
  readonly property real dragLiftScale: 1.15
  readonly property int dragLiftDurationMs: 120
  // Where an app dragged in from the app grid would land, or -1.
  property int insertIndex: -1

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

  // An app from the app grid lands where the pointer is, once it is over the
  // dock or close to it on the inward side.
  function moveExternalDrag(screenX, screenY) {
    var at = window.origin()
    var point = Qt.point(screenX - at.x - body.x, screenY - at.y - body.y)
    var reach = window.slotSize
    var along = window.vertical ? point.y : point.x
    var across = window.vertical ? point.x : point.y
    var appEnd = (window.vertical ? slots.y : slots.x) + window.appSlotsLength
    var end = window.dividerSpace > 0 ? appEnd + window.dividerSpace
      : (window.vertical ? body.height : body.width) + reach
    var depth = window.vertical ? body.width : body.height
    var near = along >= -reach && along <= end && across >= -reach && across <= depth + reach
    if (window.shown && window.autohide && near) window.revealed = true
    window.insertIndex = window.shown && near ? window.slotIndexAt(point) : -1
  }

  function dropExternalDrag(screenX, screenY, key) {
    window.moveExternalDrag(screenX, screenY)
    window.settleShifts()
    if (window.insertIndex >= 0 && key && window.dock) window.dock.pinAt(key, window.insertIndex)
    window.endExternalDrag()
  }

  function endExternalDrag() {
    window.insertIndex = -1
    if (window.autohide) hideTimer.restart()
  }

  // The slot a point along the dock falls before, counting from the first app.
  function slotIndexAt(point) {
    var along = window.vertical ? point.y : point.x
    var first = (window.vertical ? slots.y : slots.x) + window.slotSize
    var count = window.dock ? window.dock.itemModel.count : 0
    return Math.max(0, Math.min(count, Math.round((along - first) / window.slotSize)))
  }

  function fileDropSlotAt(x, y) {
    var slotX = x - body.x - slots.x
    var slotY = y - body.y - slots.y
    var across = window.vertical ? slotX : slotY
    if (across < 0 || across >= window.slotSize) return null
    var along = window.vertical ? slotY : slotX
    if (along < window.slotSize) return null
    if (along < window.appSlotsLength) return appRepeater.itemAt(Math.floor(along / window.slotSize) - 1)
    var extensionOffset = along - window.appSlotsLength - window.dividerSpace
    return extensionOffset >= 0 ? extensionRepeater.itemAt(Math.floor(extensionOffset / window.slotSize)) : null
  }

  property string menuAppKey: ""
  readonly property var menuItem: dock && menuAppKey ? dock.itemFor(menuAppKey) : null
  property Item menuSlot: null
  property string menuExtensionId: ""
  property string menuExtensionKey: ""
  property var menuExtension: null
  property var extensionMenuSession: null
  property Item anchoredView: null
  property Item anchoredSlot: null
  property var anchoredOwner: null
  property var anchoredHandle: null
  readonly property var extensionActions: {
    if (!dock) return []
    if (extensionMenuSession) return dock.extensions.actionsFor(extensionMenuSession, extensionMenuSession)
    return dock.extensions.actionsFor(menuExtension, dock.extensions.iconFor(menuExtensionKey))
  }
  // The apps button's menu: where the dock sits and whether it hides.
  property bool settingsMenu: false
  property var forceQuitTargets: []
  property int appMenuRevision: 0
  property string launcherUri: ""

  onExtensionActionsChanged: {
    Qt.callLater(checkExtensionMenu)
    if (extensionMenuSession) Qt.callLater(browseViewport.positionViewAtBeginning)
  }

  Connections {
    target: window.dock ? window.dock.extensions : null
    function onInstancesChanged() { window.checkExtensionMenu() }
    function onIconsByKeyChanged() {
      var slot = window.anchoredSlot
      if (window.anchoredView && (!slot || !window.dock.extensions.iconFor(slot.iconKey)
        || window.dock.extensions.instanceFor(slot.extensionId) !== window.anchoredOwner)) window.closeAnchoredView()
    }
  }
  onAnchoredSlotChanged: if (!anchoredSlot && anchoredView) closeAnchoredView()
  onMenuSlotChanged: if (!menuSlot && menuAppKey) closeMenu()

  onShownChanged: {
    if (shown) return
    closeMenu()
    window.revealed = false
  }

  function openMenu(item, slot) {
    window.closeMenu()
    if (!item) return
    window.menuSlot = slot
    window.menuAppKey = item.key
    var revision = window.appMenuRevision
    window.dock.forceQuit.inspect(item, function(targets) {
      if (revision === window.appMenuRevision) window.forceQuitTargets = targets
    })
    window.dock.inspectLauncher(item, function(uri) {
      if (revision === window.appMenuRevision) window.launcherUri = uri
    })
  }

  function activateMenuWindow(selectedWindow) {
    window.closeMenu()
    window.dock.bringForward(selectedWindow)
  }

  function openSettingsMenu(slot) {
    window.closeMenu()
    window.settingsMenu = true
    window.menuSlot = slot
  }

  function openExtensionMenu(slot) {
    if (window.dispatchExtensionClick(slot, Qt.RightButton)) return
    window.closeMenu()
    if (!window.dock.extensions.actionsFor(slot.extension, slot.icon).length) return
    window.setExtensionMenuSlot(slot)
  }

  function activateExtension(slot) {
    if (window.dispatchExtensionClick(slot, Qt.LeftButton)) return
    var toggleOff = window.extensionMenuSession && window.menuExtensionKey === slot.iconKey
    window.closeMenu()
    if (toggleOff) return
    var session = window.dock.extensions.invokeIcon(slot.iconKey, "createMenu", [])
    if (session) {
      window.extensionMenuSession = session
      window.setExtensionMenuSlot(slot)
    } else {
      window.dock.extensions.invokeIcon(slot.iconKey, "activate", [])
    }
  }

  function dispatchExtensionClick(slot, button) {
    var owner = slot.extension
    if (!owner || typeof owner.iconClicked !== "function") return false
    var key = slot.iconKey
    window.dock.extensions.invokeIcon(key, "iconClicked", [button === Qt.RightButton ? "right" : "left", {
      current: window.anchoredSlot === slot ? window.anchoredHandle : null,
      openSettings: function() {
        if (!slot || slot.extension !== owner || slot.iconKey !== key || !slot.icon || !window.shown) return
        var source = window.dock.extensions.settingsSources.find(function(entry) {
          return entry.instance === owner && !!entry.settingsPanel
        })
        if (!source) return
        window.closeMenu()
        window.dock.settingsPanel.selectedKey = "extension:" + source.reference
        window.dock.settingsPanel.open(window.screen)
      },
      show: function(component, properties, options) {
        if (!slot || slot.extension !== owner || slot.iconKey !== key || !slot.icon || !window.shown) return null
        return window.showAnchoredView(slot, component, properties, options)
      }
    }])
    return true
  }

  function showAnchoredView(slot, component, properties, options) {
    window.closeMenu()
    var view = component.createObject(anchoredSurface, properties || {})
    if (!(view instanceof Item)) {
      if (view) view.destroy()
      return null
    }
    view.width = Qt.binding(function() { return anchoredSurface.width })
    view.height = Qt.binding(function() { return anchoredSurface.height })
    window.anchoredSlot = slot
    window.anchoredOwner = slot.extension
    window.anchoredView = view
    window.anchoredHandle = { item: view, onOutsideClick: options ? options.onOutsideClick : null, close: function() {
      if (window.anchoredView === view) window.closeAnchoredView()
    }}
    return window.anchoredHandle
  }

  function handleOutsideClick() {
    if (!window.anchoredHandle) {
      window.closeMenu()
      return
    }
    var handle = window.anchoredHandle
    if (typeof handle.onOutsideClick === "function") handle.onOutsideClick(handle)
  }

  function closeAnchoredView() {
    var view = window.anchoredView
    window.anchoredView = null
    window.anchoredHandle = null
    window.anchoredSlot = null
    window.anchoredOwner = null
    if (view) view.destroy()
    if (window.autohide) hideTimer.restart()
  }

  function setExtensionMenuSlot(slot) {
    window.menuExtension = slot.extension
    window.menuExtensionId = slot.extensionId
    window.menuExtensionKey = slot.iconKey
    window.menuSlot = slot
  }

  function checkExtensionMenu() {
    if (!window.menuExtensionId) return
    if (!window.dock || !window.extensionActions.length || !window.dock.extensions.iconFor(window.menuExtensionKey)
      || window.dock.extensions.instanceFor(window.menuExtensionId) !== window.menuExtension)
      window.closeMenu()
  }

  function chooseExtensionAction(id) {
    var extensionId = window.menuExtensionId
    var iconKey = window.menuExtensionKey
    var action = window.extensionActions.find(function(entry) { return entry.id === id })
    if (!action || action.enabled === false) return
    var allowed = window.dock && window.dock.extensions.iconFor(iconKey)
      && window.dock.extensions.instanceFor(extensionId) === window.menuExtension
    if (allowed && window.extensionMenuSession) {
      try {
        if (window.extensionMenuSession.triggerAction(id) === true) return
      } catch (error) {
        window.dock.extensions.warn(extensionId, "menu action failed: " + error)
      }
      window.closeMenu()
      return
    }
    window.closeMenu()
    if (allowed) window.dock.extensions.invokeIcon(iconKey, "triggerAction", [id])
  }

  function settleShifts() {
    window.animateShifts = false
    Qt.callLater(function() { window.animateShifts = true })
  }

  function endDrag() {
    window.settleShifts()
    window.dragIndex = -1
    window.dropIndex = -1
    window.dragOffset = 0
  }

  function closeMenu() {
    window.appMenuRevision += 1
    window.launcherUri = ""
    window.forceQuitTargets = []
    if (window.anchoredView) window.closeAnchoredView()
    var session = window.extensionMenuSession
    window.extensionMenuSession = null
    if (session && typeof session.destroy === "function") session.destroy()
    window.menuAppKey = ""
    window.settingsMenu = false
    window.menuExtensionId = ""
    window.menuExtensionKey = ""
    window.menuExtension = null
    window.menuSlot = null
    if (window.autohide) hideTimer.restart()
  }

  // Places the menu inward of the dock, centered on a slot.
  function popupX(slot, popup) {
    if (!slot) return 0
    var center = slot.mapToItem(window.contentItem, slot.width / 2, 0).x
    if (window.position === "left") return body.x + body.width + window.gap
    if (window.position === "right") return body.x - window.gap - popup.width
    return Math.max(window.gap, Math.min(window.width - popup.width - window.gap, center - popup.width / 2))
  }

  function popupY(slot, popup) {
    if (!slot) return 0
    var center = slot.mapToItem(window.contentItem, 0, slot.height / 2).y
    if (window.position === "top") return body.y + body.height + window.gap
    if (window.position === "bottom") return body.y - window.gap - popup.height
    return Math.max(window.gap, Math.min(window.height - popup.height - window.gap, center - popup.height / 2))
  }

  visible: window.surfacesReady && window.present
  color: "transparent"
  WlrLayershell.namespace: window.layerNamespace
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  // Reserve just the plate and its inset. Menus extend into the workspace.
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: window.shown && !window.autohide ? window.edgeInset + window.dockDepth : 0
  onPositionChanged: dock?.scheduleDockLayerRefresh()
  onExclusiveZoneChanged: dock?.scheduleDockLayerRefresh()
  onBackingWindowVisibleChanged: if (backingWindowVisible) dock?.scheduleDockLayerRefresh()
  onWidthChanged: dock?.scheduleDockLayerRefresh()
  onHeightChanged: dock?.scheduleDockLayerRefresh()

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.edgeInset + window.dockDepth + window.popupRoom : 0
  implicitHeight: window.vertical ? 0 : window.edgeInset + window.dockDepth + window.horizontalPopupRoom

  QtObject {
    id: backdropGeometry

    readonly property point dockOrigin: window.screen ? window.origin() : Qt.point(0, 0)
    readonly property int leftEdge: Math.max(0, body.restingX - (window.position === "left" ? window.edgeInset : 0))
    readonly property int topEdge: Math.max(0, body.restingY - (window.position === "top" ? window.edgeInset : 0))
    readonly property int rightEdge: Math.min(window.width, body.restingX + body.width
      + (window.position === "right" ? window.edgeInset : 0))
    readonly property int bottomEdge: Math.min(window.height, body.restingY + body.height
      + (window.position === "bottom" ? window.edgeInset : 0))
    readonly property int width: Math.max(1, rightEdge - leftEdge)
    readonly property int height: Math.max(1, bottomEdge - topEdge)
  }

  Region {
    id: plateBlur

    // Keep the integer blur boundary inside the antialiased plate edge.
    readonly property int edgeInset: 1
    x: Math.ceil(body.x) - backdropGeometry.leftEdge + edgeInset
    y: Math.ceil(body.y) - backdropGeometry.topEdge + edgeInset
    width: Math.max(0, Math.floor(body.x + body.width) - backdropGeometry.leftEdge - x - edgeInset)
    height: Math.max(0, Math.floor(body.y + body.height) - backdropGeometry.topEdge - y - edgeInset)
    radius: Math.max(0, Math.ceil(plate.radius) - edgeInset)
  }

  Loader {
    id: backdropLoader

    // Wayland assigns the namespace when the surface is first created.
    active: window.visible && window.dock?.blurLayerReady === true && !!window.backgroundBlurRegion
    sourceComponent: window.explicitBlurBackground ? explicitBackdrop : systemBackdrop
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
      left: Math.round(backdropGeometry.dockOrigin.x) + backdropGeometry.leftEdge
      top: Math.round(backdropGeometry.dockOrigin.y) + backdropGeometry.topEdge
    }
    implicitWidth: backdropGeometry.width
    implicitHeight: backdropGeometry.height
    mask: Region {}
    BackgroundEffect.blurRegion: window.backgroundBlurRegion
    HyprlandWindow.opacity: window.backgroundBlurOpacity
  }

  mask: Region {
    item: window.contentShown ? body : null

    Region { item: window.shown && window.autohide ? edgeTrigger : null }
    Region { item: menu.visible ? menu : null }
    Region { item: anchoredSurface.visible ? anchoredSurface : null }
  }

  onAutohideChanged: window.revealed = false
  onSettingsOpenChanged: {
    if (!window.settingsOpen && window.autohide) {
      if (bodyHover.hovered || edgeHover.hovered) window.revealed = true
      hideTimer.restart()
    }
  }

  DockFileDrop {
    id: fileDrop

    anchors.fill: parent
    enabled: window.shown && !window.menuOpen && !window.dragging && window.insertIndex < 0
    appIds: window.dock ? window.dock.shownKeys() : []
    slotAt: window.fileDropSlotAt
    onFilesDropped: function(slot, uris) {
      if (slot.dropExtensionKey) window.dock.extensions.invokeIcon(slot.dropExtensionKey, "dropFiles", [uris])
      else window.dock.openFiles(slot.appId, uris)
    }
    onActiveChanged: {
      if (active) window.revealed = true
      else if (window.autohide) hideTimer.restart()
    }
  }

  Timer {
    id: hideTimer
    // Long enough to cross a gap between the edge and the icons, no longer.
    interval: 150
    onTriggered: {
      if (!bodyHover.hovered && !edgeHover.hovered && !window.menuOpen && !window.settingsOpen && !window.dragging && !fileDrop.active) window.revealed = false
    }
  }

  // The strip along the screen edge that brings an auto-hidden dock back.
  Item {
    id: edgeTrigger

    // A file drag needs a continuous input region across the gap and the
    // moving plate until it reaches an app slot.
    readonly property int depth: window.edgeInset + (fileDrop.active ? window.dockDepth : Math.max(1, Style.spacing.xxs))

    x: window.position === "left" ? 0 : window.position === "right" ? window.width - depth : body.x
    y: window.position === "top" ? 0 : window.position === "bottom" ? window.height - depth : body.y
    width: window.vertical ? depth : body.width
    height: window.vertical ? body.height : depth

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  HyprlandFocusGrab {
    active: window.anchoredHandle
      ? typeof window.anchoredHandle.onOutsideClick === "function" : window.menuOpen
    windows: [window]
    onCleared: window.handleOutsideClick()
  }

  Item {
    id: body

    // The strip keeps its order in every language, like the bar: drags and
    // drops reckon slots along x from the first app. Only the menu mirrors.
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    width: slots.implicitWidth + window.platePadding * 2
    height: slots.implicitHeight + window.platePadding * 2
    // How far the dock is tucked past its edge when auto-hide is active.
    property real tuck: window.tucked ? window.dockDepth + window.edgeInset : 0

    // Tucking away is quicker than coming back. A gentler curve than
    // Style.easeOut, which crosses the short slide in a frame or two.
    readonly property int tuckDurationMs: 120
    readonly property int revealDurationMs: 180
    Behavior on tuck {
      id: tuckMotion
      enabled: window.shown
      NumberAnimation {
        duration: Style.duration(tuckMotion.targetValue > 0 ? body.tuckDurationMs : body.revealDurationMs)
        easing.type: Easing.OutCubic
      }
    }

    readonly property real restingX: window.position === "left" ? window.edgeInset
      : window.position === "right" ? window.width - width - window.edgeInset
      : Math.round((window.width - width) / 2)
    readonly property real restingY: window.position === "top" ? window.edgeInset
      : window.position === "bottom" ? window.height - height - window.edgeInset
      : Math.round((window.height - height) / 2)
    x: restingX + (window.vertical ? (window.position === "left" ? -tuck : tuck) : 0)
    y: restingY + (window.vertical ? 0 : (window.position === "top" ? -tuck : tuck))
    // Hide for fullscreen windows while keeping the icon textures ready.
    opacity: window.shown ? 1 : 0

    Rectangle {
      id: plate

      readonly property bool lightTheme: DockModel.isLightBackground(Commons.Color.background)
      readonly property color surfaceColor: lightTheme ? "#ffffff" : "#000000"

      objectName: "dockPlate"
      anchors.fill: parent
      color: Util.alpha(surfaceColor, window.backgroundTintOpacity)
      border.color: {
        if (window.frostedBackground) {
          var gray = surfaceColor.r * window.backgroundOpacity + 0.73 * window.backgroundTransparency
          return Qt.rgba(gray, gray, gray, 1)
        }
        return Util.alpha(Commons.Color.foreground, 0.20 * Math.min(1, window.backgroundOpacity / 0.9))
      }
      border.width: {
        var width = window.preferences ? window.preferences.displayedBorderWidth : -1
        return width >= 0 ? width : window.defaultBorderWidth
      }
      radius: window.preferences?.cornerStyle === "square" ? 0
        : Math.min(window.dockDepth / 2, window.scaled(Math.max(Style.cornerRadius, Style.space(15))))
      antialiasing: radius > 0
    }

    HoverHandler {
      id: bodyHover
      onHoveredChanged: if (!hovered && window.autohide) hideTimer.restart()
    }

    Grid {
      id: slots
      anchors.centerIn: parent
      columns: window.vertical ? 1 : appRepeater.count + extensionRepeater.count + (window.dividerSpace > 0 ? 2 : 1)

      AppsSlot {}

      Repeater {
        id: appRepeater
        model: window.dock ? window.dock.itemModel : null

        delegate: AppSlot {}
      }

      Item {
        id: divider

        visible: window.dividerSpace > 0
        width: window.vertical ? window.slotSize : window.dividerSpace
        height: window.vertical ? window.dividerSpace : window.slotSize
        property real shift: window.insertIndex >= 0 ? window.slotSize / 2 : 0

        Behavior on shift {
          enabled: window.animateShifts
          NumberAnimation { duration: Style.duration(window.slotShiftDurationMs); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }

        transform: Translate {
          x: window.vertical ? 0 : divider.shift
          y: window.vertical ? divider.shift : 0
        }

        Rectangle {
          // A subdued rule separates the application and extension groups.
          readonly property real dividerOpacity: 0.24

          anchors.centerIn: parent
          width: window.vertical ? window.iconSize : 1
          height: window.vertical ? 1 : window.iconSize
          color: Util.alpha(Commons.Color.foreground, dividerOpacity)
        }
      }

      Repeater {
        id: extensionRepeater
        model: window.dock ? window.dock.extensions.model : null

        delegate: ExtensionSlot {}
      }
    }
  }

  component Slot: Item {
    id: slot

    property bool pressed: mouse.pressed
    property alias mouse: mouse

    width: window.slotSize
    height: window.slotSize

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.ArrowCursor
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    }
  }

  component AppsSlot: Slot {
    id: appsSlot

    property real displayedShift: window.insertIndex >= 0 ? -window.slotSize / 2 : 0

    Behavior on displayedShift {
      enabled: window.animateShifts
      NumberAnimation { duration: Style.duration(window.slotShiftDurationMs); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    transform: Translate {
      x: window.vertical ? 0 : appsSlot.displayedShift
      y: window.vertical ? appsSlot.displayedShift : 0
    }

    mouse.onClicked: function(event) {
      if (event.button === Qt.RightButton) {
        window.openSettingsMenu(appsSlot)
        return
      }
      window.closeMenu()
      if (window.dock) window.dock.openApps()
    }

    // A grid of app squares reads as "all apps" in any icon theme. Drawn
    // rather than taken from a font, so its edges stay crisp at every scale.
    Item {
      x: window.iconInset
      y: window.iconInset
      width: window.iconSize
      height: window.iconSize

      Grid {
        id: appsGlyph

        objectName: "dockAppsGlyph"

        // Proportions of the launcher glyph's squares, gaps, and rounded corners.
        readonly property int gridSide: 3
        readonly property real squareRatio: 0.16
        readonly property real gapRatio: 0.07
        readonly property real cornerRatio: 0.2
        readonly property int square: Math.round(window.iconSize * squareRatio)

        anchors.centerIn: parent
        columns: gridSide
        spacing: Math.max(1, Math.round(window.iconSize * gapRatio))

        Repeater {
          model: appsGlyph.gridSide * appsGlyph.gridSide

          delegate: Rectangle {
            width: appsGlyph.square
            height: appsGlyph.square
            radius: Math.max(1, Math.round(appsGlyph.square * appsGlyph.cornerRatio))
            color: Commons.Color.bar.text
          }
        }
      }
    }
  }

  component AppSlot: IconSlot {
    id: appSlot

    required property int index
    required property string key
    readonly property var modelData: window.dock ? window.dock.itemFor(key) : null
    property point pressPoint
    property bool dragged: false

    appId: key
    lifted: window.dragIndex === index
    displayName: window.dock ? window.dock.nameFor(modelData) : ""
    iconSource: window.dock && modelData ? window.dock.iconFor(modelData) : ""
    running: !!modelData && modelData.windows.length > 0

    // Slots between where the dragged app was and where it would land step
    // aside to make room; the dragged one follows the pointer.
    readonly property real shift: window.insertIndex >= 0 ? (index >= window.insertIndex ? 1 : -1) * window.slotSize / 2
      : !window.dragging ? 0
      : lifted ? window.dragOffset
      : (window.dragIndex < index && index <= window.dropIndex) ? -window.slotSize
      : (window.dropIndex <= index && index < window.dragIndex) ? window.slotSize
      : 0
    displayedShift: shift

    // Only while dragging: once the drop reorders the slots, they are already
    // where they were shown.
    Behavior on displayedShift {
      enabled: window.animateShifts && ((window.dragging && !appSlot.lifted) || window.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(window.slotShiftDurationMs); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    z: lifted ? 1 : 0

    // The slot, and the pointer handling in it, stays where it is; only the
    // icon moves. Reading the pointer through a slot that moves with it would
    // feed each move back into the next.
    function bodyPoint(event) {
      return appSlot.mapToItem(body, event.x, event.y)
    }

    mouse.onPressed: function(event) {
      appSlot.dragged = false
      if (event.button === Qt.LeftButton) appSlot.pressPoint = appSlot.bodyPoint(event)
    }

    mouse.onPositionChanged: function(event) {
      if (!(appSlot.mouse.pressedButtons & Qt.LeftButton)) return
      var point = appSlot.bodyPoint(event)
      var delta = window.vertical ? point.y - appSlot.pressPoint.y : point.x - appSlot.pressPoint.x
      // A press that wanders is a drag in the making, not a click.
      if (Math.hypot(point.x - appSlot.pressPoint.x, point.y - appSlot.pressPoint.y) > window.clickCancelDistance) appSlot.dragged = true
      if (!window.dragging) {
        if (Math.abs(delta) < window.reorderDragDistance) return
        window.closeMenu()
        // The landing slot first: with the dragged slot set and no landing
        // slot yet, every slot before it would count as in between and step
        // aside for a moment.
        window.dropIndex = appSlot.index
        window.dragIndex = appSlot.index
      }
      if (!appSlot.lifted) return
      window.dragOffset = delta
      window.dropIndex = DockModel.dropIndex(appSlot.index, delta, window.slotSize, appRepeater.count)
    }

    mouse.onReleased: {
      if (!appSlot.lifted) return
      var from = window.dragIndex
      var to = window.dropIndex
      appSlot.dragged = true
      window.endDrag()
      window.dock.moveItem(from, to)
    }

    mouse.onCanceled: if (appSlot.lifted) window.endDrag()

    mouse.onClicked: function(event) {
      // A drag ends in a release over the app, which is not a click on it.
      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
        return
      }
      window.closeMenu()
      if (event.button === Qt.MiddleButton) window.dock.launch(appSlot.modelData)
      else window.dock.activate(appSlot.modelData)
    }
  }

  component IconSlot: Slot {
    id: iconSlot

    property string displayName: ""
    property url iconSource
    property var iconData: null
    property string appId: ""
    property string dropExtensionKey: ""
    property bool lifted: false
    property bool running: false
    property real displayedShift: 0

    readonly property bool tooltipHovered: displayName.length > 0 && window.contentShown && mouse.containsMouse
      && !pressed && !window.dragging && window.insertIndex < 0 && !window.menuOpen && !fileDrop.active

    // The panel's input region excludes the tooltip so it never catches clicks.
    Loader {
      active: iconSlot.tooltipHovered

      readonly property real slotX: body.x + slots.x + iconSlot.x
      readonly property real slotY: body.y + slots.y + iconSlot.y
      readonly property int clearance: window.platePadding + window.gap

      x: window.position === "left" ? iconSlot.width + clearance
        : window.position === "right" ? -width - clearance
        : Math.round(Math.max(window.gap - slotX,
          Math.min((iconSlot.width - width) / 2, window.width - window.gap - width - slotX)))
      y: window.position === "bottom" ? -height - clearance
        : window.position === "top" ? iconSlot.height + clearance
        : Math.round(Math.max(window.gap - slotY,
          Math.min((iconSlot.height - height) / 2, window.height - window.gap - height - slotY)))

      sourceComponent: DockToolTip {
        text: iconSlot.displayName
        maximumWidth: Math.max(1, Math.min(Style.space(240),
          window.vertical ? window.popupRoom - window.gap : window.width - 2 * window.gap))
      }
    }

    Item {
      anchors.fill: parent
      transform: Translate {
        x: window.vertical ? 0 : iconSlot.displayedShift
        y: window.vertical ? iconSlot.displayedShift : 0
      }

      Rectangle {
        visible: fileDrop.highlightedSlot === iconSlot
        anchors.fill: parent
        anchors.margins: window.gap
        radius: Style.cornerRadius
        color: Util.alpha(plate.lightTheme ? "#000000" : "#ffffff", window.dropHighlightOpacity)
      }

      DockAppIcon {
        id: appIcon

        x: window.iconInset
        y: window.iconInset
        width: window.iconSize
        height: window.iconSize
        visible: !customIcon.view
        source: iconSlot.iconSource
        scale: iconSlot.lifted ? window.dragLiftScale : 1
        transformOrigin: window.popOrigin

        Behavior on scale { NumberAnimation { duration: Style.duration(window.dragLiftDurationMs); easing.type: Easing.OutCubic } }
      }

      DockExtensionIcon {
        id: customIcon

        x: window.iconInset
        y: window.iconInset
        width: window.iconSize
        height: window.iconSize
        icon: iconSlot.iconData
      }

      Rectangle {
        visible: iconSlot.running && !iconSlot.lifted
        width: window.indicatorSize
        height: width
        x: Math.round((parent.width - width) / 2)
        y: appIcon.y + appIcon.height + window.indicatorGap
        radius: width / 2
        color: Commons.Color.foreground
      }
    }
  }

  component ExtensionSlot: IconSlot {
    id: extensionSlot

    required property string extensionId
    required property string iconKey
    readonly property var extension: window.dock ? window.dock.extensions.instanceFor(extensionId) : null
    readonly property var icon: window.dock ? window.dock.extensions.iconFor(iconKey) : null

    iconData: icon
    displayName: icon && typeof icon.tooltip === "string" ? icon.tooltip : extensionId
    iconSource: {
      if (!icon) return ""
      var source = String(icon.iconSource || "")
      if (source.startsWith("file:///")) return source
      var name = icon.iconName || "application-x-executable"
      return Quickshell.iconPath(name, true) || Quickshell.iconPath("application-x-executable", true)
    }
    dropExtensionKey: icon && icon.acceptsFiles === true && extension && typeof extension.dropFiles === "function" ? iconKey : ""
    displayedShift: window.insertIndex >= 0 ? window.slotSize / 2 : 0

    Behavior on displayedShift {
      enabled: window.animateShifts
      NumberAnimation { duration: Style.duration(window.slotShiftDurationMs); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    mouse.acceptedButtons: Qt.LeftButton | Qt.RightButton
    mouse.onClicked: function(event) {
      if (event.button === Qt.RightButton) {
        window.openExtensionMenu(extensionSlot)
      } else {
        window.activateExtension(extensionSlot)
      }
    }
  }

  Item {
    id: anchoredSurface

    visible: window.contentShown && !!window.anchoredView
    width: visible ? Math.max(0, Math.min(window.anchoredView.implicitWidth,
      (window.vertical ? window.popupRoom : window.width - window.gap) - window.gap)) : 0
    height: visible ? Math.max(0, Math.min(window.anchoredView.implicitHeight,
      (window.vertical ? window.height : window.horizontalPopupRoom) - window.gap * 2)) : 0
    x: window.popupX(window.anchoredSlot, anchoredSurface)
    y: window.popupY(window.anchoredSlot, anchoredSurface)
  }

  BorderSurface {
    id: menu

    objectName: "dockActionMenu"
    readonly property var item: window.menuItem
    readonly property bool hasEntry: !!item && !!window.dock && !!window.dock.entryFor(item)
    readonly property var appImage: window.dock && !hasEntry ? window.dock.appImages.launchableFor(item) : null
    readonly property bool running: !!item && item.windows.length > 0
    readonly property bool canForceQuit: !!item && window.forceQuitTargets.length > 0
    readonly property var topAction: window.extensionMenuSession && window.extensionActions.length ? window.extensionActions[0] : null
    readonly property bool wideMenu: running || !!window.extensionMenuSession
    // Let window and browse labels use more width than short action lists.
    readonly property int browseMenuWidth: 320
    readonly property int extensionMenuWidth: 218
    readonly property int appMenuWidth: running ? 260 : 140
    readonly property real heightLimit: Math.max(0, window.vertical ? window.height - window.gap * 2
      : Math.min(window.horizontalPopupRoom, wideMenu ? window.browsePopupRoom : window.popupRoom) - window.gap)
    readonly property real browseRowsHeight: topActionRow.height + browseViewport.count * Style.spacing.popupRowHeight
    readonly property bool browseOverflow: !!window.extensionMenuSession
      && browseRowsHeight + contentTopInset + contentBottomInset > heightLimit
    // Keep both bands reserved while scrolling so the list never shifts at an end.
    readonly property int hintBand: browseOverflow ? window.scrollHintSize : 0
    readonly property real rowsHeight: window.extensionMenuSession
      ? browseRowsHeight + hintBand * 2 : menuColumn.implicitHeight

    visible: window.contentShown && window.actionMenuOpen
    width: Math.min(Style.space(window.extensionMenuSession ? browseMenuWidth : window.menuExtensionId ? extensionMenuWidth : appMenuWidth) + padding * 2,
      (window.vertical ? window.popupRoom : window.width - window.gap) - window.gap)
    height: Math.min(rowsHeight + contentTopInset + contentBottomInset, heightLimit)
    x: window.popupX(window.menuSlot, menu)
    y: window.popupY(window.menuSlot, menu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    MenuRow {
      id: topActionRow

      x: menu.contentLeftInset
      y: menu.contentTopInset
      width: menu.width - menu.contentLeftInset - menu.contentRightInset
      visible: !!menu.topAction
      enabled: !!menu.topAction && menu.topAction.enabled !== false
      text: menu.topAction ? menu.topAction.text : ""
      iconName: menu.topAction ? menu.topAction.iconName || "" : ""
      closeOnTrigger: false
      onTriggered: if (menu.topAction) window.chooseExtensionAction(menu.topAction.id)
    }

    ListView {
      id: browseViewport

      visible: !!window.extensionMenuSession
      x: menu.contentLeftInset
      y: menu.contentTopInset + topActionRow.height + menu.hintBand
      width: topActionRow.width
      height: Math.max(0, menu.height - y - menu.contentBottomInset - menu.hintBand)
      model: window.extensionMenuSession ? window.extensionActions.slice(1) : []
      boundsBehavior: Flickable.StopAtBounds
      clip: true
      delegate: MenuRow {
        required property var modelData

        width: browseViewport.width
        text: modelData.text
        iconName: modelData.iconName || ""
        enabled: modelData.enabled !== false
        closeOnTrigger: false
        onTriggered: window.chooseExtensionAction(modelData.id)
      }
    }

    ScrollHint {
      anchors.horizontalCenter: browseViewport.horizontalCenter
      anchors.bottom: browseViewport.top
      rotation: 180
      visible: menu.browseOverflow && !browseViewport.atYBeginning
    }

    ScrollHint {
      anchors.horizontalCenter: browseViewport.horizontalCenter
      anchors.top: browseViewport.bottom
      visible: menu.browseOverflow && !browseViewport.atYEnd
    }

    Flickable {
      id: menuViewport

      visible: !window.extensionMenuSession
      x: menu.contentLeftInset
      y: menu.contentTopInset
      width: menu.width - menu.contentLeftInset - menu.contentRightInset
      height: menu.height - menu.contentTopInset - menu.contentBottomInset
      contentWidth: width
      contentHeight: menuColumn.implicitHeight
      flickableDirection: Flickable.VerticalFlick
      boundsBehavior: Flickable.StopAtBounds
      interactive: contentHeight > height
      clip: true

      Column {
        id: menuColumn

        width: menuViewport.width

        Repeater {
          model: menu.item ? menu.item.windows : []

          delegate: MenuRow {
            required property var modelData

            text: modelData.toplevel?.title?.trim() || window.dock.nameFor(menu.item)
            closeOnTrigger: false
            onTriggered: window.activateMenuWindow(modelData)
          }
        }

        Item {
          visible: menu.running
          width: parent.width
          height: Style.spacing.xxs * 2 + Style.spacing.hairline

          Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.spacing.controlPaddingX
            anchors.rightMargin: Style.spacing.controlPaddingX
            height: Style.spacing.hairline
            color: Commons.Color.popups.border
          }
        }

        Repeater {
          model: [["top", Commons.I18n.t("dock.positionTop")], ["bottom", Commons.I18n.t("dock.positionBottom")], ["left", Commons.I18n.t("dock.positionLeft")], ["right", Commons.I18n.t("dock.positionRight")]]

          delegate: MenuRow {
            required property var modelData

            visible: window.settingsMenu
            text: modelData[1]
            checked: window.position === modelData[0]
            onTriggered: window.preferences.setPosition(modelData[0])
          }
        }

        MenuRow {
          visible: window.settingsMenu
          text: Commons.I18n.t("dock.autoHide", qsTr("Auto-hide Dock"))
          checked: window.preferences?.autohide ?? false
          onTriggered: window.preferences.setAutohide(!window.preferences.autohide)
        }

        MenuRow {
          visible: window.settingsMenu && !!window.dock
          text: window.dock ? window.dock.settingsPanel.label : ""
          onTriggered: window.dock.settingsPanel.open(window.screen)
        }

        MenuRow {
          visible: menu.hasEntry && menu.running
          text: Commons.I18n.t("dock.newWindow")
          onTriggered: window.dock.launch(menu.item)
        }

        MenuRow {
          visible: menu.hasEntry
          text: menu.item && menu.item.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
          onTriggered: window.dock.setPinned(menu.item.key, !menu.item.pinned)
        }

        MenuRow {
          objectName: "createAppImageLauncher"
          visible: !!menu.appImage
          text: qsTr("Create Launcher…")
          onTriggered: window.dock.appImages.ask(window.screen, menu.appImage.pid, menu.item.key,
            window.dock.iconFor(menu.item))
        }

        MenuRow {
          objectName: "showAppLauncher"
          visible: menu.hasEntry && !!window.launcherUri
          text: qsTr("Show Launcher")
          onTriggered: window.dock.showLauncher(window.launcherUri)
        }

        Item {
          visible: menu.running || menu.canForceQuit
          width: parent.width
          height: visible ? Style.spacing.popupRowHeight : 0

          MenuRow {
            anchors.left: parent.left
            width: parent.width - (forceQuitButton.visible ? forceQuitButton.width : 0)
            visible: menu.running
            text: Commons.I18n.t("dock.quit")
            onTriggered: window.dock.quit(menu.item)
          }

          Button {
            id: forceQuitButton

            anchors.right: parent.right
            width: Math.min(height, parent.width)
            height: parent.height
            visible: menu.canForceQuit
            iconText: "󰍃"
            tooltipText: window.dock?.forceQuit.label ?? ""
            Accessible.role: Accessible.Button
            Accessible.name: tooltipText
            foreground: Commons.Color.popups.text
            borderSpec: Border.none()
            onClicked: {
              var request = { key: menu.item.key, name: window.dock.nameFor(menu.item), targets: window.forceQuitTargets }
              window.closeMenu()
              window.dock.forceQuit.ask(window.screen, request)
            }
          }
        }

        Repeater {
          model: window.extensionMenuSession ? [] : window.extensionActions

          delegate: MenuRow {
            required property var modelData

            text: modelData.text
            enabled: modelData.enabled !== false
            closeOnTrigger: false
            onTriggered: window.chooseExtensionAction(modelData.id)
          }
        }

        MenuRow {
          visible: menu.hasEntry && !menu.running
          text: Commons.I18n.t("dock.open")
          onTriggered: window.dock.launch(menu.item)
        }
      }
    }

    onVisibleChanged: if (visible) menuViewport.contentY = 0
  }

  component ScrollHint: Shape {
    id: hint

    // Inset the chevron in its square and set the height of its shoulders and tip.
    readonly property real chevronInset: 0.25
    readonly property real chevronShoulder: 0.4
    readonly property real chevronTip: 0.65

    width: window.scrollHintSize
    height: width
    antialiasing: true

    ShapePath {
      strokeColor: Commons.Color.popups.text
      strokeWidth: Style.spacing.hairline
      fillColor: "transparent"
      capStyle: ShapePath.RoundCap
      joinStyle: ShapePath.RoundJoin
      startX: hint.width * hint.chevronInset
      startY: hint.height * hint.chevronShoulder

      PathLine { x: hint.width / 2; y: hint.height * hint.chevronTip }
      PathLine { x: hint.width * (1 - hint.chevronInset); y: hint.height * hint.chevronShoulder }
    }
  }

  component MenuRow: Rectangle {
    id: row

    property string text: ""
    property string iconName: ""
    property bool checked: false
    property bool closeOnTrigger: true
    // Dim disabled actions while keeping the labels readable.
    readonly property real disabledTextOpacity: 0.5
    signal triggered()

    width: parent ? parent.width : 0
    height: visible ? Style.spacing.popupRowHeight : 0
    radius: Style.cornerRadius
    color: rowMouse.containsMouse ? Style.hoverFill : "transparent"

    Image {
      id: rowIcon

      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.controlPaddingX
      width: Style.space(16)
      height: width
      sourceSize: Qt.size(width, height)
      source: row.iconName ? Quickshell.iconPath(row.iconName, true) : ""
      visible: status === Image.Ready
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.controlPaddingX + (rowIcon.visible ? rowIcon.width + Style.spacing.xs : 0)
      anchors.right: parent.right
      anchors.rightMargin: Style.spacing.controlPaddingX + (row.checked ? Style.space(18) : 0)
      elide: Text.ElideRight
      textFormat: Text.PlainText
      text: row.text
      color: Commons.Color.popups.text
      opacity: row.enabled ? 1 : row.disabledTextOpacity
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    Text {
      visible: row.checked
      anchors.verticalCenter: parent.verticalCenter
      anchors.right: parent.right
      anchors.rightMargin: Style.spacing.controlPaddingX
      textFormat: Text.PlainText
      text: "✓"
      color: Commons.Color.accent
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        var closeOnTrigger = row.closeOnTrigger
        row.triggered()
        if (closeOnTrigger) window.closeMenu()
      }
    }
  }
}
