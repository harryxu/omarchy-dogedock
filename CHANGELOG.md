# Changelog

## Unreleased

## v0.7.0

- Refresh unmodified AppImage launchers when an update changes the window class so app switchers can still find the icon.
- Improve detection of AppImages that keep running after their original launcher exits.
- Release the Trash confirmation window as soon as you dismiss it.

[Compare v0.6.7 and v0.7.0](https://github.com/harryxu/omarchy-dogedock/compare/v0.6.7...v0.7.0)

## v0.6.7

- Prevent file managers opened from the Dock’s Trash menu from filling temporary storage with logs.

[Compare v0.6.6 and v0.6.7](https://github.com/harryxu/omarchy-dogedock/compare/v0.6.6...v0.6.7)

## v0.6.6

- Open Dock settings at their preferred size, including in floating workspaces.
- Show sharper Folders and Trash icons and fix the black background on the empty Trash icon.
- Open Folio's Trash view from the Dock.
- Select the launcher file in Folio when using **Show Launcher**.
- Fix opening pinned folders and their contents from the Dock when the file manager stays running.

[Compare v0.6.5 and v0.6.6](https://github.com/harryxu/omarchy-dogedock/compare/v0.6.5...v0.6.6)

## v0.6.5

- Launch an app from **Open** at the bottom of its Dock menu when it has no open windows.
- Name newly created AppImage launcher files after the app.
- Restore Dock loading and edge reveal on Omarchy 4.6 and support its Dock visibility settings.

[Compare v0.6.4 and v0.6.5](https://github.com/harryxu/omarchy-dogedock/compare/v0.6.4...v0.6.5)

## v0.6.4

- Set up Modifier Keys from its settings page with a load line you add to `hyprland.lua` once.

[Compare v0.6.3 and v0.6.4](https://github.com/harryxu/omarchy-dogedock/compare/v0.6.3...v0.6.4)

## v0.6.3

- Preserve concurrent edits to `hyprland.lua` when saving or rolling back Modifier Keys mappings.

[Compare v0.6.2 and v0.6.3](https://github.com/harryxu/omarchy-dogedock/compare/v0.6.2...v0.6.3)

## v0.6.2

- Require a desktop entry ID or declared startup class match for Force Quit.

[Compare v0.6.1 and v0.6.2](https://github.com/harryxu/omarchy-dogedock/compare/v0.6.1...v0.6.2)

## v0.6.1

- Use a fixed generic theme icon for windows without a desktop entry or an accepted AppImage thumbnail.

[Compare v0.6.0 and v0.6.1](https://github.com/harryxu/omarchy-dogedock/compare/v0.6.0...v0.6.1)

## v0.6.0

- Select a user-installed desktop launcher in the file manager with **Show Launcher** in the app’s Dock menu.
- Create a launcher from a running AppImage's Dock menu, then use **Keep in Dock** to pin it.
- Show directly launched AppImages in the Dock even without an installed desktop entry. Display supported bundled PNG icons as size-limited thumbnails and use a generic icon when a thumbnail is unavailable.
- Show the current wallpaper on a paper-roll Dock icon, or turn off the preview to use a fixed terracotta photo icon.
- Switch to the previous or next wallpaper from the Wallpaper Dock menu in directory rotation mode.

[Compare v0.5.0 and v0.6.0](https://github.com/harryxu/omarchy-dogedock/compare/v0.5.0...v0.6.0)

## v0.5.0

- Add external extensions with the plus button beside the Extensions heading. Hover over it for installation guidance.
- Open the extension development documentation with the document icon beside the plus button.
- Configure Omarchy Super Switcher's background, outline thickness, workspace previews, and shortcut modifiers from an optional DogeDock settings page.
- Configure keyboard modifier key remapping from an optional Modifier Keys settings extension, showing modifier labels for the selected keyboard.
- Adjust the Dock outline thickness from 0 to 5 pixels in General settings.
- Match Super Switcher's light and dark panel colors and update the Dock tint and outline live as transparency changes.
- Keep explicit Dock blur working with every Omarchy menu bar style. Follow system uses ordinary translucency when compositor blur or system animations are off.
- Keep Super Switcher blurred when the Dock automatically hides after the switcher opens.
- Force-quit a running app from its Dock context menu.
- Skip future Trash confirmations from the confirmation dialog and turn them back on from the Trash settings page.

[Compare v0.3.0 and v0.5.0](https://github.com/harryxu/omarchy-dogedock/compare/v0.3.0...v0.5.0)

## v0.3.0

- Clicking an app icon brings forward its most recently focused window, even after switching windows outside the Dock.
- Improve Dock icon matching for Wayland windows without an app ID.
- Keep the Dock inset from the screen edge when its size changes.
- Adjust Dock background transparency with a live slider in General settings.
- Choose a translucent or blurred Dock background, or follow the system animation setting.
- Choose square or rounded Dock corners in General settings.
- Match the Dock background and outline to light and dark themes, with blur that follows the rounded corners.
- Dock settings fit narrow screens, and extension rows can be toggled with the keyboard.
- Enable Wallpaper to set a single image or rotate through the images in a directory.
- The optional Wallpaper Dock icon opens a menu for changing the source, choosing the rotation order, and saving a copy of the current wallpaper.
- Enabled extensions can provide their own settings page with a sidebar entry and a Settings button in the extension list.
- Trash opens a compact confirmation window when emptying the Trash. Extensions that used the old `confirmation` menu field must provide their own dialog.

[Compare v0.2.0 and v0.3.0](https://github.com/harryxu/omarchy-dogedock/compare/v0.2.0...v0.3.0)

## v0.2.0

- Right-click a running app to list its open windows and bring a selected window to the front.
- The translucent Dock background blurs when Hyprland's `decoration.blur.enabled` is on.
- Drop local files and folders onto apps whose desktop entries accept file or URI arguments or declare D-Bus activation. The target app decides which items it can open.
- Drop files onto a pinned Folders extension icon to copy them into that directory. Existing items are preserved, and failures show a notification.
- Open the extension development guide directly from the Dock's Extensions settings.
- Updated the README and its Dock preview.

[Compare with the baseline](https://github.com/harryxu/omarchy-dogedock/compare/3c4c7af765bd4c1c2da9e904013bd395a5a07206...v0.2.0)
