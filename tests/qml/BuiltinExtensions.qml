import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons

ShellRoot {
  id: test

  readonly property string fixture: harness.fixture
  readonly property var dock: harness.dock
  readonly property var extensionWindow: harness.dockView
  readonly property var trash: dock.extensions.instanceFor("trash")
  readonly property var folders: dock.extensions.instanceFor("folders")
  readonly property var wallpaper: dock.extensions.instanceFor("wallpaper")
  readonly property var superSwitcher: dock.extensions.instanceFor("super-switcher")
  readonly property string firstFolder: fixture + "/First # folder % ready"
  readonly property string secondFolder: fixture + "/Second folder"
  readonly property string missingFolder: fixture + "/Unavailable <folder>"
  readonly property string wallpaperDirectory: fixture + "/Pictures # 100%"
  readonly property string firstImage: wallpaperDirectory + "/A # first.png"
  readonly property string secondImage: wallpaperDirectory + "/B % second.PNG"
  readonly property string thirdImage: wallpaperDirectory + "/C third.png"
  property string menuStepStart: ""
  readonly property string menuImage: fixture + "/Menu # image.png"
  readonly property string droppedImage: fixture + "/Drop # image.png"
  readonly property string menuDirectory: fixture + "/Menu # directory"

  onTrashChanged: if (trash) trash.confirmationSurfaceComponent = harness.overlaySurface

  FileView {
    id: hyprlandFixtureSettings

    path: Quickshell.env("XDG_CONFIG_HOME") + "/hypr/hyprland.lua"
    atomicWrites: true
    property bool saved: false

    onSaved: saved = true
  }

  FileView {
    id: installedPlugins
    path: test.fixture + "/installed-plugins.json"
    blockWrites: true
  }

  FileView {
    id: mimeDefaults
    path: Quickshell.env("XDG_CONFIG_HOME") + "/mimeapps.list"
    atomicWrites: true
    property bool saved: false

    onSaved: saved = true
  }

  FileView {
    id: switcherBackground
    path: Quickshell.env("XDG_CONFIG_HOME") + "/omarchy/super-switcher-background-mode"
    property string value: ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: value = text().trim()
  }

  FileView {
    id: switcherOutline
    path: Quickshell.env("XDG_CONFIG_HOME") + "/omarchy/super-switcher-border-width"
    property string value: ""
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: value = text().trim()
    onLoadFailed: value = ""
  }

  function expect(condition, message) { harness.expect(condition, message) }
  function findItem(item, matches) { return harness.findItem(item, matches) }
  function findControl(item, propertyName, value) { return harness.findControl(item, propertyName, value) }
  function findAction(item, accessibleName) { return harness.findAction(item, accessibleName) }
  function findNamedObject(item, name) { return harness.findNamedObject(item, name) }
  function visibleIds(loader) { return harness.visibleIds(loader) }
  function chooseDirectory(path) { harness.chooseDirectory(path) }

  function folderSlot(path) {
    return findItem(extensionWindow, function(item) { return item.iconKey && item.displayName === path })
  }

  function trashSlot() {
    return findItem(extensionWindow, function(item) { return item.iconKey && item.extensionId === "trash" })
  }

  function wallpaperSlot() {
    return findItem(extensionWindow, function(item) { return item.iconKey && item.extensionId === "wallpaper" })
  }

  function dropOnWallpaper(paths) {
    var slot = wallpaperSlot()
    expect(slot && slot.dropExtensionKey === slot.iconKey, "The Wallpaper icon should accept file drops")
    var area = findItem(extensionWindow, function(item) { return typeof item.filesDropped === "function" })
    area.filesDropped(slot, paths.map(Commons.Util.fileUrl))
  }

  function folderAction(text) {
    return extensionWindow.popup.anchoredView?.menuActions.find(function(action) { return action.text === text })
  }

  function browseControl(name) {
    return findNamedObject(extensionWindow, "extensionBrowse" + name)
  }

  function folderPaths() {
    var paths = []
    for (var i = 0; i < dock.extensions.model.count; i++) {
      var row = dock.extensions.model.get(i)
      if (row.extensionId === "folders") paths.push(dock.extensions.iconFor(row.iconKey).tooltip)
    }
    return paths.join("|")
  }

  TestHarness {
    id: harness

    suiteName: "DogeDock builtin extensions integration"

    checks: [
      { name: "open Extensions settings after Trash initializes", run: function() {
        if (!trash || trash.itemCount !== 0) return false
        if (!dock.settingsPanel.visible) {
          dock.settingsPanel.open(Quickshell.screens[0])
          return false
        }
        var button = findControl(dock.settingsPanel.contentItem, "text", "Extensions")
        expect(button, "Missing Extensions navigation button")
        button.clicked()
        return true
      }},
      { name: "disable Trash from the Extensions page", run: function() {
        var toggle = findControl(dock.settingsPanel.contentItem, "label", "Trash")
        if (!toggle) return false
        expect(toggle.checked, "The Trash switch should reflect the legacy enabled entry")
        toggle.clicked()
        return true
      }},
      { name: "enable Trash again from the Extensions page", run: function() {
        if (trash || dock.extensions.saving) return false
        var toggle = findControl(dock.settingsPanel.contentItem, "label", "Trash")
        expect(!toggle.checked && visibleIds(dock.extensions) === "", "Disabling should remove the Trash icon and clear the switch")
        toggle.clicked()
        return true
      }},
      { name: "offer Open and disable Empty Trash when there are no items", run: function() {
        if (!trash || !trash.confirmationSettingsReady || trash.itemCount !== 0 || trash.iconSetup.running
            || dock.extensions.saving) return false
        expect(trash.confirmEmpty, "Trash confirmation should be on by default")
        var key = dock.extensions.model.get(0).iconKey
        var icon = dock.extensions.iconFor(key)
        var slot = trashSlot()
        if (!slot) return false
        extensionWindow.popup.openExtensionMenu(slot)
        var open = findControl(extensionWindow.popup.anchoredView, "text", "Open")
        var empty = findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash…")
        expect(open.enabled, "Open should be available on empty Trash")
        expect(!empty.enabled, "Empty Trash should be disabled")
        expect(icon.iconName === "user-trash", "Empty Trash should have its empty icon")
        expect(!icon.iconSource || String(icon.iconSource).endsWith("/user-trash-256.png"),
          "Empty Trash should use a rendered PNG when the scalable icon is available")
        empty.clicked()
        expect(!trash.confirmation.visible, "Disabled Empty Trash should not show a confirmation")
        open.clicked()
        dock.extensions.invokeIcon(key, "dropFiles", [[
          "file:///example/keep%20spaces", "file:///example/failed", "file:///example/keep%20spaces"
        ]])
        return true
      }},
      { name: "open the compact Trash confirmation and cancel it", run: function() {
        if (!trash.canEmpty) return false
        expect(trash.icons[0].iconName === "user-trash-full", "Nonempty Trash should have its full icon")
        extensionWindow.popup.openExtensionMenu(trashSlot())
        var empty = findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash…")
        expect(empty.enabled, "Empty Trash should be enabled after the drop")
        empty.clicked()
        var confirmation = trash.confirmation
        expect(!extensionWindow.popup.anchoredView && confirmation.visible && confirmation.screen === extensionWindow.screen,
          "The extension should replace its menu with a dialog on the same screen")
        expect(confirmation.contentItem && confirmation.implicitHeight > 0, "The Trash dialog should render its card")
        expect(confirmation.implicitWidth < confirmation.screen.width && confirmation.implicitHeight < confirmation.screen.height,
          "The confirmation surface should be smaller than the screen")
        var toggle = findControl(confirmation.contentItem, "label", "Don't ask again")
        expect(toggle && !toggle.checked, "Don't ask again should start off")
        toggle.clicked()
        findControl(confirmation.contentItem, "text", "Cancel").clicked()
        expect(!confirmation.visible && !confirmation.contentItem && trash.canEmpty && trash.confirmEmpty && !trash.savingConfirmation,
          "Cancel should close the dialog without emptying Trash or saving the preference")
        return true
      }},
      { name: "empty Trash only after accepting the extension dialog", run: function() {
        expect(trash.canEmpty && trash.itemCount === 1, "Cancel should leave the item in the Trash")
        extensionWindow.popup.openExtensionMenu(trashSlot())
        findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash…").clicked()
        expect(trash.confirmation.visible, "Empty Trash should request confirmation again")
        expect(!findControl(trash.confirmation.contentItem, "label", "Don't ask again").checked,
          "Reopening the dialog should reset Don't ask again")
        findControl(trash.confirmation.contentItem, "text", "Empty Trash").clicked()
        expect(!trash.confirmation.visible && trash.confirmEmpty && !trash.savingConfirmation,
          "Confirming with the switch off should keep future confirmations enabled")
        return true
      }},
      { name: "refresh Trash state after emptying", run: function() {
        if (trash.itemCount !== 0) return false
        expect(dock.extensions.iconFor(dock.extensions.model.get(0).iconKey).iconName === "user-trash",
          "Emptying should restore the empty icon")
        dock.extensions.invokeIcon(dock.extensions.model.get(0).iconKey, "dropFiles", [["file:///example/skip-confirmation"]])
        return true
      }},
      { name: "save Don't ask again when accepting the Trash dialog", run: function() {
        if (!trash.canEmpty) return false
        extensionWindow.popup.openExtensionMenu(trashSlot())
        findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash…").clicked()
        var confirmation = trash.confirmation
        findControl(confirmation.contentItem, "label", "Don't ask again").clicked()
        findControl(confirmation.contentItem, "text", "Empty Trash").clicked()
        expect(!confirmation.visible && trash.operation.running, "Confirming should start the empty operation")
        return true
      }},
      { name: "reload the Trash extension after opting out of confirmation", run: function() {
        if (trash.savingConfirmation || trash.itemCount !== 0) return false
        expect(!trash.confirmEmpty, "Accepting with Don't ask again should turn off confirmation")
        dock.extensions.setEnabled("trash", false)
        return true
      }},
      { name: "enable the Trash extension again", run: function() {
        if (dock.extensions.saving || trash) return false
        dock.extensions.setEnabled("trash", true)
        return true
      }},
      { name: "restore the saved Trash preference", run: function() {
        if (!trash || !trash.confirmationSettingsReady || trash.itemCount !== 0) return false
        expect(!trash.confirmEmpty, "The saved preference should survive a reload")
        dock.extensions.invokeIcon(dock.extensions.model.get(0).iconKey, "dropFiles", [["file:///example/direct-empty"]])
        return true
      }},
      { name: "empty Trash directly after turning confirmation off", run: function() {
        if (!trash.canEmpty) return false
        extensionWindow.popup.openExtensionMenu(trashSlot())
        findControl(extensionWindow.popup.anchoredView, "text", "Empty Trash").clicked()
        expect(!extensionWindow.popup.anchoredView && !trash.confirmation.visible && trash.operation.running,
          "Empty Trash should start immediately when confirmation is off")
        return true
      }},
      { name: "refresh Trash state after emptying without confirmation", run: function() {
        if (trash.itemCount !== 0) return false
        dock.settingsPanel.open(extensionWindow.screen)
        var page = dock.settingsPanel.contentItem
        findAction(findControl(page, "label", "Trash"), "Settings for Trash").clicked()
        return true
      }},
      { name: "restore confirmation from the Trash settings page", run: function() {
        var toggle = findControl(dock.settingsPanel.contentItem, "label", "Confirm before emptying Trash")
        if (!toggle?.enabled) return false
        expect(!toggle.checked, "The settings switch should reflect Don't ask again")
        toggle.clicked()
        return true
      }},
      { name: "show confirmations again after re-enabling them", run: function() {
        if (trash.savingConfirmation) return false
        expect(trash.confirmEmpty, "The settings switch should turn confirmation back on")
        findControl(dock.settingsPanel.contentItem, "text", "Extensions").clicked()
        return true
      }},
      { name: "enable Folders from the Extensions list", run: function() {
        var toggle = findControl(dock.settingsPanel.contentItem, "label", "Folders")
        if (!toggle) return false
        expect(!toggle.checked, "Folders should be available as a built-in")
        toggle.clicked()
        return true
      }},
      { name: "show no icons for an empty Folders extension and add the first directory", run: function() {
        if (!folders || dock.extensions.saving) return false
        expect(visibleIds(dock.extensions) === "trash", "An empty directory list should have no icons")
        chooseDirectory(firstFolder)
        return true
      }},
      { name: "add a second directory with its own icon", run: function() {
        if (folderPaths() !== firstFolder || dock.extensions.saving) return false
        chooseDirectory(secondFolder)
        return true
      }},
      { name: "reject a repeated directory and reorder folder icons from the panel", run: function() {
        if (folderPaths() !== [firstFolder, secondFolder].join("|") || dock.extensions.saving) return false
        chooseDirectory(secondFolder)
        expect(!dock.extensions.saving, "Adding an already configured directory should not write settings")
        var down = findControl(dock.settingsPanel.contentItem, "text", "Down")
        expect(down && down.enabled, "The first directory should be movable down")
        down.clicked()
        return true
      }},
      { name: "route file drops to the folder represented by the icon", run: function() {
        if (folderPaths() !== [secondFolder, firstFolder].join("|") || dock.extensions.saving) return false
        var slot = folderSlot(firstFolder)
        expect(slot && slot.dropExtensionKey, "Folder icons should accept file drops")
        dock.extensions.invokeIcon(slot.dropExtensionKey, "dropFiles", [[
          Commons.Util.fileUrl(fixture + "/Folder alias/top-level.txt"),
          Commons.Util.fileUrl(fixture + "/top-level.txt"),
          Commons.Util.fileUrl(fixture + "/copy # 100%.txt"),
          Commons.Util.fileUrl(fixture + "/copy # 100%.txt")
        ]])
        return true
      }},
      { name: "show a folder menu with a top action, subdirectories and files", run: function() {
        if (folderPaths() !== [secondFolder, firstFolder].join("|") || dock.extensions.saving) return false
        extensionWindow.popup.activateExtension(folderSlot(firstFolder))
        expect(extensionWindow.popup.open, "Left click should open the folder menu")
        expect(!findNamedObject(extensionWindow, "dockActionMenu").visible,
          "An anchored view should not show the Dock action menu")
        expect(extensionWindow.popup.anchoredView.menuActions[0].text === "Open Current Folder", "Open Current Folder belongs at the top")
        extensionWindow.popup.activateExtension(folderSlot(firstFolder))
        expect(!extensionWindow.popup.open, "Clicking the same folder again should close its menu")
        extensionWindow.popup.activateExtension(folderSlot(firstFolder))
        expect(extensionWindow.popup.open, "Clicking again should reopen the folder menu")
        extensionWindow.popup.handleOutsideClick()
        expect(!extensionWindow.popup.open, "Folders should close its view when the host forwards an outside click")
        extensionWindow.popup.activateExtension(folderSlot(firstFolder))
        return true
      }},
      { name: "replace the menu contents when entering a subdirectory", run: function() {
        var nested = folderAction("Nested # folder")
        if (!nested) return false
        expect(!browseControl("ScrollUp").visible && !browseControl("ScrollDown").visible,
          "A short list should show neither scroll indicator")
        expect(folderAction("top-level.txt"), "The root file should be present")
        extensionWindow.popup.anchoredView.activateAction(nested.id)
        expect(extensionWindow.popup.open, "Entering a subdirectory should keep the menu open")
        return true
      }},
      { name: "open a file from the subdirectory menu", run: function() {
        var file = folderAction("notes %20.txt")
        if (!file) return false
        expect(!folderAction("top-level.txt"), "The submenu should replace the parent contents")
        extensionWindow.popup.anchoredView.activateAction(file.id)
        expect(!extensionWindow.popup.open, "Opening a file should close the menu")
        extensionWindow.popup.activateExtension(folderSlot(firstFolder))
        return true
      }},
      { name: "browse into the subdirectory again", run: function() {
        var nested = folderAction("Nested # folder")
        if (!nested) return false
        extensionWindow.popup.anchoredView.activateAction(nested.id)
        return true
      }},
      { name: "return to the parent folder in the same menu", run: function() {
        if (!folderAction("notes %20.txt")) return false
        extensionWindow.popup.anchoredView.activateAction(folderAction("Back").id)
        expect(extensionWindow.popup.open, "Back should keep the menu open")
        return true
      }},
      { name: "enter a child again from the restored parent contents", run: function() {
        var nested = folderAction("Nested # folder")
        if (!nested) return false
        expect(!folderAction("Back") && !folderAction("notes %20.txt"), "The root menu should restore just the root contents")
        extensionWindow.popup.anchoredView.activateAction(nested.id)
        return true
      }},
      { name: "open the current subdirectory and use the context menu to open the configured root", run: function() {
        if (!folderAction("notes %20.txt")) return false
        extensionWindow.popup.anchoredView.activateAction(extensionWindow.popup.anchoredView.menuActions[0].id)
        expect(!extensionWindow.popup.open, "Opening the current folder should close the menu")
        extensionWindow.popup.openExtensionMenu(folderSlot(firstFolder))
        expect(extensionWindow.popup.anchoredView.menuActions.length === 1 && extensionWindow.popup.anchoredView.menuActions[0].text === "Open",
          "The right-click menu should have one Open action")
        extensionWindow.popup.anchoredView.activateAction(extensionWindow.popup.anchoredView.menuActions[0].id)
        dock.extensions.setSetting("folders", "directories", [missingFolder, secondFolder, firstFolder])
        return true
      }},
      { name: "open the browser for an unavailable folder", run: function() {
        if (folderPaths() !== [missingFolder, secondFolder, firstFolder].join("|") || dock.extensions.saving) return false
        extensionWindow.popup.activateExtension(folderSlot(missingFolder))
        return true
      }},
      { name: "show a read error and preserve the unavailable folder until removed", run: function() {
        var error = folderAction("Could not read this folder.")
        if (!error) return false
        expect(error.enabled === false && extensionWindow.popup.anchoredView.menuActions[0].id === "open", "Keep Open visible during listing errors")
        extensionWindow.popup.openExtensionMenu(folderSlot(missingFolder))
        extensionWindow.popup.anchoredView.activateAction("open")
        var field = findItem(dock.settingsPanel.contentItem, function(item) { return item.field && item.field.key === "directories" && typeof item.removeItem === "function" })
        var remove = findControl(field, "text", "Remove")
        expect(remove, "The directory list should offer removal")
        remove.clicked()
        return true
      }},
      { name: "persist the remaining folders in display order", run: function() {
        if (dock.extensions.saving || folderPaths() !== [secondFolder, firstFolder].join("|")) return false
        dock.preferences.setPosition("bottom")
        return true
      }},
      { name: "open a long folder list on a horizontal dock", run: function() {
        if (extensionWindow.position !== "bottom") return false
        extensionWindow.popup.activateExtension(folderSlot(secondFolder))
        return true
      }},
      { name: "show more than six rows and hint when there is content below", run: function() {
        var viewport = browseControl("Viewport")
        if (viewport.count !== 60) return false
        expect(viewport.height > extensionWindow.popupRoom, "A long list should have more height than a standard menu")
        expect(!browseControl("ScrollUp").visible && browseControl("ScrollDown").visible,
          "Only the down indicator should appear at the top")
        var start = viewport.contentY
        browseControl("ScrollDown").scroll()
        expect(viewport.contentY > start, "The down control should move the list down")
        return true
      }},
      { name: "show both scroll indicators in the middle of the folder", run: function() {
        expect(browseControl("ScrollUp").visible && browseControl("ScrollDown").visible,
          "Both indicators should appear when there is content above and below")
        var viewport = browseControl("Viewport")
        var start = viewport.contentY
        browseControl("ScrollUp").scroll()
        expect(viewport.atYBeginning && viewport.contentY < start, "The up control should move back to the top")
        var down = browseControl("ScrollDown")
        var pointer = findItem(down, function(item) { return typeof item.pressAndHold === "function" })
        pointer.pressAndHold(null)
        return true
      }},
      { name: "repeat scrolling while an indicator is held", run: function() {
        var viewport = browseControl("Viewport")
        if (viewport.atYBeginning) return false
        var down = browseControl("ScrollDown")
        var pointer = findItem(down, function(item) { return typeof item.pressAndHold === "function" })
        pointer.released(null)
        expect(!down.held, "Releasing the indicator should stop the repeat timer")
        for (var i = 0; i < viewport.count; i++) browseControl("ScrollDown").scroll()
        return true
      }},
      { name: "show only the up indicator at the bottom of the folder", run: function() {
        expect(browseControl("ScrollUp").visible && !browseControl("ScrollDown").visible,
          "Only the up indicator should appear at the bottom")
        extensionWindow.popup.close()
        dock.preferences.setPosition("right")
        return true
      }},
      { name: "restore the original test dock position", run: function() {
        return extensionWindow.position === "right"
      }},
      { name: "switch the default file manager to Dolphin", run: function() {
        mimeDefaults.setText("[Default Applications]\ninode/directory=org.kde.dolphin.desktop;\n")
        return true
      }},
      { name: "open the current folder in a new Dolphin window", run: function() {
        if (!mimeDefaults.saved) return false
        extensionWindow.popup.activateExtension(folderSlot(firstFolder))
        extensionWindow.popup.anchoredView.activateAction("open")
        expect(!extensionWindow.popup.open, "Opening in Dolphin should close the folder menu")
        return true
      }},
      { name: "enable the built-in wallpaper extension from its disabled list row", run: function() {
        var content = dock.settingsPanel.contentItem
        var toggle = findControl(content, "label", "Wallpaper")
        expect(toggle && !toggle.checked && !wallpaper, "Wallpaper should be opt-in")
        expect(!findControl(content, "text", "Wallpaper"), "Disabled extensions should have no sidebar entry")
        var settings = findAction(toggle, "Settings for Wallpaper")
        expect(settings && !settings.enabled, "The list jump should be available when enabled")
        toggle.clicked()
        return true
      }},
      { name: "enable the wallpaper icon before choosing an image", run: function() {
        if (!wallpaper || !wallpaper.ready || dock.extensions.saving) return false
        var content = dock.settingsPanel.contentItem
        expect(findControl(content, "text", "Wallpaper"), "Enabled extensions should have a sidebar entry")
        var settings = findAction(findControl(content, "label", "Wallpaper"), "Settings for Wallpaper")
        settings.clicked()
        var page = findItem(content, function(item) { return item.wallpaper === wallpaper })
        expect(page, "The settings button should load a page bound to the running extension")
        var picker = findNamedObject(content, "wallpaperImagePicker")
        expect(picker && page.pathFromUrl(Commons.Util.fileUrl(secondImage)) === secondImage,
          "The picker should preserve special characters in a local path")
        var toggle = findNamedObject(content, "showDockIcon")
        expect(toggle && !toggle.checked && !wallpaperSlot(), "Wallpaper should default to no Dock icon")
        toggle.toggled()
        return true
      }},
      { name: "use the terracotta roll when no system wallpaper is available", run: function() {
        var slot = wallpaperSlot()
        if (wallpaper.busy || !slot) return false
        expect(String(slot.iconSource).endsWith("/icons/wallpaper.svg") && !slot.icon.iconComponent,
          "An empty wallpaper should use the bundled fixed icon")
        var toggle = findNamedObject(dock.settingsPanel.contentItem, "showWallpaperPreview")
        expect(toggle.visible && toggle.checked, "Preview should default to on")
        toggle.toggled()
        return true
      }},
      { name: "apply an image with the Dock preview turned off", run: function() {
        if (wallpaper.busy || wallpaper.config.showWallpaperPreview) return false
        var content = dock.settingsPanel.contentItem
        var page = findItem(content, function(item) { return item.wallpaper === wallpaper })
        page.image = secondImage
        findControl(content, "text", "Apply").clicked()
        return true
      }},
      { name: "switch from the fixed icon to the preview without reapplying the image", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === secondImage && !wallpaper.rotation.running, "Single mode should apply once")
        expect(!wallpaperSlot().icon.iconComponent, "The fixed icon should not load a wallpaper thumbnail")
        findNamedObject(dock.settingsPanel.contentItem, "showWallpaperPreview").toggled()
        return true
      }},
      { name: "open the same single-image menu with either mouse button", run: function() {
        var slot = wallpaperSlot()
        if (wallpaper.busy || !slot) return false
        var artwork = findNamedObject(slot, "wallpaperIconArtwork")
        var preview = findNamedObject(slot, "wallpaperIconPreview")
        if (wallpaper.currentWallpaperPath !== secondImage
          || !artwork || artwork.status !== Image.Ready
          || !preview || !preview.visible || preview.status !== Image.Ready) return false
        expect(wallpaper.pathFromUrl(preview.source) === secondImage,
          "The Dock icon preview should render the active system wallpaper")
        expect(preview.width >= extensionWindow.iconSize * 0.95 && preview.height >= extensionWindow.iconSize * 0.85
          && String(artwork.source).endsWith("/icons/paper-curl.svg") && artwork.height <= extensionWindow.iconSize * 0.21,
          "The wallpaper should fill the paper face above the rolled edge")
        extensionWindow.popup.activateExtension(slot)
        var left = extensionWindow.popup.anchoredView.menuActions.map(function(action) { return action.id }).join(",")
        extensionWindow.popup.close()
        extensionWindow.popup.openExtensionMenu(slot)
        var right = extensionWindow.popup.anchoredView.menuActions.map(function(action) { return action.id }).join(",")
        expect(left === "image,export,settings" && right === left, "Both clicks should open the same single-image menu")
        dock.settingsPanel.close()
        dock.settingsPanel.selectedKey = "general"
        extensionWindow.popup.anchoredView.activateAction("settings")
        expect(!extensionWindow.popup.anchoredView, "The menu Settings action should close the menu")
        return true
      }},
      { name: "open the Wallpaper settings from the menu", run: function() {
        if (!dock.settingsPanel.visible) return false
        expect(dock.settingsPanel.selectedKey === "extension:wallpaper",
          "The menu Settings action should open the Wallpaper page")
        extensionWindow.popup.openExtensionMenu(wallpaperSlot())
        extensionWindow.popup.anchoredView.activateAction("image")
        var picker = findNamedObject(extensionWindow.popup.anchoredView, "wallpaperMenuImagePicker")
        expect(picker && picker.visible, "Change wallpaper should show the image picker")
        picker.selectedFile = Commons.Util.fileUrl(menuImage)
        picker.accepted()
        return true
      }},
      { name: "drop the first supported image onto the single wallpaper icon", run: function() {
        var slot = wallpaperSlot()
        var preview = slot ? findNamedObject(slot, "wallpaperIconPreview") : null
        if (wallpaper.busy || wallpaper.currentWallpaperPath !== menuImage
          || !preview || preview.status !== Image.Ready
          || wallpaper.pathFromUrl(preview.source) !== menuImage) return false
        expect(wallpaper.lastPath === menuImage, "The Dock picker should apply the selected image")
        dropOnWallpaper([wallpaperDirectory + "/0 fake.png", droppedImage, firstImage])
        return true
      }},
      { name: "open Wallpaper from the sidebar and start rotation with the first image", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === droppedImage && wallpaper.config.image === droppedImage && !wallpaper.rotation.running,
          "The first supported dropped file should become the saved single image")
        var content = dock.settingsPanel.contentItem
        findControl(content, "text", "Extensions").clicked()
        expect(!findNamedObject(content, "wallpaperImagePicker"), "Leaving a page should unload its view")
        findControl(content, "text", "Wallpaper").clicked()
        var page = findItem(content, function(item) { return item.wallpaper === wallpaper })
        expect(page && page.image === droppedImage, "The settings page should show the saved single image")
        findControl(content, "text", "Directory rotation").clicked()
        page.directory = wallpaperDirectory
        expect(!findControl(content, "text", "Previous").enabled && !findControl(content, "text", "Next").enabled,
          "Navigation should wait until the selected directory is applied")
        findControl(content, "text", "Apply").clicked()
        return true
      }},
      { name: "step backward from the first image and pause the timer during the switch", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === firstImage && wallpaper.rotation.running, "Directory mode should apply the first image and start the timer")
        var previous = findControl(dock.settingsPanel.contentItem, "text", "Previous")
        expect(previous.enabled, "Previous should be available for the applied directory")
        previous.clicked()
        expect(wallpaper.busy && !wallpaper.rotation.running, "A manual switch should stop the pending countdown")
        return true
      }},
      { name: "step forward from the last image after the timer restarts", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === thirdImage && wallpaper.rotation.running, "Previous should wrap to the last image and restart the timer")
        findControl(dock.settingsPanel.contentItem, "text", "Next").clicked()
        expect(wallpaper.busy && !wallpaper.rotation.running, "Next should also stop the pending countdown")
        return true
      }},
      { name: "rotate while the settings window is closed", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === firstImage && wallpaper.rotation.running, "Next should wrap to the first image and restart the timer")
        dock.settingsPanel.close()
        expect(!findNamedObject(dock.settingsPanel.contentItem, "wallpaperDirectoryPicker"), "Closing settings should unload the view")
        wallpaper.rotation.triggered()
        return true
      }},
      { name: "disable rotation and return to the Extensions page", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === secondImage, "The next timer tick should use the next image")
        dock.settingsPanel.open(Quickshell.screens[0])
        dock.extensions.setEnabled("wallpaper", false)
        return true
      }},
      { name: "remove the disabled extension's page and sidebar item", run: function() {
        if (wallpaper || dock.extensions.saving) return false
        var content = dock.settingsPanel.contentItem
        expect(dock.settingsPanel.selectedKey === "extensions", "Disabling a selected extension should return to Extensions")
        expect(!findControl(content, "text", "Wallpaper") && !findNamedObject(content, "wallpaperDirectoryPicker"),
          "A disabled extension should have no mounted settings page")
        dock.extensions.setEnabled("wallpaper", true)
        return true
      }},
      { name: "resume the wallpaper timer from saved settings", run: function() {
        if (!wallpaper || !wallpaper.ready || dock.extensions.saving) return false
        expect(wallpaper.config.directory === wallpaperDirectory && wallpaper.rotation.running && !wallpaper.busy && !wallpaper.lastPath,
          "Restarting the extension should restore settings and wait for its interval")
        expect(wallpaperSlot(), "The Dock icon should be restored with the extension")
        var content = dock.settingsPanel.contentItem
        findControl(content, "text", "Wallpaper").clicked()
        var order = findNamedObject(content, "wallpaperRotationOrder")
        expect(order && order.value === "filename", "Rotation should default to filename order")
        order.changed("random")
        findControl(content, "text", "Apply").clicked()
        return true
      }},
      { name: "save random order without applying the unchanged directory", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.config.order === "random" && !wallpaper.lastPath && wallpaper.rotation.running,
          "Saving the order should keep the current wallpaper and resume the timer")
        wallpaper.rotation.triggered()
        return true
      }},
      { name: "use random order on a rotation tick", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === firstImage || wallpaper.lastPath === thirdImage, "A random tick should skip the current image")
        extensionWindow.popup.openExtensionMenu(wallpaperSlot())
        var menu = extensionWindow.popup.anchoredView
        expect(menu.menuActions.map(function(action) { return action.id }).join(",") === "previous,next,directory,open,filename,random,export,settings"
          && menu.menuActions[5].checked, "Directory mode should offer navigation and both orders, marking the current one")
        menu.activateAction("filename")
        return true
      }},
      { name: "switch to the next wallpaper from the Dock menu", run: function() {
        if (wallpaper.busy) return false
        menuStepStart = wallpaper.lastPath
        extensionWindow.popup.activateExtension(wallpaperSlot())
        var menu = extensionWindow.popup.anchoredView
        expect(menu.menuActions[0].enabled && menu.menuActions[1].enabled, "Previous and Next should be available for the applied directory")
        var navigation = findNamedObject(menu, "wallpaperMenuNavigation")
        var previousButton = findControl(navigation, "text", "Previous")
        var nextButton = findControl(navigation, "text", "Next")
        if (navigation) navigation.forceLayout()
        expect(navigation && navigation.visible && previousButton && nextButton
          && previousButton.iconText === "\uf053" && nextButton.iconText === "\uf054"
          && previousButton.y === nextButton.y && previousButton.x < nextButton.x
          && menu.listActions.length === menu.menuActions.length - 2,
          "Previous and Next should share one menu row with left and right arrows")
        nextButton.clicked()
        expect(wallpaper.busy && !wallpaper.rotation.running && extensionWindow.popup.anchoredView === menu,
          "Next should pause the countdown and keep the menu open")
        expect(!menu.menuActions[0].enabled && !menu.menuActions[1].enabled, "Navigation should wait for the current switch")
        return true
      }},
      { name: "switch back to the previous wallpaper from the Dock menu", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath && wallpaper.lastPath !== menuStepStart && wallpaper.rotation.running,
          "Next should apply a different image and restart the timer")
        extensionWindow.popup.anchoredView.activateAction("previous")
        return true
      }},
      { name: "close the menu after Dock navigation", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === menuStepStart && wallpaper.rotation.running, "Previous should return to the earlier image")
        extensionWindow.popup.anchoredView.dismiss()
        return true
      }},
      { name: "open the applied directory and pick a different directory from the Dock", run: function() {
        if (wallpaper.busy) return false
        var order = findNamedObject(dock.settingsPanel.contentItem, "wallpaperRotationOrder")
        expect(order.value === "filename" && wallpaper.rotation.running, "The menu order should synchronize to settings")
        extensionWindow.popup.activateExtension(wallpaperSlot())
        extensionWindow.popup.anchoredView.activateAction("open")
        extensionWindow.popup.activateExtension(wallpaperSlot())
        extensionWindow.popup.anchoredView.activateAction("directory")
        var picker = findNamedObject(extensionWindow.popup.anchoredView, "wallpaperMenuDirectoryPicker")
        expect(picker && picker.visible, "Change directory should show the folder picker")
        picker.selectedFolder = Commons.Util.fileUrl(menuDirectory)
        picker.accepted()
        return true
      }},
      { name: "start Save As for the current background", run: function() {
        if (wallpaper.busy || wallpaper.menuBusy) return false
        expect(wallpaper.lastPath === menuDirectory + "/Current.PNG", "The new directory should apply its first image")
        extensionWindow.popup.activateExtension(wallpaperSlot())
        extensionWindow.popup.anchoredView.activateAction("export")
        return true
      }},
      { name: "save the current wallpaper to the chosen file", run: function() {
        var picker = findNamedObject(extensionWindow.popup.anchoredView, "wallpaperMenuSavePicker")
        if (!picker.visible) return false
        expect(picker.sourcePath === wallpaper.lastPath && picker.defaultSuffix === "PNG", "Save As should use the actual wallpaper and suggest its extension")
        picker.selectedFile = Commons.Util.fileUrl(fixture + "/Saved # wallpaper.PNG")
        picker.accepted()
        return true
      }},
      { name: "drop images into the rotation directory without replacing the current wallpaper", run: function() {
        if (wallpaper.menuBusy) return false
        dropOnWallpaper([droppedImage, fixture + "/Duplicate/Current.PNG", wallpaperDirectory + "/0 fake.png"])
        return true
      }},
      { name: "hide the Dock icon while leaving wallpaper rotation active", run: function() {
        if (wallpaper.busy) return false
        expect(wallpaper.lastPath === menuDirectory + "/Current.PNG" && wallpaper.rotation.running,
          "Copying dropped images should leave the wallpaper and countdown active")
        expect(wallpaper.error.length > 0, "Invalid images and name collisions should be reported")
        findNamedObject(dock.settingsPanel.contentItem, "showWallpaperPreview").toggled()
        return true
      }},
      { name: "keep rotation active with the fixed icon and hide it", run: function() {
        if (wallpaper.busy || wallpaperSlot().icon.iconComponent) return false
        expect(wallpaper.rotation.running, "Turning off the preview should leave rotation active")
        findNamedObject(dock.settingsPanel.contentItem, "showDockIcon").toggled()
        return true
      }},
      { name: "remove the wallpaper extension after saving the hidden icon preference", run: function() {
        if (wallpaper.busy || wallpaperSlot()) return false
        expect(wallpaper.rotation.running && !wallpaper.config.showDockIcon, "Hiding the icon should leave rotation active")
        dock.extensions.setEnabled("wallpaper", false)
        return true
      }},
      { name: "enable Super Switcher as a built-in settings-only extension", run: function() {
        if (wallpaper || dock.extensions.saving) return false
        var content = dock.settingsPanel.contentItem
        var toggle = findControl(content, "label", "Super Switcher")
        expect(toggle && !toggle.checked && !superSwitcher, "Super Switcher should be opt-in")
        expect(!findControl(content, "text", "Super Switcher"), "The disabled extension should have no sidebar entry")
        toggle.clicked()
        return true
      }},
      { name: "open the Super Switcher page from the Extensions list", run: function() {
        if (!superSwitcher || dock.extensions.saving) return false
        var content = dock.settingsPanel.contentItem
        expect(findControl(content, "text", "Super Switcher"), "Enabling the extension should add a sidebar entry")
        expect(superSwitcher.icons.length === 0, "Super Switcher should publish no Dock icons")
        findAction(findControl(content, "label", "Super Switcher"), "Settings for Super Switcher").clicked()
        return true
      }},
      { name: "show only installation help when Super Switcher is absent", run: function() {
        var content = dock.settingsPanel.contentItem
        if (!findItem(content, function(item) { return item.text === "Super Switcher is not installed." })) return false
        expect(findItem(content, function(item) {
          return item.text === "omarchy plugin add https://github.com/harryxu/omarchy-super-switcher.git --enable"
        }), "The page should show Super Switcher's official installation command")
        expect(!findNamedObject(content, "super-switcher-background-mode"), "The page should omit settings when absent")
        expect(!findNamedObject(content, "super-switcher-border-width"), "The page should omit outline settings when absent")
        expect(findNamedObject(content, "super-switcher-project-link")?.visible,
          "The installation help should link to the Super Switcher project")
        dock.settingsPanel.selectedKey = "extensions"
        installedPlugins.setText("Invalid response")
        dock.settingsPanel.selectedKey = "extension:super-switcher"
        return true
      }},
      { name: "retry a failed installation check", run: function() {
        var retry = findControl(dock.settingsPanel.contentItem, "text", "Retry")
        if (!retry || !retry.visible) return false
        installedPlugins.setText(JSON.stringify([{ id: "harryxu.super-switcher", enabled: false }]))
        retry.clicked()
        return true
      }},
      { name: "edit all settings with Super Switcher installed but disabled", run: function() {
        var content = dock.settingsPanel.contentItem
        var background = findNamedObject(content, "super-switcher-background-mode")
        var outline = findNamedObject(content, "super-switcher-border-width")
        var preview = findNamedObject(content, "super-switcher-preview-mode")
        var modifiers = findNamedObject(content, "super-switcher-modifiers")
        if (!background?.enabled || !outline?.enabled || !preview?.enabled || !modifiers?.enabled) return false
        expect(findItem(content, function(item) { return item.visible && item.text?.startsWith("Super Switcher is disabled.") }),
          "The page should distinguish disabled and absent plugins")
        expect(background.value === "system" && preview.value === "static" && modifiers.value === "alt super",
          "Expected default background and preview plus the legacy modifier alias, got "
            + [background.value, preview.value, modifiers.value].join(", "))
        expect(outline.value === -1 && outline.widthText === "Default"
          && outline.minimum === -1 && outline.maximum === 6 && outline.integer && outline.tickCount === 8,
          "The outline setting should start at Default and offer the full pixel range")
        background.changed("translucent")
        outline.adjust(outline.step)
        preview.changed("live")
        modifiers.changed("super alt")
        return true
      }},
      { name: "confirm the file watcher sees a setting created by the extension", run: function() {
        if (switcherBackground.value !== "translucent" || switcherOutline.value !== "0") return false
        var content = dock.settingsPanel.contentItem
        if (findNamedObject(content, "super-switcher-preview-mode").value !== "live"
            || findNamedObject(content, "super-switcher-modifiers").value !== "super alt") return false
        dock.settingsPanel.close()
        installedPlugins.setText(JSON.stringify([{ id: "harryxu.super-switcher", enabled: true }]))
        dock.settingsPanel.open(Quickshell.screens[0])
        return true
      }},
      { name: "read the saved Super Switcher settings each time the page opens", run: function() {
        var content = dock.settingsPanel.contentItem
        var background = findNamedObject(content, "super-switcher-background-mode")
        var outline = findNamedObject(content, "super-switcher-border-width")
        var preview = findNamedObject(content, "super-switcher-preview-mode")
        var modifiers = findNamedObject(content, "super-switcher-modifiers")
        if (!background?.enabled || !outline?.enabled || !preview?.enabled || !modifiers?.enabled) return false
        expect(background.value === "translucent" && preview.value === "live" && modifiers.value === "super alt",
          "The installed extension should display its saved values")
        expect(outline.value === 0 && outline.widthText === "0 px", "A saved zero should reopen as zero instead of Default")
        expect(!findItem(content, function(item) { return item.visible && item.text?.startsWith("Super Switcher is disabled.") }),
          "An enabled Super Switcher should show its controls without the disabled message")
        expect(findNamedObject(content, "super-switcher-project-link")?.visible,
          "The settings page should link to the Super Switcher project")
        outline.dragging = true
        outline.liveValue = 6
        outline.moved(6)
        return true
      }},
      { name: "show the dragged outline width and save it on release", run: function() {
        var outline = findNamedObject(dock.settingsPanel.contentItem, "super-switcher-border-width")
        expect(outline.widthText === "6 px" && outline.value === 0 && switcherOutline.value === "0",
          "Dragging should update the readout and preserve the saved width until release")
        outline.dragging = false
        outline.released(6)
        return true
      }},
      { name: "save the maximum Super Switcher outline width and restore the default", run: function() {
        var outline = findNamedObject(dock.settingsPanel.contentItem, "super-switcher-border-width")
        if (switcherOutline.value !== "6" || !outline.enabled) return false
        expect(outline.value === 6 && outline.widthText === "6 px", "The outline slider should show the saved width")
        outline.released(outline.minimum)
        return true
      }},
      { name: "return to the automatic outline width after removing the override", run: function() {
        var outline = findNamedObject(dock.settingsPanel.contentItem, "super-switcher-border-width")
        if (switcherOutline.value || !outline.enabled) return false
        expect(outline.value === -1 && outline.widthText === "Default", "Resetting the width should select Default")
        dock.extensions.setEnabled("super-switcher", false)
        return true
      }},
      { name: "enable Modifier Keys as a built-in settings-only extension", run: function() {
        if (superSwitcher || dock.extensions.saving) return false
        var content = dock.settingsPanel.contentItem
        var toggle = findControl(content, "label", "Modifier Keys")
        expect(toggle && !toggle.checked && !dock.extensions.instanceFor("modifier-keys"),
          "Modifier Keys should be opt-in")
        expect(!findControl(content, "text", "Modifier Keys"), "The disabled extension should have no sidebar entry")
        toggle.clicked()
        return true
      }},
      { name: "open Modifier Keys from the Extensions list", run: function() {
        var extension = dock.extensions.instanceFor("modifier-keys")
        if (!extension || dock.extensions.saving) return false
        expect(extension.icons.length === 0 && !visibleIds(dock.extensions).includes("modifier-keys"),
          "Modifier Keys should publish no Dock icons")
        var content = dock.settingsPanel.contentItem
        findAction(findControl(content, "label", "Modifier Keys"), "Settings for Modifier Keys").clicked()
        return true
      }},
      { name: "show each keyboard's key labels and keep drafts separate before Hyprland setup", run: function() {
        var extension = dock.extensions.instanceFor("modifier-keys")
        if (extension.operation || extension.keyboards.length !== 2) return false
        var content = dock.settingsPanel.contentItem
        var picker = findItem(content, item => item.label === "Keyboard" && typeof item.changed === "function")
        var caps = findItem(content, item => item.label === "Caps Lock" && typeof item.changed === "function")
        var refresh = findAction(content, "Refresh keyboards")
        expect(refresh && picker.height > 0 && refresh.height === picker.height,
          "The refresh button should match the keyboard selector height")
        expect(picker.value === "first-keyboard" && caps.value === "caps", "The first keyboard should start at its default")
        expect(findItem(content, item => item.label === "Option") && findItem(content, item => item.label === "Command"),
          "The Apple keyboard should show Option and Command")
        expect(caps.options.map(option => option.value).join(",") === "caps,control,alt,super",
          "Each modifier should have the four mapping choices")
        caps.changed("control")
        picker.changed("second-keyboard")
        expect(caps.value === "caps", "The second keyboard should keep its own settings")
        expect(findItem(content, item => item.label === "Alt") && findItem(content, item => item.label === "Win"),
          "The PC keyboard should show Alt and Win in the same session")
        picker.changed("first-keyboard")
        expect(caps.value === "control", "Returning to the first keyboard should retain its draft")
        var copy = findControl(content, "text", "Copy load line")
        expect(extension.setup?.path === hyprlandFixtureSettings.path && copy && copy.visible,
          "First use should show the path and offer to copy the load line")
        expect(!findControl(content, "text", "Apply").enabled, "Applying mappings should wait for Hyprland setup")
        hyprlandFixtureSettings.setText(hyprlandFixtureSettings.text() + extension.setup.line + "\n")
        return true
      }},
      { name: "refresh Modifier Keys after the user adds the load line", run: function() {
        if (!hyprlandFixtureSettings.saved) return false
        findAction(dock.settingsPanel.contentItem, "Refresh keyboards").clicked()
        return true
      }},
      { name: "apply the draft after Hyprland setup", run: function() {
        var extension = dock.extensions.instanceFor("modifier-keys")
        if (extension.operation || extension.setup) return false
        var content = dock.settingsPanel.contentItem
        var apply = findControl(content, "text", "Apply")
        var copy = findControl(content, "text", "Copy load line")
        expect(apply.enabled && (!copy || !copy.visible), "The completed setup should unlock the current draft")
        apply.clicked()
        return true
      }},
      { name: "reopen Modifier Keys and restore the saved mapping", run: function() {
        var extension = dock.extensions.instanceFor("modifier-keys")
        if (extension.operation || extension.keyboards[0].overrides.caps !== "control") return false
        var pageKey = dock.settingsPanel.selectedKey
        dock.settingsPanel.selectedKey = "extensions"
        dock.settingsPanel.selectedKey = pageKey
        return true
      }},
      { name: "apply restored defaults and disable the extension", run: function() {
        var extension = dock.extensions.instanceFor("modifier-keys")
        if (extension.operation) return false
        var content = dock.settingsPanel.contentItem
        var caps = findItem(content, item => item.label === "Caps Lock" && typeof item.changed === "function")
        expect(caps.value === "control", "Opening settings should reload the applied mapping")
        findControl(content, "text", "Restore Defaults").clicked()
        expect(caps.value === "caps", "Restore Defaults should stage the original mapping")
        findControl(content, "text", "Apply").clicked()
        return true
      }},
      { name: "unload Modifier Keys with its applied defaults intact", run: function() {
        var extension = dock.extensions.instanceFor("modifier-keys")
        if (extension.operation || extension.keyboards[0].overrides.caps !== undefined) return false
        dock.extensions.setEnabled("modifier-keys", false)
        return true
      }},
      { name: "select Folio as the fixture's default file manager", run: function() {
        if (dock.extensions.instanceFor("modifier-keys") || dock.extensions.saving) return false
        mimeDefaults.saved = false
        mimeDefaults.setText("[Default Applications]\ninode/directory=folio.desktop;\n")
        return true
      }},
      { name: "open the Trash menu's Open action in Folio", run: function() {
        if (!mimeDefaults.saved || !trashSlot() || trash.openTrash.running) return false
        extensionWindow.popup.openExtensionMenu(trashSlot())
        findControl(extensionWindow.popup.anchoredView, "text", "Open").clicked()
        expect(!extensionWindow.popup.anchoredView, "Open should dismiss the Trash menu")
        return true
      }},
      { name: "finish launching the default file manager", run: function() {
        return !trash.openTrash.running
      }}
    ]
  }
}
