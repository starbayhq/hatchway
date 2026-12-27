// The root-search calculator, our own, which reads questions much as Soulver
// does:
//
//   arithmetic      2+2, 3(4+5), 2^10, 5!, 10 mod 3, sqrt 16, sin(30°), 2pi
//   numbers         1,000.5 and, where it can't be misread, 1.000,5 or 1,5
//   percentages     20% of 50, 20% off 50, 20% on 50, $30 + 20%, 50 as a % of 200
//   units           5 ft to cm, 60 mph in km/h, 5 ft 3 in to cm, 16px to rem
//   currencies      10 usd to eur, €30 in £, $5k + 10%, and 100 usd in your own
//   dates           3 days from now, christmas - today, days until dec 25, 2 weeks ago
//   time zones      time in tokyo, tokyo time, 3pm london to new york
//   bases           255 to hex, 0xff + 1, 10 in binary
//   work time       40 hours in work days, 2 work weeks to hours
//   unix time       unix 1700000000, 1700000000 to date, now to unix, unix time
//
// evaluate(query, env) returns null unless the query clearly is a calculation:
// its row takes ↵, so a bare number, a word or "5 kg" must never produce one.
// Money in another currency than yours does.
//
// env: { nowMs, localOffset (minutes east of UTC), hour12,
//        rates: {base, date, rates: {CODE: perBase}}, currency (yours, a code),
//        zones: {IANA: minutes east},
//        remToPxRate, workHoursPerDay }

// A lookup by typed words, where "constructor" is just another word.
function table(entries) { return Object.assign(Object.create(null), entries) }
function setOf(words) { return words.split(" ").reduce((out, word) => { out[word] = true; return out }, table()) }

// Thrown when the query is no calculation, or has no answer.
var DECLINED = {}
function need(ok) { if (!ok) throw DECLINED }

// ------------------------------------------------------------------ units

// Dimensions are a list of powers: of length, mass, time, temperature,
// current, data, angle, CSS pixels and money.
var DIMENSIONS = ["L", "M", "T", "K", "I", "D", "A", "P", "C"], MONEY = 8
var NONE = DIMENSIONS.map(() => 0)
function dimensions(text) {     // "L T-1"
  const out = NONE.slice()
  text.split(" ").forEach((part) => { out[DIMENSIONS.indexOf(part.charAt(0))] = Number(part.slice(1) || 1) })
  return out
}
function combine(a, b, power) { return a.map((n, i) => n + b[i] * power) }
function sameDimensions(a, b) { return a.every((n, i) => n === b[i]) }

var UNITS = table()          // by symbol, as written
var UNIT_NAMES = table()     // by name, in lower case

// A unit is shown by its first symbol, or `spelled` out: "1.5 hours". One of
// it is (n + offset) * factor in SI units.
function define(dims, factor, symbols, names, spelled) {
  const unit = { symbol: symbols[0], name: names[0], plural: names[1] || names[0], dims: dims, factor: factor, offset: 0, spelled: spelled }
  unit.parts = [unit]     // the units a compound is made of
  symbols.forEach((s) => { UNITS[s] = unit })
  names.forEach((n) => { UNIT_NAMES[n.toLowerCase()] = unit })
  return unit
}

// "meter(s), metre(s)" is meter, meters, metre and metres.
function spellings(text) {
  return text.split(", ").reduce((out, name) => out.concat(name.indexOf("(s)") < 0 ? name : [name.replace("(s)", ""), name.replace("(s)", "s")]), [])
}

var PREFIXES = { "": ["", 1], P: ["peta", 1e15], T: ["tera", 1e12], G: ["giga", 1e9], M: ["mega", 1e6], k: ["kilo", 1e3], h: ["hecto", 1e2],
  d: ["deci", 1e-1], c: ["centi", 1e-2], m: ["milli", 1e-3], n: ["nano", 1e-9],
  Ki: ["kibi", 1024], Mi: ["mebi", 1048576], Gi: ["gibi", 1073741824], Ti: ["tebi", 1099511627776], Pi: ["pebi", 1125899906842624] }

// Rows of [factor, symbols, names, prefixes]: names are the singular, the
// plural, then other spellings.
function units(dims, rows, spelled) {
  const powers = dimensions(dims)
  rows.forEach((row) => {
    (row[3] ? " " + row[3] : "").split(" ").forEach((p) => {
      define(powers, row[0] * PREFIXES[p][1], row[1].split(", ").map((s) => p + s), spellings(row[2]).map((n) => PREFIXES[p][0] + n), spelled)
    })
  })
}

units("L", [[1, "m", "meter(s), metre(s)", "k d c m n"], [1e-6, "µm, um, μm", "micrometer(s), micrometre(s)"], [0.0254, "in", "inch, inches"],
  [0.3048, "ft", "foot, feet"], [0.9144, "yd", "yard(s)"], [1609.344, "mi", "mile(s)"], [1852, "nmi", "nautical mile(s)"],
  [9.4607304725808e15, "ly", "light year(s), lightyear(s)"], [1.495978707e11, "au, AU", "astronomical unit(s)"]])
units("M", [[1, "kg", "kilogram(s), kilo(s)"], [1e-3, "g", "gram(s), gramme(s)"], [1e-6, "mg", "milligram(s)"], [1e-9, "µg, ug, μg, mcg", "microgram(s)"],
  [1000, "t", "tonne(s), metric ton(s)"], [0.45359237, "lb, lbs", "pound(s)"], [0.028349523125, "oz", "ounce(s)"], [6.35029318, "st", "stone(s)"], [0.0002, "ct", "carat(s)"]])
units("M", [[907.18474, "tons", "ton(s), short ton(s)"]], true)
units("T", [[1e-3, "ms", "millisecond(s)"], [1e-6, "µs, us, μs", "microsecond(s)"], [1e-9, "ns", "nanosecond(s)"]])
units("T", [[1, "s, sec, secs", "second(s)"], [60, "min, mins", "minute(s)"], [3600, "h, hr, hrs", "hour(s)"], [86400, "d", "day(s)"], [604800, "wk, wks", "week(s)"],
  [2629746, "mo", "month(s)"], [31556952, "yr, yrs, y", "year(s)"], [315569520, "decade", "decade(s)"], [3155695200, "century", "century, centuries"],
  [8 * 3600, "work day", "work day(s), workday(s)"], [40 * 3600, "work week", "work week(s), workweek(s)"]], true)
units("K", [[1, "K", "kelvin(s)"], [1, "°C, C, c, degC", "celsius, celsius, °c, degrees celsius, centigrade"], [5 / 9, "°F, F, f, degF", "fahrenheit, fahrenheit, °f, degrees fahrenheit"]])
UNITS.C.offset = 273.15
UNITS.F.offset = 459.67
var WORK_DAY = UNIT_NAMES["work day"], WORK_WEEK = UNIT_NAMES["work week"]
// "sq ft" and "cubic yard" are worked out by unitWord().
units("L2", [[1, "m², m2, sqm", "square meter(s)"], [1e6, "km², km2", "square kilometer(s)"], [1e-4, "cm², cm2", "square centimeter(s)"], [1e-6, "mm², mm2", "square millimeter(s)"],
  [0.09290304, "ft², ft2, sqft", "square foot, square feet"], [0.00064516, "in², in2", "square inch, square inches"], [0.83612736, "yd², yd2", "square yard(s)"],
  [2589988.110336, "mi², mi2", "square mile(s)"], [1e4, "ha", "hectare(s)"], [4046.8564224, "ac", "acre(s)"]])
units("L3", [[1e-3, "L, l", "liter(s), litre(s)", "m c d"], [1, "m³, m3", "cubic meter(s)"], [1e-6, "cm³, cm3, cc", "cubic centimeter(s)"],
  [0.028316846592, "ft³, ft3", "cubic foot, cubic feet"], [1.6387064e-5, "in³, in3", "cubic inch, cubic inches"], [3.785411784e-3, "gal", "gallon(s), us gallon(s)"],
  [4.54609e-3, "imp gal", "imperial gallon(s)"], [9.46352946e-4, "qt", "quart(s)"], [2.95735295625e-5, "fl oz, floz", "fluid ounce(s)"],
  [1.478676478125e-5, "tbsp", "tablespoon(s)"], [4.92892159375e-6, "tsp", "teaspoon(s)"]])
units("L3", [[4.73176473e-4, "pints", "pint(s)"], [2.365882365e-4, "cup", "cup(s)"]], true)
units("L T-1", [[1000 / 3600, "km/h, kph, kmh", "kilometer(s) per hour, kilometre(s) per hour"], [1, "m/s", "meter(s) per second, metre(s) per second"],
  [0.44704, "mph", "mile(s) per hour"], [1852 / 3600, "kn, kt", "knot(s)"], [0.3048, "ft/s, fps", "foot per second, feet per second"]])
