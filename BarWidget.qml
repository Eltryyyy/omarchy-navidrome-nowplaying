import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Navidrome now playing. Polls the user's own Navidrome server through
// fetch.sh (Subsonic getNowPlaying), so it sees every device: phone, web,
// desktop. Left click opens the popup, middle click refreshes.
BarWidget {
  id: root
  moduleName: "ameona.navidrome"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string pluginDir: decodeURIComponent(String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "")).replace(/\/$/, "")
  readonly property string helperPath: pluginDir + "/fetch.sh"
  // Same cache folder fetch.sh uses; both follow XDG_CACHE_HOME.
  readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || ((Quickshell.env("HOME") || "") + "/.cache")).replace(/\/$/, "") + "/omarchy-navidrome"

  readonly property bool pollEnabled: setting("poll", true) === true
  readonly property int intervalSec: Math.max(5, Math.min(300, Number(setting("interval", 15)) || 15))
  readonly property bool onlyMe: setting("onlyMe", true) === true
  readonly property bool hideWhenIdle: setting("hideWhenIdle", true) === true
  readonly property bool scrollEnabled: setting("scroll", true) === true
  readonly property real maxLabelWidth: Math.max(80, Math.min(400, Number(setting("maxLabelWidth", 220)) || 220))

  property var result: ({ state: "idle", message: "", current: null, others: [] })
  readonly property var current: result.current
  readonly property bool hasTrack: current !== null
  property string coverPath: ""
  property string coverFor: ""

  // Local MPRIS player (if any) for transport controls; Navidrome itself
  // has no remote control in the Subsonic API.
  readonly property var mediaService: bar?.shell?.firstPartyServiceFor("omarchy.media")
  readonly property var localPlayer: mediaService ? mediaService.activePlayer : null

  property bool popupOpen: false
  function close() { popupOpen = false }

  function refresh() {
    if (!fetchProc.running) fetchProc.running = true
  }

  function statusText() {
    switch (result.state) {
      case "noconfig": return strings.t("panel.notConfigured")
      case "unreachable": return strings.t("panel.unreachable")
      case "server": return strings.t("panel.serverError").arg(result.message)
      case "badresponse": return strings.t("panel.unreachable")
      default: return strings.t("panel.nothingPlaying")
    }
  }

  function agoText(mins) {
    if (!mins || mins < 1) return strings.t("panel.justNow")
    return strings.tn("panel.minutesAgo", mins).arg(Commons.I18n.formatNumber(mins))
  }

  function sourceText(entry) {
    if (!entry) return ""
    if (entry.playerName && entry.username) return strings.t("panel.onPlayer").arg(entry.username).arg(entry.playerName)
    return entry.playerName || entry.username || ""
  }

  onCurrentChanged: {
    var id = current && current.coverArt ? current.coverArt : ""
    if (id === coverFor) return
    coverFor = id
    coverPath = ""
    if (id) {
      coverProc.command = ["bash", helperPath, "cover", id]
      coverProc.running = true
    }
  }

  visible: hasTrack || !hideWhenIdle
  implicitWidth: visible ? row.implicitWidth + Style.space(14) : 0
  implicitHeight: barSize

  Timer {
    interval: root.intervalSec * 1000
    running: root.pollEnabled
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: fetchProc
    command: ["bash", root.helperPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.result = Model.parse(text, root.onlyMe)
    }
  }

  Process {
    id: coverProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var p = String(text || "").trim()
        var prefix = root.cacheDir + "/cover-"
        // Only accept a path inside our own cache, for the cover still wanted.
        if (p.indexOf(prefix) === 0 && p.indexOf("\n") < 0 && p.indexOf("..") < 0
            && p === prefix + root.coverFor + ".img")
          root.coverPath = p
      }
    }
  }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(6)

    Text {
      id: glyph
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      text: "󰝚"
      color: root.hasTrack ? root.bar.barForeground : Qt.darker(root.bar.barForeground, 1.5)
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
    }

    Item {
      id: scrollClip
      anchors.verticalCenter: parent.verticalCenter
      visible: !root.vertical && root.hasTrack
      width: Math.min(root.maxLabelWidth, labelText.implicitWidth)
      height: glyph.height
      clip: true

      Text {
        id: labelText
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: Model.barLabel(root.current)
        color: root.bar.barForeground
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body

        readonly property bool needsScroll: implicitWidth > scrollClip.width

        // Ticker for titles wider than the slot. Every frame redraws the bar,
        // so it only runs while the bar is on screen and the popup is closed,
        // and never with animations turned off.
        NumberAnimation on x {
          running: root.scrollEnabled && labelText.needsScroll && scrollClip.visible
            && !root.bar.barHidden && !root.popupOpen && !Style.reduceMotion
          onRunningChanged: if (!running) labelText.x = 0
          loops: Animation.Infinite
          duration: Style.duration(Math.max(6000, labelText.implicitWidth * 25))
          from: scrollClip.width
          to: -labelText.implicitWidth
          easing.type: Easing.Linear
        }
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    onClicked: function(mouse) {
      if (mouse.button === Qt.MiddleButton) root.refresh()
      else root.popupOpen = !root.popupOpen
    }
    onEntered: if (root.bar && !root.popupOpen) root.bar.showTooltip(root, root.hasTrack ? root.sourceText(root.current) : root.statusText())
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    onOpenChanged: if (open) root.refresh()
    contentWidth: popup.fittedContentWidth(Style.space(320))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      anchors.fill: parent
      spacing: Style.space(10)

      Row {
        spacing: Style.space(10)
        width: parent.width

        BorderSurface {
          width: Style.space(64)
          height: Style.space(64)
          radius: Style.spacing.labelGap
          color: Style.normalFillFor(root.bar.foreground, Commons.Color.accent)
          borderSpec: Border.controlSpec("normal", root.bar.foreground, Commons.Color.accent)

          SizedImage {
            anchors.fill: parent
            anchors.margins: Style.space(2)
            crop: true
            url: root.coverPath ? "file://" + root.coverPath : ""
            visible: url != ""
          }

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            visible: !root.coverPath
            text: "󰝚"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.displayLarge
          }
        }

        Column {
          spacing: Style.space(4)
          width: parent.width - Style.space(74)
          anchors.verticalCenter: parent.verticalCenter

          Text {
            textFormat: Text.PlainText
            text: root.hasTrack ? root.current.title : root.statusText()
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: root.hasTrack ? Style.font.subtitle : Style.font.bodySmall
            font.bold: root.hasTrack
            wrapMode: root.hasTrack ? Text.NoWrap : Text.Wrap
            elide: Text.ElideRight
            width: parent.width
          }

          Text {
            textFormat: Text.PlainText
            text: root.hasTrack ? root.current.artist : ""
            color: Qt.darker(root.bar.foreground, 1.3)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            elide: Text.ElideRight
            width: parent.width
            visible: text !== ""
          }

          Text {
            textFormat: Text.PlainText
            text: root.hasTrack ? root.current.album : ""
            color: Qt.darker(root.bar.foreground, 1.6)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
            width: parent.width
            visible: text !== ""
          }

          Text {
            textFormat: Text.PlainText
            text: root.hasTrack ? root.sourceText(root.current) + "  ·  " + root.agoText(root.current.minutesAgo) : ""
            color: Qt.darker(root.bar.foreground, 1.6)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
            width: parent.width
            visible: text !== ""
          }
        }
      }

      // Transport for a local player (Feishin, browser tab, etc.) if one exists.
      Column {
        width: parent.width
        spacing: Style.space(4)
        visible: root.localPlayer !== null

        Row {
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(6)
          LayoutMirroring.enabled: false
          LayoutMirroring.childrenInherit: true

          Button {
            iconText: "󰒮"
            foreground: root.bar.foreground
            horizontalPadding: Style.spacing.controlPaddingX
            verticalPadding: Style.spacing.controlPaddingY
            enabled: root.localPlayer && root.localPlayer.canGoPrevious
            opacity: enabled ? 1.0 : 0.4
            onClicked: root.mediaService.runAction("previous", false, root.mediaService.playerKey(root.localPlayer))
          }

          Button {
            iconText: root.localPlayer && root.localPlayer.isPlaying ? "󰏤" : "󰐊"
            foreground: root.bar.foreground
            horizontalPadding: Style.spacing.panelGap
            verticalPadding: Style.spacing.controlPaddingY
            iconSize: Style.font.iconLarge
            enabled: root.localPlayer && (root.localPlayer.canTogglePlaying || root.localPlayer.canPlay || root.localPlayer.canPause)
            opacity: enabled ? 1.0 : 0.4
            onClicked: root.mediaService.runAction("playPause", false, root.mediaService.playerKey(root.localPlayer))
          }

          Button {
            iconText: "󰒭"
            foreground: root.bar.foreground
            horizontalPadding: Style.spacing.controlPaddingX
            verticalPadding: Style.spacing.controlPaddingY
            enabled: root.localPlayer && root.localPlayer.canGoNext
            opacity: enabled ? 1.0 : 0.4
            onClicked: root.mediaService.runAction("next", false, root.mediaService.playerKey(root.localPlayer))
          }
        }

        Text {
          textFormat: Text.PlainText
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.localPlayer ? strings.t("panel.localControls").arg(Model.clip(root.localPlayer.identity || root.localPlayer.desktopEntry || "", 64)) : ""
          color: Qt.darker(root.bar.foreground, 1.6)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      PanelSeparator {
        visible: root.result.others.length > 0
        foreground: root.bar.foreground
      }

      Text {
        textFormat: Text.PlainText
        visible: root.result.others.length > 0
        text: strings.t("panel.alsoListening")
        color: Qt.darker(root.bar.foreground, 1.3)
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.caption
        font.bold: true
      }

      Repeater {
        model: root.result.others

        Text {
          required property var modelData
          textFormat: Text.PlainText
          width: column.width
          elide: Text.ElideRight
          text: Model.barLabel(modelData) + "  —  " + root.sourceText(modelData)
          color: root.bar.foreground
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }
}
