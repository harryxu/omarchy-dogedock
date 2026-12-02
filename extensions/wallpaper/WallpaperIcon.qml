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
  readonly property int sampleSize: 144
  property var artworkBounds
  readonly property var placement: {
    if (!artworkBounds || width <= 0 || height <= 0) return null
    var scale = Math.min(width, height) / Math.max(artworkBounds.width, artworkBounds.height)
    return {
      size: sampleSize * scale,
      x: width / 2 - (artworkBounds.x + artworkBounds.width / 2) * scale,
      y: height / 2 - (artworkBounds.y + artworkBounds.height / 2) * scale,
      artworkWidth: artworkBounds.width * scale,
      artworkHeight: artworkBounds.height * scale
    }
  }
  readonly property real artworkWidth: placement ? placement.artworkWidth : width
  readonly property real artworkHeight: placement ? placement.artworkHeight : height
  readonly property int decodeSize: Math.max(64, Math.min(256,
    Math.ceil(Math.max(frame.width, frame.height) * (Screen.devicePixelRatio || 1))))

  onFallbackIconSourceChanged: artworkBounds = undefined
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
    id: baseIcon

    objectName: "wallpaperIconBase"
    x: root.placement ? root.placement.x : 0
    y: root.placement ? root.placement.y : 0
    width: root.placement ? root.placement.size : root.width
    height: width
    source: root.fallbackIconSource
    sourceSize: Qt.size(root.sampleSize, root.sampleSize)
    fillMode: Image.PreserveAspectFit
    asynchronous: true
    smooth: true
    mipmap: true
  }

  Loader {
    id: samplerLoader

    active: root.artworkBounds === undefined && baseIcon.status === Image.Ready
      && root.width > 0 && root.height > 0 && root.visible
      && !!root.Window.window && root.Window.window.visible

    sourceComponent: Canvas {
      id: sampler

      readonly property string sourceKey: String(root.fallbackIconSource)
      property var request: null

      width: root.sampleSize
      height: root.sampleSize
      canvasSize: Qt.size(width, height)
      opacity: 0
      renderTarget: Canvas.Image
      contextType: "2d"

      onAvailableChanged: if (available) Qt.callLater(measure)
      onImageLoaded: requestPaint()
      onSourceKeyChanged: {
        if (request && request.result) unloadImage(request.result.url)
        request = null
        Qt.callLater(measure)
      }

      function measure() {
        if (!available || request || !samplerLoader.active) return
        var pending = { result: null }
        request = pending
        if (!baseIcon.grabToImage(function(result) {
          if (!sampler || sampler.request !== pending) return
          pending.result = result
          sampler.loadImage(result.url)
          sampler.requestPaint()
        }, Qt.size(width, height))) request = null
      }

      onPaint: {
        if (!request || !request.result || !isImageLoaded(request.result.url)) return
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        ctx.drawImage(request.result.url, 0, 0, width, height)
        var data = ctx.getImageData(0, 0, width, height).data
        unloadImage(request.result.url)
        request = null
        var left = width, top = height, right = -1, bottom = -1
        for (var y = 0; y < height; y++) {
          for (var x = 0; x < width; x++) {
            if (data[(y * width + x) * 4 + 3] < 32) continue
            left = Math.min(left, x)
            top = Math.min(top, y)
            right = Math.max(right, x)
            bottom = Math.max(bottom, y)
          }
        }
        if (sourceKey === String(root.fallbackIconSource)) {
          root.artworkBounds = right < left
            ? null
            : { x: left, y: top, width: right - left + 1, height: bottom - top + 1 }
        }
      }
    }
  }

  Item {
    id: frame

    anchors.centerIn: parent
    width: Math.max(1, Math.round(root.artworkWidth * 0.72))
    height: Math.max(1, Math.round(root.artworkHeight * 0.72))

    Rectangle {
      id: previewMask

      anchors.fill: parent
      radius: Math.max(3, Math.round(Math.min(width, height) * 0.16))
      visible: false
      layer.enabled: true
      layer.smooth: true
    }

    Rectangle {
      anchors.fill: parent
      visible: root.hasPreview
      radius: previewMask.radius
      color: Util.alpha(Commons.Color.background, 0.75)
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
      border.color: Util.alpha(Commons.Color.foreground, 0.35)
    }
  }
}
