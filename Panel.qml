import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Pomodoro focus timer. The bar shows only the phase icon; clicking it opens
// a popup with the countdown, progress, and start/pause/reset/skip controls.
//
// Work phases auto-advance into a break with a desktop notification; breaks
// pause on completion so a work session only ever starts on a deliberate
// click.
Panel {
  id: root
  moduleName: "pomodoro"
  ipcTarget: "pomodoro"

  readonly property int workMinutes: setting("workMinutes", 25)
  readonly property int breakMinutes: setting("breakMinutes", 5)
  readonly property int longBreakMinutes: setting("longBreakMinutes", 15)
  readonly property int sessionsUntilLongBreak: setting("sessionsUntilLongBreak", 4)

  PersistentProperties {
    id: state
    reloadableId: "pomodoro-timer"
    property string phase: "work"
    property int remainingSeconds: root.workMinutes * 60
    property bool running: false
    property int completedWorkSessions: 0
  }

  // Nerd Font glyph, not an emoji — bar icons stay monochrome (theme
  // foreground) rather than pulling in a color emoji font.
  readonly property string icon: ""
  readonly property string phaseLabel: state.phase === "work" ? "Focus" : (state.phase === "longBreak" ? "Long break" : "Break")
  readonly property int phaseDuration: durationFor(state.phase)
  readonly property real fraction: phaseDuration > 0 ? state.remainingSeconds / phaseDuration : 0
  readonly property string timeText: formatTime(state.remainingSeconds)
  readonly property string statusText: state.running ? phaseLabel : phaseLabel + " (paused)"
  readonly property string tooltipText: phaseLabel + " — " + timeText + (state.running ? "" : ", paused")

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function formatTime(totalSeconds) {
    var m = Math.floor(totalSeconds / 60)
    var s = totalSeconds % 60
    return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
  }

  function durationFor(phase) {
    if (phase === "work") return root.workMinutes * 60
    if (phase === "longBreak") return root.longBreakMinutes * 60
    return root.breakMinutes * 60
  }

  function toggleRunning() {
    state.running = !state.running
  }

  function resetPhase() {
    state.running = false
    state.remainingSeconds = durationFor(state.phase)
  }

  function completePhase() {
    if (state.phase === "work") {
      state.completedWorkSessions += 1
      var isLong = (state.completedWorkSessions % root.sessionsUntilLongBreak) === 0
      state.phase = isLong ? "longBreak" : "break"
      state.remainingSeconds = durationFor(state.phase)
      state.running = true
      notify("Pomodoro", isLong ? "Long break — nice work!" : "Break time — step away")
    } else {
      state.phase = "work"
      state.remainingSeconds = durationFor("work")
      state.running = false
      notify("Pomodoro", "Break's over — back to work")
    }
  }

  Process { id: notifyProcess }

  function notify(summary, body) {
    if (notifyProcess.running) return
    notifyProcess.command = ["notify-send", "-a", "Pomodoro", summary, body]
    notifyProcess.running = true
  }

  Timer {
    interval: 1000
    repeat: true
    running: state.running
    onTriggered: {
      if (state.remainingSeconds > 0) {
        state.remainingSeconds -= 1
        if (state.remainingSeconds === 0) root.completePhase()
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.icon
    active: state.running
    tooltipText: root.tooltipText
    onPressed: function(b) {
      if (b === Qt.RightButton) root.resetPhase()
      else if (b === Qt.MiddleButton) root.completePhase()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(280))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onActivateRequested: root.toggleRunning()

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(14)

        // ---------- Hero: icon · title/status · countdown ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroTime.implicitHeight)

          Text {
            id: heroIcon
            text: root.icon
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.space(14)
            anchors.right: heroTime.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: "Pomodoro"
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }

            Text {
              text: root.statusText.toUpperCase()
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }

          Text {
            id: heroTime
            text: root.timeText
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.displayLarge
            font.bold: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        // ---------- Time-remaining progress bar ----------
        Item {
          width: parent.width
          implicitHeight: Style.space(8)

          Rectangle {
            id: track
            anchors.fill: parent
            radius: height / 2
            color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.12)
          }

          Rectangle {
            anchors.left: track.left
            anchors.verticalCenter: track.verticalCenter
            height: track.height
            radius: track.radius
            color: root.bar.foreground
            width: Math.max(track.height, track.width * root.fraction)

            Behavior on width { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
          }
        }

        PanelSeparator {
          foreground: root.bar.foreground
        }

        // ---------- Controls ----------
        Row {
          width: parent.width
          spacing: Style.space(6)

          Button {
            width: (parent.width - parent.spacing * 2) / 3
            text: state.running ? "Pause" : "Start"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            horizontalPadding: Style.spacing.controlPaddingX
            verticalPadding: Style.spacing.controlPaddingY
            bordered: true
            active: state.running
            onClicked: root.toggleRunning()
          }

          Button {
            width: (parent.width - parent.spacing * 2) / 3
            text: "Reset"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            horizontalPadding: Style.spacing.controlPaddingX
            verticalPadding: Style.spacing.controlPaddingY
            bordered: true
            onClicked: root.resetPhase()
          }

          Button {
            width: (parent.width - parent.spacing * 2) / 3
            text: "Skip"
            foreground: root.bar.foreground
            fontFamily: root.bar.fontFamily
            horizontalPadding: Style.spacing.controlPaddingX
            verticalPadding: Style.spacing.controlPaddingY
            bordered: true
            onClicked: root.completePhase()
          }
        }

        Text {
          width: parent.width
          text: "Sessions completed: " + state.completedWorkSessions
          color: root.bar.foreground
          opacity: 0.6
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }
    }
  }
}
