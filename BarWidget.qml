import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TimerModel.js" as Model

// FocusFlow v2 bar widget — lean Pomodoro timer with zero-spawn tick audio,
// deadline-accurate countdown, horizontal & vertical bar layouts, and lazy popup.
BarWidget {
  id: root
  moduleName: "focusflow-v2"

  // ---- Paths ----
  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
  readonly property string statePath: stateHome + "/omarchy/focusflow-v2.json"
  readonly property string pluginDir: Qt.resolvedUrl(".").toString().replace("file://", "").replace(/\/+$/, "")

  // ---- Canonical state & flat reactive properties ----
  property var modelState: Model.defaultState()
  property bool loaded: false

  property string phase: Model.PHASE_WORK
  property string timerStatus: Model.STATUS_STOPPED
  property int remainingSec: 1500
  property int phaseDurationSec: 1500
  property real deadlineMs: 0
  property int elapsedSec: 0
  property real startMs: 0
  property int completedWorkPhases: 0
  property int todaySessions: 0
  property int todayFocusSec: 0
  property var cfg: Model.defaultSettings()

  readonly property bool isContinuous: cfg.continuousMode === true
  readonly property bool isRunning: timerStatus === Model.STATUS_RUNNING
  readonly property bool isPaused: timerStatus === Model.STATUS_PAUSED
  readonly property bool isStopped: timerStatus === Model.STATUS_STOPPED
  readonly property int activeSec: isContinuous ? elapsedSec : remainingSec
  readonly property real timerProgress: isContinuous
    ? ((elapsedSec % 60) / 60)
    : Model.progress(phaseDurationSec, remainingSec)
  readonly property string displayText: Model.formatTime(activeSec)
  readonly property string minutesText: {
    var sec = Math.max(0, Math.floor(activeSec))
    var m = Math.floor(sec / 60)
    return (m < 10 ? "0" : "") + m
  }
  readonly property string secondsText: {
    var s = Math.max(0, Math.floor(activeSec)) % 60
    return (s < 10 ? "0" : "") + s
  }
  readonly property string phaseTitle: Model.phaseLabel(phase)
  readonly property color dimText: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.62)
  readonly property color phaseColor: phase === Model.PHASE_WORK
    ? Commons.Color.accent
    : (phase === Model.PHASE_LONG_BREAK ? Commons.Color.urgent : Commons.Color.foreground)

  function syncPropertiesFromModel() {
    var s = root.modelState
    root.phase = s.timer.phase
    root.timerStatus = s.timer.status
    root.remainingSec = s.timer.remainingSec
    root.phaseDurationSec = s.timer.phaseDurationSec
    root.deadlineMs = s.timer.deadlineMs
    root.elapsedSec = s.timer.elapsedSec || 0
    root.startMs = s.timer.startMs || 0
    root.completedWorkPhases = s.timer.completedWorkPhases
    root.todaySessions = s.stats.completedSessions
    root.todayFocusSec = s.stats.focusSec
    root.cfg = Object.assign({}, s.settings)
  }

  // ---- Persistence (writes ONLY on transitions & settings changes) ----
  property string _lastSerialized: ""

  Component.onCompleted: {
    Quickshell.execDetached(["/usr/bin/mkdir", "-p", root.stateHome + "/omarchy"])
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    atomicWrites: false
    printErrors: false
    onLoaded: {
      root.modelState = Model.settleLoadedState(Model.parse(text()))
      root.loaded = true
      root.syncSettingsFromShellJson(false)
      root.syncPropertiesFromModel()
      root.saveState()
      root.scheduleNextTick()
    }
    onTextChanged: {
      if (!root.loaded) return
      var raw = text()
      if (!raw || raw === root._lastSerialized) return
      root._lastSerialized = raw
      root.modelState = Model.parse(raw)
      root.syncPropertiesFromModel()
      root.scheduleNextTick()
    }
    onFileChanged: reload()
  }

  function saveState() {
    if (!root.loaded) return
    var out = Model.serialize(root.modelState)
    root._lastSerialized = out
    stateFile.setText(out)
  }

  function commitMutation() {
    root.syncPropertiesFromModel()
    root.saveState()
    root.scheduleNextTick()
  }

  function syncSettingsFromShellJson(commitAfter) {
    var s = root.modelState.settings
    var allKeys = [
      "workSec", "shortBreakSec", "longBreakSec", "longBreakInterval",
      "tickVolume", "alarmVolume",
      "tickEnabled", "alarmEnabled", "soundMuted",
      "autoStartBreaks", "autoStartWork", "continueOnPhaseSwitch", "continuousMode", "notificationsEnabled",
      "showBarRing", "showBarTimeWhenIdle", "showPresets", "showDialDetails", "showSessionStats"
    ]
    var changed = false

    for (var i = 0; i < allKeys.length; i++) {
      var key = allKeys[i]
      var rawVal = root.setting(key, undefined)
      if (rawVal === undefined || rawVal === null) continue
      var candidate = Object.assign({}, s)
      candidate[key] = rawVal
      var clean = Model.sanitizeSettings(candidate)
      if (s[key] !== clean[key]) {
        s[key] = clean[key]
        changed = true
      }
    }

    if (changed) {
      if (key === "continuousMode" && root.modelState.timer.status === Model.STATUS_RUNNING) {
      if (clean.continuousMode) {
        root.modelState.timer.startMs = Date.now() - (root.modelState.timer.elapsedSec || 0) * 1000
      } else {
        var dSec = Model.phaseDurationSec(root.modelState.timer.phase, clean)
        root.modelState.timer.phaseDurationSec = dSec
        root.modelState.timer.remainingSec = dSec
        root.modelState.timer.deadlineMs = Date.now() + dSec * 1000
      }
    }
    if (root.modelState.timer.status === Model.STATUS_STOPPED) {
        var dur = Model.phaseDurationSec(root.modelState.timer.phase, s)
        root.modelState.timer.remainingSec = dur
        root.modelState.timer.phaseDurationSec = dur
      }
      if (commitAfter !== false) root.commitMutation()
    }
  }

  // ---- Zero-spawn audio engine (SoundEffect + pw-play fallback) ----
  SoundEffect {
    id: tickSfx
    source: Qt.resolvedUrl("sounds/tick.wav")
    volume: root.cfg.tickVolume !== undefined ? root.cfg.tickVolume : 0.35
  }

  SoundEffect {
    id: alarmSfx
    source: Qt.resolvedUrl("sounds/alarm.wav")
    volume: root.cfg.alarmVolume !== undefined ? root.cfg.alarmVolume : 0.6
  }

  function playTickAudio() {
    var vol = root.cfg.tickVolume !== undefined ? root.cfg.tickVolume : 0.35
    if (vol <= 0) return
    if (tickSfx.status !== SoundEffect.Error) {
      if (tickSfx.playing) tickSfx.stop()
      tickSfx.volume = vol
      tickSfx.play()
    } else if (root.pluginDir) {
      Quickshell.execDetached(["/usr/bin/pw-play", "--volume", String(vol), root.pluginDir + "/sounds/tick.ogg"])
    }
  }

  function playAlarmAudio(vol) {
    var v = Math.max(0, Math.min(1, Number(vol) || 0.6))
    if (v <= 0) return
    if (alarmSfx.status !== SoundEffect.Error) {
      alarmSfx.volume = v
      alarmSfx.play()
    } else if (root.pluginDir) {
      Quickshell.execDetached(["/usr/bin/pw-play", "--volume", String(v), root.pluginDir + "/sounds/alarm.ogg"])
    }
  }

  function testTickAudio() {
    if (root.cfg.soundMuted) return
    root.playTickAudio()
  }

  function testAlarmAudio() {
    if (root.cfg.soundMuted) return
    root.playAlarmAudio(root.cfg.alarmVolume !== undefined ? root.cfg.alarmVolume : 0.6)
  }

  function stopAllAudio() {
    if (tickSfx.playing) tickSfx.stop()
    if (alarmSfx.playing) alarmSfx.stop()
    if (root.pluginDir) {
      var base = root.pluginDir.split("/").pop() || "focusflow"
      Quickshell.execDetached(["/usr/bin/pkill", "-f", base.replace(/[^a-zA-Z0-9_-]/g, "_") + "/sounds"])
    }
  }

  function sendPhaseNotification(finishedLabel, nextLabel, autoStarted) {
    if (!root.cfg.notificationsEnabled) return
    var omarchyPath = Quickshell.env("OMARCHY_PATH") || ""
    var headline = finishedLabel + " complete"
    if (omarchyPath) {
      var bin = omarchyPath + "/bin/omarchy-notification-send"
      var shellBin = omarchyPath + "/bin/omarchy-shell"
      var body = autoStarted
        ? (nextLabel + " started automatically")
        : ("Click to start " + nextLabel)
      var actionLabel = autoStarted ? "Open Timer" : ("Start " + nextLabel)
      var actionCmd = autoStarted ? "open" : "start"
      Quickshell.execDetached([
        bin,
        "--app-name", "FocusFlow v2",
        "-g", "\u{F051B}",
        "-u", "normal",
        headline,
        body,
        "--action", actionLabel, shellBin, "focusflow-v2", actionCmd
      ])
    } else {
      Quickshell.execDetached([
        "/usr/bin/notify-send",
        "--app-name", "FocusFlow v2",
        headline,
        autoStarted ? (nextLabel + " started") : ("Up next: " + nextLabel)
      ])
    }
  }

  // ---- Timer engine (phase-locked to deadline boundaries to prevent 1s drift pauses) ----
  Timer {
    id: alarmMuteTimer
    interval: 4500
    repeat: false
  }

  Timer {
    id: tickTimer
    interval: 1000
    repeat: false
    running: false
    onTriggered: root.onTick()
  }

  function scheduleNextTick() {
    if (!root.isRunning) {
      tickTimer.stop()
      return
    }
    if (root.isContinuous) {
      if (root.startMs <= 0) {
        tickTimer.stop()
        return
      }
      var msElapsed = Math.max(0, Date.now() - root.startMs)
      var nextSec = Math.floor(msElapsed / 1000) + 1
      var delayC = Math.round((nextSec * 1000 - msElapsed) + 30)
      tickTimer.interval = Math.max(30, Math.min(1150, delayC))
      tickTimer.restart()
      return
    }
    if (root.deadlineMs <= 0) {
      tickTimer.stop()
      return
    }
    var msLeft = root.deadlineMs - Date.now()
    if (msLeft <= 0) {
      tickTimer.interval = 10
      tickTimer.restart()
      return
    }
    // Fire ~30ms past the next integer-second boundary so Math.ceil never
    // straddles .000 and repeats/skips a second after ~30s of timer jitter.
    var currentSec = Math.ceil(msLeft / 1000)
    var nextBoundaryMsLeft = (currentSec - 1) * 1000
    var delay = Math.round((msLeft - nextBoundaryMsLeft) + 30)
    tickTimer.interval = Math.max(30, Math.min(1150, delay))
    tickTimer.restart()
  }

  function onTick() {
    if (root.modelState.timer.status !== Model.STATUS_RUNNING) {
      tickTimer.stop()
      return
    }
    if (root.isContinuous) {
      var el = Model.elapsedFromStart(root.modelState.timer.startMs)
      if (el !== root.elapsedSec) {
        root.elapsedSec = el
        root.modelState.timer.elapsedSec = el
        if (ipc.enabled && root.cfg.tickEnabled && !root.cfg.soundMuted && !alarmMuteTimer.running) {
          root.playTickAudio()
        }
      }
      root.scheduleNextTick()
      return
    }
    var rem = Model.remainingFromDeadline(root.modelState.timer.deadlineMs)
    if (rem <= 0) {
      var res = Model.completePhase(root.modelState)
      var finishedLabel = Model.phaseLabel(res.finishedPhase)
      var nextLabel = Model.phaseLabel(root.modelState.timer.phase)
      var autoStarted = Model.shouldAutoStart(root.modelState)
      if (autoStarted) {
        Model.startTimer(root.modelState)
      }
      root.firePhaseDone(finishedLabel, nextLabel, autoStarted)
      alarmMuteTimer.restart()
      root.commitMutation()
      return
    }

    if (rem !== root.remainingSec) {
      root.remainingSec = rem
      root.modelState.timer.remainingSec = rem
      if (ipc.enabled && root.cfg.tickEnabled && !root.cfg.soundMuted && !alarmMuteTimer.running) {
        root.playTickAudio()
      }
    }
    root.scheduleNextTick()
  }

  // Single-flight notification + alarm across multi-monitor widget instances.
  property string _lastPhaseDoneKey: ""
  function firePhaseDone(finishedLabel, nextLabel, autoStarted) {
    var payload = ""
    try {
      payload = JSON.stringify({
        key: String(finishedLabel || "Phase") + "#" + String(root.modelState.timer.completedWorkPhases),
        finished: String(finishedLabel || "Phase"),
        next: String(nextLabel || "Break"),
        autoStarted: !!autoStarted,
        alarmVolume: Number(root.modelState.settings.alarmVolume),
        alarmEnabled: root.modelState.settings.alarmEnabled !== false,
        soundMuted: !!root.modelState.settings.soundMuted
      })
    } catch (e) { payload = "" }
    if (!payload) return
    var omarchyPath = Quickshell.env("OMARCHY_PATH") || ""
    if (omarchyPath) {
      Quickshell.execDetached([omarchyPath + "/bin/omarchy-shell", "focusflow-v2", "phaseDone", payload])
    } else {
      root.handlePhaseDonePayload(payload)
    }
  }

  function handlePhaseDonePayload(jsonStr) {
    var p = null
    try { p = JSON.parse(String(jsonStr || "")) } catch (e) { return false }
    if (!p || typeof p.finished !== "string" || typeof p.next !== "string") return false
    var key = typeof p.key === "string" ? p.key : ""
    if (key !== "" && key === root._lastPhaseDoneKey) return true
    if (key !== "") root._lastPhaseDoneKey = key
    root.sendPhaseNotification(p.finished, p.next, !!p.autoStarted)
    if (p.alarmEnabled !== false && !p.soundMuted) {
      alarmMuteTimer.restart()
      root.playAlarmAudio(Number(p.alarmVolume))
    }
    return true
  }

  // ---- Controls ----
  function startTimer() {
    alarmMuteTimer.stop()
    Model.startTimer(root.modelState)
    root.commitMutation()
  }

  function pauseTimer() {
    Model.pauseTimer(root.modelState)
    root.commitMutation()
  }

  function resumeTimer() {
    alarmMuteTimer.stop()
    Model.resumeTimer(root.modelState)
    root.commitMutation()
  }

  function toggleTimer() {
    if (root.isRunning) root.pauseTimer()
    else if (root.isPaused) root.resumeTimer()
    else root.startTimer()
  }

  function resetTimer() {
    alarmMuteTimer.stop()
    Model.resetTimer(root.modelState)
    root.commitMutation()
  }

  function skipPhase() {
    alarmMuteTimer.stop()
    Model.skipPhase(root.modelState)
    root.commitMutation()
  }

  function setPhase(newPhase) {
    alarmMuteTimer.stop()
    Model.setPhase(root.modelState, newPhase)
    root.commitMutation()
  }

  function adjustMinutes(deltaMin) {
    var t = root.modelState.timer
    var deltaSec = Math.floor(Number(deltaMin) || 0) * 60
    if (deltaSec === 0) return
    if (t.status === Model.STATUS_STOPPED) {
      var key = t.phase === Model.PHASE_WORK ? "workSec" : (t.phase === Model.PHASE_SHORT_BREAK ? "shortBreakSec" : "longBreakSec")
      var maxSec = t.phase === Model.PHASE_SHORT_BREAK ? 1800 : (t.phase === Model.PHASE_LONG_BREAK ? 3600 : 7200)
      var nextVal = Math.max(60, Math.min(maxSec, root.modelState.settings[key] + deltaSec))
      root.applySetting(key, nextVal)
    } else if (t.status === Model.STATUS_RUNNING) {
      var curRem = Model.remainingFromDeadline(t.deadlineMs)
      var nextRem = Math.max(60, Math.min(7200, curRem + deltaSec))
      t.remainingSec = nextRem
      t.deadlineMs = Date.now() + nextRem * 1000
      if (nextRem > t.phaseDurationSec) t.phaseDurationSec = nextRem
      root.commitMutation()
    } else if (t.status === Model.STATUS_PAUSED) {
      var nextPaused = Math.max(60, Math.min(7200, t.remainingSec + deltaSec))
      t.remainingSec = nextPaused
      if (nextPaused > t.phaseDurationSec) t.phaseDurationSec = nextPaused
      root.commitMutation()
    }
  }

  function toggleMute() {
    root.modelState.settings.soundMuted = !root.modelState.settings.soundMuted
    if (root.modelState.settings.soundMuted) root.stopAllAudio()
    root.commitMutation()
  }

  function resetTodayStats() {
    root.modelState.stats = {
      date: Model.localDateKey(),
      completedSessions: 0,
      focusSec: 0
    }
    root.commitMutation()
  }

  function applySetting(key, value) {
    var s = root.modelState.settings
    if (!(key in s)) return false
    var candidate = Object.assign({}, s)
    candidate[key] = value
    var clean = Model.sanitizeSettings(candidate)
    root.modelState.settings = clean

    if (key === "continuousMode" && root.modelState.timer.status === Model.STATUS_RUNNING) {
      if (clean.continuousMode) {
        root.modelState.timer.startMs = Date.now() - (root.modelState.timer.elapsedSec || 0) * 1000
      } else {
        var dSec = Model.phaseDurationSec(root.modelState.timer.phase, clean)
        root.modelState.timer.phaseDurationSec = dSec
        root.modelState.timer.remainingSec = dSec
        root.modelState.timer.deadlineMs = Date.now() + dSec * 1000
      }
    }
    if (root.modelState.timer.status === Model.STATUS_STOPPED) {
      if ((key === "workSec" && root.modelState.timer.phase === Model.PHASE_WORK)
        || (key === "shortBreakSec" && root.modelState.timer.phase === Model.PHASE_SHORT_BREAK)
        || (key === "longBreakSec" && root.modelState.timer.phase === Model.PHASE_LONG_BREAK)) {
        var dur = Model.phaseDurationSec(root.modelState.timer.phase, clean)
        root.modelState.timer.remainingSec = dur
        root.modelState.timer.phaseDurationSec = dur
      }
    }
    root.commitMutation()
    return true
  }

  // ---- Lazy-loaded popup panel ----
  property bool panelReady: false
  property bool _openAfterLoad: false
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false

  function open() {
    if (!panelLoader.active) {
      root._openAfterLoad = true
      root.panelReady = true
      return
    }
    if (panelLoader.item) panelLoader.item.open()
  }

  function close() {
    root._openAfterLoad = false
    if (panelLoader.item) panelLoader.item.close()
  }

  function togglePanel() {
    if (!panelLoader.active) {
      root._openAfterLoad = true
      root.panelReady = true
      return
    }
    if (panelLoader.item) panelLoader.item.toggle()
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
    if ("focusflow" in target) target.focusflow = root
  }

  Connections {
    target: root
    function onBarChanged() { root.injectPanel() }
    function onSettingsChanged() { if (root.loaded) root.syncSettingsFromShellJson(true) }
  }

  Loader {
    id: panelLoader
    active: root.panelReady
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      if (root._openAfterLoad) {
        root._openAfterLoad = false
        Qt.callLater(function() {
          root.injectPanel()
          if (panelLoader.item) panelLoader.item.open()
        })
      }
    }
  }

  ShellIpc {
    id: ipc
    target: "focusflow-v2"
    function start() { root.startTimer() }
    function pause() { root.pauseTimer() }
    function resume() { root.resumeTimer() }
    function toggle() { root.toggleTimer() }
    function reset() { root.resetTimer() }
    function skip() { root.skipPhase() }
    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function togglePanel() { root.togglePanel() }
    function phaseDone(json: string) { return root.handlePhaseDonePayload(json) }
  }

  // ---- Bar Widget UI ----
  readonly property bool showTimeReadout: !root.isStopped || root.cfg.showBarTimeWhenIdle === true
  readonly property bool showHorizontalBar: !root.vertical && root.showTimeReadout
  readonly property bool showVerticalBar: root.vertical && root.showTimeReadout
  readonly property bool showRingOnBar: root.cfg.showBarRing !== false && !root.isStopped

  readonly property real openPanelIndicatorWidth: root.showHorizontalBar ? barRow.implicitWidth : Style.bar.iconCanvas
  readonly property real openPanelIndicatorHeight: Math.max(Style.space(10), Math.round(Style.bar.iconSlot * 0.55))

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    labelVisible: false
    hasVisualContent: true
    horizontalMargin: root.showHorizontalBar ? Style.space(6) : 8.75
    verticalPadding: 8.75
    fixedWidth: root.showHorizontalBar ? (barRow.implicitWidth + Style.space(12)) : -1
    fixedHeight: root.showVerticalBar ? (vertCol.implicitHeight + Style.space(8)) : -1
    tooltipText: ""

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.toggleTimer()
      else if (mouseButton === Qt.MiddleButton) root.resetTimer()
      else root.togglePanel()
    }

    // Minimal medium-sized icon when idle (horizontal or vertical bar)
    Item {
      id: iconSlot
      anchors.centerIn: parent
      width: Style.bar.iconSlot
      height: Style.bar.iconSlot
      visible: !root.showTimeReadout

      OpticalGlyph {
        anchors.centerIn: parent
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas
        text: "\u{F051B}"
        fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
        fontSize: Style.bar.iconFont
        paintedSize: Style.bar.iconSize
        color: button.foreground
      }
    }

    // Horizontal bar readout (top / bottom bar)
    Row {
      id: barRow
      anchors.centerIn: parent
      visible: root.showHorizontalBar
      spacing: Style.space(5)

      Item {
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas
        anchors.verticalCenter: parent.verticalCenter

        Canvas {
          id: barRingH
          anchors.fill: parent
          visible: root.showRingOnBar
          property real progress: root.timerProgress
          property color ringColor: root.isPaused ? root.dimText : button.foreground
          property real ringWidth: Math.max(1.5, Style.space(1.3))
          onProgressChanged: requestPaint()
          onRingColorChanged: requestPaint()
          onVisibleChanged: if (visible) requestPaint()
          onWidthChanged: if (visible) requestPaint()
          onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var w = width, h = height
            if (w <= 0 || h <= 0 || !visible) return
            var cx = w / 2, cy = h / 2
            var r = Math.max(1, Math.min(cx, cy) - ringWidth / 2)
            ctx.beginPath()
            ctx.arc(cx, cy, r, 0, Math.PI * 2)
            ctx.strokeStyle = Qt.rgba(ringColor.r, ringColor.g, ringColor.b, 0.22)
            ctx.lineWidth = ringWidth
            ctx.stroke()
            if (progress > 0) {
              ctx.beginPath()
              ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0, Math.min(1, progress)))
              ctx.strokeStyle = ringColor
              ctx.lineWidth = ringWidth
              ctx.lineCap = "round"
              ctx.stroke()
            }
          }
        }

        OpticalGlyph {
          anchors.centerIn: parent
          width: parent.width
          height: parent.height
          text: root.isPaused ? "\u{F03E4}" : "\u{F051B}"
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.bar.iconFont
          paintedSize: root.showRingOnBar ? Math.round(Style.bar.iconSize * 0.72) : Style.bar.iconSize
          color: root.isPaused ? root.dimText : button.foreground
        }
      }

      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.displayText
        color: root.isPaused ? root.dimText : button.foreground
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.body
        font.bold: true
      }
    }

    // Vertical bar readout (left / right bar): compact ring + stacked MM / SS
    Column {
      id: vertCol
      anchors.centerIn: parent
      visible: root.showVerticalBar
      spacing: Style.space(2)

      Item {
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas
        anchors.horizontalCenter: parent.horizontalCenter

        Canvas {
          id: barRingV
          anchors.fill: parent
          visible: root.showRingOnBar
          property real progress: root.timerProgress
          property color ringColor: root.isPaused ? root.dimText : button.foreground
          property real ringWidth: Math.max(1.5, Style.space(1.3))
          onProgressChanged: requestPaint()
          onRingColorChanged: requestPaint()
          onVisibleChanged: if (visible) requestPaint()
          onWidthChanged: if (visible) requestPaint()
          onPaint: {
            var ctx = getContext("2d")
            ctx.reset()
            var w = width, h = height
            if (w <= 0 || h <= 0 || !visible) return
            var cx = w / 2, cy = h / 2
            var r = Math.max(1, Math.min(cx, cy) - ringWidth / 2)
            ctx.beginPath()
            ctx.arc(cx, cy, r, 0, Math.PI * 2)
            ctx.strokeStyle = Qt.rgba(ringColor.r, ringColor.g, ringColor.b, 0.22)
            ctx.lineWidth = ringWidth
            ctx.stroke()
            if (progress > 0) {
              ctx.beginPath()
              ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0, Math.min(1, progress)))
              ctx.strokeStyle = ringColor
              ctx.lineWidth = ringWidth
              ctx.lineCap = "round"
              ctx.stroke()
            }
          }
        }

        OpticalGlyph {
          anchors.centerIn: parent
          width: parent.width
          height: parent.height
          text: root.isPaused ? "\u{F03E4}" : "\u{F051B}"
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          fontSize: Style.bar.iconFont
          paintedSize: root.showRingOnBar ? Math.round(Style.bar.iconSize * 0.72) : Style.bar.iconSize
          color: root.isPaused ? root.dimText : button.foreground
        }
      }

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: root.minutesText
        color: root.isPaused ? root.dimText : button.foreground
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }

      Text {
        anchors.horizontalCenter: parent.horizontalCenter
        textFormat: Text.PlainText
        text: root.secondsText
        color: root.isPaused ? root.dimText : Qt.rgba(button.foreground.r, button.foreground.g, button.foreground.b, 0.78)
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: true
      }
    }
  }
}
