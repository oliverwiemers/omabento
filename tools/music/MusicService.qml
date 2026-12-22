import QtQuick
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "../../core/Config.js" as Config
import "../../core/Files.js" as Files
import "Model.js" as Model

// What is playing, how far it is, how loud, and its words. Nothing here ticks
// unless the page is open or the bar shows it, and then only while it plays.
Item {
  id: root

  required property var service

  // --- the player ----------------------------------------------------------

  property var players: Mpris.players ? Mpris.players.values : []
  readonly property var choices: Model.known(players)
  // Picked by hand, by its name on the bus.
  property string chosen: ""
  readonly property var player: Model.pick(choices, chosen)

  readonly property string title: player ? Model.line(player.trackTitle) : ""
  readonly property string artist: player ? Model.line(player.trackArtist) : ""
  readonly property string album: player ? Model.line(player.trackAlbum) : ""
  readonly property string art: player ? Model.art(player.trackArtUrl) : ""
  readonly property string source: player ? Model.line(player.identity) : ""
  readonly property bool playing: !!player && player.isPlaying === true
  // In seconds; 0 when it has no end, or none that it tells.
  readonly property real length: player && player.lengthSupported ? Math.max(0, player.length) : 0
  readonly property bool seekable: length > 0 && player.canSeek === true && player.positionSupported === true

  function toggle() { if (player && player.canTogglePlaying) player.togglePlaying() }
  function next() { if (player && player.canGoNext) player.next() }
  function previous() { if (player && player.canGoPrevious) player.previous() }
  function seek(seconds) {
    if (!seekable) return
    player.position = Math.max(0, Math.min(length - 1, seconds))
    follow()
  }
  function otherPlayer() {
    var other = Model.after(choices, player)
    if (other) chosen = other.dbusName
  }

  // --- what for ------------------------------------------------------------

  // The page is open.
  property bool watched: false
  // "", "song" or "level"
  readonly property string bar: Config.musicBar(service.config)
  readonly property bool wantsLyrics: Config.musicLyrics(service.config)

  // A song paused a moment ago can still be resumed from the bar.
  property bool lingering: false
  readonly property bool inBar: bar !== "" && (playing || (lingering && player !== null))
  onPlayingChanged: {
    lingering = true
    linger.restart()
  }
  Timer { id: linger; interval: 60000; onTriggered: root.lingering = false }

  // --- where it is ---------------------------------------------------------

  property real position: 0
  readonly property bool following: playing && (watched || (bar === "song" && lyrics.synced))

  // A player tells where it is only when asked, so it is asked when the next
  // line is due, and a page with a clock on it twice a second.
  function follow() {
    position = player && player.positionSupported ? player.position : 0
    tick.stop()
    if (!following) return
    var due = lyrics.synced ? Model.untilNext(lyrics.lines, position * 1000) : -1
    var most = watched ? 500 : 5000
    tick.interval = Math.max(20, due >= 0 ? Math.min(most, due + 10) : most)
    tick.start()
  }
  Timer { id: tick; onTriggered: root.follow() }
  onFollowingChanged: follow()
  onPlayerChanged: follow()
  onWatchedChanged: {
    follow()
    draw()
  }
  onLyricsChanged: follow()
  Connections {
    target: root.player
    ignoreUnknownSignals: true
    function onPositionChanged() { root.follow() }
  }

  // --- its cover -----------------------------------------------------------

  // Only the page shows it. libexec/picture.py makes it small enough and safe to
  // draw: a player can name any file there is.
  property string cover: ""
  // What `cover` was made of.
  property string drawn: ""
  onArtChanged: draw()
  function draw() {
    if (art === "") cover = drawn = ""
    if (!watched || art === drawn || painter.running) return
    painter.about = art
    painter.stdinEnabled = true
    painter.running = true
  }

  Process {
    id: painter
    property string about: ""
    command: root.service.program("picture.py", ["288"])
    onStarted: {
      write(JSON.stringify([about]))
      stdinEnabled = false
    }
    stdout: StdioCollector {
      onStreamFinished: {
        if (painter.about !== root.art) return
        root.cover = Files.parsePicture(text).picture
        root.drawn = painter.about
      }
    }
    // Another song by now.
    onExited: if (root.art !== about) Qt.callLater(root.draw)
  }

  // --- lyrics --------------------------------------------------------------

  property var lyrics: Model.NOTHING
  readonly property int line: lyrics.synced ? Model.lineAt(lyrics.lines, position * 1000) : -1
  // For the bar: the line being sung, or else what it is.
  readonly property string words: line >= 0 && lyrics.lines[line].text !== "" ? lyrics.lines[line].text
    : [title, artist].filter(function(part) { return part !== "" }).join(" · ")
  // What to look up, or "" for nothing.
  readonly property string wanted: wantsLyrics && (watched || bar === "song") && Model.isSong(title, artist, length)
    ? JSON.stringify([title, artist, album, Math.round(length)]) : ""
  // What `lyrics` belongs to.
  property string held: ""
  readonly property bool looking: wanted !== "" && held !== wanted

  onWantedChanged: {
    // Closing the page needn't lose them.
    if (wanted === "" || wanted === held) return
    lyrics = Model.NOTHING
    held = ""
    settle.restart()
  }
  // Title, artist and length of the next song come one by one.
  Timer { id: settle; interval: 700; onTriggered: root.lookUp() }

  function lookUp() {
    if (wanted === "" || wanted === held || finder.running) return
    var song = JSON.parse(wanted)
    finder.key = wanted
    finder.request = JSON.stringify({ title: song[0], artist: song[1], album: song[2], length: song[3] })
    finder.stdinEnabled = true
    finder.running = true
  }
  function lookAgain() {
    held = ""
    lookUp()
  }

  Process {
    id: finder
    property string key: ""
    property string request: ""
    command: root.service.program("lyrics.py", [])
    onStarted: {
      write(request)
      stdinEnabled = false
    }
    stdout: StdioCollector {
      onStreamFinished: {
        if (finder.key !== root.wanted) return
        root.held = finder.key
        root.lyrics = Model.parse(text)
      }
    }
    // Another song by now.
    onExited: if (root.looking) settle.restart()
  }

  // --- level ---------------------------------------------------------------

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property bool metering: playing && (watched || bar === "level")
  // The last few seconds of what comes out of the speakers, newest last.
  property var levels: []
  onMeteringChanged: if (!metering) levels = []

  PwObjectTracker { objects: root.metering && root.sink ? [root.sink] : [] }
  PwNodePeakMonitor {
    id: meter
    node: root.metering ? root.sink : null
    enabled: root.metering && !!root.sink
  }
  Timer {
    // Every step draws the bar anew, on every monitor.
    interval: root.watched ? 50 : 100
    repeat: true
    running: root.metering
    onTriggered: root.levels = Model.pushed(root.levels, Model.level(meter.peak), 72)
  }
}
