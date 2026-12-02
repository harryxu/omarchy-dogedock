pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Window
import Quickshell
import qs.Commons
import qs.Commons as Commons

Item {
  id: root

  required property var icon

  readonly property url wallpaperUrl: icon && icon.wallpaperUrl ? icon.wallpaperUrl : ""
  readonly property int wallpaperRevision: icon && typeof icon.wallpaperRevision === "number" ? icon.wallpaperRevision : 0
  readonly property url fallbackIconSource: Quickshell.iconPath("preferences-desktop-wallpaper", true)
    || Quickshell.iconPath("application-x-executable", true)
  property url activeSource: wallpaperUrl
  readonly property bool hasPreview: String(activeSource) !== "" && preview.status === Image.Ready
  readonly property int inset: Math.max(2, Math.round(Math.min(width, height) * 0.06))
  readonly property int decodeSize: Math.max(64, Math.min(256,
    Math.ceil(Math.max(frame.width, frame.height) * (Screen.devicePixelRatio || 1))))

  onWallpaperUrlChanged: activeSource = wallpaperUrl
  onWallpaperRevisionChanged: {
    var expected = String(wallpaperUrl)
    if (!expected || String(activeSource) !== expected) return
    activeSource = ""
    Qt.callLater(function() {
      if (String(root.wallpaperUrl) === expected) root.activeSource = root.wallpaperUrl
    })
  }

  Image {
    id: fallback

    objectName: "wallpaperIconFallback"
    anchors.fill: parent
    visible: !root.hasPreview
    source: root.hasPreview ? "" : root.fallbackIconSource
    sourceSize: Qt.size(128, 128)
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    smooth: true
    mipmap: true
  }

  Item {
    id: frame

    anchors.fill: parent
    anchors.margins: root.inset

    Rectangle {
      id: previewMask

      anchors.fill: parent
      radius: Math.max(Style.cornerRadius, Math.round(Math.min(width, height) * 0.2))
      visible: false
      layer.enabled: true
      layer.smooth: true
    }

    Item {
      id: previewLayer

      anchors.fill: parent
      opacity: root.hasPreview ? 1 : 0
      layer.enabled: root.hasPreview
      layer.smooth: true
      layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: previewMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 0.02
      }

      Image {
        id: preview

        objectName: "wallpaperIconPreview"
        anchors.fill: parent
        source: root.activeSource
        sourceSize: Qt.size(root.decodeSize, root.decodeSize)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        smooth: true
        mipmap: true
      }
    }

    Rectangle {
      anchors.fill: parent
      visible: root.hasPreview
      color: "transparent"
      radius: previewMask.radius
      border.width: Math.max(1, Style.normalBorderWidth)
      border.color: Util.alpha(Commons.Color.foreground, 0.28)
    }
  }

  Rectangle {
    id: badge

    objectName: "wallpaperIconBadge"
    visible: root.hasPreview
    width: Math.max(14, Math.round(Math.min(root.width, root.height) * 0.42))
    height: width
    anchors.right: root.right
    anchors.bottom: root.bottom
    radius: Math.round(width * 0.28)
    color: Util.alpha(Commons.Color.background, 0.88)
    border.width: 1
    border.color: Util.alpha(Commons.Color.foreground, 0.25)

    Image {
      anchors.fill: parent
      anchors.margins: Math.max(2, Math.round(parent.width * 0.14))
      source: root.hasPreview ? root.fallbackIconSource : ""
      sourceSize: Qt.size(64, 64)
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
    }
  }
}
