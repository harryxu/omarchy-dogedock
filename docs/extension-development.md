# Develop a DogeDock extension

A Dock extension supplies icons with their own state and actions. Extensions can render their own icons with QML components. DogeDock handles icon placement, input, tooltips, and menus. It creates one instance of each enabled extension and shares it across all screens. The QML entry point supplies the current icons. The manifest can declare settings for the user to configure. External QML runs in the Omarchy Shell process with your user permissions. Enable extensions from directories you trust.

## Make a click counter

1. Create a directory for your extension, such as `/home/your-name/dock-extensions/click-counter`.
2. Save the following as `manifest.json` in that directory.

   ```json
   {
     "id": "com.example.click-counter",
     "entryPoint": "Counter.qml"
   }
   ```

3. Save this code as `Counter.qml` next to the manifest.

   ```qml
   import QtQml

   QtObject {
     id: counter

     property int clicks: 0
     readonly property var icons: [{
       id: "counter",
       iconName: clicks > 0 ? "dialog-information" : "help-about",
       tooltip: "Clicks: " + clicks,
       menuActions: [{ id: "reset", text: "Reset", enabled: clicks > 0 }]
     }]

     function activate(iconId) {
       counter.clicks++
     }

     function triggerAction(iconId, actionId) {
       if (actionId === "reset") counter.clicks = 0
     }
   }
   ```

4. With DogeDock enabled, open **Settings → Extensions**, click **+** beside the page heading, and select your extension directory. DogeDock validates `manifest.json` and the QML entry point, saves the directory, and enables the extension. Duplicate directories and IDs are rejected. The directory remains in place; keep it available for future Shell sessions.

5. Click the new icon and hover to check the count. Right-click it and choose **Reset**. Reorder the entries in the array and check that the count survives.

Add, remove, reorder, and toggle entries while the Shell is running. An object uses either `id` for a built-in or `path` for an external extension. `enabled` is a boolean and defaults to `true`. A plain ID or absolute path string also enables its extension. You can also add absolute directory paths manually to the `extensions` array in `$XDG_CONFIG_HOME/harryxu.dogedock/settings.json` (by default `~/.config/harryxu.dogedock/settings.json`). Configured extensions appear under **Settings → Extensions**, where you can enable them and edit any settings they declare. **Remove** unloads an external extension and removes its configuration, including saved settings, without deleting its directory. Built-in extensions cannot be removed. After editing your manifest or QML, run `omarchy restart shell` to reload the source. For errors, check the Extensions page and use `quickshell log -f` to look for `DogeDock extension` followed by your path or ID.

## Manifest

| Field | Type | Rules |
| --- | --- | --- |
| `id` | String | Choose a unique ID such as `com.example.click-counter`. Start with a letter or digit. Subsequent characters can also include `.`, `_`, and `-`. Built-in IDs such as `trash`, `folders`, and `wallpaper` are reserved. |
| `name` | String | Optional display name for an external extension in the settings panel. Defaults to the ID. |
| `entryPoint` | String | Path to a `.qml` file relative to `manifest.json`. The filename starts with an ASCII letter and can contain letters, digits, and underscores before `.qml`. Directory names can contain spaces and other filesystem characters. |
| `settings` | Array | Optional ordered list of settings field declarations. |
| `settingsPanel` | Boolean | Set to `true` to supply an extension settings page. Defaults to `false`. |

DogeDock uses the first enabled extension with a valid manifest in configuration order if two external extensions declare the same ID. Use a new ID when distributing a different extension. A built-in uses the same manifest and QML interface. The [Trash extension](../extensions/trash/Trash.qml) shows how a single icon handles drops and background state updates.

## QML interface

Use a nonvisual root object such as `QtObject` with an `icons` array. Bind the array to your extension state or assign a new array when an icon changes. DogeDock displays zero or more icons in array order within the extension's group. Keep each icon ID stable across reorder and state changes so DogeDock can direct interactions to the same icon.

