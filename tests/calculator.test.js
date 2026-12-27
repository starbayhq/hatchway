const test = require("node:test")
const assert = require("node:assert/strict")
const C = require("../core/Calculator.js")
const Rows = require("../core/CalculatorRows.js")
const RS = require("../core/RootSearch.js")

// Monday 19 Oct 2026, 16:06 in New York (UTC-4). Dates use the process
// zone, so pin it.
process.env.TZ = "America/New_York"
const NOW = Date.UTC(2026, 9, 19, 20, 6)
const env = {
  nowMs: NOW, localOffset: -240, hour12: true,
  rates: { base: "EUR", date: "2026-10-19", rates: { USD: 1.1225, GBP: 0.84205, JPY: 177.63 } },
  zones: { "Asia/Tokyo": 540, "Europe/London": 60, "America/New_York": -240 }
}
const noRates = { ...env, rates: null }

// {question: answer}; null is no row.
function check(answers, e) {
  for (const q in answers) {
    const r = C.evaluate(q, e || env)
    assert.equal(r && r.result, answers[q], q)
  }
}
function declined(questions, e) { for (const q of questions) assert.equal(C.evaluate(q, e || env), null, q) }

test("arithmetic, precedence, functions and constants", () => {
  check({
    "2 + 3 * 4": "14", "-2^2": "-4", "3(4+5)": "27", "2 × 3 ÷ 4": "1.5", "2^40": "1,099,511,627,776", "5!": "120", "1/3": "0.333333333333", "pi": "3.14159265359",
    "10 mod 3": "1", "10 % 3": "1", "sqrt 16": "4", "sin(30°)": "0.5", "log(8,2)": "3", "max(100,200)": "200", "3(1,000)": "3,000"
  })
  declined(["sqrt(16,25)", "pow(2)", "asin(1 m)", "asin(2)", "1/0"])
})

test("a plain search never becomes a calculation", () => {
  const everyRate = { ...env, rates: { base: "EUR", date: "", rates: Object.fromEntries(Object.keys(C.CURRENCIES).map((code) => [code, 2])) } }
  declined(["", "firefox", "42", "-5", "1,5", "20%", "kg", "5 kg", "100 aed", "€1.151,92", "e", "1password", "7zip", "now", "time", "may", "unix", "to do", "constructor", "5 to constructor",
    "php-8.3", "CVE-2026-1234", "BSD-2", "usd-eur", "km-5", "try", "PEN", "all in one", "top 10", "top 5 all", "max payne", "50% off all", "2 in 1", "sign in",
    "3,2,1", "24.12.2026", "192.168.100.200", "linux 7.3.10"], everyRate)
})

test("percentages", () => {
  check({ "20% of 50": "10", "20% off 50": "40", "20% on 50": "60", "$30 + 20%": "$36.00", "$5k + 10%": "$5,500.00", "50 as a % of 200": "25%" })
})

test("unit conversions", () => {
  check({
    "5 ft in cm": "152.4 cm", "12 in to cm": "30.48 cm", "100f to c": "37.7778 °C", "1 GiB to MB": "1,073.7418 MB", "90 min to hours": "1.5 hours", "kg to lb": "2.2046 lb",
    "1 sq mi to acres": "640 ac", "5 m^2 to ft²": "53.8196 ft²", "10 m/s to m/min": "600 m/min", "9.8 m/s^2 to ft/s^2": "32.1522 ft/s²", "4 J/K to J/°F": "2.2222 J/°F",
    "5 ft 3 in to cm": "160.02 cm", "1 h 30 min + 45 min": "2.25 hours"
  })
  declined(["5 kg to cm", "2 kg 3", "100 °F 3 °C"])
})

test("units combine through arithmetic", () => {
  check({
    "3 m * 4 m": "12 m²", "(5 m/s)^2": "25 (m/s)²", "60 mph * 2 h": "120 mi", "10 km / 2 h": "5 km/h", "5 kW * 3 h": "15 kWh", "10 m / (2 m/s)": "5 seconds", "5 ft + 6 in": "5.5 ft"
  })
  declined(["20 °C * 2 m", "5 ft + 3 kg"])
})

