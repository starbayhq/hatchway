import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../core/Windows.js" as WindowList

// The open windows as Hyprland lists them, and what can be done to one. An
// address goes into a command, so anything that doesn't look like one is refused.
Item {
  id: service

  required property var host
  property var waiting: []
  readonly property bool browsing: service.host.activeView === "windows"
  readonly property bool hasKeyboard: service.host.launcherHasKeyboard
  onHasKeyboardChanged: if (!service.hasKeyboard) service.cancelPendingCloses()
  onBrowsingChanged: if (!service.browsing) {
    refreshTimer.stop()
    service.cancelPendingCloses()
  }

  // Remember when each address last closed during this opening. A browser
  // can reuse both the address and the process for a different window.
  property var generations: ({})
  property int revision: 0
  Connections {
    target: service.host.desktop === "hyprland" && (service.browsing || service.waiting.length || service.focusing || service.closing) ? Hyprland : null
    function onRawEvent(event) {
      switch (event.name) {
        case "closewindow":
          var address = WindowList.addressOf(String(event.data || "").trim().replace(/^(?:0x)?/i, "0x"))
          if (address) service.clientsChanged(address)
          break
        case "openwindow": service.clientsChanged(); break
        case "windowtitle": case "windowtitlev2": case "movewindow": case "movewindowv2":
        case "fullscreen": case "renameworkspace": case "changefloatingmode":
          if (service.browsing) service.clientsChanged()
          break
      }
    }
  }
  // Title changes can arrive in bursts. Keep a deadline from the first
  // event so a continuously updating terminal title still gets through.
  function scheduleUpdate() { if (service.browsing && !refreshTimer.running) refreshTimer.start() }
  Timer { id: refreshTimer; interval: 50; onTriggered: service.changed() }

  readonly property var active: ToplevelManager.activeToplevel
  // The window you are in, or were in when the launcher opened: it has the
  // keyboard now. Null on an empty workspace.
  property QtObject front: null
  Binding on front { when: !service.host.launcherOpen; value: service.active; restoreMode: Binding.RestoreNone }

  // A lookup can outlive the key that dismissed the launcher. Neither that
  // reply nor a focus retry belongs to the next opening.
  function opened() {
    service.waiting = []
    service.generations = {}
    service.revision = 0
    service.focusing = ""
    clients.cancel()
    focusProcess.cancel()
  }

  // Refreshing the view can join a lookup. An action must check a list
  // taken after the key was pressed, even with a refresh already in flight.
  function list(callback, refresh) {
    service.waiting = service.waiting.concat([callback])
    if (!refresh || service.waiting.length === 1) service.readClients()
  }
  function forget(callback) {
    service.waiting = service.waiting.filter((other) => other !== callback)
    if (!service.waiting.length) clients.cancel()
  }
  signal changed()
  function clientsChanged(closed) {
    service.revision++
    if (closed) {
      service.generations[closed] = service.revision
      if (service.closing) service.closing.pending = service.closing.pending.filter(a => a !== closed)
      if (closed === service.focusing) {
        service.focusing = ""
        focusProcess.cancel()
        service.host.toast("failure", "That window is no longer open")
      }
    }
    if (service.waiting.length) service.changed() // Let the view join an action's lookup.
    else service.scheduleUpdate()
  }
  Connections {
    target: ToplevelManager.toplevels
    function onValuesChanged() { service.clientsChanged() }
  }
  function readClients(retry) {
    var revision = service.revision
    clients.queue({ script: "exec timeout -k 0.2 1 hyprctl clients -j",
      done: (text, code) => service.answer(text, code, revision, retry) })
  }
  function answer(text, code, revision, retry) {
    // Retry once. Continuous changes mustn't keep a key waiting forever.
    var stale = revision !== service.revision
    if (stale && !retry) { service.readClients(true); return }
    if (stale) service.scheduleUpdate()
    var list = null
    if (code === 0) {
      try { list = WindowList.clients(JSON.parse(text), service.generations) } catch (e) {}
      // A close during this read invalidates that address even on retry.
      if (list && stale) list = list.filter(c => c.generation <= revision)
    }
    var callbacks = service.waiting, timedOut = [124, 137, 9].includes(code)
    service.waiting = []
    for (var callback of callbacks) callback(list || [], list !== null, timedOut)
  }

  Script { id: clients }

  // hyprctl can exit successfully with an error from the compositor.
  readonly property string dispatchScript: '
    set -o pipefail
    send() { local reply; reply=$(hyprctl dispatch "$@" 2>/dev/null) && [[ $reply == ok ]]; }
    dispatch() { send "$1" || send "$2" "$3"; }
  '

  // ---------------------------------------------------------------- focus

  // Focusing the window is what moves you to its workspace. `bring` moves it to
  // the workspace in front of you first. Fullscreen is applied after focus.
  function switchTo(address, options) {
    if (!WindowList.addressOf(address)) return
    // Apps have just looked up their windows. A switcher row may have
    // been on screen for a while, even after its address was reused.
    if (!options.targetKey) { service.focusWindow(address, options.bring ? "here" : ""); return }
    service.list(function(current, valid) {
      var client = current.find((c) => c.address === address && WindowList.targetKey(c) === options.targetKey)
      if (!client) { service.host.toast("failure", valid ? "That window is no longer open" : "Could not check which windows are open"); return }
      if (options.restoreTo && WindowList.minimizedFrom(client) !== options.restoreTo) {
        service.host.toast("failure", "Original workspace changed. Check the window again.")
        return
      }
      var destination = options.restoreTo || (options.bring || WindowList.isMinimized(client) ? "here" : "")
      service.focusWindow(address, destination, options.fullscreen)
    })
  }
  // Keep following close events through the keyboard handoff and retries.
  property string focusing: ""
  function focusWindow(address, destination, fullscreen) {
    service.focusing = address
    service.host.whenHidden(function() {
      if (service.focusing !== address) return
      focusProcess.queue({
        timeout: 2, script: service.focusScript, parameters: [address, destination, fullscreen || ""],
        done: function(output, code) {
          service.focusing = ""
          if (code) service.host.toast("failure", code === 3 ? "Could not change fullscreen" : "Could not switch to that window")
        }
      })
    })
  }
  Script { id: focusProcess }

  // Each dispatch is tried in Hyprland's Lua form, then in its classic one. The
  // focus is retried for half a second in case it still lands early. As in
  // Omarchy's dock, raising a tiled window would change the cycling order.
  readonly property string focusScript: service.dispatchScript + '
    window="window = \\"address:$1\\""
    if [[ $2 ]]; then
      workspace=$2
      if [[ $workspace == here ]]; then workspace=$(hyprctl activeworkspace -j | jq -r .id) || exit 1; fi
      [[ $workspace =~ ^[1-9][0-9]*$ ]] || exit 1
      dispatch "hl.dsp.window.move({ workspace = \\"$workspace\\", $window })" movetoworkspacesilent "$workspace,address:$1" || exit 1
    fi
    for _ in {1..10}; do
      dispatch "hl.dsp.focus({ $window })" focuswindow "address:$1"
      active=$(hyprctl activewindow -j | jq -r "[.address, .floating] | @tsv") || exit 1
      read -r address floating <<<"$active"
      [[ $address == "$1" ]] && break
      sleep 0.05
    done
    [[ $address == "$1" ]] || exit 1
    if [[ $floating == true ]]; then dispatch "hl.dsp.window.alter_zorder({ mode = \\"top\\", $window })" alterzorder "top,address:$1"; fi
    [[ $3 ]] || exit 0
    send "hl.dsp.window.fullscreen({ mode = \\"fullscreen\\", action = \\"$3\\", $window })" && exit 0

    # The classic dispatcher toggles the focused window. Check both
    # the address and the state again before using it.
    active=$(hyprctl activewindow -j | jq -r "[.address, (.fullscreen // 0)] | @tsv") || exit 3
    read -r address mode <<<"$active"
    [[ $address == "$1" && $mode =~ ^[0-3]$ ]] || exit 3
    if [[ $3 == set && $mode -lt 2 || $3 == unset && $mode -ge 2 ]]; then send fullscreen 0 || exit 3; fi'

  // Ask each window to close, as its own close button does. Check one
  // fresh list and send the requests in order, even for a large group.
  property var closing: null
  Script { id: closer }
  function cancelPendingCloses() {
    var group = service.closing
    if (!group) return
    // A verified batch can finish. Drop anything still waiting for a lookup.
    if (!group.check) { group.later.clear(); return }
    service.forget(group.check)
    service.closing = null
  }
  function close(keys) {
    // Ctrl+D on another row can arrive before the first close finishes.
    var group = service.closing
    if (group) {
      for (var key of keys) if (!group.keys.includes(key)) group.later.add(key)
      return
    }
    group = { keys, pending: [], later: new Set() }
    group.check = (current, valid) => service.beginClose(group, current, valid)
    service.closing = group
    service.list(group.check)
  }
  function beginClose(group, current, valid) {
    if (group !== service.closing) return
    group.check = null
    if (!valid) { service.finishClose("Could not check which windows are open"); return }
    var matches = WindowList.targets(current, group.keys)
    if (matches.length !== group.keys.length) service.changed()
    if (!matches.length) { service.finishClose("That window is no longer open"); return }
    group.pending = matches.map(c => c.address)
    group.until = Date.now() + 3000
    service.closeNext()
  }
  // Give close events a chance to remove retired addresses between
  // requests. Share one time budget across the whole group.
  function closeNext(output, code) {
    var group = service.closing
    if (code) group.failed = true
    var remaining = Math.min(3000, group.until - Date.now())
    if (group.pending.length && remaining > 0) {
      closer.queue({ timeout: remaining / 1000, parameters: [group.pending.shift()], done: service.closeNext,
        script: service.dispatchScript + 'dispatch "hl.dsp.window.close({ window = \\"address:$1\\" })" closewindow "address:$1"' })
      return
    }
    var error = group.keys.length === 1 ? "Could not close that window" : "Could not close every window"
    service.finishClose(group.failed || group.pending.length ? error : "")
  }
  function finishClose(error) {
    var later = service.closing.later
    service.closing = null
    if (error) service.host.toast("failure", error)
    if (later.size) service.close(Array.from(later))
  }
}
