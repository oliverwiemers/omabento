import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui
import "../../ui"
import "Model.js" as Model

// What is playing, with its words and how loud it is.
Column {
  id: root

  property var hub: null
  property var service: null
  property bool active: false

  readonly property var music: service ? service.music : null
  readonly property bool playing: !!music && music.playing
  readonly property var lyrics: music ? music.lyrics : Model.NOTHING
  readonly property string status: music && music.player ? music.source : ""

  Binding { target: root.music; property: "watched"; value: root.active; when: !!root.music }

  function move(dx, dy) {
    if (dx !== 0 && music) music.seek(music.position + dx * 5)
    if (dy !== 0) words.flick(dy)
  }
  function activate() { if (music) music.toggle() }
  function textKey(text) {
    if (!music) return
    if (text === "n") music.next()
    else if (text === "p") music.previous()
  }

  readonly property Component headerActions: Component {
    PanelActionButton {
      visible: !!root.music && root.music.choices.length > 1
      iconText: "󰓡"
      tooltipText: root.hub.t("music.otherPlayer")
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      onClicked: root.music.otherPlayer()
    }
  }

  spacing: Style.space(10)

  PlainLabel {
    hub: root.hub
    dimmed: true
    visible: !!root.music && !root.music.player
    width: parent.width
    topPadding: Style.space(12)
    bottomPadding: Style.space(12)
    wrapMode: Text.WordWrap
    text: root.hub.t("music.empty")
  }

  Item {
    id: song
    visible: !!root.music && !!root.music.player
    width: parent.width
    implicitHeight: Style.space(72)

    Rectangle {
      id: frame
      width: Style.space(72)
      height: width
      anchors.left: parent.left
      radius: Math.min(Style.cornerRadius, Style.space(8))
      color: Style.normalFillFor(root.hub.fg, root.hub.accent)

      PlainLabel {
        hub: root.hub
        dimmed: true
        anchors.centerIn: parent
        visible: picture.status !== Image.Ready
        text: "󰝚"
        font.pixelSize: Style.font.display
      }
      Image {
        id: picture
        anchors.fill: parent
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(Style.space(144), Style.space(144))
        cache: false
        source: root.active && root.music ? root.music.cover : ""
      }
    }
    Column {
      anchors.left: frame.right
      anchors.leftMargin: Style.space(12)
      anchors.right: controls.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(3)

      PlainLabel {
        hub: root.hub
        width: parent.width
        text: root.music ? root.music.title || root.music.artist : ""
        font.pixelSize: Style.font.subtitle
        font.bold: true
      }
      PlainLabel {
        hub: root.hub
        visible: text !== ""
        width: parent.width
        text: root.music && root.music.title !== "" ? root.music.artist : ""
      }
      PlainLabel {
        hub: root.hub
        dimmed: true
        visible: text !== ""
        width: parent.width
        text: root.music ? root.music.album : ""
        font.pixelSize: Style.font.bodySmall
      }
    }
    Row {
      id: controls
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter

      component Control: PanelActionButton {
        property bool able: true
        enabled: able
        opacity: able ? 1 : 0.3
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
      }

      Control {
        able: !!root.music && !!root.music.player && root.music.player.canGoPrevious === true
        iconText: "󰒮"
        tooltipText: root.hub.t("action.media.previous") + " (P)"
        onClicked: root.music.previous()
      }
      Control {
        able: !!root.music && !!root.music.player && root.music.player.canTogglePlaying === true
        iconText: root.playing ? "󰏤" : "󰐊"
        tooltipText: root.hub.t("action.media.play")
        onClicked: root.music.toggle()
      }
      Control {
        able: !!root.music && !!root.music.player && root.music.player.canGoNext === true
        iconText: "󰒭"
        tooltipText: root.hub.t("action.media.next") + " (N)"
        onClicked: root.music.next()
      }
    }
  }

  Item {
    visible: song.visible && root.music.length > 0
    width: parent.width
    implicitHeight: bar.implicitHeight

    PlainLabel {
      id: here
      hub: root.hub
      dimmed: true
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      font.pixelSize: Style.font.caption
      text: root.music ? Model.clock(bar.dragging ? bar.liveValue : root.music.position) : ""
    }
    PanelSlider {
      id: bar
      anchors.left: here.right
      anchors.right: whole.left
      anchors.leftMargin: Style.space(4)
      anchors.rightMargin: Style.space(4)
      anchors.verticalCenter: parent.verticalCenter
      enabled: !!root.music && root.music.seekable
      maximum: root.music && root.music.length > 0 ? root.music.length : 1
      value: root.music ? Math.min(maximum, root.music.position) : 0
      trackColor: Style.selectedFillFor(root.hub.fg, root.hub.accent)
      fillColor: root.hub.fg
      knobColor: root.hub.fg
      onReleased: function(value) { root.music.seek(value) }
    }
    PlainLabel {
      id: whole
      hub: root.hub
      dimmed: true
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      font.pixelSize: Style.font.caption
      text: root.music ? Model.clock(root.music.length) : ""
    }
  }

  LevelBars {
    visible: song.visible
    width: parent.width
    height: Style.space(28)
    count: 64
    levels: root.music ? root.music.levels : []
    color: root.playing ? root.hub.accent : root.hub.dim
  }

  // --- the words -----------------------------------------------------------

  Item {
    id: words
    readonly property string note: !root.music || !song.visible || !root.music.wantsLyrics ? ""
      : root.music.looking ? root.hub.t("music.lyrics.looking")
      : root.music.wanted === "" || root.lyrics.state === "none" ? root.hub.t("music.lyrics.none")
      : root.lyrics.state === "instrumental" ? root.hub.t("music.lyrics.instrumental")
      : root.lyrics.state === "offline" ? root.hub.t("music.lyrics.offline") : ""
    visible: !!root.music && song.visible && root.music.wantsLyrics
    width: parent.width
    implicitHeight: note !== "" ? Style.space(44) : Math.min(Style.space(240), Math.max(Style.space(44), root.lyrics.lines.length * Style.space(24)))

    function flick(direction) {
      list.contentY = Math.max(list.originY, Math.min(list.originY + list.contentHeight - list.height, list.contentY + direction * Style.space(80)))
    }

    Row {
      anchors.centerIn: parent
      visible: words.note !== ""
      spacing: Style.space(8)

      PlainLabel { hub: root.hub; dimmed: true; anchors.verticalCenter: parent.verticalCenter; text: words.note }
      PanelActionButton {
        visible: !!root.music && !root.music.looking && root.lyrics.state === "offline"
        anchors.verticalCenter: parent.verticalCenter
        iconText: "󰑐"
        tooltipText: root.hub.t("music.lyrics.again")
        foreground: root.hub.fg
        fontFamily: root.hub.fontFamily
        onClicked: root.music.lookAgain()
      }
    }

    ListView {
      id: list
      anchors.fill: parent
      visible: words.note === "" && count > 0
      clip: true
      spacing: Style.space(6)
      boundsBehavior: Flickable.StopAtBounds
      interactive: false
      model: root.lyrics.lines
      ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }
      WheelScroll { flickable: list; gate: gate }

      // The line being sung stays in the middle, until someone reads on.
      readonly property int sung: root.music ? root.music.line : -1
      property bool reading: false
      property bool placing: false
      function follow() {
        if (reading) return
        placing = true
        if (sung >= 0) positionViewAtIndex(sung, ListView.Center)
        else positionViewAtBeginning()
        placing = false
      }
      onSungChanged: follow()
      onModelChanged: {
        reading = false
        Qt.callLater(follow)
      }
      onReadingChanged: if (!reading) follow()
      onContentYChanged: {
        if (placing) return
        reading = true
        resume.restart()
      }
      Timer { id: resume; interval: 5000; onTriggered: list.reading = false }

      delegate: PlainLabel {
        id: line
        required property int index
        required property var modelData
        readonly property bool current: index === list.sung
        hub: root.hub
        width: list.width - Style.space(12)
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        text: modelData.text !== "" ? modelData.text : root.lyrics.synced ? "󰝚" : " "
        color: current ? root.hub.accent : root.lyrics.synced && index > list.sung ? root.hub.fg : root.lyrics.synced ? root.hub.dim : root.hub.fg
        font.bold: current

        MouseArea {
          anchors.fill: parent
          enabled: root.lyrics.synced && !!root.music && root.music.seekable
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onClicked: {
            list.reading = false
            root.music.seek(line.modelData.at / 1000)
          }
        }
      }
    }
    PointerMoveGate { id: gate; referenceItem: root }
  }

  PanelSeparator { foreground: root.hub.fg }

  SwitchRow {
    hub: root.hub
    title: root.hub.t("music.lyrics")
    about: root.hub.t("music.lyricsAbout").arg("lrclib.net")
    checked: !!root.music && root.music.wantsLyrics
    onToggled: root.service.setValue("music", "lyrics", !root.music.wantsLyrics)
  }
  Item {
    width: parent.width
    implicitHeight: choice.implicitHeight

    PlainLabel {
      hub: root.hub
      anchors.left: parent.left
      anchors.right: choice.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: root.hub.t("music.bar")
    }
    ButtonGroup {
      id: choice
      anchors.right: parent.right
      options: [{ value: "off", label: root.hub.t("music.bar.off") }, { value: "song", label: root.hub.t("music.bar.song") },
        { value: "level", label: root.hub.t("music.bar.level") }]
      value: root.music && root.music.bar !== "" ? root.music.bar : "off"
      foreground: root.hub.fg
      fontFamily: root.hub.fontFamily
      fontSize: Style.font.bodySmall
      onChanged: function(value) { root.service.setValue("music", "bar", value) }
    }
  }
}
