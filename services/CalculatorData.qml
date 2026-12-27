import QtQuick
import Quickshell.Io

// Live inputs for core/Calculator.js: exchange rates (cached daily,
// central bank rates blended by frankfurter.dev), the current UTC offset of
// every time zone the calculator knows and the currency used where we are.
// QML's JS engine has no Intl, so one bash process asks the system (~40 ms).
Item {
  id: data
  // Share the feature's calculator so its unit and currency tables are built once.
  required property var engine

  // $XDG_CACHE_HOME/hatchway; empty until the directory exists.
  property string cacheDir: ""
  property bool ratesEnabled: true
  onRatesEnabledChanged: data.refresh()
  // Rates are downloaded only while the launcher is open.
  required property bool open

  property var rates: null          // {base, date, rates: {CODE: perBase}}
  property var zones: ({})          // IANA name -> minutes east of UTC
  property string currency: ""      // the local one

  property double ratesFetchedAt: 0
  property double ratesTriedAt: 0
  property double zonesAt: 0
  property bool cacheRead: false
  property var request: null

  readonly property string ratesUrl: "https://api.frankfurter.dev/v2/rates"     // a fixed address: nothing typed is ever sent
  readonly property double ratesMaxAgeMs: 12 * 3600 * 1000     // central banks publish once a working day
  readonly property double retryAfterMs: 30 * 60 * 1000
  readonly property double zonesMaxAgeMs: 10 * 60 * 1000       // catches DST switches

  // Cheap; called on every launcher open.
  function refresh() {
    var now = Date.now()
    if (now - data.zonesAt > data.zonesMaxAgeMs && !zoneProcess.running) zoneProcess.running = true
    if (data.open && data.ratesEnabled && data.cacheRead && !data.request
        && now - data.ratesFetchedAt > data.ratesMaxAgeMs && now - data.ratesTriedAt > data.retryAfterMs)
      data.fetchRates()
  }

  function fetchRates() {
    data.ratesTriedAt = Date.now()
    var xhr = new XMLHttpRequest()
    data.request = xhr
    xhr.onreadystatechange = function() {
      // data is null once the plugin reloads with this request in flight.
      if (!data || xhr.readyState !== XMLHttpRequest.DONE || data.request !== xhr) return
      data.request = null
      requestTimeout.stop()
      var parsed = null
      try { parsed = xhr.status === 200 ? data.engine.parseRates(JSON.parse(xhr.responseText)) : null } catch (e) { }
      if (!parsed) {
        console.warn("[hatchway] calculator: could not fetch exchange rates (status " + xhr.status + ")")
        return
      }
      data.rates = parsed
      data.ratesFetchedAt = Date.now()
      cache.setText(JSON.stringify({ fetchedAt: data.ratesFetchedAt, source: data.ratesUrl, base: parsed.base, date: parsed.date, rates: parsed.rates }))
    }
    xhr.open("GET", data.ratesUrl)
    xhr.send()
    requestTimeout.restart()
  }

  Timer {
    id: requestTimeout
    interval: 15000
    onTriggered: {
      if (!data.request) return
      var xhr = data.request
      data.request = null
      xhr.abort()
      console.warn("[hatchway] calculator: the exchange rates request timed out")
    }
  }

  FileView {
    id: cache
    path: data.cacheDir ? data.cacheDir + "/currencies.json" : ""
    atomicWrites: true
    printErrors: false
    onLoaded: {
      try {
        var doc = JSON.parse(text())
        var parsed = data.engine.parseRates(doc)
        if (parsed) {
          data.rates = parsed
          // A cache from before v2 has 30 currencies: use it, but fetch the rest now.
          data.ratesFetchedAt = doc.source === data.ratesUrl ? Number(doc.fetchedAt) || 0 : 0
        }
      } catch (e) {
        console.warn("[hatchway] calculator: ignoring the unreadable exchange rate cache")
      }
      data.cacheRead = true
      data.refresh()
    }
    onLoadFailed: { data.cacheRead = true; data.refresh() }
  }

  // The currency is that of the time zone's country, since English is often set
  // up as en_US anywhere. The locale has the last word, or the first one with an
  // LC_MONETARY of its own.
  Process {
    id: zoneProcess
    command: ["bash", "-c", `
      for z in "$@"; do TZ=$z printf '%s %(%z)T\\n' "$z" -1; done
      here=\${TZ:-$(readlink /etc/localtime)} here=\${here#*/zoneinfo/}
      cd /usr/share/zoneinfo
      # An old name, like Asia/Calcutta, stands for another one.
      [[ $LC_MONETARY ]] || for zone in "$here" $(sed -nE "s|^L (.*) $here$|\\1|p" tzdata.zi); do
        grep -hs ^int_curr_symbol /usr/share/i18n/locales/*_$(awk -v zone="$zone" '$3 == zone { print $1 }' zone.tab)
      done
      locale -k int_curr_symbol`, "hatchway-zones"].concat(data.engine.ZONES)
    stdout: StdioCollector {
      onStreamFinished: {
        var next = ({})
        var lines = text.split("\n")
        for (var i = 0; i < lines.length; i++) {
          var m = /^(\S+) ([+-])(\d\d)(\d\d)$/.exec(lines[i])
          if (m) next[m[1]] = (m[2] === "-" ? -1 : 1) * (Number(m[3]) * 60 + Number(m[4]))
        }
        data.zones = next
        data.currency = (text.match(/^int_curr_symbol\W+[A-Z]{3}/gm) || []).map((line) => line.slice(-3)).find((code) => data.engine.CURRENCIES[code]) || ""
        data.zonesAt = Date.now()
      }
    }
  }

  Component.onCompleted: zoneProcess.running = true
}