units("D", [[1, "bit, b", "bit(s)", "k M G T P"], [8, "B", "byte(s)", "k M G T P Ki Mi Gi Ti Pi"]])
units("D T-1", [[1e3, "kbps, Kbps", "kilobit(s) per second"], [1e6, "Mbps", "megabit(s) per second"], [1e9, "Gbps", "gigabit(s) per second"],
  [1e12, "Tbps", "terabit(s) per second"], [1e15, "Pbps", "petabit(s) per second"]])
UNITS.KB = UNITS.kB
UNITS.Kb = UNITS.kb
// In lower case people mean bytes, but bits per second.
UNITS.kb = UNITS.kB; UNITS.mb = UNITS.MB; UNITS.gb = UNITS.GB; UNITS.tb = UNITS.TB; UNITS.mbps = UNITS.Mbps; UNITS.gbps = UNITS.Gbps
units("A", [[1, "rad", "radian(s)"], [Math.PI / 180, "°, deg", "degree(s)"], [Math.PI / 200, "grad", "gradian(s)"], [Math.PI / 10800, "arcmin", "arcminute(s)"],
  [Math.PI / 648000, "arcsec", "arcsecond(s)"], [2 * Math.PI, "rev", "turn(s), revolution(s)"]])
units("M L2 T-2", [[1, "J", "joule(s)", "k M"], [4.184, "cal", "calorie(s)"], [4184, "kcal, Cal", "kilocalorie(s)"], [3600, "Wh", "watt hour(s)", "k M G"],
  [1.602176634e-19, "eV", "electronvolt(s)"], [1055.05585262, "BTU, btu", "british thermal unit(s)"]])
units("M L2 T-3", [[1, "W", "watt(s)", "m k M G"], [745.69987158227022, "hp", "horsepower"]])
units("M L-1 T-2", [[1, "Pa", "pascal(s)", "h k M"], [1e5, "bar", "bar(s)"], [100, "mbar", "millibar(s)"], [101325, "atm", "atmosphere(s)"],
  [6894.757293168, "psi", "psi"], [133.322387415, "mmHg", "millimeter(s) of mercury"], [133.322368, "torr, Torr", "torr"]])
units("M L T-2", [[1, "N", "newton(s)", "k"], [4.4482216152605, "lbf", "pound(s) force"]])
units("T-1", [[1, "Hz", "hertz", "k M G"]])
units("M L2 T-3 I-1", [[1, "V", "volt(s)", "m k"]])
units("I", [[1, "A", "ampere(s), amp(s)", "m"]])
units("P", [[1, "px", "pixel(s)"], [4 / 3, "pt", "point(s)"], [16, "rem", "rem(s)"], [16, "em", "em(s)"]])
// Words, not symbols: a product of tons comes out in kg.
"tons,pints,imp gal,decade,century,work day,work week".split(",").forEach((word) => { delete UNITS[word] })

// Currencies: the ISO 4217 ones frankfurter.dev quotes, by their proper name
// and then others. This list decides which rates are kept, so crypto, metals
// and local issues (CNH, JEP) stay out, and so does CUP: "2 cup to ml" is the
// kitchen measure. XAF and XOF have one fixed rate, so "cfa franc" is right
// for both.
var CURRENCIES = table({
  USD: "US Dollar(s), dollar(s), buck(s)", EUR: "Euro(s)", GBP: "British Pound(s), pound(s) sterling, quid", JPY: "Japanese Yen, yen",
  CNY: "Yuan, renminbi, rmb", INR: "Indian Rupee(s), rupee(s), rs", KRW: "Korean Won, won", TRY: "Turkish Lira, lira", CHF: "Swiss Franc(s), franc(s)",
  CAD: "Canadian Dollar(s)", AUD: "Australian Dollar(s)", NZD: "New Zealand Dollar(s)", HKD: "Hong Kong Dollar(s)", SGD: "Singapore Dollar(s)",
  MXN: "Mexican Peso(s)", BRL: "Brazilian Real, real, reais", SEK: "Swedish Krona, swedish kronor", NOK: "Norwegian Krone, norwegian kroner",
  DKK: "Danish Krone, danish kroner", PLN: "Polish Zloty, zloty(s)", CZK: "Czech Koruna, koruna", HUF: "Forint(s)", RON: "Romanian Leu, leu, lei",
  ISK: "Icelandic Krona", ILS: "Shekel(s)", ZAR: "South African Rand, rand", THB: "Thai Baht, baht", MYR: "Ringgit", PHP: "Philippine Peso(s)",
  IDR: "Indonesian Rupiah, rupiah", AED: "UAE Dirham(s), dirham(s), emirati dirham(s)", AFN: "Afghan Afghani, afghani(s)", ALL: "Albanian Lek",
  AMD: "Armenian Dram(s)", AOA: "Angolan Kwanza, kwanza(s)", ARS: "Argentine Peso(s)", AWG: "Aruban Florin(s)", AZN: "Azerbaijani Manat",
  BAM: "Bosnian Mark(s), convertible mark(s)", BBD: "Barbadian Dollar(s), barbados dollar(s)", BDT: "Bangladeshi Taka, taka", BHD: "Bahraini Dinar(s)",
  BIF: "Burundian Franc(s)", BMD: "Bermudian Dollar(s), bermuda dollar(s)", BND: "Brunei Dollar(s)", BOB: "Bolivian Boliviano, boliviano(s)",
  BSD: "Bahamian Dollar(s)", BTN: "Bhutanese Ngultrum, ngultrum", BWP: "Botswana Pula, pula", BYN: "Belarusian Ruble(s)", BZD: "Belize Dollar(s)",
  CDF: "Congolese Franc(s)", CLP: "Chilean Peso(s)", COP: "Colombian Peso(s)", CRC: "Costa Rican Colón, costa rican colon, costa rican colones",
  CVE: "Cape Verdean Escudo(s)", DJF: "Djiboutian Franc(s)", DOP: "Dominican Peso(s)", DZD: "Algerian Dinar(s)", EGP: "Egyptian Pound(s)",
  ERN: "Eritrean Nakfa, nakfa", ETB: "Ethiopian Birr, birr", FJD: "Fijian Dollar(s), fiji dollar(s)", FKP: "Falkland Pound(s), falkland islands pound(s)",
  GEL: "Georgian Lari, lari", GHS: "Ghanaian Cedi(s), cedi(s)", GIP: "Gibraltar Pound(s)", GMD: "Gambian Dalasi, dalasi", GNF: "Guinean Franc(s)",
  GTQ: "Guatemalan Quetzal, quetzal, quetzales", GYD: "Guyanese Dollar(s)", HNL: "Honduran Lempira, lempira(s)", HTG: "Haitian Gourde, gourde(s)",
  IQD: "Iraqi Dinar(s)", IRR: "Iranian Rial(s)", JMD: "Jamaican Dollar(s)", JOD: "Jordanian Dinar(s)", KES: "Kenyan Shilling(s)",
  KGS: "Kyrgyz Som, kyrgyzstani som", KHR: "Cambodian Riel, riel(s)", KMF: "Comorian Franc(s)", KPW: "North Korean Won", KWD: "Kuwaiti Dinar(s)",
  KYD: "Cayman Islands Dollar(s), cayman dollar(s)", KZT: "Kazakhstani Tenge, tenge", LAK: "Lao Kip", LBP: "Lebanese Pound(s)", LKR: "Sri Lankan Rupee(s)",
  LRD: "Liberian Dollar(s)", LSL: "Lesotho Loti, loti, maloti", LYD: "Libyan Dinar(s)", MAD: "Moroccan Dirham(s)", MDL: "Moldovan Leu, moldovan lei",
  MGA: "Malagasy Ariary, ariary", MKD: "Macedonian Denar, denar(s)", MMK: "Myanmar Kyat, kyat(s), burmese kyat", MNT: "Mongolian Tugrik, tugrik(s), tögrög",
  MOP: "Macanese Pataca, pataca(s)", MRU: "Mauritanian Ouguiya, ouguiya", MUR: "Mauritian Rupee(s)", MVR: "Maldivian Rufiyaa, rufiyaa",
  MWK: "Malawian Kwacha", MZN: "Mozambican Metical, metical, meticais", NAD: "Namibian Dollar(s)", NGN: "Nigerian Naira, naira",
  NIO: "Nicaraguan Córdoba, nicaraguan cordoba(s)", NPR: "Nepalese Rupee(s), nepali rupee(s)", OMR: "Omani Rial(s)", PAB: "Panamanian Balboa, balboa(s)",
  PEN: "Peruvian Sol, peruvian soles", PGK: "Papua New Guinean Kina, kina", PKR: "Pakistani Rupee(s)", PYG: "Paraguayan Guarani, guarani, guaraní, guaranies",
  QAR: "Qatari Riyal(s)", RSD: "Serbian Dinar(s)", RUB: "Russian Ruble(s), ruble(s), rouble(s)", RWF: "Rwandan Franc(s)", SAR: "Saudi Riyal(s), riyal(s)",
  SBD: "Solomon Islands Dollar(s)", SCR: "Seychellois Rupee(s)", SDG: "Sudanese Pound(s)", SHP: "Saint Helena Pound(s)", SLE: "Sierra Leonean Leone(s)",
  SOS: "Somali Shilling(s)", SRD: "Surinamese Dollar(s)", SSP: "South Sudanese Pound(s)", STN: "São Tomé Dobra, dobra(s), sao tome dobra",
  SVC: "Salvadoran Colón, salvadoran colon, salvadoran colones", SYP: "Syrian Pound(s)", SZL: "Swazi Lilangeni, lilangeni, emalangeni",
  TJS: "Tajikistani Somoni, somoni", TMT: "Turkmenistani Manat", TND: "Tunisian Dinar(s)", TOP: "Tongan Paanga, paanga",
  TTD: "Trinidad and Tobago Dollar, trinidad dollar(s)", TWD: "New Taiwan Dollar(s), taiwan dollar(s)", TZS: "Tanzanian Shilling(s)",
  UAH: "Ukrainian Hryvnia, hryvnia(s)", UGX: "Ugandan Shilling(s)", UYU: "Uruguayan Peso(s)", UZS: "Uzbekistani Som, uzbek som",
  VES: "Venezuelan Bolívar, bolívar, bolivar, bolivares, venezuelan bolivar", VND: "Vietnamese Dong, dong", VUV: "Vanuatu Vatu, vatu", WST: "Samoan Tala",
  XAF: "Central African CFA Franc, central african franc(s)", XCD: "East Caribbean Dollar(s)", XCG: "Caribbean Guilder(s)",
  XOF: "West African CFA Franc, cfa franc(s), west african franc(s)", XPF: "CFP Franc(s)", YER: "Yemeni Rial(s)", ZMW: "Zambian Kwacha", ZWG: "Zimbabwe Gold"
})
var CURRENCY_SIGNS = table({ "$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₹": "INR", "₩": "KRW", "₺": "TRY", "₪": "ILS" })
var NO_DECIMALS = setOf("JPY KRW HUF ISK IDR BIF CLP DJF GNF KMF PYG RWF UGX VND VUV XAF XOF XPF")
var THREE_DECIMALS = setOf("BHD IQD JOD KWD LYD OMR TND")
var MONEY_DIMENSIONS = dimensions("C")
Object.keys(CURRENCIES).forEach((code) => {
  const names = spellings(CURRENCIES[code])
  Object.assign(define(MONEY_DIMENSIONS, 1, [code], names.concat(code)), { currency: code, name: names[0] + " (" + code + ")", decimals: NO_DECIMALS[code] ? 0 : THREE_DECIMALS[code] ? 3 : 2 })
})
Object.keys(CURRENCY_SIGNS).forEach((sign) => { UNITS[CURRENCY_SIGNS[sign]].sign = sign })

