import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// The Dock's interactive strip, drag/drop, auto-hide, blur region, and popup host.
Item {
  id: dockView

  // Right-to-left languages mirror popup layout; the strip itself keeps slot order.
  LayoutMirroring.enabled: Commons.I18n.rightToLeft
  LayoutMirroring.childrenInherit: true

  property var dock: null
  property var screen: null
  property bool surfaceVisible: true
  property bool workspaceActive: true
  property bool fullscreenHidden: false
  property bool hasWorkspaceWindows: false
  property point surfaceOrigin: Qt.point(0, 0)
  property Component explicitBackdrop: null
  property Component systemBackdrop: null

  property alias popup: popup
  readonly property Item bodyItem: body
  readonly property Item edgeTriggerItem: edgeTrigger
  readonly property var backdropGeometry: backdropGeometry

  readonly property var preferences: dock ? dock.preferences : null
  readonly property string position: preferences ? preferences.position : "bottom"
  readonly property bool vertical: preferences ? preferences.vertical : false
  readonly property bool present: !!preferences && preferences.visibility !== "off"
  readonly property bool shown: present && workspaceActive && !fullscreenHidden
  // With auto-hide on, the dock waits off screen until the pointer reaches its
  // edge, and stays while the pointer, a menu, or a drag still needs it.
  readonly property bool autohide: present && (preferences.visibility === "hidden"
    || (preferences.visibility === "first-app" && hasWorkspaceWindows))
  property bool revealed: false
  readonly property bool settingsOpen: !!dock && dock.settingsPanel.visible && dock.settingsPanel.screen === screen
  readonly property bool tucked: autohide && !(revealed || popup.open || settingsOpen || dragging || insertIndex >= 0 || fileDrop.active)
  readonly property bool contentShown: shown && !tucked
  readonly property int exclusiveZone: shown && !autohide ? edgeInset + dockDepth : 0
  readonly property bool explicitBlurBackground: preferences?.backgroundStyle === "blur"
  readonly property bool blurRequested: explicitBlurBackground
    || (preferences?.backgroundStyle === "system" && !!dock && dock.systemBlurEnabled && !Style.reduceMotion)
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
    return Math.round(pixels * dockView.sizeScale)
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

  // An app from the app grid lands where the pointer is, once it is over the
  // dock or close to it on the inward side.
  function moveExternalDrag(screenX, screenY) {
    var at = dockView.surfaceOrigin
    var point = Qt.point(screenX - at.x - body.x, screenY - at.y - body.y)
    var reach = dockView.slotSize
    var along = dockView.vertical ? point.y : point.x
    var across = dockView.vertical ? point.x : point.y
    var appEnd = (dockView.vertical ? slots.y : slots.x) + dockView.appSlotsLength
    var end = dockView.dividerSpace > 0 ? appEnd + dockView.dividerSpace
      : (dockView.vertical ? body.height : body.width) + reach
    var depth = dockView.vertical ? body.width : body.height
    var near = along >= -reach && along <= end && across >= -reach && across <= depth + reach
    if (dockView.shown && dockView.autohide && near) dockView.revealed = true
    dockView.insertIndex = dockView.shown && near ? dockView.slotIndexAt(point) : -1
  }

  function dropExternalDrag(screenX, screenY, key) {
    dockView.moveExternalDrag(screenX, screenY)
    dockView.settleShifts()
    if (dockView.insertIndex >= 0 && key && dockView.dock) dockView.dock.pinAt(key, dockView.insertIndex)
    dockView.endExternalDrag()
  }

  function endExternalDrag() {
    dockView.insertIndex = -1
    if (dockView.autohide) hideTimer.restart()
  }

  // The slot a point along the dock falls before, counting from the first app.
  function slotIndexAt(point) {
    var along = dockView.vertical ? point.y : point.x
    var first = (dockView.vertical ? slots.y : slots.x) + dockView.slotSize
    var count = dockView.dock ? dockView.dock.itemModel.count : 0
    return Math.max(0, Math.min(count, Math.round((along - first) / dockView.slotSize)))
  }

  function fileDropSlotAt(x, y) {
    var slotX = x - body.x - slots.x
    var slotY = y - body.y - slots.y
    var across = dockView.vertical ? slotX : slotY
    if (across < 0 || across >= dockView.slotSize) return null
    var along = dockView.vertical ? slotY : slotX
    if (along < dockView.slotSize) return null
    if (along < dockView.appSlotsLength) return appRepeater.itemAt(Math.floor(along / dockView.slotSize) - 1)
    var extensionOffset = along - dockView.appSlotsLength - dockView.dividerSpace
    return extensionOffset >= 0 ? extensionRepeater.itemAt(Math.floor(extensionOffset / dockView.slotSize)) : null
  }

  function settleShifts() {
    dockView.animateShifts = false
    Qt.callLater(function() { dockView.animateShifts = true })
  }

  function endDrag() {
    dockView.settleShifts()
    dockView.dragIndex = -1
    dockView.dropIndex = -1
    dockView.dragOffset = 0
  }

  visible: dockView.present
  implicitWidth: dockView.vertical ? dockView.edgeInset + dockView.dockDepth + dockView.popupRoom : 0
  implicitHeight: dockView.vertical ? 0 : dockView.edgeInset + dockView.dockDepth + dockView.horizontalPopupRoom

  onShownChanged: if (!shown) dockView.revealed = false
  onAutohideChanged: dockView.revealed = false
  onSettingsOpenChanged: {
    if (!dockView.settingsOpen && dockView.autohide) {
      if (bodyHover.hovered || edgeHover.hovered) dockView.revealed = true
      hideTimer.restart()
    }
  }

  QtObject {
    id: backdropGeometry

    readonly property point dockOrigin: dockView.surfaceOrigin
    readonly property int leftEdge: Math.max(0, body.restingX - (dockView.position === "left" ? dockView.edgeInset : 0))
    readonly property int topEdge: Math.max(0, body.restingY - (dockView.position === "top" ? dockView.edgeInset : 0))
    readonly property int rightEdge: Math.min(dockView.width, body.restingX + body.width
      + (dockView.position === "right" ? dockView.edgeInset : 0))
    readonly property int bottomEdge: Math.min(dockView.height, body.restingY + body.height
      + (dockView.position === "bottom" ? dockView.edgeInset : 0))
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

    objectName: "dockBackdrop"
    // Wayland assigns the namespace when the surface is first created.
    active: dockView.surfaceVisible && dockView.dock?.blurLayerReady === true && !!dockView.backgroundBlurRegion
    sourceComponent: dockView.explicitBlurBackground ? dockView.explicitBackdrop : dockView.systemBackdrop
  }

  DockFileDrop {
    id: fileDrop

    anchors.fill: parent
    enabled: dockView.shown && !popup.open && !dockView.dragging && dockView.insertIndex < 0
    appIds: dockView.dock ? dockView.dock.shownKeys() : []
    slotAt: dockView.fileDropSlotAt
    onFilesDropped: function(slot, uris) {
      if (slot.dropExtensionKey) dockView.dock.extensions.invokeIcon(slot.dropExtensionKey, "dropFiles", [uris])
      else dockView.dock.openFiles(slot.appId, uris)
    }
    onActiveChanged: {
      if (active) dockView.revealed = true
      else if (dockView.autohide) hideTimer.restart()
    }
  }

  Timer {
    id: hideTimer
    // Long enough to cross a gap between the edge and the icons, no longer.
    interval: 150
    onTriggered: {
      if (!bodyHover.hovered && !edgeHover.hovered && !popup.open && !dockView.settingsOpen && !dockView.dragging && !fileDrop.active)
        dockView.revealed = false
    }
  }

  // The strip along the screen edge that brings an auto-hidden dock back.
  Item {
    id: edgeTrigger

    // A file drag needs a continuous input region across the gap and the
    // moving plate until it reaches an app slot.
    readonly property int depth: dockView.edgeInset + (fileDrop.active ? dockView.dockDepth : Math.max(1, Style.spacing.xxs))

    x: dockView.position === "left" ? 0 : dockView.position === "right" ? dockView.width - depth : body.x
    y: dockView.position === "top" ? 0 : dockView.position === "bottom" ? dockView.height - depth : body.y
    width: dockView.vertical ? depth : body.width
    height: dockView.vertical ? body.height : depth

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) dockView.revealed = true
        else hideTimer.restart()
      }
    }
  }

  Item {
    id: body

    // The strip keeps its order in every language, like the bar: drags and
    // drops reckon slots along x from the first app. Only the menu mirrors.
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    width: slots.implicitWidth + dockView.platePadding * 2
    height: slots.implicitHeight + dockView.platePadding * 2
    // How far the dock is tucked past its edge when auto-hide is active.
    property real tuck: dockView.tucked ? dockView.dockDepth + dockView.edgeInset : 0

    // Tucking away is quicker than coming back. A gentler curve than
    // Style.easeOut, which crosses the short slide in a frame or two.
    readonly property int tuckDurationMs: 120
    readonly property int revealDurationMs: 180
    Behavior on tuck {
      id: tuckMotion
      enabled: dockView.shown
      NumberAnimation {
        duration: Style.duration(tuckMotion.targetValue > 0 ? body.tuckDurationMs : body.revealDurationMs)
        easing.type: Easing.OutCubic
      }
    }

    readonly property real restingX: dockView.position === "left" ? dockView.edgeInset
      : dockView.position === "right" ? dockView.width - width - dockView.edgeInset
      : Math.round((dockView.width - width) / 2)
    readonly property real restingY: dockView.position === "top" ? dockView.edgeInset
      : dockView.position === "bottom" ? dockView.height - height - dockView.edgeInset
      : Math.round((dockView.height - height) / 2)
    x: restingX + (dockView.vertical ? (dockView.position === "left" ? -tuck : tuck) : 0)
    y: restingY + (dockView.vertical ? 0 : (dockView.position === "top" ? -tuck : tuck))
    // Hide for fullscreen windows while keeping the icon textures ready.
    opacity: dockView.shown ? 1 : 0

    Rectangle {
      id: plate

      readonly property bool lightTheme: DockModel.isLightBackground(Commons.Color.background)
      readonly property color surfaceColor: lightTheme ? "#ffffff" : "#000000"

      objectName: "dockPlate"
      anchors.fill: parent
      color: Util.alpha(surfaceColor, dockView.backgroundTintOpacity)
      border.color: {
        if (dockView.frostedBackground) {
          var gray = surfaceColor.r * dockView.backgroundOpacity + 0.73 * dockView.backgroundTransparency
          return Qt.rgba(gray, gray, gray, 1)
        }
        return Util.alpha(Commons.Color.foreground, 0.20 * Math.min(1, dockView.backgroundOpacity / 0.9))
      }
      border.width: {
        var width = dockView.preferences ? dockView.preferences.displayedBorderWidth : -1
        return width >= 0 ? width : dockView.defaultBorderWidth
      }
      radius: dockView.preferences?.cornerStyle === "square" ? 0
        : Math.min(dockView.dockDepth / 2, dockView.scaled(Math.max(Style.cornerRadius, Style.space(15))))
      antialiasing: radius > 0
    }

    HoverHandler {
      id: bodyHover
      onHoveredChanged: if (!hovered && dockView.autohide) hideTimer.restart()
    }

    Grid {
      id: slots
      anchors.centerIn: parent
      columns: dockView.vertical ? 1 : appRepeater.count + extensionRepeater.count + (dockView.dividerSpace > 0 ? 2 : 1)

      AppsSlot {}

      Repeater {
        id: appRepeater
        model: dockView.dock ? dockView.dock.itemModel : null

        delegate: AppSlot {}
      }

      Item {
        id: divider

        visible: dockView.dividerSpace > 0
        width: dockView.vertical ? dockView.slotSize : dockView.dividerSpace
        height: dockView.vertical ? dockView.dividerSpace : dockView.slotSize
        property real shift: dockView.insertIndex >= 0 ? dockView.slotSize / 2 : 0

        Behavior on shift {
          enabled: dockView.animateShifts
          NumberAnimation { duration: Style.duration(dockView.slotShiftDurationMs); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }

        transform: Translate {
          x: dockView.vertical ? 0 : divider.shift
          y: dockView.vertical ? divider.shift : 0
        }

        Rectangle {
          // A subdued rule separates the application and extension groups.
          readonly property real dividerOpacity: 0.24

          anchors.centerIn: parent
          width: dockView.vertical ? dockView.iconSize : 1
          height: dockView.vertical ? 1 : dockView.iconSize
          color: Util.alpha(Commons.Color.foreground, dividerOpacity)
        }
      }

      Repeater {
        id: extensionRepeater
        model: dockView.dock ? dockView.dock.extensions.model : null

        delegate: ExtensionSlot {}
      }
    }
  }

  DockPopupMenu {
    id: popup

    anchors.fill: parent
    dock: dockView.dock
    screen: dockView.screen
    position: dockView.position
    vertical: dockView.vertical
    contentShown: dockView.contentShown
    viewShown: dockView.shown
    gap: dockView.gap
    popupRoom: dockView.popupRoom
    browsePopupRoom: dockView.browsePopupRoom
    horizontalPopupRoom: dockView.horizontalPopupRoom
    scrollHintSize: dockView.scrollHintSize
    bodyItem: body
    onClosed: if (dockView.autohide) hideTimer.restart()
  }

  component Slot: Item {
    id: slot

    property bool pressed: mouse.pressed
    property alias mouse: mouse

    width: dockView.slotSize
    height: dockView.slotSize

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

    property real displayedShift: dockView.insertIndex >= 0 ? -dockView.slotSize / 2 : 0

    Behavior on displayedShift {
      enabled: dockView.animateShifts
      NumberAnimation { duration: Style.duration(dockView.slotShiftDurationMs); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    transform: Translate {
      x: dockView.vertical ? 0 : appsSlot.displayedShift
      y: dockView.vertical ? appsSlot.displayedShift : 0
    }

    mouse.onClicked: function(event) {
      if (event.button === Qt.RightButton) {
        popup.openSettingsMenu(appsSlot)
        return
      }
      popup.close()
      if (dockView.dock) dockView.dock.openApps()
    }

    // A grid of app squares reads as "all apps" in any icon theme. Drawn
    // rather than taken from a font, so its edges stay crisp at every scale.
    Item {
      x: dockView.iconInset
      y: dockView.iconInset
      width: dockView.iconSize
      height: dockView.iconSize

      Grid {
        id: appsGlyph

        objectName: "dockAppsGlyph"

        // Proportions of the launcher glyph's squares, gaps, and rounded corners.
        readonly property int gridSide: 3
        readonly property real squareRatio: 0.16
        readonly property real gapRatio: 0.07
        readonly property real cornerRatio: 0.2
        readonly property int square: Math.round(dockView.iconSize * squareRatio)

        anchors.centerIn: parent
        columns: gridSide
        spacing: Math.max(1, Math.round(dockView.iconSize * gapRatio))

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
    readonly property var modelData: dockView.dock ? dockView.dock.itemFor(key) : null
    property point pressPoint
    property bool dragged: false

    appId: key
    lifted: dockView.dragIndex === index
    displayName: dockView.dock ? dockView.dock.nameFor(modelData) : ""
    iconSource: dockView.dock && modelData ? dockView.dock.iconFor(modelData) : ""
    running: !!modelData && modelData.windows.length > 0

    // Slots between where the dragged app was and where it would land step
    // aside to make room; the dragged one follows the pointer.
    readonly property real shift: dockView.insertIndex >= 0 ? (index >= dockView.insertIndex ? 1 : -1) * dockView.slotSize / 2
      : !dockView.dragging ? 0
      : lifted ? dockView.dragOffset
      : (dockView.dragIndex < index && index <= dockView.dropIndex) ? -dockView.slotSize
      : (dockView.dropIndex <= index && index < dockView.dragIndex) ? dockView.slotSize
      : 0
    displayedShift: shift

    // Only while dragging: once the drop reorders the slots, they are already
    // where they were shown.
    Behavior on displayedShift {
      enabled: dockView.animateShifts && ((dockView.dragging && !appSlot.lifted) || dockView.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(dockView.slotShiftDurationMs); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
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
      var delta = dockView.vertical ? point.y - appSlot.pressPoint.y : point.x - appSlot.pressPoint.x
      // A press that wanders is a drag in the making, not a click.
      if (Math.hypot(point.x - appSlot.pressPoint.x, point.y - appSlot.pressPoint.y) > dockView.clickCancelDistance) appSlot.dragged = true
      if (!dockView.dragging) {
        if (Math.abs(delta) < dockView.reorderDragDistance) return
        popup.close()
        // The landing slot first: with the dragged slot set and no landing
        // slot yet, every slot before it would count as in between and step
        // aside for a moment.
        dockView.dropIndex = appSlot.index
        dockView.dragIndex = appSlot.index
      }
      if (!appSlot.lifted) return
      dockView.dragOffset = delta
      dockView.dropIndex = DockModel.dropIndex(appSlot.index, delta, dockView.slotSize, appRepeater.count)
    }

    mouse.onReleased: {
      if (!appSlot.lifted) return
      var from = dockView.dragIndex
      var to = dockView.dropIndex
      appSlot.dragged = true
      dockView.endDrag()
      dockView.dock.moveItem(from, to)
    }

    mouse.onCanceled: if (appSlot.lifted) dockView.endDrag()

    mouse.onClicked: function(event) {
      // A drag ends in a release over the app, which is not a click on it.
      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        popup.openAppMenu(appSlot.modelData, appSlot)
        return
      }
      popup.close()
      if (event.button === Qt.MiddleButton) dockView.dock.launch(appSlot.modelData)
      else dockView.dock.activate(appSlot.modelData)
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

    readonly property bool tooltipHovered: displayName.length > 0 && dockView.contentShown && mouse.containsMouse
      && !pressed && !dockView.dragging && dockView.insertIndex < 0 && !popup.open && !fileDrop.active

    // The panel's input region excludes the tooltip so it never catches clicks.
    Loader {
      active: iconSlot.tooltipHovered

      readonly property real slotX: body.x + slots.x + iconSlot.x
      readonly property real slotY: body.y + slots.y + iconSlot.y
      readonly property int clearance: dockView.platePadding + dockView.gap

      x: dockView.position === "left" ? iconSlot.width + clearance
        : dockView.position === "right" ? -width - clearance
        : Math.round(Math.max(dockView.gap - slotX,
          Math.min((iconSlot.width - width) / 2, dockView.width - dockView.gap - width - slotX)))
      y: dockView.position === "bottom" ? -height - clearance
        : dockView.position === "top" ? iconSlot.height + clearance
        : Math.round(Math.max(dockView.gap - slotY,
          Math.min((iconSlot.height - height) / 2, dockView.height - dockView.gap - height - slotY)))

      sourceComponent: DockToolTip {
        text: iconSlot.displayName
        maximumWidth: Math.max(1, Math.min(Style.space(240),
          dockView.vertical ? dockView.popupRoom - dockView.gap : dockView.width - 2 * dockView.gap))
      }
    }

    Item {
      anchors.fill: parent
      transform: Translate {
        x: dockView.vertical ? 0 : iconSlot.displayedShift
        y: dockView.vertical ? iconSlot.displayedShift : 0
      }

      Rectangle {
        visible: fileDrop.highlightedSlot === iconSlot
        anchors.fill: parent
        anchors.margins: dockView.gap
        radius: Style.cornerRadius
        color: Util.alpha(plate.lightTheme ? "#000000" : "#ffffff", dockView.dropHighlightOpacity)
      }

      DockAppIcon {
        id: appIcon

        x: dockView.iconInset
        y: dockView.iconInset
        width: dockView.iconSize
        height: dockView.iconSize
        visible: !customIcon.view
        source: iconSlot.iconSource
        scale: iconSlot.lifted ? dockView.dragLiftScale : 1
        transformOrigin: dockView.popOrigin

        Behavior on scale { NumberAnimation { duration: Style.duration(dockView.dragLiftDurationMs); easing.type: Easing.OutCubic } }
      }

      DockExtensionIcon {
        id: customIcon

        x: dockView.iconInset
        y: dockView.iconInset
        width: dockView.iconSize
        height: dockView.iconSize
        icon: iconSlot.iconData
      }

      Rectangle {
        visible: iconSlot.running && !iconSlot.lifted
        width: dockView.indicatorSize
        height: width
        x: Math.round((parent.width - width) / 2)
        y: appIcon.y + appIcon.height + dockView.indicatorGap
        radius: width / 2
        color: Commons.Color.foreground
      }
    }
  }

  component ExtensionSlot: IconSlot {
    id: extensionSlot

    required property string extensionId
    required property string iconKey
    readonly property var extension: dockView.dock ? dockView.dock.extensions.instanceFor(extensionId) : null
    readonly property var icon: dockView.dock ? dockView.dock.extensions.iconFor(iconKey) : null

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
    displayedShift: dockView.insertIndex >= 0 ? dockView.slotSize / 2 : 0

    Behavior on displayedShift {
      enabled: dockView.animateShifts
      NumberAnimation { duration: Style.duration(dockView.slotShiftDurationMs); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    mouse.acceptedButtons: Qt.LeftButton | Qt.RightButton
    mouse.onClicked: function(event) {
      if (event.button === Qt.RightButton) {
        popup.openExtensionMenu(extensionSlot)
      } else {
        popup.activateExtension(extensionSlot)
      }
    }
  }
}