test("what binary rounding leaves over is zero, and small answers stay", () => {
  check({ "round(1.005,2)": "1.01", "round(-1.005,2)": "-1", "round(1.00499,2)": "1", "$19.99 * 0.50": "$10.00", "$4.50 - 5%": "$4.28" })
  check({ "1.5 m mod 30 cm": "0 m", "0.9 mod 0.3": "0", "2 mod 1e20": "2", "1e-17 mod 1": "1e-17", "10 mod -3": "-2", "-10 mod 3": "2" })
  declined(["1e308 as percent", "1/(1/0)", "min(1/0, 2)"])
  check({ "0.1+0.2-0.3": "0", "32 °F to °C": "0 °C", "sin(pi)": "0", "tan(90°)": null, "0.3 mod 0.1": "0", "1e-10 * 2": "2e-10", "1.00000000000001 - 1": "9.99200722163e-15" })
})

test("amounts and sizes the way people write them", () => {
  check({
    "12,34,567 * 2": "2,469,134", "2 million / 4": "500,000", "$2.5m * 2": "$5,000,000.00", "10K usd in eur": "€8,908.69", "1.5 crore inr / 3 inr": "5,000,000",
    "Rs. 500 * 300": "₹1,50,000.00", "3 x 4": "12", "5'11\" to cm": "180.34 cm", "500 mb in gb": "0.5 GB", "300K in °C": "26.85 °C", "5m to cm": "500 cm",
    "$500 + 18% GST": "$590.00", "what is 5 * 6 =": "30", "square root of 9 + square root of 16": "7", "Rs. 500 + Rs. 200": "₹700.00",
    "1 MB in kilobits": "8,000 kbit", "8000 kbit in MB": "1 MB", "8000 kb in MB": "8 MB"
  })
  declined(["5 lakh", "2 million", "rs 232", "1920x1080", "5 mb", "5 x", "iphone x 10", "1'000 * 2", "2.5m", "what is 42", "18% gst", "=", "5'11\"", "80 + 15% discount"])
})

test("European numbers are read where the English reading makes no number", () => {
  check({
    "1.151,92 * 2": "2,303.84", "1,5 kg to lb": "3.3069 lb", "1.000.000 / 4": "250,000", "1,50 € + 2,30 €": "€3.80",
    "1,000 * 3": "3,000", "1.234 * 2": "2.468", "max(1,5)": "5"
  })
  declined(["1,2,3 + 4", "192.168.100.200/24"])
})

test("currencies need rates only to meet another one", () => {
  check({ "10 usd to eur": "€8.91", "€30 in £": "£25.26", "1000 yen to usd": "$6.32", "10 USD + 5 EUR": "$15.61", "10 INR to EUR": null, "10 GBP * 5 GBP": null })
  check({ "10 usd to eur": null, "10 USD + 5 EUR": null, "$30/h * 8 h": "$240.00", "30 INR/h / 15 INR/h": "2" }, noRates)
  check({ "10 eur to kwd": "3.300 KWD", "10 eur to cfa francs": "6,560 XOF", "1 vnd to eur": "€0.00003571", "2 cup to ml": "473.1765 mL" },
    { ...env, rates: { base: "EUR", date: "", rates: { KWD: 0.33, VND: 28000, XOF: 655.957 } } })
})

