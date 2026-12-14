// FocusFlow v2 TimerModel — pure Pomodoro state machine, deadline math, and settings sanitization.

var PHASE_WORK = "work"
var PHASE_SHORT_BREAK = "short-break"
var PHASE_LONG_BREAK = "long-break"

var STATUS_STOPPED = "stopped"
var STATUS_RUNNING = "running"
var STATUS_PAUSED = "paused"

function localDateKey(nowMsVal) {
  var d = nowMsVal !== undefined ? new Date(nowMsVal) : new Date()
  var y = d.getFullYear()
  var m = d.getMonth() + 1
  var day = d.getDate()
  return y + "-" + (m < 10 ? "0" : "") + m + "-" + (day < 10 ? "0" : "") + day
}

function defaultSettings() {
  return {
    workSec: 1500,
    shortBreakSec: 300,
    longBreakSec: 900,
    longBreakInterval: 4,
    tickEnabled: true,
    tickVolume: 0.35,
    alarmEnabled: true,
    alarmVolume: 0.6,
    soundMuted: false,
    autoStartBreaks: false,
    autoStartWork: false,
    continueOnPhaseSwitch: true,
    continuousMode: false,
    notificationsEnabled: true,
    showBarRing: true,
    showBarTimeWhenIdle: false,
    showPresets: true,
    showDialDetails: true,
    showSessionStats: true
  }
}

function defaultState() {
  return {
    version: 2,
    timer: {
      phase: PHASE_WORK,
      status: STATUS_STOPPED,
      phaseDurationSec: 1500,
      remainingSec: 1500,
      deadlineMs: 0,
      elapsedSec: 0,
      startMs: 0,
      completedWorkPhases: 0
    },
    stats: {
      date: localDateKey(),
      completedSessions: 0,
      focusSec: 0
    },
    settings: defaultSettings()
  }
}

function clampInt(val, min, max, fallback) {
  var n = Math.floor(Number(val))
  if (!isFinite(n)) return fallback
  return Math.max(min, Math.min(max, n))
}

function clampReal(val, min, max, fallback) {
  var n = Number(val)
  if (!isFinite(n)) return fallback
  return Math.max(min, Math.min(max, n))
}

function coerceBool(val, fallback) {
  if (val === undefined || val === null) return fallback
  if (typeof val === "boolean") return val
  if (val === "true" || val === 1 || val === "1") return true
  if (val === "false" || val === 0 || val === "0") return false
  return !!val
}

function sanitizeSettings(raw) {
  var def = defaultSettings()
  var src = (raw && typeof raw === "object") ? raw : {}
  return {
    workSec: clampInt(src.workSec, 60, 7200, def.workSec),
    shortBreakSec: clampInt(src.shortBreakSec, 30, 1800, def.shortBreakSec),
    longBreakSec: clampInt(src.longBreakSec, 60, 3600, def.longBreakSec),
    longBreakInterval: clampInt(src.longBreakInterval, 1, 12, def.longBreakInterval),
    tickEnabled: coerceBool(src.tickEnabled, def.tickEnabled),
    tickVolume: clampReal(src.tickVolume, 0, 1, def.tickVolume),
    alarmEnabled: coerceBool(src.alarmEnabled, def.alarmEnabled),
    alarmVolume: clampReal(src.alarmVolume, 0, 1, def.alarmVolume),
    soundMuted: coerceBool(src.soundMuted, def.soundMuted),
    autoStartBreaks: coerceBool(src.autoStartBreaks, def.autoStartBreaks),
    autoStartWork: coerceBool(src.autoStartWork, def.autoStartWork),
    continueOnPhaseSwitch: coerceBool(src.continueOnPhaseSwitch, def.continueOnPhaseSwitch),
    continuousMode: coerceBool(src.continuousMode, def.continuousMode),
    notificationsEnabled: coerceBool(src.notificationsEnabled, def.notificationsEnabled),
    showBarRing: coerceBool(src.showBarRing, def.showBarRing),
    showBarTimeWhenIdle: coerceBool(src.showBarTimeWhenIdle, def.showBarTimeWhenIdle),
    showPresets: coerceBool(src.showPresets, def.showPresets),
    showDialDetails: coerceBool(src.showDialDetails, def.showDialDetails),
    showSessionStats: coerceBool(src.showSessionStats, def.showSessionStats)
  }
}

