pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import qs.Commons as Commons

Item {
  id: root

  required property var icon

  readonly property url wallpaperUrl: icon.wallpaperUrl
  readonly property int wallpaperRevision: icon.wallpaperRevision
  property url activeSource: wallpaperUrl
  readonly property bool hasPreview: preview.status === Image.Ready
  readonly property int decodeSize: Math.max(1, Math.min(256,
    Math.ceil(Math.max(paper.width, paper.height) * Screen.devicePixelRatio)))

  onWallpaperUrlChanged: activeSource = wallpaperUrl
  onWallpaperRevisionChanged: {
    // The wallpaper may have been overwritten at the same path.
    var expected = String(wallpaperUrl)
    if (!expected || String(activeSource) !== expected) return
    activeSource = ""
    Qt.callLater(function() {
      if (String(root.wallpaperUrl) === expected) root.activeSource = root.wallpaperUrl
    })
  }

  // Match the printable face of the bundled roll. Its lower edge sits under the curl.
  ClippingRectangle {
    id: paper

    x: root.width * 0.003
    y: root.height * 0.02
    width: root.width * 0.97
    height: root.height * 0.90
    topLeftRadius: width * 0.12
    topRightRadius: topLeftRadius
    color: Commons.Color.background
    visible: root.hasPreview

    Image {
      id: preview

      objectName: "wallpaperIconPreview"
      anchors.fill: parent
      source: root.activeSource
      sourceSize: Qt.size(root.decodeSize, root.decodeSize)
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
    }
  }

  Image {
    objectName: "wallpaperIconArtwork"
    anchors.bottom: parent.bottom
    width: root.width
    height: root.hasPreview ? root.height * 0.20 : root.height
    source: root.hasPreview ? Qt.resolvedUrl("icons/paper-curl.svg") : root.icon.iconSource
    mipmap: true
  }
}