// Words that are units only right after a number ("5 in", "3 d"): "in" and
// "top" say something else on their own. TOP in capitals is the currency.
var AFTER_NUMBER = setOf("in d t y s h m g b B c C f F K A V N J W L l cup st ct pt em mo kn kt ac ha bar "
  + "all amd ars bam bob bsd btn cop crc cve ern gel gip lak mad mop mur nad nio pab pen rub sar sle sos stn top ves")
// The length a speed is measured in, so 60 mph × 2 h is miles.
var SPEED_LENGTHS = { "km/h": "km", "m/s": "m", mph: "mi", kn: "nmi", "ft/s": "ft" }

UNIT_NAMES.kgs = UNITS.kg     // KGS is the som
// Codes that say something else after a number too, unless in capitals: "7800 amd".
var NOT_MONEY = setOf("all amd bsd cve pen sos top")

// What evaluate() was given, and the units whose size depends on it.
var env = null, ratesInUse = null
function use(settings) {
  env = settings
  UNITS.rem.factor = UNITS.em.factor = env.remToPxRate || 16
  WORK_DAY.factor = (env.workHoursPerDay || 8) * 3600
  WORK_WEEK.factor = 5 * WORK_DAY.factor
  if (env.rates === ratesInUse) return
  ratesInUse = env.rates
  for (const code in CURRENCIES) {
    const perBase = !ratesInUse ? 0 : code === ratesInUse.base ? 1 : ratesInUse.rates[code]
    UNITS[code].rated = perBase > 0
    UNITS[code].factor = 1 / (perBase || 1)
  }
}

// ------------------------------------------------------------- vocabulary

var CONSTANTS = table({ pi: Math.PI, "π": Math.PI, tau: 2 * Math.PI, "τ": 2 * Math.PI, e: Math.E, phi: (1 + Math.sqrt(5)) / 2, "φ": (1 + Math.sqrt(5)) / 2 })
var FUNCTIONS = table({
  sqrt: Math.sqrt, cbrt: Math.cbrt, abs: Math.abs, exp: Math.exp, ln: Math.log, log10: Math.log10, log2: Math.log2,
  log: (x, base) => base === undefined ? Math.log10(x) : Math.log(x) / Math.log(base),
  floor: Math.floor, ceil: Math.ceil, trunc: Math.trunc, sign: Math.sign,
  round: round,
  sin: Math.sin, cos: Math.cos, tan: Math.tan, sinh: Math.sinh, cosh: Math.cosh, tanh: Math.tanh,
  asin: Math.asin, acos: Math.acos, atan: Math.atan, arcsin: Math.asin, arccos: Math.acos, arctan: Math.atan,
  min: Math.min, max: Math.max, pow: Math.pow, hypot: Math.hypot
})
var MAX_ARGUMENTS = { log: 2, round: 2, pow: 2, min: Infinity, max: Infinity, hypot: Infinity }     // the rest take one
var TAKES_ANGLE = setOf("sin cos tan"), GIVES_ANGLE = setOf("asin acos atan arcsin arccos arctan")
var KEEPS_UNIT = setOf("abs floor ceil round trunc min max")

var CONVERTS = setOf("to in as into"), PERCENT = setOf("% percent"), POWERS = table({ "²": 2, "³": 3 }), AREAS = table({ sq: 2, square: 2, cubic: 3 })
// What "20% of", "20% off" and "20% on" leave of a whole.
var SHARES = table({ of: (p) => p, off: (p) => 1 - p, on: (p) => 1 + p })
// "3 days after …" and "days until …", with the way they count.
var SHIFTS = table({ from: 1, after: 1, before: -1, ago: -1 }), COUNTDOWNS = table({ until: 1, till: 1, before: 1, since: -1 })
var BASES = table({ hex: 16, hexadecimal: 16, bin: 2, binary: 2, oct: 8, octal: 8, dec: 10, decimal: 10, sci: "sci", scientific: "sci" })
var BASE_LABELS = { 16: ["0x", "Hexadecimal"], 2: ["0b", "Binary"], 8: ["0o", "Octal"], 10: ["", "Decimal"] }

var MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
var WEEKDAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
// "jan" and "january" -> 0
function positions(names) {
  return names.reduce((out, name, i) => { out[name.toLowerCase()] = out[name.slice(0, 3).toLowerCase()] = i; return out }, table())
}
var MONTH = positions(MONTHS), WEEKDAY = positions(WEEKDAYS)
MONTH.sept = 8
var DAYS = table({ today: 0, tomorrow: 1, yesterday: -1 }), HOURS = table({ noon: 12, midnight: 0 })
// Fixed-date holidays without their apostrophes: the next one.
var HOLIDAYS = table({ christmas: [11, 25], xmas: [11, 25], "christmas day": [11, 25], "christmas eve": [11, 24], halloween: [9, 31], valentines: [1, 14], "valentines day": [1, 14],
  "new year": [0, 1], "new years": [0, 1], "new years day": [0, 1], "new years eve": [11, 31] })