function ensureTodayStats(stats, nowMsVal) {
  var today = localDateKey(nowMsVal)
  var src = (stats && typeof stats === "object") ? stats : {}
  if (src.date !== today) {
    return { date: today, completedSessions: 0, focusSec: 0 }
  }
  return {
    date: today,
    completedSessions: Math.max(0, Math.floor(Number(src.completedSessions) || 0)),
    focusSec: Math.max(0, Math.floor(Number(src.focusSec) || 0))
  }
}

function parse(raw) {
  var fallback = defaultState()
  if (!raw) return fallback
  try {
    var parsed = JSON.parse(String(raw))
    if (!parsed || typeof parsed !== "object") return fallback
    var s = sanitizeSettings(parsed.settings)
    var tmSrc = (parsed.timer && typeof parsed.timer === "object") ? parsed.timer : {}
    var phase = [PHASE_WORK, PHASE_SHORT_BREAK, PHASE_LONG_BREAK].indexOf(tmSrc.phase) !== -1
      ? tmSrc.phase : PHASE_WORK
    var status = [STATUS_STOPPED, STATUS_RUNNING, STATUS_PAUSED].indexOf(tmSrc.status) !== -1
      ? tmSrc.status : STATUS_STOPPED
    var phaseDur = clampInt(tmSrc.phaseDurationSec, 1, 7200, phaseDurationSec(phase, s))
    var rem = clampInt(tmSrc.remainingSec, 0, 7200, phaseDur)
    var deadlineMs = (typeof tmSrc.deadlineMs === "number" && isFinite(tmSrc.deadlineMs) && tmSrc.deadlineMs > 0)
      ? tmSrc.deadlineMs : 0
    var elapsedSec = clampInt(tmSrc.elapsedSec, 0, 864000, 0)
    var startMs = (typeof tmSrc.startMs === "number" && isFinite(tmSrc.startMs) && tmSrc.startMs > 0)
      ? tmSrc.startMs : 0
    var completed = Math.max(0, Math.floor(Number(tmSrc.completedWorkPhases) || 0))
    return {
      version: 2,
      timer: {
        phase: phase,
        status: status,
        phaseDurationSec: phaseDur,
        remainingSec: rem,
        deadlineMs: deadlineMs,
        elapsedSec: elapsedSec,
        startMs: startMs,
        completedWorkPhases: completed
      },
      stats: ensureTodayStats(parsed.stats),
      settings: s
    }
  } catch (e) {
    return fallback
  }
}

function serialize(state) {
  return JSON.stringify(state, null, 2) + "\n"
}

function phaseDurationSec(phase, settings) {
  if (phase === PHASE_WORK) return settings.workSec
  if (phase === PHASE_SHORT_BREAK) return settings.shortBreakSec
  if (phase === PHASE_LONG_BREAK) return settings.longBreakSec
  return settings.workSec
}

function phaseLabel(phase) {
  if (phase === PHASE_WORK) return "Focus"
  if (phase === PHASE_SHORT_BREAK) return "Short Break"
  if (phase === PHASE_LONG_BREAK) return "Long Break"
  return "Focus"
}

function nextBreakPhase(completedWorkPhases, settings) {
  if (completedWorkPhases > 0 && completedWorkPhases % settings.longBreakInterval === 0) {
    return PHASE_LONG_BREAK
  }
  return PHASE_SHORT_BREAK
}

function formatTime(totalSec) {
  var sec = Math.max(0, Math.floor(Number(totalSec) || 0))
  var h = Math.floor(sec / 3600)
  var m = Math.floor((sec % 3600) / 60)
  var s = sec % 60
  var mm = (m < 10 ? "0" : "") + m
  var ss = (s < 10 ? "0" : "") + s
  if (h > 0) return h + ":" + mm + ":" + ss
  return mm + ":" + ss
}

