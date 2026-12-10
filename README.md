# FocusFlow v2

A fast, focused Pomodoro timer plugin for [Omarchy](https://omarchy.org) — built around a Swiss-chronograph dial, crisp escapement tick audio, and zero UI clutter.

![FocusFlow v2 Bar States](assets/bar.png)

![FocusFlow v2 Timer](assets/timer.png)

## Why v2

FocusFlow v1 bundled Kanban boards, To-Do lists, multi-space state, a fullscreen overlay, and Obsidian sync. **v2** strips everything down to do **one thing exceptionally well**: a responsive, drift-free Pomodoro timer that stays out of your way.

- **Lightweight & Optimized** — Lazy-loads the popup (`Panel.qml`) on first open, uses flat reactive properties (no per-second JSON deep-clones), and writes state to disk only on transitions or settings changes.
- **Deadline-Locked 1Hz Tick Engine** — Schedules each beat 30ms past the next integer-second boundary of `deadlineMs`, eliminating software timer drift and 1-second pauses.
- **Zero-Spawn Audio** — Plays normalized `tick.wav` (`-0.6 dBFS`) and clean 4.2s `alarm.wav` via `QtMultimedia.SoundEffect` with `/usr/bin/pw-play` fallback.
- **Horizontal & Vertical Bar Ready** — Uses Omarchy's native `OpticalGlyph` (`Style.bar.iconSize`) and adapts cleanly between top/bottom bars (`[ring] 15:32`) and left/right vertical bars (stacked `MM` / `SS`).
- **Actionable Notifications** — Clicking a phase-completion notification immediately starts the next phase (or opens the timer when auto-started).
- **Every Extra Toggleable** — All optional behaviors and visual details can be toggled individually in Settings.

---

## How It Works

```text
BarWidget.qml (always active, lightweight)
 ├── Deadline-locked Timer (scheduleNextTick -> remainingFromDeadline)
 ├── QtMultimedia.SoundEffect (tick.wav / alarm.wav) + pw-play fallback
 ├── ShellIpc ("focusflow-v2") -> single-flight ticks, alarms & CLI control
 ├── FileView (~/.local/state/omarchy/focusflow-v2.json, transition writes only)
 └── Loader (active: false until opened) ──▶ Panel.qml (KeyboardPanel)
                                              ├── Timer view (dial + controls)
                                              └── Settings view (all toggles)
```

1. **Timing & Reload Safety**: When a session starts or resumes, `TimerModel.js` stores a wall-clock `deadlineMs`. On each tick, remaining seconds are derived from `deadlineMs - Date.now()`. If the shell reloads mid-session, the countdown picks up seamlessly; if the deadline passed while suspended or powered off, `settleLoadedState()` settles cleanly into `paused` without firing a stale alarm.
2. **Multi-Monitor Deduplication**: `ShellIpc` registers with Omarchy's `IpcRegistry` so only the lead bar instance plays tick sounds and routes `phaseDone` notifications/alarms once, while all mounted instances stay synced through `FileView`.
3. **Phase Switching**: Clicking the active phase pill is a safe no-op. Switching between `Focus`, `Short`, and `Long` while running preserves momentum by immediately starting the chosen phase (configurable via `continueOnPhaseSwitch`).

---

## Settings

![FocusFlow v2 Settings](assets/settings.png)

All timing, audio, and optional UI features live in the in-panel **Settings** view (`S` / gear icon) or in `shell.json` under `focusflow-v2`:

| Setting | Default | Description |
|---|---|---|
| `workSec` | `1500` (25m) | Focus session duration (seconds) |
| `shortBreakSec` | `300` (5m) | Short break duration (seconds) |
| `longBreakSec` | `900` (15m) | Long break duration (seconds) |
| `longBreakInterval` | `4` | Focus cycles before a long break |
| `tickEnabled` | `true` | Play escapement tick every second while running |
| `tickVolume` | `0.35` | Tick loudness (`0.0`–`1.0`) |
| `alarmEnabled` | `true` | Play completion chime on phase end |
| `alarmVolume` | `0.60` | Alarm loudness (`0.0`–`1.0`) |
| `soundMuted` | `false` | Master mute for tick & alarm (`M`) |
| `autoStartBreaks` | `false` | Automatically start break when focus ends |
| `autoStartWork` | `false` | Automatically start focus when break ends |
| `continueOnPhaseSwitch` | `true` | Keep running when switching Focus ↔ Break |
| `notificationsEnabled` | `true` | Desktop notification with click-to-start action |
| `showBarRing` | `true` | Show circular progress ring in the bar |
| `showBarTimeWhenIdle` | `false` | Keep duration readout visible when stopped |
| `showPresets` | `true` | Show duration presets (`15/25/45/60m`) & live `±min` nudges |
| `showDialDetails` | `true` | Show 60-tick chronograph marks & `→ HH:MM` finish time |
| `showSessionStats` | `true` | Track today's completed focus sessions & minutes |

---

## Install & Usage

```bash
omarchy plugin add https://github.com/kamal-v8/flowfocus --enable
omarchy bar put focusflow-v2 --section right
```

### Bar Controls
- **Left-click**: Open / close the timer panel
- **Right-click**: Start / pause / resume timer
- **Middle-click**: Reset current phase

### Panel Shortcuts
| Key | Action |
|---|---|
| `Space` | Start / pause / resume |
| `R` | Reset current phase |
| `N` | Skip to next phase |
| `M` | Mute / unmute all sounds |
| `S` / `Tab` | Toggle Timer / Settings |
| `1` / `2` / `3` | Switch to Focus / Short / Long |
| `Esc` | Close panel |

### CLI / IPC Control
```bash
omarchy-shell focusflow-v2 toggle
omarchy-shell focusflow-v2 start
omarchy-shell focusflow-v2 reset
omarchy-shell focusflow-v2 open
```

---

## Repository Structure

```text
.
├── manifest.json       # Omarchy plugin manifest & settings schema (id: focusflow-v2)
├── BarWidget.qml       # Bar widget, deadline-locked ticker, audio & IPC
├── Panel.qml           # Lazy-loaded chronograph timer & settings popup
├── TimerModel.js       # Pure state machine, deadline math & sanitization
├── sounds/             # Normalized tick.wav/ogg & clean 4.2s alarm.wav/ogg
├── assets/             # UI screenshots (timer.png, settings.png, bar.png)
├── README.md
└── LICENSE
```

State is saved at `~/.local/state/omarchy/focusflow-v2.json`. Custom sounds can be swapped directly in `sounds/`.

## License

MIT — see [LICENSE](LICENSE).