// Time zones, each for the city in its name, and the other places in them.
// "United Kingdom/uk" is one place with two names.
var ZONES = ("America/Anchorage America/Argentina/Buenos_Aires America/Bogota America/Chicago America/Denver America/Edmonton America/Lima America/Los_Angeles "
  + "America/Mexico_City America/New_York America/Phoenix America/Santiago America/Sao_Paulo America/Toronto America/Vancouver Atlantic/Reykjavik "
  + "Africa/Cairo Africa/Johannesburg Africa/Lagos Africa/Nairobi Asia/Bangkok Asia/Dhaka Asia/Dubai Asia/Hong_Kong Asia/Jakarta Asia/Jerusalem Asia/Karachi "
  + "Asia/Kathmandu Asia/Kolkata Asia/Kuala_Lumpur Asia/Manila Asia/Riyadh Asia/Seoul Asia/Shanghai Asia/Singapore Asia/Taipei Asia/Tehran Asia/Tokyo "
  + "Australia/Adelaide Australia/Brisbane Australia/Melbourne Australia/Perth Australia/Sydney Pacific/Auckland Pacific/Honolulu "
  + "Europe/Amsterdam Europe/Athens Europe/Berlin Europe/Brussels Europe/Copenhagen Europe/Dublin Europe/Helsinki Europe/Istanbul Europe/Kyiv Europe/Lisbon "
  + "Europe/London Europe/Madrid Europe/Moscow Europe/Oslo Europe/Paris Europe/Prague Europe/Rome Europe/Stockholm Europe/Vienna Europe/Warsaw Europe/Zurich").split(" ")
var OTHER_PLACES = {
  UTC: "UTC/z, GMT",
  "America/New_York": "New York/nyc/ny, Boston, Washington, Miami, Atlanta, Eastern Time/eastern/et/est/edt",
  "America/Chicago": "Dallas, Houston, Austin, Central Time/central/cst/cdt",
  "America/Denver": "Mountain Time/mountain/mst/mdt",
  "America/Los_Angeles": "Los Angeles/la, San Francisco/sf, Seattle, Portland, Pacific Time/pacific/pt/pst/pdt",
  "America/Toronto": "Montreal", "America/Edmonton": "Calgary", "America/Bogota": "Bogotá/bogota",
  "America/Sao_Paulo": "São Paulo/sao paulo, Rio de Janeiro/rio", "Atlantic/Reykjavik": "Reykjavík/reykjavik",
  "America/Anchorage": "Alaska/akst", "Pacific/Honolulu": "Hawaii/hst", "Pacific/Auckland": "New Zealand", "Australia/Sydney": "Sydney/aest",
  "Europe/London": "United Kingdom/uk, British Time/bst", "Europe/Berlin": "Central European Time/cet/cest", "Europe/Madrid": "Barcelona",
  "Europe/Rome": "Milan", "Europe/Kyiv": "Kyiv/kiev", "Africa/Johannesburg": "Cape Town", "Asia/Jerusalem": "Tel Aviv",
  "Asia/Kolkata": "India/ist, Mumbai, Delhi, New Delhi, Bangalore, Bengaluru", "Asia/Bangkok": "Hanoi", "Asia/Shanghai": "Beijing, China", "Asia/Tokyo": "Japan/jst, Osaka"
}
var PLACES = table()     // lowercased name -> { zone, label }
ZONES.concat("UTC").forEach((zone) => {
  const city = zone.slice(zone.lastIndexOf("/") + 1).replace(/_/g, " ")
  city.concat(OTHER_PLACES[zone] ? ", " + OTHER_PLACES[zone] : "").split(", ").forEach((place) => {
    const names = place.split("/")
    names.forEach((name) => { PLACES[name.toLowerCase()] = { zone: zone, label: names[0] } })
  })
})

// ---------------------------------------------------------------- reading