test("money on its own is converted to your currency, and nothing else is", () => {
  const home = { ...env, currency: "GBP" }
  check({ "100 usd": "£75.02", "$5k": "£3,750.78", "50 yen": "£0.24", "€1.151,92": "£969.97", "$30 + 20%": "$36.00", "100 usd in eur": "€89.09" }, home)
  assert.deepEqual([C.evaluate("100 usd", home)].map((r) => [r.kind, r.copy, r.inputCaption, r.resultCaption]), [["currency", "£75.02", "US Dollar (USD)", "British Pound (GBP)"]])
  declined(["100 gbp", "£5", "100 inr", "usd", "usd eur", "100 usd to", "$30/h", "5 kg", "100 pounds", "42", "top 5 all", "$"], home)
  for (const e of [env, { ...home, currency: "XYZ" }, { ...home, rates: null }]) declined(["100 usd"], e)
  // What looks like money but says something else.
  const everyRate = { ...home, rates: { base: "EUR", date: "", rates: Object.fromEntries(Object.keys(C.CURRENCIES).map((code) => [code, 2])) } }
  declined(["10 kgs", "7800 amd", "3 Pen", "(3 pen)", "-usd", "--php"], everyRate)
  check({ "7800 AMD": "£7,800.00", "100 sar": "£100.00", "-5 usd": "-£5.00", "10 kgs to lb": "22.0462 lb", "10 KGS to usd": "$10.00" }, everyRate)
})

test("no two currencies share a name", () => {
  const names = Object.values(C.CURRENCIES).flatMap((text) => text.toLowerCase().split(", "))
  assert.equal(new Set(names).size, names.length)
})

test("rates are read from the v2 list and from a v1 reply or a cache file", () => {
  const row = (quote, rate, date = "2026-12-23", base = "EUR") => ({ date, base, quote, rate })
  assert.deepEqual(C.parseRates([row("USD", 1.069, "2026-12-24"), row("AED", 3.9258), row("EUR", 1), row("BTC", 0.00001), row("GBP", 0), row("NOK", 10, "", "USD"), null]),
    { base: "EUR", date: "2026-12-24", rates: { USD: 1.069, AED: 3.9258 } })
  const v1 = { base: "EUR", date: "2026-12-23", rates: { USD: 1.0678 } }
  assert.deepEqual(C.parseRates({ fetchedAt: 1798084017519, ...v1 }), v1)
  for (const bad of [null, [], { base: "EUR" }, { message: "not found" }]) assert.equal(C.parseRates(bad), null)
})

test("dates and durations", () => {
  check({
    "3 days from now": "Thursday, 22 October 2026 at 4:06 PM", "3 days 4 hours from now": "Thursday, 22 October 2026 at 8:06 PM", "2026-12-25 + 1 week": "Friday, 1 January 2027",
    "next friday + 1 day": "Saturday, 24 October 2026", "dec 25,2026 + 1 day": "Saturday, 26 December 2026", "today + 1e17 s": null,
    "days until christmas": "67 days", "christmas - today": "67 days"     // whole days across the DST switch
  })
  // A month or a year from the last days of a month stays in the month it leads to.
  check({
    "jan 31, 2026 + 1 month": "Saturday, 28 February 2026", "31 mar 2026 - 1 month": "Saturday, 28 February 2026", "aug 31, 2026 + 1 month": "Wednesday, 30 September 2026",
    "2028-02-29 + 1 year": "Wednesday, 28 February 2029", "jan 31, 2026 + 2 months": "Tuesday, 31 March 2026", "1 month ago": "Saturday, 19 September 2026 at 4:06 PM"
  })
  // What comes round again is the next one, or the last one after "since".
  check({
    "days until 5 jan": "78 days", "days since 25 dec": "298 days", "days since friday": "3 days", "days until 5 jan 2026": "-287 days",
    "hours until 6am": "13.9 hours", "hours since 6pm": "22.1 hours", "days between 25 dec and 5 jan": "11 days", "hours from 10pm to 6am": "8 hours"
  })
})

test("recurring dates follow the start date and hours count the actual elapsed time", () => {
  check({
    "days until monday": "0 days", "hours until monday": "151.9 hours",
    "days between 2028-12-25 and 5 jan": "11 days", "days between 2026-03-01 and monday": "1 day",
    "hours from 2027-03-01 to 6am": "6 hours", "days between 2026-03-08 and 2026-03-09": "1 day",
    "hours between 2026-03-08 and 2026-03-09": "23 hours", "hours between 2026-11-01 and 2026-11-02": "25 hours"
  })
})