| Icon field | Behavior |
| --- | --- |
| `id` | A nonempty string unique within the extension. |
| `iconName` | A name from the current icon theme. DogeDock provides a generic fallback if the name cannot be resolved. |
| `iconSource` | A local `file:///` URL. It takes priority over `iconName`. Use `Qt.resolvedUrl("icons/ready.svg")` for an asset shipped with the extension. Provide `iconName`, `iconSource`, or `iconComponent`. |
| `iconComponent` | Optional QML `Component` that renders this icon. It takes priority over the image fields. See [Custom icon rendering](#custom-icon-rendering). |
| `tooltip` | Optional hover text. Defaults to the manifest ID. Set an empty string to hide it. |
| `menuActions` | Optional ordered array of action objects. |
| `acceptsFiles` | Set to `true` to accept local file and directory drops. Defaults to `false`. |

Define the callbacks your extension uses on the root object.

| Callback | Arguments |
| --- | --- |
| `iconClicked(iconId, button, anchor)` | Handles clicks on either button. `button` is `"left"` or `"right"`. See [Anchored views](#anchored-views). |
| `activate(iconId)` | The icon that was left-clicked. |
| `createMenu(iconId)` | Optionally create a menu on left click. Return `null` to use `activate(iconId)`. |
| `triggerAction(iconId, actionId)` | The icon and the selected, enabled menu action. |
| `dropFiles(iconId, uris)` | The icon accepting the drop and an array of local file URI strings. |

### Custom icon rendering

Provide `iconComponent` to draw an icon entirely inside your extension. The component must create an `Item` (for example, a `Rectangle`) with a writable `icon` property. Declaring it as `required property var icon` ensures that it receives the icon's data when created. Any extra fields in an icon entry are available to the component through this property.

```qml
property Component badge: Component {
  Rectangle {
    id: tile
    required property var icon
    color: "steelblue"
    Text {
      anchors.centerIn: parent
      text: tile.icon.caption
      textFormat: Text.PlainText
      color: "white"
      font.pixelSize: tile.height * 0.5
    }
  }
}
readonly property var icons: [{ id: "badge", iconComponent: badge, caption: "A", tooltip: "Alice" }]
```

DogeDock creates a separate visual for each icon on each screen. The extension's nonvisual instance remains shared. The host sets the visual's `width` and `height` to the current icon size and clips it to that area. Use those dimensions for your layout; leave the root's position and size to the host. Components retain access to the extension's QML creation context, including with `pragma ComponentBehavior: Bound`.

The `icon` property follows the current icon entry reactively. Updating or reordering icons preserves the visual when its ID and component stay the same. Changing the component replaces the visual. Removing an icon, disabling the extension, or destroying its Dock destroys the corresponding visual. Keep shared work on the nonvisual extension and view-specific resources on the visual.

The visual's host is disabled for input. DogeDock owns pointer handling, the arrow cursor, tooltips, menus, and file drops; use the root callbacks for actions and `anchor.show()` for interactive content. A component that fails to create a visual falls back to the image fields or the generic application icon. Existing extensions using `iconName` or `iconSource` need no changes.

### Anchored views

When an extension defines `iconClicked`, DogeDock delivers both buttons to it. The callback can perform an action directly or call `anchor.show(component, properties)` with a QML `Component` whose root is an `Item`. The item supplies its preferred size through `implicitWidth` and `implicitHeight`. DogeDock sets its actual dimensions to fit the available space, positions it beside the clicked icon, and includes it in the Dock's input region. The extension implements its own rendering, controls, and interaction rules.

`anchor.current` is the handle for a view already open at this icon on this screen, or `null`. `anchor.show()` replaces the open Dock popup and returns a handle with `item` and `close()`, or `null` if the view cannot be created. To handle outside clicks, pass `{ onOutsideClick: function(handle) { handle.close() } }` as the third argument. Each click gets its own anchor. Destroyed icons and screens invalidate their anchors. DogeDock destroys the mounted item when the view closes or loses its anchor. Keep temporary view state on the item and use `Component.onDestruction` to clean up extension-owned resources.

Extensions can also own standalone windows, including confirmation dialogs. The [Trash extension](../extensions/trash/Trash.qml) takes the screen from its anchored menu and opens a window sized to its confirmation card. It handles dismissal and runs the action after acceptance. Keep standalone windows on the extension instance so disabling the extension closes them.

Call `anchor.openSettings()` to close the Dock menu and open the extension’s settings page. This requires an active anchor and a declared settings panel.

The [Folders extension](../extensions/folders/Folders.qml) uses the button to choose between its browser and context menu, and closes the current view when its icon receives the same click again.

### Declare settings

When your manifest includes `settings`, declare `required property var settings` on the QML root. DogeDock supplies the resolved settings object at creation and replaces it after edits. Treat it as read-only. An empty manifest array supplies an empty settings object. Extensions without a settings declaration can omit the QML property.

Each field in the manifest's `settings` array has a unique `key`, a user-facing `label`, a `type`, and a valid `default`. Start keys with an ASCII letter and use letters, digits, underscores, or hyphens after that. Set `multiple: true` for a list. Lists use an array default. DogeDock renders the fields in manifest order when the extension is enabled and uses the standard settings controls.

| Type | Value |
| --- | --- |
| `string` | A text string. |
| `boolean` | `true` or `false`. |
| `number` | A finite JSON number. The editor accepts a decimal point and exponent notation. |
| `choice` | A string from `options`, an array of objects with unique nonempty string `value` keys and display `label` strings. |
| `directory` | An absolute local path string. A single directory can be empty. Directory lists use distinct paths and omit trailing slashes except for `/`. |

The saved values are stored by field key in the `settings` object of the corresponding `extensions` entry in DogeDock's `settings.json`. An omitted field uses the manifest default. Invalid saved values are marked in the panel and use the default at runtime. A list with both valid and invalid entries uses the valid entries in order. Disabling an extension preserves its settings.

### Supply a settings page

Set `"settingsPanel": true` in the manifest and expose a `readonly property Component settingsPanel` on the entry point. The component must create a Qt Quick `Item` with an implicit height. DogeDock sizes the item to the available width up to a theme-scaled maximum of 480 pixels, centers it in the content area, and provides vertical scrolling. The enabled extension appears in the Settings sidebar, and its row under **Extensions** has a **Settings** button that opens the same page. Extensions with a settings page use that page in place of inline fields. Any declared fields still supply their resolved values to the entry point.

The page retains access to the running extension's QML context. It is recreated when opened and destroyed when the user leaves the page or closes Settings. Keep background work on the extension instance, own persistence in the extension, and restore saved values when creating the page. Disabling or removing the extension unloads the instance. Removing an external extension clears its DogeDock configuration, and any files it saves independently remain under the extension's control.

See the [Wallpaper extension](../extensions/wallpaper/Wallpaper.qml) for a settings page and a background timer on an extension with an empty icon list.

### Example with a directory list

This manifest declares one list field. Configured paths become separate icons.

```json
{
  "id": "com.example.folder-links",
  "name": "Folder Links",
  "entryPoint": "FolderLinks.qml",
  "settings": [
    { "key": "directories", "label": "Directories", "type": "directory", "multiple": true, "default": [] }
  ]
}
```

```qml
import QtQml
import Quickshell
import qs.Commons

QtObject {
  required property var settings

  readonly property var icons: settings.directories.map(function(path) {
    return { id: path, iconName: "folder", tooltip: path }
  })

  function activate(iconId) {
    Quickshell.execDetached(["gio", "open", Util.fileUrl(iconId)])
  }
}
```

Add the extension's absolute path to the `extensions` array in DogeDock's `settings.json`, enable it in **Settings → Extensions**, and use **Add directory…** to select two directories. Each should appear immediately. Reorder them in the panel and check that each still opens its own directory. The built-in [Folders extension](../extensions/folders/Folders.qml) adds an interactive directory browser.

An entry with two saved directories looks like this inside `extensions`.

```json
{
  "path": "/home/your-name/dock-extensions/folder-links",
  "enabled": true,
  "settings": {
    "directories": ["/home/your-name/Downloads", "/home/your-name/Projects"]
  }
}
```

### Legacy menus and file drops

For extensions without `iconClicked`, right-click menus use the icon's `menuActions`. A left-click `createMenu(iconId)` can return a fresh nonvisual QML object with a reactive `menuActions` array and a `triggerAction(actionId)` callback. The first action stays visible above the scrolling rows. Return `true` to keep the menu open while changing its contents. DogeDock destroys the object on close. Scrolling actions can specify a theme `iconName`.

Each menu action needs a unique string `id` and a string `text`. `enabled` defaults to `true`. For actions that require confirmation, open a dialog in the extension and run the action when the user accepts it.

For file drops, DogeDock accepts URI transfer when the drag source offers `CopyAction`. The extension decides what to do with the items after receiving the URIs. Use argument arrays or a file API to pass URIs to your code. Report failures from your operation and keep Shell callbacks short. For long tasks, use a child `Process` or another asynchronous API. The instance and its child QML objects are destroyed when the extension is disabled, so keep work that belongs to the instance on those objects.

## Compatibility

DogeDock ignores the former manifest field `apiVersion`. Existing entry points that expose root-level `iconName` or `iconSource` without an `icons` property still display one icon and use `activate()`, `triggerAction(actionId)`, and `dropFiles(uris)`. To migrate, move the icon properties into one `icons` entry and add the icon ID argument to the callbacks.

Menu actions with the old `confirmation` field are skipped. To migrate, remove the field and have the extension open its own confirmation dialog before running the action.

If an older extension declares `required property var settings` and omits its manifest settings, remove the unused QML property or add `"settings": []` to the manifest to receive an empty object.

## Hello Extension example

[examples/helloext](../examples/helloext/) demonstrates multiple text settings, first-character Dock icons, and a closable anchored greeting. It is not installed automatically. Add its directory from the Extensions page to try it.