// Spaces, then a date, a time (3pm, 15:00), 0xff, the start of a number, a
// word or a sign.
var TOKEN = /(\s*)(?:(\d{4})-(\d\d)-(\d\d)(?!\d)|(\d{1,2})(?::(\d\d))?\s*([ap])(?:m|\.m\.)(?![a-z])|(\d{1,2}):(\d\d)(?![\d:])|(0x[\da-f]+|0b[01]+|0o[0-7]+)(?![\da-z])|(\.?\d)|(°(?:\s*[cf](?![a-z]))?|[a-zµμπτφà-öø-ÿ_][a-z0-9µμà-öø-ÿ_]*(?:'s)?)|(\*\*|->|[^]))/gi
var SIGNS = table({ "**": "^", "->": "to", "→": "to", "×": "*", "·": "*", "⋅": "*", "÷": "/", "−": "-", "–": "-", "√": "sqrt" })
"+-*/^%!(),²³".split("").forEach((sign) => { SIGNS[sign] = sign })

// Or with commas the Indian way: 12,34,567.
var ENGLISH = /^(?:(?:\d{1,3}(?:,\d{3})+(?!\d)|\d{1,2}(?:,\d\d)+,\d{3}(?!\d)|\d+)(?:\.\d+)?|\.\d+)(?:e[+-]?\d+)?/i
var NO_COMMAS = /^(?:\d+(?:\.\d+)?|\.\d+)(?:e[+-]?\d+)?/i
// The European way round, where the English one makes no number: 1.000.000,
// 1.151,92 and 1,5. 1,000 is still one thousand and 1.000 still one.
var DOTTED = /^[1-9]\d{0,2}(?:\.\d{3}){2,}(?![.,]?\d)/
var DECIMAL_COMMA = /^(?!(?!0,)\d{1,3},\d{3}(?!\d))(?:[1-9]\d{0,2}(?:\.\d{3})+|\d+),\d+(?![.,]?\d)(?:e[+-]?\d+)?/i

// 192.168.100.200 is grouped like a number too.
function isAddress(text) {
  const parts = text.split(".")
  return parts.length === 4 && parts.every((p) => p <= 255 && p.charAt(0) !== "0")
}

var MULTIPLES = table({ k: 1e3, m: 1e6, b: 1e9, bn: 1e9, thousand: 1e3, million: 1e6, billion: 1e9, trillion: 1e12, lakh: 1e5, lakhs: 1e5, crore: 1e7, crores: 1e7, cr: 1e7 })

// The number `text` starts with, and its length. listed: a comma separates
// here, as in max(1,5) or dec 25,2026. priced: it follows a currency sign.
function readNumber(text, listed, priced) {
  const dotted = DOTTED.exec(text)
  const european = dotted && !isAddress(dotted[0]) ? dotted : listed ? null : DECIMAL_COMMA.exec(text)
  const digits = (european || (listed ? NO_COMMAS : ENGLISH).exec(text))[0]
  const n = Number(european ? digits.replace(/\./g, "").replace(",", ".") : digits.replace(/,/g, ""))
  // 5k (Soulver), 2 million, 5 lakh, 1.5 cr, and of money also 10K and 2.5m.
  const [, space, word, next] = /^( ?)([a-z]+)(?: +([a-z]{3})(?![a-z]))?/i.exec(text.slice(digits.length)) || ["", "", "", ""]
  const money = priced || CURRENCIES[String(next).toUpperCase()]
  const by = word.length > 1 || !space && (word === "k" || money) ? MULTIPLES[word.toLowerCase()] : 0
  return by ? { n: n * by, length: digits.length + space.length + word.length } : { n: n, length: digits.length }
}

// Tokens have a `key`, the sign or the word in lower case, and what they hold:
// {word} as typed, {n}, {unit} of a currency sign, {date} or {hours, minutes}.
function lex(text) {
  const out = [], calls = []     // for each open bracket, whether it holds a function's arguments
  let last = END
  for (let i = 0; i < text.length;) {
    TOKEN.lastIndex = i
    const m = TOKEN.exec(text)
    let token = { key: "" }, length = m[0].length
    if (m[2]) token.date = [Number(m[2]), m[3] - 1, Number(m[4])]
    else if (m[5] || m[8]) {
      token = { key: "@", hours: Number(m[5] || m[8]), minutes: Number(m[6] || m[9] || 0) }
      need(token.minutes < 60 && (m[5] ? token.hours > 0 && token.hours < 13 : token.hours < 24))
      if (m[5]) token.hours = token.hours % 12 + (/p/i.test(m[7]) ? 12 : 0)
    } else if (m[10]) token = { key: "#", n: Number(m[10].toLowerCase()), based: true }
    else if (m[11]) {
      const number = readNumber(text.slice(i + m[1].length), calls[calls.length - 1] || MONTH[last.key] !== undefined, last.unit)
      token = { key: "#", n: number.n }
      length = m[1].length + number.length
    } else if (m[12]) {
      const word = m[12].replace(/\s/g, ""), key = word.toLowerCase()
      token = HOURS[key] !== undefined ? { key: "@", hours: HOURS[key], minutes: 0 }
        : key === "x" && m[1] && /^ +[\d(]/.test(text.slice(i + length)) ? { key: "*" } : { key: key, word: word }     // 3 x 4
    } else if (CURRENCY_SIGNS[m[13]]) token.unit = UNITS[CURRENCY_SIGNS[m[13]]]
    else {
      token.key = SIGNS[m[13]]
      need(token.key)
      // "unix -1" is a timestamp; "unix-7" and "unix - 7" are not.
      token.negates = m[1] !== "" && /\d/.test(text.charAt(i + length))
      if (token.key === "(") calls.push(!!FUNCTIONS[last.key])
      if (token.key === ")") calls.pop()
    }
    out.push(token)
    last = token
    i += length
  }
  return out
}

// ----------------------------------------------------------------- values

// A value is an amount {n, unit}, a percentage {n: 0.2, pct} or a date {ms,
// hasTime, every: the unit after which it comes round again, as "friday" and
// "3pm" do}. A date's n is NaN, so a sum that makes no sense of one has no
// answer. `lone`: a unit without an amount, like the kg in "kg to lb".
function amount(n, unit) { need(isFinite(n)); return { n: n, unit: unit || null } }
function percent(n) { return { n: n, unit: null, pct: true } }
function date(ms, hasTime, every) {
  need(Math.abs(ms) <= 8.64e15 - DAY)     // where JS dates end, with room for zones
  return { n: NaN, unit: null, ms: ms, hasTime: !!hasTime, every: every }
}
function isDate(v) { return v.ms !== undefined }
function plain(v) { need(!v.unit && !v.pct); return v.n }

// 0.1 + 0.2 − 0.3 leaves 5.6e-17 in binary: what is below the rounding error
// of the numbers it came from (size, the largest of them) is zero.
function dropNoise(n, size) { return Math.abs(n) < 1e-6 && Math.abs(n) <= size * Math.pow(2, -50) ? 0 : n }

// Two currencies meet only through both their rates; one needs none, as its
// factor cancels ("$30/h × 8 h").
function needRates(a, b) {
  if (!a.dims[MONEY] || !b.dims[MONEY]) return
  const x = a.parts.find((u) => u.currency), y = b.parts.find((u) => u.currency)
  need(x === y || (x.rated && y.rated))
}

function convert(v, unit) {
  if (v.unit === unit) return amount(v.n, unit)
  need(v.unit && sameDimensions(v.unit.dims, unit.dims))
  needRates(v.unit, unit)
  const n = (v.n + v.unit.offset) * v.unit.factor / unit.factor
  return amount(unit.offset ? dropNoise(n - unit.offset, unit.offset) : n, unit)
}

// One of a product, quotient or power of units, as a unit there is a name for
// if one fits: its own, that of a family it was made from ("60 mph × 2 h" is
// miles, "3 m × 4 m" m²) or the SI one. asWritten: a unit to convert to
// stays as it was asked for, so "to m/min" doesn't answer in m/s.
function compound(symbol, dims, factor, parts, asWritten) {
  if (sameDimensions(dims, NONE)) return amount(factor)
  if (!dims[MONEY]) parts = parts.filter((u) => !u.currency)     // cancelled money must not name a later result
  const symbols = [symbol, symbol.replace("·", "")]
  if (!asWritten) {
    parts.forEach((u) => {
      [SPEED_LENGTHS[u.symbol], u.symbol.replace(/[²³]$/, "")].forEach((s) => { symbols.push(s, s + "²", s + "³") })
    })
    symbols.push("m", "kg", "s", "m²", "m³", "m/s", "B")
  }
  const known = symbols.find((s) => UNITS[s] && sameDimensions(UNITS[s].dims, dims))
  return known ? amount(factor / UNITS[known].factor, UNITS[known])
    : amount(1, { symbol: symbol, name: "", plural: "", dims: dims, factor: factor, offset: 0, parts: parts })
}

// "(m/s)²" and "kg/(m/s)": m/s² would be an acceleration.
function bracket(symbol) { return /[\/·]/.test(symbol) ? "(" + symbol + ")" : symbol }

var ONE = { symbol: "1", dims: NONE, factor: 1, offset: 0, parts: [] }
function times(a, b, divide, asWritten) {
  const n = divide ? a.n / b.n : a.n * b.n, x = a.unit || ONE, y = b.unit
  if (!y || (!a.unit && !divide)) return amount(n, a.unit || y)
  needRates(x, y)
  const parts = x.parts.concat(y.parts)
  const one = divide ? compound(x.symbol + "/" + bracket(y.symbol), combine(x.dims, y.dims, -1), x.factor / y.factor, parts, asWritten)
    : compound(x.symbol + "·" + y.symbol, combine(x.dims, y.dims, 1), x.factor * y.factor, parts, asWritten)
  return amount(n * one.n, one.unit)
}

function power(v, p, asWritten) {
  const u = v.unit
  if (!u) return amount(Math.pow(v.n, p))
  need(Math.floor(p) === p)
  const one = compound(bracket(u.symbol) + ({ 2: "²", 3: "³" }[p] || "^" + p), combine(NONE, u.dims, p), Math.pow(u.factor, p), u.parts, asWritten)
  return amount(Math.pow(v.n, p) * one.n, one.unit)
}

// J/°F is a unit, but 20 °C times something has no answer.
function hasOffset(v) { return !!v.unit && v.unit.offset !== 0 }

function multiply(a, b, divide) {
  need(!(a.unit && b.unit) || !(hasOffset(a) || hasOffset(b)))
  did(a.pct !== b.pct && (b.pct || !divide) ? "percentage" : "")
  const product = times(a, b, divide)
  return a.pct && b.pct ? percent(product.n) : product
}

function raise(v, p) {
  did()
  need(!isDate(v) && !hasOffset(v))
  return power(v, p)
}

function add(a, b, sign) {
  if (isDate(a) && isTime(b.unit)) return shift(a, b, sign)
  if (isTime(a.unit) && isDate(b) && sign > 0) return shift(b, a, 1)
  if (isDate(a) && isDate(b) && sign < 0) return between(b, a)
  // "php-8", "CVE-2026" and "usd-eur" are names, not one of a unit less something.
  need(!(a.lone && (b.lone || !b.unit)) && !(b.lone && !a.unit))
  did(b.pct && !a.pct ? "percentage" : "")
  if (b.pct && !a.pct) return amount(a.n * (1 + sign * b.n), a.unit)
  need(!a.pct || b.pct)
  if (a.unit && b.unit) b = convert(b, a.unit)
  const size = Math.max(Math.abs(a.n), Math.abs(b.n), a.size || 0)
  return { n: dropNoise(a.n + sign * b.n, size), unit: a.unit || b.unit, pct: a.pct, size: size }
}

function modulo(a, b) {
  did()
  const by = a.unit && b.unit ? convert(b, a.unit).n : b.n, rest = a.n % by
  // A whole number of steps can leave a trace at either end of the interval.
  const noise = Math.min(Number.EPSILON * Math.abs(a.n), 1e-12 * Math.abs(by))
  if (Math.min(Math.abs(rest), Math.abs(by) - Math.abs(rest)) <= noise) return amount(0, a.unit)
  return amount((rest < 0) !== (by < 0) ? rest + by : rest, a.unit)
}

function factorial(n) {
  did()
  need(n >= 0 && n <= 170 && Math.floor(n) === n)
  let out = 1
  for (let i = 2; i <= n; i++) out *= i
  return amount(out)
}

function call(name, args) {
  did()
  const f = FUNCTIONS[name], unit = args[0].unit
  need(args.length <= (MAX_ARGUMENTS[name] || 1) && !args.some((a) => a.lone || isDate(a)))
  if (TAKES_ANGLE[name]) {
    // sin(pi) and cos(90°) miss zero by the rounding of pi; tan(90°) has no value.
    const angle = unit ? convert(args[0], UNITS.rad).n : args[0].n
    need(name !== "tan" || dropNoise(Math.cos(angle), Math.abs(angle)))
    return amount(dropNoise(f(angle), Math.abs(angle)))
  }
  if (unit && KEEPS_UNIT[name]) return amount(f.apply(null, args.map((a) => a.unit ? convert(a, unit).n : a.n)), unit)
  need(!args.some((a) => a.unit))
  return amount(f.apply(null, args.map((a) => a.n)), GIVES_ANGLE[name] ? UNITS.rad : null)
}

// ------------------------------------------------------------------ dates

var DAY = 864e5
function now() { return new Date(env.nowMs) }
// Midnight that many days from today.
function midnight(days) { const t = now(); return new Date(t.getFullYear(), t.getMonth(), t.getDate() + days).getTime() }
// Rounded, as a day the clocks change has 23 or 25 hours.
function daysAway(ms) { return Math.round((new Date(ms).setHours(0, 0, 0, 0) - midnight(0)) / DAY) }
function onDay(year, month, day, every) {
  const t = new Date(year, month, day)
  need(t.getFullYear() === year && t.getMonth() === month && t.getDate() === day)
  return date(t.getTime(), false, every)
}
function isTime(unit) { return !!unit && sameDimensions(unit.dims, UNITS.s.dims) }

// Whole days, weeks, months and years move the calendar; the rest are seconds.
var CALENDAR = table({ d: ["Date", 1], wk: ["Date", 7], mo: ["Month", 1], yr: ["FullYear", 1] })
function shift(from, duration, sign) {
  did("date")
  const n = duration.n * sign, unit = duration.unit, t = new Date(from.ms), field = Math.floor(n) === n && CALENDAR[unit.symbol]
  // "3 work days from now" would mean business days, which we don't have.
  need(isDate(from) && unit !== WORK_DAY && unit !== WORK_WEEK)
  if (field) {
    const day = t.getDate()
    t["set" + field[0]](t["get" + field[0]]() + n * field[1])
    // A month after January 31 is the last of February, not March 3.
    if (field[0] !== "Date" && t.getDate() < day) t.setDate(0)
    return date(t.getTime(), from.hasTime)
  }
  const ms = n * unit.factor * 1000
  return date(from.ms + ms, from.hasTime || ms % DAY !== 0)
}

// Whole days between dates; with a time of day, the largest unit that fits.
function between(from, to, elapsed) {
  did("date")
  if (elapsed) return amount((to.ms - from.ms) / 1000, UNITS.s)
  if (!from.hasTime && !to.hasTime) return amount(Math.round((to.ms - from.ms) / DAY), UNITS.d)
  const seconds = (to.ms - from.ms) / 1000
  return convert(amount(seconds, UNITS.s), [UNITS.yr, UNITS.d, UNITS.h, UNITS.min].find((u) => Math.abs(seconds) >= u.factor) || UNITS.s)
}

// Unix time: seconds, or milliseconds from 12 digits up.
function fromUnix(n) {
  did()
  asked = "Unix Timestamp"
  need(Math.floor(n) === n)
  return date(Math.abs(n) >= 1e11 ? n : n * 1000, true)
}
function toUnix(ms) { did("unix"); return { n: Math.floor(ms / 1000), unit: null, as: "unix" } }

// ----------------------------------------------------------------- parser

// The tokens, the next one's place, the kind of calculation, "" while nothing
// was calculated, and what to call the question if not by its kind.
var END = { key: "" }
var tokens = [], at = 0, kind = "", asked = ""

function did(what) { kind = what || kind || "math" }
function peek(k) { return tokens[at + (k || 0)] || END }
function is(key, k) { return peek(k).key === key }
function isNumber(k) { return peek(k).n !== undefined }
function isNamed(k) { const t = peek(k); return !!FUNCTIONS[t.key] || (CONSTANTS[t.key] !== undefined && t.word !== "E") }
function take(key) { if (!is(key)) return false; at++; return true }
// Takes the next token if the table has it, and gives what it says there.
function takeFrom(table) { const found = table[peek().key]; if (found !== undefined) at++; return found }
// How many words come next, up to three, and the first n of them as typed.
function wordsAhead() { let n = 0; while (n < 3 && peek(n).word) n++; return n }
function phrase(n) { return tokens.slice(at, at + n).map((t) => t.word).join(" ") }

// "unix", "unix time", "unix timestamp", "timestamp" or "epoch": how many
// words, 0 for none.
function unixWords() {
  if (is("unix")) return is("time", 1) || is("timestamp", 1) ? 2 : 1
  return is("timestamp") || is("epoch") ? 1 : 0
}

// Takes the longest unit that comes next: "fluid ounces", "sq ft", "km".
function unitWord(afterNumber) {
  if (peek().unit) return tokens[at++].unit
  if (!peek().word) return null
  // "in" is inches, unless a unit to convert to follows.
  if (is("in") && (peek(1).word || peek(1).unit) && !CONVERTS[peek(1).key] && !is("per", 1)) return null
  const area = AREAS[peek().key]
  for (let n = wordsAhead(); n > 0; n--) {
    const words = phrase(n), lower = words.toLowerCase()
    let unit = UNITS[words] || UNIT_NAMES[lower]
    if (!unit && area && n > 1) {
      const side = words.slice(words.indexOf(" ") + 1), length = UNITS[side] || UNIT_NAMES[side.toLowerCase()] || UNITS[side.toLowerCase()]
      if (length && sameDimensions(length.dims, UNITS.m.dims)) unit = power(amount(1, length), area, true).unit
    }
    if (unit && !afterNumber && (AFTER_NUMBER[words] || (AFTER_NUMBER[lower] && unit.currency && unit.currency !== words))) unit = null
    if (unit) { at += n; return unit }
  }
  return null
}

// One of a whole unit, like "kg/m^3" or "miles per hour": every part has its
// own power, so m/s^2 is m/(s²). first: its first part, if it was taken.
function unitPhrase(afterNumber, asWritten, first) {
  let one = null, unit = first || unitWord(afterNumber)
  while (unit) {
    let part = amount(1, unit), exponent = takeFrom(POWERS)
    if (is("^") && isNumber(1)) {
      exponent = peek(1).n
      need(exponent)
      at += 2
    }
    if (exponent) part = power(part, exponent, asWritten)
    one = one ? times(one, part, true, asWritten) : part
    need(one.unit)
    unit = null
    if ((is("/") || is("per")) && peek(1).word) {
      at++
      unit = unitWord(true)
      if (!unit) at--
    }
  }
  return one
}

function statement() {
  const countdown = daysUntil()
  if (countdown) return countdown
  let value = sum()
  const start = at
  // "50 as a % of 200", "50 is what % of 200"
  if (take("as") || take("is")) {
    if (is("a") || is("what")) at++
    if (takeFrom(PERCENT) && take("of")) {
      const whole = sum()
      need(!whole.pct)
      did("percentage")
      value = percent((value.unit && whole.unit ? convert(value, whole.unit).n : value.n) / whole.n)
    } else at = start
  }
  return takeFrom(CONVERTS) ? target(value) : value
}

// In "between … and Friday", Friday is relative to the first date.
function nextOccurrence(from, end) {
  if (!end.every) return end
  const start = new Date(from.ms), t = new Date(end.ms)
  if (end.every === UNITS.yr) t.setFullYear(start.getFullYear())
  else {
    const days = end.every === UNITS.wk ? (t.getDay() - start.getDay() + 7) % 7 : 0
    t.setFullYear(start.getFullYear(), start.getMonth(), start.getDate() + days)
  }
  const next = date(t.getTime(), end.hasTime)
  return next.ms < from.ms ? shift(next, amount(1, end.every), 1) : next
}

// "days until christmas", "how many weeks since 2020-01-01", "days between
// 25 dec and 5 jan"
function daysUntil() {
  const start = at
  if (is("how") && is("many", 1)) at += 2
  const unit = unitWord(false), way = isTime(unit) && takeFrom(COUNTDOWNS)
  if (!way && isTime(unit) && (take("between") || take("from"))) {
    const from = sum()
    need(isDate(from) && (take("and") || take("to")))
    const to = sum()
    need(isDate(to))
    return convert(between(from, nextOccurrence(from, to), unit.factor < 86400), unit)
  }
  if (!way) {
    at = start
    return null
  }
  let end = sum()
  need(isDate(end))
  did("date")
  // "5 jan" and "6am" are the next ones, after "since" the last ones.
  const timed = end.hasTime || unit.factor < 86400
  if (end.every && way * (end.ms - (timed ? env.nowMs : midnight(0))) < 0) end = shift(end, amount(1, end.every), way)
  const ms = timed ? end.ms - env.nowMs : daysAway(end.ms) * DAY
  return amount(way * ms / 1000 / unit.factor, unit)
}

// "to cm", "in hex", "to unix", "to date", "as %"
function target(value) {
  const base = takeFrom(BASES), unix = unixWords()
  if (base) {
    did("base")
    return { n: plain(value), unit: null, as: base }
  }
  if (unix) {
    at += unix
    need(isDate(value))
    return toUnix(value.ms)
  }
  if (take("date")) return fromUnix(plain(value))
  if (takeFrom(PERCENT)) {
    need(!value.unit)
    did("percentage")
    return percent(value.n)
  }
  const to = unitPhrase(true, true)
  need(to && value.unit)
  did(to.unit.currency ? "currency" : "conversion")
  asked = caption(value.unit, 0)
  return convert(value, to.unit)
}

function sum() {
  let left = product()
  while (at < tokens.length) {
    const word = peek().key
    if (SHIFTS[word] && isTime(left.unit)) {
      at++
      left = shift(word === "ago" ? date(env.nowMs, true) : product(), left, SHIFTS[word])
    } else if (take("+")) left = add(left, product(), 1)
    else if (take("-")) left = add(left, product(), -1)
    else break
  }
  return left
}

function product() {
  let left = signed()
  while (at < tokens.length) {
    const share = left.pct && takeFrom(SHARES)
    if (share) {
      const whole = signed()
      need(!whole.lone)
      did("percentage")
      left = amount(whole.n * share(left.n), whole.unit)
    } else if (take("*")) left = multiply(left, signed())
    else if (take("/")) left = multiply(left, signed(), true)
    else if (take("%") || take("mod")) left = modulo(left, signed())
    else if (!left.unit && !left.pct && (is("(") || isNamed())) left = multiply(left, signed())     // 2pi, 3(4+5), 2 sqrt 9
    else break
  }
  return left
}

function signed() {
  if (take("+")) return signed()
  if (!take("-")) return raised()
  const v = signed()
  return { n: -v.n, unit: v.unit, pct: v.pct, lone: v.lone }
}

function raised() {
  const v = postfix()
  return take("^") ? raise(v, plain(signed())) : v
}

function postfix() {
  let v = primary()
  while (at < tokens.length) {
    const exponent = takeFrom(POWERS)
    if (exponent) v = raise(v, exponent)
    else if (take("!")) v = factorial(plain(v))
    else if (is("%") && !isNumber(1) && !peek(1).unit && !is("(", 1) && !isNamed(1)) {     // "10 % 3" is modulo
      at++
      v = percent(plain(v) / 100)
    } else break
  }
  return v
}

function primary() {
  const t = peek(), key = t.key
  if (isNumber()) return quantity()
  if (FUNCTIONS[key]) {
    at++
    const args = []
    if (take("(")) {
      do args.push(sum())
      while (take(","))
      need(take(")"))
    } else args.push(raised())
    return call(key, args)
  }
  if (isNamed()) {
    if (key !== "e") did()
    return amount(takeFrom(CONSTANTS))
  }
  if (t.word) return timestamp() || day() || loneUnit()
  at++
  if (t.date) return onDay.apply(null, t.date)
  if (t.hours !== undefined) return date(new Date(midnight(0)).setHours(t.hours, t.minutes), true, UNITS.d)
  if (t.unit) {
    const price = amount(plain(postfix()))
    return times(price, unitPhrase(true, false, t.unit))     // "$30/h"
  }
  need(key === "(")
  const inner = sum()
  need(take(")"))
  const unit = unitPhrase(true)     // "(2 + 3) kg"
  need(!unit || !inner.unit)
  return unit ? times(inner, unit) : inner
}

// A number with its unit, "5 ft 3 in" being one amount, or "25 dec 2026".
function quantity() {
  const number = tokens[at++]
  if (number.based) did()     // 0xff reads as 255
  const month = takeFrom(MONTH)
  if (month !== undefined) return dayOf(month, number.n)
  let unit = unitPhrase(true)
  if (!unit) return amount(number.n)
  let out = times(amount(number.n), unit)
  const before = kind
  while (isNumber() && !peek().based && !out.unit.offset && !out.unit.currency) {
    const start = at++
    unit = unitPhrase(true)
    if (!unit || unit.unit.offset || !sameDimensions(unit.unit.dims, out.unit.dims)) {
      at = start
      break
    }
    out = add(out, times(amount(tokens[start].n), unit), 1)
    kind = before     // still one amount, not a sum
  }
  return out
}

// A year may follow.
function dayOf(month, day) { return peek().n >= 1000 ? onDay(tokens[at++].n, month, day) : onDay(now().getFullYear(), month, day, UNITS.yr) }

// "unix 1700000000", "epoch 1700000000", "unix time", "unix now". A bare
// "unix" or "epoch" is a word, not a row.
function timestamp() {
  const words = unixWords(), unix = is("unix")
  if (!words) return null
  at += words
  if (peek().negates && take("-")) return fromUnix(-tokens[at++].n)
  if (isNumber() && !peek().based) return fromUnix(tokens[at++].n)
  need(unix && (take("now") || words === 2))
  return toUnix(env.nowMs)
}

// "now", "today", "christmas eve", "dec 25, 2026", "friday", "next friday"
function day() {
  const key = peek().key, days = takeFrom(DAYS)
  if (days !== undefined) return date(midnight(days))
  if (take("now")) return date(env.nowMs, true)
  for (let n = wordsAhead(); n > 0; n--) {
    const holiday = HOLIDAYS[phrase(n).toLowerCase().replace("'", "")]
    if (!holiday) continue
    at += n
    const next = onDay(now().getFullYear(), holiday[0], holiday[1], UNITS.yr)
    return next.ms < midnight(0) ? onDay(now().getFullYear() + 1, holiday[0], holiday[1], UNITS.yr) : next
  }
  if (MONTH[key] !== undefined && isNumber(1)) {
    const number = peek(1).n
    at += 2
    if (isNumber(1)) take(",")
    return dayOf(MONTH[key], number)
  }
  const relative = key === "next" || key === "last" || key === "this"
  const weekday = WEEKDAY[peek(relative ? 1 : 0).key]
  if (weekday === undefined) return null
  at += relative ? 2 : 1
  const ahead = (weekday - now().getDay() + 7) % 7
  return date(midnight(key === "last" ? ahead - 7 : key === "next" ? ahead || 7 : ahead), false, relative ? null : UNITS.wk)
}

// A unit alone is one of it: "kg to lb", "mile in km".
function loneUnit() {
  const one = unitPhrase(false)
  need(one)
  one.lone = true
  return one
}

// ------------------------------------------------------------- time zones

// Minutes east of UTC. No place is the one we are in.
function offsetOf(place) {
  const minutes = !place.zone ? env.localOffset : place.zone === "UTC" ? 0 : env.zones[place.zone]
  need(typeof minutes === "number")
  return minutes
}

// "time in tokyo", "tokyo time", "3pm in tokyo", "3pm london to new york";
// null for any other question.
function zoneAnswer(question) {
  const time = tokens[0].hours !== undefined
  if (!time && !(tokens[0].word && /time|now/i.test(question))) return null
  const text = tokens.map((t) => t.key).join(" ")
  const m = time ? /^@(?: (.+?))??(?: (?:to|in|as|into|at) (.+))?$/.exec(text)
    : /^(what time is it |current time |time |now )?(?:in |at )?(.+?)( time| now)?$/.exec(text)
  if (!m || (time ? !m[1] && !m[2] : !m[1] && !m[3])) return null
  const here = { zone: "", label: "Local Time" }
  const from = time && m[1] ? PLACES[m[1]] : here, to = m[2] ? PLACES[m[2]] : here
  if (!from || !to) return null

  // That time today, over there.
  const away = offsetOf(from) * 6e4
  const instant = time ? new Date(env.nowMs + away).setUTCHours(tokens[0].hours, tokens[0].minutes, 0, 0) - away : env.nowMs
  const start = seenFrom(from, instant), end = seenFrom(to, instant), days = end.day - start.day
  return {
    kind: "time", result: end.clock + (days ? " (" + (days > 0 ? "+" : "") + days + " day)" : ""), copy: end.clock,
    inputCaption: time ? start.caption : "Current Time", resultCaption: end.caption
  }
}

function seenFrom(place, instant) {
  const offset = offsetOf(place), minutes = Math.abs(offset), t = new Date(instant + offset * 6e4)
  const utc = "UTC" + (offset > 0 ? "+" : offset ? "-" : "") + (offset ? Math.floor(minutes / 60) : "") + (minutes % 60 ? ":" + twoDigits(minutes % 60) : "")
  return {
    clock: clock(t.getUTCHours(), t.getUTCMinutes()), day: Math.floor(t.getTime() / DAY),
    caption: dayName(t.getUTCDay(), t.getUTCDate(), t.getUTCMonth()) + " · " + place.label + " (" + utc + ")"
  }
}

// ---------------------------------------------------------------- showing

function twoDigits(n) { return String(n).padStart(2, "0") }
function clock(h, m) {
  return env.hour12 === false ? twoDigits(h) + ":" + twoDigits(m) : (h % 12 || 12) + ":" + twoDigits(m) + (h < 12 ? " AM" : " PM")
}
function dayName(weekday, day, month) { return WEEKDAYS[weekday] + ", " + day + " " + MONTHS[month] }
function titled(text) { return text.replace(/(^|\s)([a-z])/g, (_, space, letter) => space + letter.toUpperCase()) }
function caption(unit, n) { return unit.currency ? unit.name : titled(Math.abs(n) === 1 ? unit.name : unit.plural) || unit.symbol }

// Scaling a decimal such as 1.005 can leave it just below the half.
function round(x, places) {
  const scale = Math.pow(10, places || 0), scaled = x * scale
  if (Math.abs(scaled) >= Number.MAX_SAFE_INTEGER) return x
  if (Math.floor(scaled) === scaled) return scaled / scale
  const half = Math.floor(scaled) + 0.5
  return Math.round(Math.abs(scaled - half) <= Math.abs(scaled) * Number.EPSILON ? half : scaled) / scale
}

// Up to 12 digits.
function decimal(x) {
  need(isFinite(x))
  if (Math.floor(x) === x && Math.abs(x) < 1e15) return String(x)
  const r = Number(x.toPrecision(12)), size = Math.abs(r)
  if (size >= 1e15 || size < 1e-9) return r.toExponential().replace("e+", "e")
  return size < 1e-6 ? r.toFixed(12).replace(/0+$/, "") : String(r)
}
// A measured quantity: 4 decimals, or 4 digits below 1.
function measured(x) { return decimal(Math.abs(x) >= 1 ? round(x, 4) : Number(x.toPrecision(4))) }
function grouped(text, indian) { return text.replace(/\d+/, (whole) => whole.replace(indian ? /\B(?=(\d\d)*\d{3}$)/g : /\B(?=(\d{3})+$)/g, ",")) }

function money(n, unit) {
  const rounded = round(n, unit.decimals) + 0     // no -0
  // 1 dong is not $0.00.
  const text = grouped(rounded || Math.abs(n) < 1e-9 ? rounded.toFixed(unit.decimals) : measured(n), unit === UNITS.INR)
  return unit.sign ? text.replace(/\d/, (digit) => unit.sign + digit) : text + " " + unit.currency
}

var ONES = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen",
  "sixteen", "seventeen", "eighteen", "nineteen"]
var TENS = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
var SCALES = [[1e12, "trillion"], [1e9, "billion"], [1e6, "million"], [1e3, "thousand"], [100, "hundred"]]
function inWords(n) {
  if (n < 20) return ONES[n]
  if (n < 100) return TENS[Math.floor(n / 10)] + (n % 10 ? "-" + ONES[n % 10] : "")
  const scale = SCALES.find((s) => n >= s[0]), rest = n % scale[0]
  return inWords(Math.floor(n / scale[0])) + " " + scale[1] + (rest ? " " + inWords(rest) : "")
}

function relativeDay(ms) {
  const days = daysAway(ms), name = Object.keys(DAYS).find((name) => DAYS[name] === days)
  return name ? titled(name) : days > 0 ? "In " + grouped(String(days)) + " days" : grouped(String(-days)) + " days ago"
}

// [the answer, what to call it]
function shown(v) {
  const n = v.n, unit = v.unit
  if (isDate(v)) {
    const t = new Date(v.ms)
    return [dayName(t.getDay(), t.getDate(), t.getMonth()) + " " + t.getFullYear() + (v.hasTime ? " at " + clock(t.getHours(), t.getMinutes()) : ""), relativeDay(v.ms)]
  }
  if (v.as === "unix") return [String(n), "Unix Timestamp"]
  if (v.as === "sci") return [n.toExponential().replace("e+", "e"), "Scientific Notation"]
  if (v.as) {
    need(Math.floor(n) === n && Math.abs(n) <= Number.MAX_SAFE_INTEGER)
    return [(n < 0 ? "-" : "") + BASE_LABELS[v.as][0] + Math.abs(n).toString(v.as).toUpperCase(), BASE_LABELS[v.as][1]]
  }
  if (v.pct) return [grouped(decimal(n * 100)) + "%", "Percent"]
  // The number in words, whole ones below a quadrillion.
  if (!unit) return [grouped(decimal(n)), Math.floor(n) === n && Math.abs(n) < 1e15 ? titled((n < 0 ? "minus " : "") + inWords(Math.abs(n))) : ""]
  need(Math.abs(unit.dims[MONEY]) < 2)     // no such thing as square dollars
  if (unit.currency) return [money(n, unit), unit.name]
  return [grouped(measured(n)) + " " + (!unit.spelled ? unit.symbol : Math.abs(n) === 1 ? unit.name : unit.plural), caption(unit, n)]
}

// -------------------------------------------------------------------- API

var QUESTIONS = { math: "Expression", percentage: "Percentage", date: "Date", base: "Number", unix: "Date" }

// "100 usd" and nothing else: what it is in your currency.
function inYours(value) {
  const unit = value.unit, yours = CURRENCIES[env.currency] && UNITS[env.currency]
  need(unit && unit.currency && !value.lone && yours && unit !== yours)
  need(!tokens.some((t) => NOT_MONEY[t.key] && t.word !== t.word.toUpperCase()))
  did("currency")
  asked = unit.name
  return convert(value, yours)
}

function sumAnswer() {
  let value = statement()
  if (!kind && !isDate(value)) value = inYours(value)
  need(kind && at === tokens.length && (isDate(value) || isFinite(value.n)))
  if (isDate(value)) kind = "date"
  const answer = shown(value)
  return { kind: kind, result: answer[0], copy: isDate(value) ? answer[0] : answer[0].replace(/,/g, ""), inputCaption: asked || QUESTIONS[kind], resultCaption: answer[1] }
}

// How people write what the grammar has another form for.
var WORDINGS = [
  [/^(what is|what[’']?s|calculate) /i, ""],
  [/ ?=$/, ""],
  [/\bsquare root of\b/gi, "sqrt"],
  [/([+-] ?[\d.]+ ?%) ?(tip|tax|gst|vat)$/i, "$1"],
  [/(- ?[\d.]+ ?%) ?discount$/i, "$1"],
  [/(\d) ?['′] ?(\d\d?(?:\.\d+)?)(?!\d)["″]?/g, "$1 ft $2 in"],     // 5'11"
  [/\brs\.? ?(?=\d[\d.,]* +\S)/gi, "₹"],     // but "rs 232"
  [/([-+*/] ?)rs\.? ?(?=\d)/gi, "$1₹"]
]

function evaluate(query, settings) {
  const question = String(query || "").trim()
  if (!question || question.length > 200) return null
  use(settings)
  at = 0; kind = ""; asked = ""
  try {
    tokens = lex(WORDINGS.reduce((text, w) => text.replace(w[0], w[1]), question))
    need(tokens.length)
    return Object.assign({ input: question }, zoneAnswer(question) || sumAnswer())
  } catch (e) {
    if (e === DECLINED) return null
    throw e
  }
}

// {code: "Indian Rupee (INR)"}, for the settings.
function currencyNames() { return Object.keys(CURRENCIES).reduce((out, code) => { out[code] = UNITS[code].name; return out }, {}) }

// env.rates from a frankfurter.dev reply: v2's list of {date, base, quote,
// rate}, or the {base, date, rates} of v1 and of our own cache. Null unless it
// holds a rate for a currency we know.
function parseRates(doc) {
  const list = Array.isArray(doc) ? doc : Object.keys(doc && doc.rates || {}).map((code) => ({ date: doc.date, base: doc.base, quote: code, rate: doc.rates[code] }))
  const good = list.filter((r) => r && CURRENCIES[r.base] && CURRENCIES[r.quote] && r.quote !== r.base && typeof r.rate === "number" && r.rate > 0 && isFinite(r.rate))
  if (!good.length) return null
  const out = { base: good[0].base, date: "", rates: {} }
  good.filter((r) => r.base === out.base).forEach((r) => {
    out.rates[r.quote] = r.rate
    if (r.date > out.date) out.date = r.date
  })
  return out
}

// History: newest first, each question once, for 90 days.
var HISTORY_LIMIT = 4096

function pruneHistory(history, nowMs) { return history.filter((h) => nowMs - h.createdAt < 90 * DAY) }

function pushHistory(history, entry, nowMs) {
  const kept = pruneHistory(history, nowMs).filter((h) => h.query !== entry.query)
  return [Object.assign({ createdAt: nowMs }, entry)].concat(kept).slice(0, HISTORY_LIMIT)
}

function filterHistory(history, query) {
  const q = String(query || "").trim().toLowerCase()
  return history.filter((h) => (h.query + " " + h.result).toLowerCase().indexOf(q) >= 0)
}

if (typeof module !== "undefined") {
  module.exports = {
    evaluate: evaluate, currencyNames: currencyNames, parseRates: parseRates,
    pruneHistory: pruneHistory, pushHistory: pushHistory, filterHistory: filterHistory,
    HISTORY_LIMIT: HISTORY_LIMIT, CURRENCIES: CURRENCIES, ZONES: ZONES
  }
}
