import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TimerModel.js" as Model

// FocusFlow v2 popup panel — compact horizontal Swiss-chronograph instrument
// that works cleanly from top, bottom, left, or right Omarchy bars.
Panel {
  id: root
  moduleName: "focusflow-v2"
  ipcTarget: "focusflow-v2"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root
  property var focusflow: null

  readonly property var ff: focusflow
  readonly property var cfg: ff ? ff.cfg : Model.defaultSettings()
  readonly property string phase: ff ? ff.phase : Model.PHASE_WORK
  readonly property bool isContinuous: ff ? ff.isContinuous : false
  readonly property bool isRunning: ff ? ff.isRunning : false
  readonly property bool isPaused: ff ? ff.isPaused : false
  readonly property bool isStopped: ff ? ff.isStopped : true
  readonly property int remainingSec: ff ? ff.remainingSec : 1500
  readonly property int phaseDurationSec: ff ? ff.phaseDurationSec : 1500
  readonly property real timerProgress: ff ? ff.timerProgress : 0
  readonly property string displayText: ff ? ff.displayText : "25:00"
  readonly property int completedWorkPhases: ff ? ff.completedWorkPhases : 0
  readonly property int todaySessions: ff ? ff.todaySessions : 0
  readonly property int todayFocusSec: ff ? ff.todayFocusSec : 0

  readonly property color popText: Commons.Color.popups.text
  readonly property color dimText: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.56)
  readonly property color surfaceTint: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.04)
  readonly property color subtleBorder: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.14)
  readonly property color phaseColor: phase === Model.PHASE_WORK
    ? Commons.Color.accent
    : (phase === Model.PHASE_LONG_BREAK ? Commons.Color.urgent : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.88))

  property string view: "timer" // "timer" | "settings"
  readonly property int panelWidth: Style.space(424)

  function toggleSettings() {
    root.view = (root.view === "settings") ? "timer" : "settings"
  }

  function stepDuration(key, deltaMin, minMin, maxMin) {
    if (!root.ff) return
    if (key === "longBreakInterval") {
      var curInt = Number(root.cfg.longBreakInterval || 4)
      root.ff.applySetting(key, Math.max(minMin, Math.min(maxMin, curInt + deltaMin)))
      return
    }
    var curMin = Math.round((root.cfg[key] || 1500) / 60)
    var nextMin = Math.max(minMin, Math.min(maxMin, curMin + deltaMin))
    root.ff.applySetting(key, nextMin * 60)
  }

  function presetsForPhase() {
    if (root.phase === Model.PHASE_SHORT_BREAK) return [3, 5, 10, 15]
    if (root.phase === Model.PHASE_LONG_BREAK) return [10, 15, 20, 30]
    return [15, 25, 45, 60]
  }

  function applyPresetMinutes(mins) {
    if (!root.ff) return
    var key = root.phase === Model.PHASE_WORK
      ? "workSec"
      : (root.phase === Model.PHASE_SHORT_BREAK ? "shortBreakSec" : "longBreakSec")
    root.ff.applySetting(key, mins * 60)
    if (!root.isStopped) root.ff.resetTimer()
  }

  function phaseShortTag() {
    if (root.isPaused) return "PAUSED"
    if (root.isContinuous) return "FLOW"
    if (root.phase === Model.PHASE_WORK) return "FOCUS"
    if (root.phase === Model.PHASE_SHORT_BREAK) return "SHORT"
    return "LONG"
  }

  // ---- Local helper components ----
  component PlainText: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
  }

  component CompactToggle: Item {
    id: tog
    property string label: ""
    property string description: ""
    property bool checked: false
    signal clicked()
    implicitHeight: description !== "" ? 34 : 28
    implicitWidth: Style.space(190)

    Row {
      anchors.fill: parent
      spacing: Style.space(6)
      Column {
        width: parent.width - sw.width - parent.spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        PlainText {
          text: tog.label
          color: root.popText
          font.pixelSize: Style.font.caption
          font.bold: true
          elide: Text.ElideRight
          width: parent.width
        }
        PlainText {
          visible: tog.description !== ""
          text: tog.description
          color: root.dimText
          font.pixelSize: Math.max(9, Style.font.caption - 1)
          elide: Text.ElideRight
          width: parent.width
        }
      }
      ToggleSwitch {
        id: sw
        checked: tog.checked
        interactive: false
        anchors.verticalCenter: parent.verticalCenter
      }
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: tog.clicked()
    }
  }

  component CompactStepper: Row {
    id: stp
    property string label: ""
    property string value: ""
    signal decrease()
    signal increase()
    height: 26
    spacing: Style.space(4)

    PlainText {
      text: stp.label
      color: root.popText
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
      width: parent.width - decBtn.width - valLbl.width - incBtn.width - parent.spacing * 3
      anchors.verticalCenter: parent.verticalCenter
    }
    Button {
      id: decBtn
      text: "−"
      foreground: root.dimText
      fontSize: Style.font.caption
      horizontalPadding: Style.space(4)
      verticalPadding: Style.space(1)
      onClicked: stp.decrease()
      anchors.verticalCenter: parent.verticalCenter
    }
    PlainText {
      id: valLbl
      text: stp.value
      color: Commons.Color.accent
      font.pixelSize: Style.font.caption
      font.bold: true
      width: 36
      horizontalAlignment: Text.AlignHCenter
      anchors.verticalCenter: parent.verticalCenter
    }
    Button {
      id: incBtn
      text: "+"
      foreground: root.dimText
      fontSize: Style.font.caption
      horizontalPadding: Style.space(4)
      verticalPadding: Style.space(1)
      onClicked: stp.increase()
      anchors.verticalCenter: parent.verticalCenter
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(root.panelWidth)
    contentHeight: panel.fittedContentHeight(content.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: root.toggleSettings()
      onActivateRequested: if (root.ff) root.ff.toggleTimer()
      onTextKey: function(t) {
        if (!root.ff) return
        var k = (t || "").toLowerCase()
        if (k === "m") root.ff.toggleMute()
        else if (k === "r") root.ff.resetTimer()
        else if (k === "s") root.toggleSettings()
        else if (k === "n") root.ff.skipPhase()
        else if (k === "1") root.ff.setPhase(Model.PHASE_WORK)
        else if (k === "2") root.ff.setPhase(Model.PHASE_SHORT_BREAK)
        else if (k === "3") root.ff.setPhase(Model.PHASE_LONG_BREAK)
      }
    }

    Column {
      id: content
      anchors.fill: parent
      spacing: Style.space(8)

      // ---- Instrument Header ----
      Row {
        width: parent.width
        spacing: Style.space(6)

        PlainText {
          id: hdrIcon
          text: "\u{F051B}"
          color: root.phaseColor
          font.pixelSize: Style.font.body
          anchors.verticalCenter: parent.verticalCenter
        }
        PlainText {
          id: hdrTitle
          text: "FOCUSFLOW"
          color: root.popText
          font.pixelSize: Style.font.caption
          font.bold: true
          font.letterSpacing: 1.4
          anchors.verticalCenter: parent.verticalCenter
        }
        Rectangle {
          id: v2Badge
          width: v2Text.implicitWidth + Style.space(6)
          height: v2Text.implicitHeight + Style.space(2)
          radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, 4) : 3
          color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.14)
          anchors.verticalCenter: parent.verticalCenter
          PlainText {
            id: v2Text
            anchors.centerIn: parent
            text: "V2"
            color: Commons.Color.accent
            font.pixelSize: Math.max(9, Style.font.caption - 1)
            font.bold: true
          }
        }

        // Live status pill (READY / LIVE / PAUSED)
        Rectangle {
          id: statePill
          width: stateRow.implicitWidth + Style.space(8)
          height: stateRow.implicitHeight + Style.space(2)
          radius: height / 2
          color: root.isRunning
            ? Qt.rgba(root.phaseColor.r, root.phaseColor.g, root.phaseColor.b, 0.14)
            : root.surfaceTint
          border.width: 1
          border.color: root.isRunning
            ? Qt.rgba(root.phaseColor.r, root.phaseColor.g, root.phaseColor.b, 0.32)
            : root.subtleBorder
          anchors.verticalCenter: parent.verticalCenter

          Row {
            id: stateRow
            anchors.centerIn: parent
            spacing: Style.space(4)
            Rectangle {
              width: 5
              height: 5
              radius: 2.5
              color: root.isPaused ? Commons.Color.urgent : (root.isRunning ? root.phaseColor : root.dimText)
              anchors.verticalCenter: parent.verticalCenter
            }
            PlainText {
              text: root.isRunning ? (root.isContinuous ? "FLOW" : "LIVE") : (root.isPaused ? "PAUSED" : "READY")
              color: root.isPaused ? Commons.Color.urgent : (root.isRunning ? root.phaseColor : root.dimText)
              font.pixelSize: Math.max(9, Style.font.caption - 1)
              font.bold: true
              font.letterSpacing: 0.8
            }
          }
        }

        Item {
          width: Math.max(0, parent.width - hdrIcon.width - hdrTitle.width - v2Badge.width - statePill.width - muteBtn.width - gearBtn.width - parent.spacing * 6)
          height: 1
        }

        Button {
          id: muteBtn
          text: root.cfg.soundMuted ? "\u{F0581}" : "\u{F057E}"
          foreground: root.cfg.soundMuted ? Commons.Color.urgent : (root.cfg.tickEnabled ? root.popText : root.dimText)
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(2)
          tooltipText: root.cfg.soundMuted ? "Unmute sounds (M)" : "Mute sounds (M)"
          onClicked: if (root.ff) root.ff.toggleMute()
          anchors.verticalCenter: parent.verticalCenter
        }

        Button {
          id: gearBtn
          text: "\u{F0493}"
          foreground: root.view === "settings" ? Commons.Color.accent : root.dimText
          selected: root.view === "settings"
          horizontalPadding: Style.space(4)
          verticalPadding: Style.space(2)
          tooltipText: root.view === "settings" ? "Back to timer (S)" : "Settings (S)"
          onClicked: root.toggleSettings()
          anchors.verticalCenter: parent.verticalCenter
        }
      }

      // ---- Horizontal Timer Instrument View ----
      Row {
        id: timerSplit
        visible: root.view === "timer"
        width: parent.width
        spacing: Style.space(12)

        // LEFT: Chronograph Dial Card
        BorderSurface {
          id: dialCard
          width: Style.space(164)
          height: Style.space(168)
          radius: Style.cornerRadius
          color: root.surfaceTint
          borderSpec: Border.localOrSurfaceSpec("popups", "border", Commons.Color.popups.border, Commons.Color.popups.border, 1)

          Canvas {
            id: heroDial
            width: Style.space(146)
            height: width
            anchors.centerIn: parent

            property real progress: root.timerProgress
            property color arcColor: root.phaseColor
            property color trackColor: root.popText
            property bool showTicks: root.cfg.showDialDetails !== false

            onProgressChanged: requestPaint()
            onArcColorChanged: requestPaint()
            onTrackColorChanged: requestPaint()
            onShowTicksChanged: requestPaint()
            onWidthChanged: requestPaint()
            onPaint: {
              var ctx = getContext("2d")
              ctx.reset()
              var w = width, h = height
              if (w <= 0 || h <= 0) return
              var cx = w / 2, cy = h / 2
              var outerR = Math.min(cx, cy) - 3

              if (showTicks) {
                var ticks = 60
                var filledTicks = Math.floor(progress * ticks)
                for (var i = 0; i < ticks; i++) {
                  var ang = -Math.PI / 2 + (i / ticks) * Math.PI * 2
                  var major = (i % 5 === 0)
                  var r1 = outerR - (major ? 5.5 : 3)
                  ctx.beginPath()
                  ctx.moveTo(cx + Math.cos(ang) * r1, cy + Math.sin(ang) * r1)
                  ctx.lineTo(cx + Math.cos(ang) * outerR, cy + Math.sin(ang) * outerR)
                  var activeTick = (progress > 0 && i <= filledTicks)
                  ctx.strokeStyle = activeTick
                    ? Qt.rgba(arcColor.r, arcColor.g, arcColor.b, major ? 0.80 : 0.45)
                    : Qt.rgba(trackColor.r, trackColor.g, trackColor.b, major ? 0.22 : 0.09)
                  ctx.lineWidth = major ? 1.4 : 1
                  ctx.stroke()
                }
              }

              var ringR = outerR - (showTicks ? 11 : 4)
              var ringW = 6

              ctx.beginPath()
              ctx.arc(cx, cy, ringR, 0, Math.PI * 2)
              ctx.strokeStyle = Qt.rgba(trackColor.r, trackColor.g, trackColor.b, 0.10)
              ctx.lineWidth = ringW
              ctx.stroke()

              if (progress > 0) {
                var startA = -Math.PI / 2
                var endA = startA + Math.PI * 2 * Math.max(0, Math.min(1, progress))
                ctx.beginPath()
                ctx.arc(cx, cy, ringR, startA, endA)
                ctx.strokeStyle = arcColor
                ctx.lineWidth = ringW
                ctx.lineCap = "round"
                ctx.stroke()

                var hx = cx + Math.cos(endA) * ringR
                var hy = cy + Math.sin(endA) * ringR
                ctx.beginPath()
                ctx.arc(hx, hy, ringW * 0.9, 0, Math.PI * 2)
                ctx.fillStyle = Qt.rgba(arcColor.r, arcColor.g, arcColor.b, 0.25)
                ctx.fill()

                ctx.beginPath()
                ctx.arc(hx, hy, ringW * 0.4, 0, Math.PI * 2)
                ctx.fillStyle = trackColor
                ctx.fill()
              }
            }
          }

          Column {
            anchors.centerIn: parent
            spacing: Style.space(1)

            PlainText {
              anchors.horizontalCenter: parent.horizontalCenter
              text: root.phaseShortTag()
              color: root.isPaused ? Commons.Color.urgent : root.phaseColor
              font.pixelSize: Math.max(9, Style.font.caption - 1)
              font.bold: true
              font.letterSpacing: 1.4
            }

            PlainText {
              anchors.horizontalCenter: parent.horizontalCenter
              text: root.displayText
              color: root.popText
              font.pixelSize: Math.round(Style.font.display * 1.12)
              font.bold: true
            }

            PlainText {
              visible: root.cfg.showDialDetails !== false
              anchors.horizontalCenter: parent.horizontalCenter
              text: root.isContinuous
                ? "STOPWATCH"
                : (root.isRunning
                    ? ("→ " + Model.formatClockTime(root.ff ? root.ff.deadlineMs : 0))
                    : (Math.round(root.phaseDurationSec / 60) + " MIN"))
              color: root.dimText
              font.pixelSize: Math.max(9, Style.font.caption - 1)
              font.letterSpacing: 0.6
            }
          }
        }

        // RIGHT: Controls, Phase Switcher, Cycle & Presets
        Column {
          width: parent.width - dialCard.width - parent.spacing
          height: dialCard.height
          spacing: Style.space(8)

          // 1. Segmented Phase Rail
          BorderSurface {
            id: phaseBar
            width: parent.width
            height: phaseRow.implicitHeight + Style.space(4)
            radius: Style.cornerRadius > 0 ? Math.min(Style.cornerRadius, height / 2) : 6
            color: root.surfaceTint
            borderSpec: Border.localOrSurfaceSpec("popups", "border", Commons.Color.popups.border, Commons.Color.popups.border, 1)

            Row {
              id: phaseRow
              anchors.centerIn: parent
              spacing: 0
              Repeater {
                model: [
                  { id: Model.PHASE_WORK, label: "Focus" },
                  { id: Model.PHASE_SHORT_BREAK, label: "Short" },
                  { id: Model.PHASE_LONG_BREAK, label: "Long" }
                ]
                delegate: Button {
                  required property var modelData
                  width: (phaseBar.width - Style.space(4)) / 3
                  text: modelData.label
                  selected: root.phase === modelData.id
                  foreground: root.phase === modelData.id ? root.phaseColor : root.dimText
                  radius: phaseBar.radius > 2 ? phaseBar.radius - 2 : phaseBar.radius
                  fontSize: Style.font.caption
                  horizontalPadding: Style.space(2)
                  verticalPadding: Style.space(3)
                  onClicked: if (root.ff) root.ff.setPhase(modelData.id)
                }
              }
            }
          }

          // 2. Cycle Pills + Today Stats
          Row {
            width: parent.width
            spacing: Style.space(6)

            Row {
              id: cycleDotsRow
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(4)
              property int intervalCount: Math.max(1, Number(root.cfg.longBreakInterval || 4))
              property int filledCount: Model.cycleIndex(root.completedWorkPhases, intervalCount)

              Repeater {
                model: cycleDotsRow.intervalCount
                delegate: Rectangle {
                  required property int index
                  property bool completed: index < cycleDotsRow.filledCount
                  property bool currentSlot: index === cycleDotsRow.filledCount && root.phase === Model.PHASE_WORK && !root.isStopped
                  width: currentSlot ? 14 : 7
                  height: 6
                  radius: 3
                  color: completed || currentSlot
                    ? root.phaseColor
                    : Qt.rgba(root.popText.r, root.popText.g, root.popText.b, 0.18)
                  Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
                }
              }
            }

            Item {
              width: Math.max(0, parent.width - cycleDotsRow.width - statsText.width - parent.spacing * 2)
              height: 1
            }

            PlainText {
              id: statsText
              visible: root.cfg.showSessionStats !== false
              anchors.verticalCenter: parent.verticalCenter
              text: root.todaySessions + " done · " + Math.round(root.todayFocusSec / 60) + "m"
              color: root.dimText
              font.pixelSize: Style.font.caption
            }
          }

          // 3. Transport Row
          Row {
            width: parent.width
            spacing: Style.space(6)

            Button {
              id: resetBtn
              text: "\u{F0450}"
              foreground: root.dimText
              enabled: !root.isStopped
              opacity: root.isStopped ? 0.35 : 1.0
              fontSize: Style.font.body
              horizontalPadding: Style.space(10)
              verticalPadding: Style.space(7)
              tooltipText: "Reset phase (R)"
              onClicked: if (root.ff) root.ff.resetTimer()
              anchors.verticalCenter: parent.verticalCenter
            }

            Button {
              id: playBtn
              width: Math.max(Style.space(96), parent.width - resetBtn.width - (skipBtn.visible ? skipBtn.width + parent.spacing : 0) - parent.spacing)
              text: root.isRunning
                ? "\u{F03E4}  Pause"
                : (root.isPaused ? "\u{F040A}  Resume" : "\u{F040A}  Start")
              foreground: root.phaseColor
              selected: true
              radius: Style.cornerRadius > 0 ? Style.cornerRadius : 6
              fontSize: Style.font.bodySmall
              horizontalPadding: Style.space(10)
              verticalPadding: Style.space(7)
              tooltipText: "Start / pause (Space)"
              onClicked: if (root.ff) root.ff.toggleTimer()
              anchors.verticalCenter: parent.verticalCenter
            }

            Button {
              id: skipBtn
              visible: !root.isContinuous
              text: "\u{F04AD}"
              foreground: root.dimText
              fontSize: Style.font.body
              horizontalPadding: Style.space(10)
              verticalPadding: Style.space(7)
              tooltipText: "Skip phase (N)"
              onClicked: if (root.ff) root.ff.skipPhase()
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          // 4. Quick Presets / Live ±min Nudges
          Row {
            id: presetRow
            visible: root.cfg.showPresets !== false && !root.isContinuous
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              model: root.isStopped ? root.presetsForPhase() : [-1, 1, 5]
              delegate: Button {
                required property int modelData
                property bool isPreset: root.isStopped
                property bool activePreset: isPreset && Math.round(root.phaseDurationSec / 60) === modelData
                width: (presetRow.width - presetRow.spacing * ((isPreset ? 4 : 3) - 1)) / (isPreset ? 4 : 3)
                text: isPreset ? (modelData + "m") : ((modelData > 0 ? "+" : "") + modelData + "m")
                selected: activePreset
                foreground: activePreset ? root.phaseColor : root.dimText
                fontSize: Style.font.caption
                horizontalPadding: Style.space(4)
                verticalPadding: Style.space(3)
                onClicked: {
                  if (isPreset) root.applyPresetMinutes(modelData)
                  else if (root.ff) root.ff.adjustMinutes(modelData)
                }
              }
            }
          }

          Item {
            width: 1
            height: Math.max(0, dialCard.height - phaseBar.height - cycleDotsRow.height - playBtn.height - (presetRow.visible ? presetRow.height : 0) - hintText.height - parent.spacing * (presetRow.visible ? 5 : 4))
          }

          // 5. Minimal Shortcut Hint Line
          PlainText {
            id: hintText
            width: parent.width
            horizontalAlignment: Text.AlignRight
            text: "␣ play · R reset · M mute · S"
            color: Qt.rgba(root.popText.r, root.popText.g, root.popText.b, 0.36)
            font.pixelSize: Math.max(9, Style.font.caption - 1)
            elide: Text.ElideRight
          }
        }
      }

      // ---- Settings View (clean 2-column grid, zero overlap) ----
      Flickable {
        visible: root.view === "settings"
        width: parent.width
        height: Math.min(settingsCol.implicitHeight, Style.space(480))
        contentHeight: settingsCol.implicitHeight
        contentWidth: width
        clip: true
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: settingsCol
          width: parent.width
          spacing: Style.space(6)

          PlainText {
            text: "DURATIONS"
            color: root.dimText
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1
          }

          Grid {
            width: parent.width
            columns: 2
            columnSpacing: Style.space(14)
            rowSpacing: Style.space(4)

            CompactStepper {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Focus"
              value: Math.round((root.cfg.workSec || 1500) / 60) + "m"
              onDecrease: root.stepDuration("workSec", -1, 1, 120)
              onIncrease: root.stepDuration("workSec", 1, 1, 120)
            }
            CompactStepper {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Short break"
              value: Math.round((root.cfg.shortBreakSec || 300) / 60) + "m"
              onDecrease: root.stepDuration("shortBreakSec", -1, 1, 30)
              onIncrease: root.stepDuration("shortBreakSec", 1, 1, 30)
            }
            CompactStepper {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Long break"
              value: Math.round((root.cfg.longBreakSec || 900) / 60) + "m"
              onDecrease: root.stepDuration("longBreakSec", -1, 1, 60)
              onIncrease: root.stepDuration("longBreakSec", 1, 1, 60)
            }
            CompactStepper {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Long every"
              value: (root.cfg.longBreakInterval || 4) + "x"
              onDecrease: root.stepDuration("longBreakInterval", -1, 1, 12)
              onIncrease: root.stepDuration("longBreakInterval", 1, 1, 12)
            }
          }

          PanelSeparator {}

          PlainText {
            text: "SOUND"
            color: root.dimText
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1
          }

          Grid {
            width: parent.width
            columns: 2
            columnSpacing: Style.space(14)
            rowSpacing: Style.space(4)

            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Tick sound"
              description: "1Hz escapement tick"
              checked: root.cfg.tickEnabled === true
              onClicked: if (root.ff) root.ff.applySetting("tickEnabled", !(root.cfg.tickEnabled === true))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Completion alarm"
              description: "Chime on phase end"
              checked: root.cfg.alarmEnabled !== false
              onClicked: if (root.ff) root.ff.applySetting("alarmEnabled", !(root.cfg.alarmEnabled !== false))
            }
          }

          Row {
            visible: root.cfg.tickEnabled === true
            width: parent.width
            spacing: Style.space(8)
            PlainText {
              text: "Tick vol"
              color: root.dimText
              font.pixelSize: Style.font.caption
              width: Style.space(62)
              anchors.verticalCenter: parent.verticalCenter
            }
            PanelSlider {
              bar: root.bar
              minimum: 0
              maximum: 1
              step: 0.05
              value: root.cfg.tickVolume !== undefined ? root.cfg.tickVolume : 0.35
              width: parent.width - Style.space(62) - tickPct.width - testTickBtn.width - parent.spacing * 3
              onMoved: function(v) { if (root.ff) root.ff.applySetting("tickVolume", v) }
              onReleased: function(v) { if (root.ff) { root.ff.applySetting("tickVolume", v); root.ff.testTickAudio() } }
            }
            PlainText {
              id: tickPct
              text: Math.round((root.cfg.tickVolume !== undefined ? root.cfg.tickVolume : 0.35) * 100) + "%"
              color: root.popText
              font.pixelSize: Style.font.caption
              width: Style.space(34)
              horizontalAlignment: Text.AlignRight
              anchors.verticalCenter: parent.verticalCenter
            }
            Button {
              id: testTickBtn
              text: "Test"
              foreground: Commons.Color.accent
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(1)
              onClicked: if (root.ff) root.ff.testTickAudio()
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          Row {
            visible: root.cfg.alarmEnabled !== false
            width: parent.width
            spacing: Style.space(8)
            PlainText {
              text: "Alarm vol"
              color: root.dimText
              font.pixelSize: Style.font.caption
              width: Style.space(62)
              anchors.verticalCenter: parent.verticalCenter
            }
            PanelSlider {
              bar: root.bar
              minimum: 0
              maximum: 1
              step: 0.05
              value: root.cfg.alarmVolume !== undefined ? root.cfg.alarmVolume : 0.6
              width: parent.width - Style.space(62) - alarmPct.width - testAlarmBtn.width - parent.spacing * 3
              onMoved: function(v) { if (root.ff) root.ff.applySetting("alarmVolume", v) }
              onReleased: function(v) { if (root.ff) root.ff.applySetting("alarmVolume", v) }
            }
            PlainText {
              id: alarmPct
              text: Math.round((root.cfg.alarmVolume !== undefined ? root.cfg.alarmVolume : 0.6) * 100) + "%"
              color: root.popText
              font.pixelSize: Style.font.caption
              width: Style.space(34)
              horizontalAlignment: Text.AlignRight
              anchors.verticalCenter: parent.verticalCenter
            }
            Button {
              id: testAlarmBtn
              text: "Test"
              foreground: Commons.Color.accent
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(1)
              onClicked: if (root.ff) root.ff.testAlarmAudio()
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          CompactToggle {
            width: parent.width
            label: "Mute all sounds"
            description: "Silence tick and alarm immediately (M)"
            checked: root.cfg.soundMuted === true
            onClicked: if (root.ff) root.ff.toggleMute()
          }

          PanelSeparator {}

          PlainText {
            text: "OPTIONAL FEATURES"
            color: root.dimText
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1
          }

          Grid {
            width: parent.width
            columns: 2
            columnSpacing: Style.space(14)
            rowSpacing: Style.space(4)

            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Auto-start breaks"
              description: "After focus ends"
              checked: root.cfg.autoStartBreaks === true
              onClicked: if (root.ff) root.ff.applySetting("autoStartBreaks", !(root.cfg.autoStartBreaks === true))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Auto-start focus"
              description: "After break ends"
              checked: root.cfg.autoStartWork === true
              onClicked: if (root.ff) root.ff.applySetting("autoStartWork", !(root.cfg.autoStartWork === true))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Keep running on switch"
              description: "Focus ↔ Break stays live"
              checked: root.cfg.continueOnPhaseSwitch !== false
              onClicked: if (root.ff) root.ff.applySetting("continueOnPhaseSwitch", !(root.cfg.continueOnPhaseSwitch !== false))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Continuous mode"
              description: "Stopwatch count-up, no reset"
              checked: root.cfg.continuousMode === true
              onClicked: if (root.ff) root.ff.applySetting("continuousMode", !(root.cfg.continuousMode === true))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Notifications"
              description: "Click toast to start next"
              checked: root.cfg.notificationsEnabled !== false
              onClicked: if (root.ff) root.ff.applySetting("notificationsEnabled", !(root.cfg.notificationsEnabled !== false))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Bar progress ring"
              description: "Circular arc in bar"
              checked: root.cfg.showBarRing !== false
              onClicked: if (root.ff) root.ff.applySetting("showBarRing", !(root.cfg.showBarRing !== false))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Time when idle"
              description: "Show 25:00 when stopped"
              checked: root.cfg.showBarTimeWhenIdle === true
              onClicked: if (root.ff) root.ff.applySetting("showBarTimeWhenIdle", !(root.cfg.showBarTimeWhenIdle === true))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Quick presets"
              description: "Duration & ±min pills"
              checked: root.cfg.showPresets !== false
              onClicked: if (root.ff) root.ff.applySetting("showPresets", !(root.cfg.showPresets !== false))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Dial ticks & clock"
              description: "Chronograph marks & → end"
              checked: root.cfg.showDialDetails !== false
              onClicked: if (root.ff) root.ff.applySetting("showDialDetails", !(root.cfg.showDialDetails !== false))
            }
            CompactToggle {
              width: (parent.width - parent.columnSpacing) / 2
              label: "Today's stats"
              description: "Sessions & focus minutes"
              checked: root.cfg.showSessionStats !== false
              onClicked: if (root.ff) root.ff.applySetting("showSessionStats", !(root.cfg.showSessionStats !== false))
            }
            Item { width: (parent.width - parent.columnSpacing) / 2; height: 28 }
          }

          Button {
            visible: root.cfg.showSessionStats !== false && (root.todaySessions > 0 || root.todayFocusSec > 0)
            width: parent.width
            text: "Reset today's stats"
            foreground: Commons.Color.urgent
            fontSize: Style.font.caption
            onClicked: if (root.ff) root.ff.resetTodayStats()
          }
        }
      }
    }
  }
}
