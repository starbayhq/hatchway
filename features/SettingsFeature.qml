import QtQuick
import Quickshell.Wayland
import qs.Commons
import "../core/Matcher.js" as Matcher
import "../core/Ranker.js" as Ranker
import "../core/RootSearch.js" as RootSearch
import "../core/Schema.js" as Schema
import "../core/Settings.js" as Settings
import "../core/Web.js" as Web

// Hatchway Settings (Ctrl+,): everything config.json and settings.json hold,
// and the commands you disabled or gave an alias.
Feature {
  id: settings

  required property var currencyNames
  onCurrencyNamesChanged: Settings.addCurrencies(settings.currencyNames)

  kinds: ["settings", "setting", "setting-text"]
  prefixes: ["settings:", "setting:", "setting-option:", "setting-add:", "setting-enable:", "setting-alias:", "setting-file"]
  candidates: [RootSearch.command({
    id: "builtin:settings", title: "Hatchway Settings", glyph: "\uf013", viewTitle: "Hatchway Settings",   // nf-fa-cog
    hotkey: "Ctrl ,", keywords: ["settings", "preferences", "options", "configure", "config", "disabled commands", "aliases"]
  })]

  // Opening a match only navigates. Even a toggle needs a separate choice.
  function titleFor(target) {
    var names = { "Clipboard History": "Clipboard", logbookUrl: "Logbook", webSearches: "Search Engine" }
    return (names[target] || target) + " Settings"
  }
  function match(query) {
    var target = Settings.shortcut(query)
    if (!target || !settings.isOn("builtin:settings")) return null
    var item = Settings.SETTINGS.find((s) => s.key === target)
    return { id: "settings:" + target, title: item ? item.title : settings.titleFor(target),
      subtitle: item ? item.section : "", typeLabel: item ? "Setting" : "", glyph: "\uf013" }
  }
  function openTarget(target) {
    if (Settings.SETTINGS.some((s) => s.section === target))
      return { push: { kind: "settings", title: settings.titleFor(target), section: target } }
    return { push: { kind: "settings", title: "Hatchway Settings", focusId: "setting:" + Settings.find(target).key } }
  }

  function viewSpec(view) {
    if (view.kind === "setting-text") return {
      layout: "prompt", placeholder: "Type it, then press ↵", submitTitle: "Save",
      empty: { glyph: "\uf013", title: view.title, message: Settings.find(view.key).hint || Settings.find(view.key).about + "." }
    }
    var one = view.kind === "setting"
    return {
      layout: "list", placeholder: one ? view.title + "…" : "Search settings…", iconless: one, startOnChecked: one,
      empty: { glyph: "\uf013", title: "Nothing to Choose", noMatchTitle: "No Matches", noMatchMessage: one ? "Nothing here has that name." : "No setting has that name." }
    }
  }

  // ------------------------------------------------------------ the values

  readonly property var store: settings.host.settings
  readonly property var general: settings.store.loaded ? settings.store.doc.general : ({})
  readonly property var config: settings.host.config
  onConfigChanged: settings.kinds.forEach((kind) => settings.host.rowsChanged(kind))
  onGeneralChanged: settings.kinds.forEach((kind) => settings.host.rowsChanged(kind))

  function valueOf(setting) { return setting.general ? settings.general[setting.key] : settings.config[setting.key] }
  function defaultOf(setting) { return setting.general ? Schema.generalDefaults[setting.key] : Schema.configDefaults[setting.key] }
  function save(setting, value) {
    if (setting.general) settings.updateGeneral({ [setting.key]: value })
    else settings.host.saveConfig(setting.key, value)
  }

  function updateGeneral(patch) {
    for (var key in patch) {
      if (!Schema.generalDefaults.hasOwnProperty(key)) throw new Error("Unknown general setting " + key)
      if (!Schema.validGeneralValue(key, patch[key])) throw new Error("“" + String(patch[key]) + "” does not fit " + key)
    }
    settings.store.update(function(doc) { Object.assign(doc.general, patch) })
    return settings.general
  }

  // What a value of a list is called, and what could go in it.
  function nameOf(setting, value) {
    if (setting.key === "webSearches") return Web.ENGINES[value]?.title || value
    return setting.key === "clipboardDisabledApplications" ? settings.host.appFor(value).name : value
  }
  function offersFor(setting) {
    if (setting.key === "webSearches") return Object.keys(Web.ENGINES)
    if (setting.key !== "clipboardDisabledApplications") return []
    return [...new Set(ToplevelManager.toplevels.values.map((t) => t.appId))].filter(Boolean)
  }

  // ------------------------------------------------------------------ rows

  function sections(request) {
    var out = settings.sectionsFor(request.view), query = request.query.trim()
    if (!query) return out
    var all = [].concat(...out.map((s) => s.rows))
    var rows = Ranker.rank(all, query, { hits: Matcher.hits(all, query, true) })
    return rows.length ? [{ id: "results", title: "", rows: rows }] : []
  }

  function sectionsFor(view) {
    if (view.kind === "setting") {
      var setting = Settings.find(view.key)
      return Settings.optionSections(setting, settings.valueOf(setting), settings.nameOf, settings.offersFor(setting))
    }
    var out = Settings.sections(Object.assign({}, settings.config, settings.general), settings.nameOf)
    if (view.section) return out.filter((s) => s.title === view.section)
    var commands = settings.store.loaded ? settings.store.doc.commands : {}, ids = Object.keys(commands)
    var off = settings.commandRows("setting-enable:", ids.filter((id) => commands[id].enabled === false), ["disabled commands"], () => ({ typeLabel: "Off" }))
    var aliased = settings.commandRows("setting-alias:", ids.filter((id) => commands[id].alias), ["alias", "aliases"], (id) => ({ alias: RootSearch.aliasOf(commands[id]) }))
    var advanced = out.pop()
    advanced.rows.push({ id: "setting-file", title: "Open Config File", subtitle: settings.host.paths.configFile.replace(settings.host.paths.home, "~"), glyph: "\uf0ad", keywords: ["config.json", "edit"] })
    if (off.length) out.push({ id: "settings-disabled", title: "Disabled Commands", rows: off })
    if (aliased.length) out.push({ id: "settings-aliases", title: "Aliases", rows: aliased })
    return out.concat([advanced])
  }

  function commandRows(prefix, ids, keywords, extra) {
    return ids.map((id) => {
      var c = settings.host.root.byId[id] || { title: id, subtitle: "Not installed", glyph: "\uf059" }   // nf-fa-question_circle
      return Object.assign({ id: prefix + id, title: c.title, subtitle: c.subtitle, glyph: c.glyph, glyphFont: c.glyphFont, iconName: c.iconName, keywords: keywords.concat(c.keywords || []) }, extra(id))
    }).sort((a, b) => a.title.localeCompare(b.title))
  }

  // --------------------------------------------------------------- actions

  // {setting, option, command}: whichever parts the row's id names.
  function parse(id) {
    if (id.startsWith("settings:")) return { kind: "jump", target: id.slice("settings:".length) }
    var m = id.match(/^setting(-option|-add|-enable|-alias|-file)?:?(.*)$/)
    var kind = m[1] || "", rest = m[2]
    if (kind === "-enable" || kind === "-alias") return { kind: kind, command: rest }
    if (kind === "-file") return { kind: kind }
    if (kind !== "-option") return { kind: kind, setting: Settings.find(rest) }
    var colon = rest.indexOf(":"), setting = Settings.find(rest.slice(0, colon)), text = rest.slice(colon + 1)
    return { kind: kind, setting: setting, option: setting.unit ? Number(text) : text }
  }

  function actions(id) {
    var row = settings.parse(id)
    switch (row.kind) {
      case "jump": return [{ id: "open", title: "Show in Settings", shortcut: "↵", icon: "settings", section: "primary" }]
      case "":
        var extra = row.setting.key === "logbookUrl" ? settings.host.notebook.actions(id) : null
        return Settings.actionsFor(row.setting, settings.valueOf(row.setting), settings.defaultOf(row.setting), extra)
      case "-option": return Settings.optionActions(row.setting, settings.valueOf(row.setting), row.option)
      case "-add": return [{ id: "open", title: "Add " + row.setting.noun, shortcut: "↵", section: "primary", icon: "edit" }]
      case "-enable": return [{ id: "open", title: "Enable Command", shortcut: "↵", section: "primary", icon: "enable" }]
      case "-alias": return [{ id: "open", title: "Change Alias", shortcut: "↵", section: "primary", icon: "alias" },
        { id: "remove", title: "Remove Alias", shortcut: "Ctrl D", section: "delete", icon: "aliasRemove" }]
    }
    return [{ id: "open", title: "Open Config File", shortcut: "↵", section: "primary", icon: "open" }]
  }

  function about(id) {
    var row = settings.parse(id), s = row.setting
    if (row.kind === "jump") return [{ label: "Hatchway Settings", value: Settings.SETTINGS.find((item) => item.key === row.target)?.title || row.target }]
    if (!s || row.kind) return []
    return [{ label: "Title", value: s.title }, { label: "What It Does", value: s.about },
      { label: "Value", value: [].concat(settings.valueOf(s)).join(", ") }, { label: "Default", value: [].concat(settings.defaultOf(s)).join(", ") },
      { label: "Name", value: s.key + (s.general ? "" : " in config.json") }].filter((r) => r.value !== "")
  }

  function confirmation(action, id) {
    var row = settings.parse(id)
    if (row.setting?.key !== "clipboardHistoryDuration") return null
    var value = settings.valueOf(row.setting), next = row.kind === "-option" ? row.option : action === "reset" ? settings.defaultOf(row.setting) : value
    if (!Settings.dropsCopies(value, next)) return null
    return { title: "Delete Older Copies?", message: "Copies older than " + Settings.valueTitle(row.setting, next).toLowerCase() + " are deleted. Pinned ones stay.", primary: "Delete", destructive: true }
  }

  function perform(action, id, request) {
    var row = settings.parse(id), root = settings.host.root, setting = row.setting
    if (row.kind === "jump") return settings.openTarget(row.target)
    if (row.kind === "-file" || action === "open-config") {
      Util.execArgv(["omarchy-launch-editor", settings.host.paths.configFile])
      return { close: true }
    }
    if (row.kind === "-enable") {
      root.updateCommand(row.command, function(s) { delete s.enabled })
      return { toast: { style: "success", title: (root.byId[row.command] || { title: row.command }).title + " enabled" } }
    }
    if (row.kind === "-alias" && action !== "remove") return root.perform("set-alias", row.command, {})
    // Also of a command that is gone.
    if (row.kind === "-alias") {
      root.setAlias(row.command, "", request.alias)
      return { toast: { style: "success", title: "Alias removed" } }
    }
    var value = settings.valueOf(setting)
    if (setting.key === "logbookUrl" && action.startsWith("logbook:")) {
      var parts = action.split("/")
      return settings.host.notebook.perform(parts[1] || "check", parts[0])
    }
    if (row.kind === "-add") return settings.ask(setting, "Add " + setting.noun)
    if (row.kind === "-option") return settings.choose(action, setting, value, row.option)
    if (action === "reset" || setting.type === "toggle") {
      settings.save(setting, action === "reset" ? settings.defaultOf(setting) : !value)
      return {}
    }
    if (setting.key === "logbookUrl" && !value) {
      var suggested = settings.host.notebook.quickLogAddress()
      if (suggested) return settings.ask(setting, "Use Quick Log’s address?", suggested)
    }
    if (setting.type === "number" || setting.type === "address") return settings.ask(setting, setting.title, value)
    return { push: { kind: "setting", title: setting.title, key: setting.key } }
  }

  function ask(setting, title, initial) {
    // A suggested Logbook address can fill an empty setting.
    var old = setting.type === "list" ? initial : settings.valueOf(setting)
    return { push: { kind: "setting-text", title: title, key: setting.key, old: old, value: initial === undefined ? "" : String(initial) } }
  }

  function choose(action, setting, value, option) {
    if (setting.type === "choice") {
      settings.save(setting, option)
      return { pop: true }
    }
    var inList = value.includes(option)
    if (action === "remove" && !inList) throw new Error("This entry is no longer in the list")
    if (action === "open" && inList && setting.type === "list") return settings.ask(setting, "Edit " + setting.noun, option)
    var rest = Settings.without(value, option)
    settings.save(setting, action === "first" ? [option].concat(rest) : inList ? rest : value.concat([option]))
    if (action !== "remove") return {}
    return { toast: { style: "success", title: "Removed from the list", actions: [
      { id: "undo", title: "Undo", done: "Back in the list", run: function() {
        var current = settings.valueOf(setting).slice()
        if (current.includes(option)) return
        current.splice(value.indexOf(option), 0, option)
        settings.save(setting, current)
      } }
    ] } }
  }

  function submit(view, text) {
    var setting = Settings.find(view.key)
    settings.save(setting, Settings.typed(setting, settings.valueOf(setting), text, view.old))
    return { pop: true }
  }

  Component.onCompleted: {
    settings.host.register("settings", {
      getGeneralSettings: () => settings.store.doc.general,
      updateGeneralSettings: settings.updateGeneral
    })
  }
}
