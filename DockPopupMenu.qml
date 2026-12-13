pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Dock action menus (apps, settings, extensions) and extension-owned anchored views.
Item {
  id: root

  required property var dock
  required property var screen
  required property string position
  required property bool vertical
  required property bool contentShown
  required property bool viewShown
  required property int gap
  required property int popupRoom
  required property int browsePopupRoom
  required property int horizontalPopupRoom
  required property int scrollHintSize
  required property Item bodyItem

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

  readonly property bool actionMenuOpen: menuItem !== null || settingsMenu || menuExtensionKey.length > 0
  readonly property bool open: actionMenuOpen || !!anchoredView
  readonly property bool focusGrabActive: anchoredHandle
    ? typeof anchoredHandle.onOutsideClick === "function" : open
  readonly property Item menuSurface: menu
  readonly property Item anchoredSurfaceItem: anchoredSurface

  signal closed()

  onExtensionActionsChanged: {
    Qt.callLater(checkExtensionMenu)
    if (extensionMenuSession) Qt.callLater(browseViewport.positionViewAtBeginning)
  }

  Connections {
    target: root.dock ? root.dock.extensions : null
    function onInstancesChanged() { root.checkExtensionMenu() }
    function onIconsByKeyChanged() {
      var slot = root.anchoredSlot
      if (root.anchoredView && (!slot || !root.dock.extensions.iconFor(slot.iconKey)
        || root.dock.extensions.instanceFor(slot.extensionId) !== root.anchoredOwner)) root.closeAnchoredView()
    }
  }
  onAnchoredSlotChanged: if (!anchoredSlot && anchoredView) closeAnchoredView()
  onMenuSlotChanged: if (!menuSlot && menuAppKey) close()
  onViewShownChanged: if (!viewShown) close()

  function openAppMenu(item, slot) {
    root.close()
    if (!item) return
    root.menuSlot = slot
    root.menuAppKey = item.key
    var revision = root.appMenuRevision
    root.dock.forceQuit.inspect(item, function(targets) {
      if (revision === root.appMenuRevision) root.forceQuitTargets = targets
    })
    root.dock.inspectLauncher(item, function(uri) {
      if (revision === root.appMenuRevision) root.launcherUri = uri
    })
  }

  function activateMenuWindow(selectedWindow) {
    root.close()
    root.dock.bringForward(selectedWindow)
  }

  function openSettingsMenu(slot) {
    root.close()
    root.settingsMenu = true
    root.menuSlot = slot
  }

  function openExtensionMenu(slot) {
    if (root.dispatchExtensionClick(slot, Qt.RightButton)) return
    root.close()
    if (!root.dock.extensions.actionsFor(slot.extension, slot.icon).length) return
    root.setExtensionMenuSlot(slot)
  }

  function activateExtension(slot) {
    if (root.dispatchExtensionClick(slot, Qt.LeftButton)) return
    var toggleOff = root.extensionMenuSession && root.menuExtensionKey === slot.iconKey
    root.close()
    if (toggleOff) return
    var session = root.dock.extensions.invokeIcon(slot.iconKey, "createMenu", [])
    if (session) {
      root.extensionMenuSession = session
      root.setExtensionMenuSlot(slot)
    } else {
      root.dock.extensions.invokeIcon(slot.iconKey, "activate", [])
    }
  }

  function dispatchExtensionClick(slot, button) {
    var owner = slot.extension
    if (!owner || typeof owner.iconClicked !== "function") return false
    var key = slot.iconKey
    root.dock.extensions.invokeIcon(key, "iconClicked", [button === Qt.RightButton ? "right" : "left", {
      current: root.anchoredSlot === slot ? root.anchoredHandle : null,
      openSettings: function() {
        if (!slot || slot.extension !== owner || slot.iconKey !== key || !slot.icon || !root.viewShown) return
        var source = root.dock.extensions.settingsSources.find(function(entry) {
          return entry.instance === owner && !!entry.settingsPanel
        })
        if (!source) return
        root.close()
        root.dock.settingsPanel.selectedKey = "extension:" + source.reference
        root.dock.settingsPanel.open(root.screen)
      },
      show: function(component, properties, options) {
        if (!slot || slot.extension !== owner || slot.iconKey !== key || !slot.icon || !root.viewShown) return null
        return root.showAnchoredView(slot, component, properties, options)
      }
    }])
    return true
  }

  function showAnchoredView(slot, component, properties, options) {
    root.close()
    var view = component.createObject(anchoredSurface, properties || {})
    if (!(view instanceof Item)) {
      if (view) view.destroy()
      return null
    }
    view.width = Qt.binding(function() { return anchoredSurface.width })
    view.height = Qt.binding(function() { return anchoredSurface.height })
    root.anchoredSlot = slot
    root.anchoredOwner = slot.extension
    root.anchoredView = view
    root.anchoredHandle = { item: view, onOutsideClick: options ? options.onOutsideClick : null, close: function() {
      if (root.anchoredView === view) root.closeAnchoredView()
    }}
    return root.anchoredHandle
  }

  function handleOutsideClick() {
    if (!root.anchoredHandle) {
      root.close()
      return
    }
    var handle = root.anchoredHandle
    if (typeof handle.onOutsideClick === "function") handle.onOutsideClick(handle)
  }

  function closeAnchoredView() {
    var view = root.anchoredView
    root.anchoredView = null
    root.anchoredHandle = null
    root.anchoredSlot = null
    root.anchoredOwner = null
    if (view) view.destroy()
    root.closed()
  }

  function setExtensionMenuSlot(slot) {
    root.menuExtension = slot.extension
    root.menuExtensionId = slot.extensionId
    root.menuExtensionKey = slot.iconKey
    root.menuSlot = slot
  }

  function checkExtensionMenu() {
    if (!root.menuExtensionId) return
    if (!root.dock || !root.extensionActions.length || !root.dock.extensions.iconFor(root.menuExtensionKey)
      || root.dock.extensions.instanceFor(root.menuExtensionId) !== root.menuExtension)
      root.close()
  }

  function chooseExtensionAction(id) {
    var extensionId = root.menuExtensionId
    var iconKey = root.menuExtensionKey
    var action = root.extensionActions.find(function(entry) { return entry.id === id })
    if (!action || action.enabled === false) return
    var allowed = root.dock && root.dock.extensions.iconFor(iconKey)
      && root.dock.extensions.instanceFor(extensionId) === root.menuExtension
    if (allowed && root.extensionMenuSession) {
      try {
        if (root.extensionMenuSession.triggerAction(id) === true) return
      } catch (error) {
        root.dock.extensions.warn(extensionId, "menu action failed: " + error)
      }
      root.close()
      return
    }
    root.close()
    if (allowed) root.dock.extensions.invokeIcon(iconKey, "triggerAction", [id])
  }

  function close() {
    root.appMenuRevision += 1
    root.launcherUri = ""
    root.forceQuitTargets = []
    if (root.anchoredView) root.closeAnchoredView()
    var session = root.extensionMenuSession
    root.extensionMenuSession = null
    if (session && typeof session.destroy === "function") session.destroy()
    root.menuAppKey = ""
    root.settingsMenu = false
    root.menuExtensionId = ""
    root.menuExtensionKey = ""
    root.menuExtension = null
    root.menuSlot = null
    root.closed()
  }

  // Places the menu inward of the dock, centered on a slot.
  function popupX(slot, popup) {
    if (!slot) return 0
    var center = slot.mapToItem(root, slot.width / 2, 0).x
    if (root.position === "left") return root.bodyItem.x + root.bodyItem.width + root.gap
    if (root.position === "right") return root.bodyItem.x - root.gap - popup.width
    return Math.max(root.gap, Math.min(root.width - popup.width - root.gap, center - popup.width / 2))
  }

  function popupY(slot, popup) {
    if (!slot) return 0
    var center = slot.mapToItem(root, 0, slot.height / 2).y
    if (root.position === "top") return root.bodyItem.y + root.bodyItem.height + root.gap
    if (root.position === "bottom") return root.bodyItem.y - root.gap - popup.height
    return Math.max(root.gap, Math.min(root.height - popup.height - root.gap, center - popup.height / 2))
  }

  Item {
    id: anchoredSurface

    visible: root.contentShown && !!root.anchoredView
    width: visible ? Math.max(0, Math.min(root.anchoredView.implicitWidth,
      (root.vertical ? root.popupRoom : root.width - root.gap) - root.gap)) : 0
    height: visible ? Math.max(0, Math.min(root.anchoredView.implicitHeight,
      (root.vertical ? root.height : root.horizontalPopupRoom) - root.gap * 2)) : 0
    x: root.popupX(root.anchoredSlot, anchoredSurface)
    y: root.popupY(root.anchoredSlot, anchoredSurface)
  }

  BorderSurface {
    id: menu

    objectName: "dockActionMenu"
    readonly property var item: root.menuItem
    readonly property bool hasEntry: !!item && !!root.dock && !!root.dock.entryFor(item)
    readonly property var appImage: root.dock && !hasEntry ? root.dock.appImages.launchableFor(item) : null
    readonly property bool running: !!item && item.windows.length > 0
    readonly property bool canForceQuit: !!item && root.forceQuitTargets.length > 0
    readonly property var topAction: root.extensionMenuSession && root.extensionActions.length ? root.extensionActions[0] : null
    readonly property bool wideMenu: running || !!root.extensionMenuSession
    // Let window and browse labels use more width than short action lists.
    readonly property int browseMenuWidth: 320
    readonly property int extensionMenuWidth: 218
    readonly property int appMenuWidth: running ? 260 : 140
    readonly property real heightLimit: Math.max(0, root.vertical ? root.height - root.gap * 2
      : Math.min(root.horizontalPopupRoom, wideMenu ? root.browsePopupRoom : root.popupRoom) - root.gap)
    readonly property real browseRowsHeight: topActionRow.height + browseViewport.count * Style.spacing.popupRowHeight
    readonly property bool browseOverflow: !!root.extensionMenuSession
      && browseRowsHeight + contentTopInset + contentBottomInset > heightLimit
    // Keep both bands reserved while scrolling so the list never shifts at an end.
    readonly property int hintBand: browseOverflow ? root.scrollHintSize : 0
    readonly property real rowsHeight: root.extensionMenuSession
      ? browseRowsHeight + hintBand * 2 : menuColumn.implicitHeight

    visible: root.contentShown && root.actionMenuOpen
    width: Math.min(Style.space(root.extensionMenuSession ? browseMenuWidth : root.menuExtensionId ? extensionMenuWidth : appMenuWidth) + padding * 2,
      (root.vertical ? root.popupRoom : root.width - root.gap) - root.gap)
    height: Math.min(rowsHeight + contentTopInset + contentBottomInset, heightLimit)
    x: root.popupX(root.menuSlot, menu)
    y: root.popupY(root.menuSlot, menu)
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
      onTriggered: if (menu.topAction) root.chooseExtensionAction(menu.topAction.id)
    }

    ListView {
      id: browseViewport

      visible: !!root.extensionMenuSession
      x: menu.contentLeftInset
      y: menu.contentTopInset + topActionRow.height + menu.hintBand
      width: topActionRow.width
      height: Math.max(0, menu.height - y - menu.contentBottomInset - menu.hintBand)
      model: root.extensionMenuSession ? root.extensionActions.slice(1) : []
      boundsBehavior: Flickable.StopAtBounds
      clip: true
      delegate: MenuRow {
        required property var modelData

        width: browseViewport.width
        text: modelData.text
        iconName: modelData.iconName || ""
        enabled: modelData.enabled !== false
        closeOnTrigger: false
        onTriggered: root.chooseExtensionAction(modelData.id)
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

      visible: !root.extensionMenuSession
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

            text: modelData.toplevel?.title?.trim() || root.dock.nameFor(menu.item)
            closeOnTrigger: false
            onTriggered: root.activateMenuWindow(modelData)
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

            visible: root.settingsMenu
            text: modelData[1]
            checked: root.position === modelData[0]
            onTriggered: root.dock.preferences.setPosition(modelData[0])
          }
        }

        MenuRow {
          visible: root.settingsMenu
          text: Commons.I18n.t("dock.autoHide", qsTr("Auto-hide Dock"))
          checked: root.dock?.preferences.autohide ?? false
          onTriggered: root.dock.preferences.setAutohide(!root.dock.preferences.autohide)
        }

        MenuRow {
          visible: root.settingsMenu && !!root.dock
          text: root.dock ? root.dock.settingsPanel.label : ""
          onTriggered: root.dock.settingsPanel.open(root.screen)
        }

        MenuRow {
          visible: menu.hasEntry && menu.running
          text: Commons.I18n.t("dock.newWindow")
          onTriggered: root.dock.launch(menu.item)
        }

        MenuRow {
          visible: menu.hasEntry
          text: menu.item && menu.item.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
          onTriggered: root.dock.setPinned(menu.item.key, !menu.item.pinned)
        }

        MenuRow {
          objectName: "createAppImageLauncher"
          visible: !!menu.appImage
          text: qsTr("Create Launcher…")
          onTriggered: root.dock.appImages.ask(root.screen, menu.appImage.pid, menu.item.key,
            root.dock.iconFor(menu.item))
        }

        MenuRow {
          objectName: "showAppLauncher"
          visible: menu.hasEntry && !!root.launcherUri
          text: qsTr("Show Launcher")
          onTriggered: root.dock.showLauncher(root.launcherUri)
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
            onTriggered: root.dock.quit(menu.item)
          }

          Button {
            id: forceQuitButton

            anchors.right: parent.right
            width: Math.min(height, parent.width)
            height: parent.height
            visible: menu.canForceQuit
            iconText: "󰍃"
            tooltipText: root.dock?.forceQuit.label ?? ""
            Accessible.role: Accessible.Button
            Accessible.name: tooltipText
            foreground: Commons.Color.popups.text
            borderSpec: Border.none()
            onClicked: {
              var request = { key: menu.item.key, name: root.dock.nameFor(menu.item), targets: root.forceQuitTargets }
              root.close()
              root.dock.forceQuit.ask(root.screen, request)
            }
          }
        }

        Repeater {
          model: root.extensionMenuSession ? [] : root.extensionActions

          delegate: MenuRow {
            required property var modelData

            text: modelData.text
            enabled: modelData.enabled !== false
            closeOnTrigger: false
            onTriggered: root.chooseExtensionAction(modelData.id)
          }
        }

        MenuRow {
          visible: menu.hasEntry && !menu.running
          text: Commons.I18n.t("dock.open")
          onTriggered: root.dock.launch(menu.item)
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

    width: root.scrollHintSize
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
        if (closeOnTrigger) root.close()
      }
    }
  }
}