function formatClockTime(targetMs) {
  if (!targetMs || !isFinite(targetMs)) return ""
  var d = new Date(targetMs)
  var h = d.getHours()
  var m = d.getMinutes()
  return (h < 10 ? "0" : "") + h + ":" + (m < 10 ? "0" : "") + m
}

function remainingFromDeadline(deadlineMs, nowMsVal) {
  if (!deadlineMs) return 0
  var now = nowMsVal !== undefined ? nowMsVal : Date.now()
  return Math.max(0, Math.ceil((deadlineMs - now) / 1000))
}

function elapsedFromStart(startMs, nowMsVal) {
  if (!startMs) return 0
  var now = nowMsVal !== undefined ? nowMsVal : Date.now()
  return Math.max(0, Math.floor((now - startMs) / 1000))
}

function progress(phaseDurationSecVal, remainingSecVal) {
  var dur = Number(phaseDurationSecVal) || 0
  if (dur <= 0) return 0
  var rem = Math.max(0, Number(remainingSecVal) || 0)
  return Math.max(0, Math.min(1, 1 - (rem / dur)))
}

// Settle loaded state: if a timer was running when the shell exited and its
// deadline already passed while away, pause it without firing a stale alarm.
// If its deadline is still in the future, recompute remainingSec and keep running.
function settleLoadedState(state, nowMsVal) {
  var now = nowMsVal !== undefined ? nowMsVal : Date.now()
  var t = state.timer
  state.stats = ensureTodayStats(state.stats, now)
  if (t.status === STATUS_RUNNING) {
    if (state.settings.continuousMode === true) {
      if (t.startMs > 0 && t.startMs <= now) {
        t.elapsedSec = elapsedFromStart(t.startMs, now)
      } else {
        t.status = STATUS_PAUSED
        t.startMs = 0
      }
      return state
    }
    if (!t.deadlineMs || t.deadlineMs <= now) {
      t.status = STATUS_PAUSED
      t.deadlineMs = 0
      if (typeof t.remainingSec !== "number" || t.remainingSec <= 0) {
        t.remainingSec = phaseDurationSec(t.phase, state.settings)
      }
    } else {
      t.remainingSec = remainingFromDeadline(t.deadlineMs, now)
    }
  }
  return state
}

function startTimer(state, nowMsVal) {
  var now = nowMsVal !== undefined ? nowMsVal : Date.now()
  var t = state.timer
  if (state.settings.continuousMode === true) {
    t.elapsedSec = 0
    t.startMs = now
    t.deadlineMs = 0
    t.status = STATUS_RUNNING
    return state
  }
  var dur = phaseDurationSec(t.phase, state.settings)
  t.phaseDurationSec = dur
  t.remainingSec = dur
  t.deadlineMs = now + dur * 1000
  t.status = STATUS_RUNNING
  return state
}

function pauseTimer(state, nowMsVal) {
  var now = nowMsVal !== undefined ? nowMsVal : Date.now()
  var t = state.timer
  if (t.status !== STATUS_RUNNING) return state
  if (state.settings.continuousMode === true) {
    t.elapsedSec = elapsedFromStart(t.startMs, now)
    t.startMs = 0
    t.status = STATUS_PAUSED
    return state
  }
  t.remainingSec = remainingFromDeadline(t.deadlineMs, now)
  t.deadlineMs = 0
  t.status = STATUS_PAUSED
  return state
}

function resumeTimer(state, nowMsVal) {
  var now = nowMsVal !== undefined ? nowMsVal : Date.now()
  var t = state.timer
  if (t.status !== STATUS_PAUSED) return state
  if (state.settings.continuousMode === true) {
    t.startMs = now - (t.elapsedSec || 0) * 1000
    t.status = STATUS_RUNNING
    return state
  }
  if (t.remainingSec <= 0) t.remainingSec = phaseDurationSec(t.phase, state.settings)
  t.deadlineMs = now + t.remainingSec * 1000
  t.status = STATUS_RUNNING
  return state
}