test("unix timestamps", () => {
  check({ "unix time -1": "Wednesday, 31 December 1969 at 6:59 PM", "unix timestamp -1": "Wednesday, 31 December 1969 at 6:59 PM" })
  const then = "Tuesday, 14 November 2023 at 5:13 PM", now = String(NOW / 1000)
  check({ "unix 1700000000": then, "1700000000000 to date": then, "unix -1": "Wednesday, 31 December 1969 at 6:59 PM", "now to unix": now, "unix time": now, "unix-7": null, "unix 1e20": null })
})

test("work time and rem follow the settings", () => {
  check({ "40 hours in work days": "5 work days", "16px to rem": "1 rem", "3 workdays from now": null })
  check({ "15 hours in workdays": "2 work days", "16px to rem": "1.6 rem" }, { ...env, workHoursPerDay: 7.5, remToPxRate: 10 })
})

test("time zones", () => {
  check({ "time in tokyo": "5:06 AM (+1 day)", "tokyo time": "5:06 AM (+1 day)", "3pm london to new york": "10:00 AM", "3pm in tokyo": "4:00 AM (+1 day)" })
  check({ "15:00 utc in nyc": "11:00" }, { ...env, hour12: false })
  declined(["time in tokyo"], { ...env, zones: {} })     // not known yet
})

test("bases", () => {
  check({ "255 to hex": "0xFF", "10 in binary": "0b1010", "0xff + 1": "256" })
})

test("captions and copy text", () => {
  assert.deepEqual(C.evaluate(" 5000 ft to m ", env), { input: "5000 ft to m", kind: "conversion", result: "1,524 m", copy: "1524 m", inputCaption: "Feet", resultCaption: "Meters" })
  assert.equal(C.evaluate("1000 - 2234", env).resultCaption, "Minus One Thousand Two Hundred Thirty-four")
})

test("history is newest first, unique, pruned after 90 days and capped", () => {
  let h = C.pushHistory([], { id: "1", query: "2+2", result: "4" }, NOW - 100 * 864e5)
  h = C.pushHistory(h, { id: "2", query: "5 ft to cm", result: "152.4 cm" }, NOW)
  h = C.pushHistory(h, { id: "3", query: "3*3", result: "9" }, NOW)
  h = C.pushHistory(h, { id: "4", query: "5 ft to cm", result: "152.4 cm" }, NOW)
  assert.deepEqual(h.map((e) => e.id), ["4", "3"])
  assert.deepEqual(C.filterHistory(h, "CM").map((e) => e.id), ["4"])
  assert.deepEqual(C.pruneHistory([{ id: "new", createdAt: NOW - 89 * 864e5 }, { id: "old", createdAt: NOW - 91 * 864e5 }], NOW).map((e) => e.id), ["new"])
  const full = Array.from({ length: C.HISTORY_LIMIT }, (_, i) => ({ query: "q" + i, createdAt: NOW }))
  assert.equal(C.pushHistory(full, { query: "new" }, NOW).length, C.HISTORY_LIMIT)
})

test("the answer's row carries both sides; ↵ copies, Ctrl ↵ pastes", () => {
  const row = Rows.resultCandidate(C.evaluate("2+2", env))
  assert.deepEqual([row.id, row.calcInput, row.calcResult], [Rows.RESULT_ID, "2+2", "4"])
  assert.deepEqual(Rows.actionsFor(false).slice(0, 2).map((a) => [a.id, a.shortcut]), [["copy-answer", "↵"], ["paste-answer", "Ctrl ↵"]])
})

test("history shows today's calculations apart from older ones", () => {
  const entries = [{ id: "a", query: "1+1", result: "2", createdAt: NOW }, { id: "b", query: "2+2", result: "4", createdAt: NOW - 3 * 864e5 }]
  assert.deepEqual(Rows.historySections(entries, NOW, RS.relativeTime).map((s) => [s.title, s.rows[0].id, s.rows[0].typeLabel]),
    [["Today", "calculator-history:a", "Just now"], ["Earlier", "calculator-history:b", "3 days ago"]])
})