function resetTimer(state) {
  var t = state.timer
  var dur = phaseDurationSec(t.phase, state.settings)
  t.status = STATUS_STOPPED
  t.deadlineMs = 0
  t.startMs = 0
  t.elapsedSec = 0
  t.phaseDurationSec = dur
  t.remainingSec = dur
  return state
}

function setPhase(state, newPhase, nowMsVal) {
  if ([PHASE_WORK, PHASE_SHORT_BREAK, PHASE_LONG_BREAK].indexOf(newPhase) === -1) return state
  if (state.timer.phase === newPhase) return state
  if (state.settings.continuousMode === true) {
    state.timer.phase = newPhase
    return state
  }
  var wasRunning = state.timer.status === STATUS_RUNNING
  state.timer.phase = newPhase
  if (wasRunning && state.settings.continueOnPhaseSwitch !== false) {
    return startTimer(state, nowMsVal)
  }
  return resetTimer(state)
}

function skipPhase(state) {
  var t = state.timer
  if (t.phase === PHASE_WORK) {
    t.completedWorkPhases++
    t.phase = nextBreakPhase(t.completedWorkPhases, state.settings)
  } else {
    t.phase = PHASE_WORK
  }
  return resetTimer(state)
}

function completePhase(state, nowMsVal) {
  var now = nowMsVal !== undefined ? nowMsVal : Date.now()
  var t = state.timer
  var finishedPhase = t.phase
  state.stats = ensureTodayStats(state.stats, now)
  if (finishedPhase === PHASE_WORK) {
    t.completedWorkPhases++
    state.stats.completedSessions++
    state.stats.focusSec += Math.max(0, Math.floor(t.phaseDurationSec || state.settings.workSec))
    t.phase = nextBreakPhase(t.completedWorkPhases, state.settings)
  } else {
    t.phase = PHASE_WORK
  }
  t.status = STATUS_STOPPED
  t.deadlineMs = 0
  t.remainingSec = phaseDurationSec(t.phase, state.settings)
  t.phaseDurationSec = t.remainingSec
  return { state: state, finishedPhase: finishedPhase }
}

function shouldAutoStart(state) {
  if (state.timer.phase === PHASE_WORK) return state.settings.autoStartWork === true
  return state.settings.autoStartBreaks === true
}

function cycleIndex(completedWorkPhases, longBreakInterval) {
  var interval = Math.max(1, Math.floor(Number(longBreakInterval) || 4))
  return (Math.max(0, Math.floor(Number(completedWorkPhases) || 0)) % interval)
}

if (typeof module !== "undefined") {
  module.exports = {
    PHASE_WORK: PHASE_WORK,
    PHASE_SHORT_BREAK: PHASE_SHORT_BREAK,
    PHASE_LONG_BREAK: PHASE_LONG_BREAK,
    STATUS_STOPPED: STATUS_STOPPED,
    STATUS_RUNNING: STATUS_RUNNING,
    STATUS_PAUSED: STATUS_PAUSED,
    localDateKey: localDateKey,
    defaultSettings: defaultSettings,
    defaultState: defaultState,
    sanitizeSettings: sanitizeSettings,
    ensureTodayStats: ensureTodayStats,
    parse: parse,
    serialize: serialize,
    phaseDurationSec: phaseDurationSec,
    phaseLabel: phaseLabel,
    nextBreakPhase: nextBreakPhase,
    formatTime: formatTime,
    formatClockTime: formatClockTime,
    remainingFromDeadline: remainingFromDeadline,
    elapsedFromStart: elapsedFromStart,
    progress: progress,
    settleLoadedState: settleLoadedState,
    startTimer: startTimer,
    pauseTimer: pauseTimer,
    resumeTimer: resumeTimer,
    resetTimer: resetTimer,
    setPhase: setPhase,
    skipPhase: skipPhase,
    completePhase: completePhase,
    shouldAutoStart: shouldAutoStart,
    cycleIndex: cycleIndex
  }
}

