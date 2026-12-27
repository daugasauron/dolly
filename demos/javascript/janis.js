// Janis: the Node-shaped runtime surface for ordinary upstream JavaScript.
// Every operation bottoms out in the in-Wasm Dolly object. This file has no
// browser globals, native host modules, filesystem mounts, or socket fallback.

globalThis.global = globalThis;

// A clock that programs may replace, as test libraries do, and its marks; nothing observes them.
{
  const { now, timeOrigin } = globalThis.performance, marks = new Map();
  const at = (point, otherwise) => typeof point === "number" ? point : marks.get(point) ?? otherwise;
  globalThis.performance = {
    now: () => now.call(performance), timeOrigin, toJSON: () => ({ timeOrigin }),
    mark(name, { startTime = performance.now(), detail = null } = {}) {
      marks.set(name, startTime);
      return { name, entryType: "mark", startTime, duration: 0, detail };
    },
    measure(name, start = {}, end) {
      const range = start !== null && typeof start === "object" ? start : { start, end };
      const startTime = at(range.start, 0);
      return { name, entryType: "measure", startTime, duration: range.duration ?? at(range.end, performance.now()) - startTime, detail: range.detail ?? null };
    },
    clearMarks(name) { if (name === undefined) marks.clear(); else marks.delete(name); }, clearMeasures() {},
    getEntries: () => [], getEntriesByName: () => [], getEntriesByType: () => [],
  };
}

// V8's error.stack: the error's own line, then one line per frame. A program may put its own
// prepareStackTrace here, as source map readers do: its frames answer what V8's do.
function janisStackTraces(errors) {
  let site;
  errors.prepareStackTrace = (_error, frames) => { site = Object.getPrototypeOf(frames[0]); };
  void new errors().stack;
  for (const [name, value] of Object.entries({ isEval: false, isAsync: false, isPromiseAll: false, isToplevel: true, getThis: undefined,
    getTypeName: null, getMethodName: null, getEvalOrigin: undefined, getPromiseIndex: null })) site[name] ??= () => value;
  site.getScriptNameOrSourceURL ??= function() { return this.getFileName(); };
  if (!Object.hasOwn(site, "toString")) site.toString = function() {
    const name = this.getFunctionName();
    if (this.isNative()) return `${name || "<anonymous>"} (native)`;
    const location = `${this.getFileName()}:${this.getLineNumber()}:${this.getColumnNumber()}`;
    return name ? `${name} (${location})` : location;
  };
  errors.prepareStackTrace = (error, frames) => {
    let header;
    try {
      const name = error?.name === undefined ? "Error" : String(error.name);
      const message = error?.message === undefined ? "" : String(error.message);
      header = !name ? message : !message ? name : `${name}: ${message}`;
    } catch { header = "Error"; }
    return header + frames.map((frame) => `\n    at ${frame}`).join("");
  };
}
janisStackTraces(Error);

// QuickJS intentionally does not ship ICU. Pi only consumes Intl.Segmenter,
// so Janis supplies that single API in-process instead of importing locale
// services from the browser. This keeps terminal editing Unicode-safe for the
// common grapheme cases (marks, emoji modifiers/ZWJ sequences, flags, CRLF,
// and Hangul syllables) and provides the word-like grouping Pi uses for cursor
// movement and mouse selection.
const janisUnicodeMark = /\p{Mark}/u;
const janisUnicodeWord = /[\p{Alphabetic}\p{Number}]/u;
const janisUnicodeWhitespace = /\s/u;
const janisEmojiModifier = /\p{Emoji_Modifier}/u;

function janisHangulClass(codepoint) {
  if (codepoint >= 0x1100 && codepoint <= 0x115f ||
      codepoint >= 0xa960 && codepoint <= 0xa97c) return "L";
  if (codepoint >= 0x1160 && codepoint <= 0x11a7 ||
      codepoint >= 0xd7b0 && codepoint <= 0xd7c6) return "V";
  if (codepoint >= 0x11a8 && codepoint <= 0x11ff ||
      codepoint >= 0xd7cb && codepoint <= 0xd7fb) return "T";
  if (codepoint >= 0xac00 && codepoint <= 0xd7a3) {
    return (codepoint - 0xac00) % 28 === 0 ? "LV" : "LVT";
  }
  return "";
}

function janisGraphemeContinues(previous, current, regionalCount) {
  const previousCodepoint = previous.codePointAt(0);
  const currentCodepoint = current.codePointAt(0);
  if (previousCodepoint === 0x0d && currentCodepoint === 0x0a) return true;
  if (janisUnicodeMark.test(current) || janisEmojiModifier.test(current) ||
      currentCodepoint === 0x200d || currentCodepoint === 0xfe0e ||
      currentCodepoint === 0xfe0f || currentCodepoint === 0x20e3) return true;
  if (previousCodepoint === 0x200d) return true;

  const previousHangul = janisHangulClass(previousCodepoint);
  const currentHangul = janisHangulClass(currentCodepoint);
  if (previousHangul === "L" &&
      (currentHangul === "L" || currentHangul === "V" || currentHangul === "LV" ||
       currentHangul === "LVT")) return true;
  if ((previousHangul === "LV" || previousHangul === "V") &&
      (currentHangul === "V" || currentHangul === "T")) return true;
  if ((previousHangul === "LVT" || previousHangul === "T") &&
      currentHangul === "T") return true;

  const previousRegional = previousCodepoint >= 0x1f1e6 && previousCodepoint <= 0x1f1ff;
  const currentRegional = currentCodepoint >= 0x1f1e6 && currentCodepoint <= 0x1f1ff;
  return previousRegional && currentRegional && regionalCount % 2 === 1;
}

function janisSegmentGraphemes(input) {
  const result = [];
  let segment = "";
  let segmentIndex = 0;
  let index = 0;
  let previous = "";
  let regionalCount = 0;
  for (const current of input) {
    const currentCodepoint = current.codePointAt(0);
    const currentRegional = currentCodepoint >= 0x1f1e6 && currentCodepoint <= 0x1f1ff;
    if (segment !== "" && !janisGraphemeContinues(previous, current, regionalCount)) {
      result.push({ segment, index: segmentIndex, input });
      segment = "";
      segmentIndex = index;
      regionalCount = 0;
    }
    if (segment === "") segmentIndex = index;
    segment += current;
    regionalCount = currentRegional ? regionalCount + 1 : 0;
    previous = current;
    index += current.length;
  }
  if (segment !== "") result.push({ segment, index: segmentIndex, input });
  return result;
}

function janisWordClass(character) {
  if (janisUnicodeWhitespace.test(character)) return "space";
  if (janisUnicodeWord.test(character) || janisUnicodeMark.test(character) ||
      character === "_") return "word";
  return "other";
}

function janisSegmentWords(input) {
  const graphemes = janisSegmentGraphemes(input);
  const result = [];
  let current;
  let currentClass = "";
  for (const item of graphemes) {
    const itemClass = janisWordClass(item.segment);
    // Match Intl's useful behavior for Pi: words and whitespace are runs,
    // while punctuation remains independently selectable.
    if (current && itemClass === currentClass && itemClass !== "other") {
      current.segment += item.segment;
      continue;
    }
    current = {
      segment: item.segment,
      index: item.index,
      input,
      isWordLike: itemClass === "word",
    };
    result.push(current);
    currentClass = itemClass;
  }
  return result;
}

class JanisSegments {
  constructor(items, input) { this.items = items; this.input = input; }
  [Symbol.iterator]() { return this.items[Symbol.iterator](); }
  containing(index = 0) {
    const position = Number(index);
    if (!Number.isInteger(position) || position < 0 || position >= this.input.length) {
      return undefined;
    }
    return this.items.find((item) =>
      position >= item.index && position < item.index + item.segment.length);
  }
}

class JanisSegmenter {
  constructor(locales = undefined, options = {}) {
    const granularity = options.granularity ?? "grapheme";
    if (granularity !== "grapheme" && granularity !== "word" &&
        granularity !== "sentence") {
      throw new RangeError(`unsupported segmenter granularity: ${granularity}`);
    }
    this.locale = Array.isArray(locales) ? locales[0] ?? "en" : locales ?? "en";
    this.granularity = granularity;
  }
  segment(value) {
    const input = String(value);
    const items = this.granularity === "grapheme"
      ? janisSegmentGraphemes(input)
      : this.granularity === "word"
        ? janisSegmentWords(input)
        : input.split(/(?<=[.!?])(?:\s+|$)/u).filter(Boolean).map((segment, index, all) => ({
            segment,
            index: all.slice(0, index).reduce((length, part) => length + part.length, 0),
            input,
          }));
    return new JanisSegments(items, input);
  }
  resolvedOptions() { return { locale: String(this.locale), granularity: this.granularity }; }
  static supportedLocalesOf(locales) {
    return locales === undefined ? [] : Array.isArray(locales) ? [...locales] : [locales];
  }
}

// The rest of Janis's Intl is CLDR's en-US only, in the zone Date's local time
// uses, and says so in resolvedOptions(); what it cannot format throws.
const janisIntlUnsupported = (what) => { throw new RangeError(`Janis Intl does not support ${what}`); };
const janisLocalZone = () => {
  const offset = -new Date().getTimezoneOffset();
  return offset === 0 ? "UTC" : offset % 60 === 0 ? `Etc/GMT${offset > 0 ? "-" : "+"}${Math.abs(offset / 60)}` : janisIntlUnsupported("a fractional-hour local time zone");
};
// Etc/GMT-9 is nine hours east of UTC, written GMT+9.
const janisZoneName = (zone) => zone === "UTC" ? "UTC" : `GMT${zone[7] === "-" ? "+" : "-"}${zone.slice(8)}`;

// Rounds |value| × 10^shift half away from zero in its shortest decimal form,
// as ICU does: the point moves in decimal, so 1.005 as a percent is 100.5.
function janisRoundDecimal(value, fraction, shift = 0) {
  const [mantissa, exponentText] = Math.abs(value).toExponential().split("e");
  const digits = mantissa.replace(".", "");
  let point = Number(exponentText) + 1 + shift;
  let kept = digits.slice(0, Math.max(0, point + fraction)).padEnd(Math.max(0, point + fraction), "0");
  if (point + fraction < 0) kept = "";
  const next = point + fraction >= 0 ? Number(digits[point + fraction] ?? 0) : 0;
  let integer = BigInt(kept || "0") + (next >= 5 ? 1n : 0n);
  let text = integer.toString().padStart(fraction + 1, "0");
  return fraction ? `${text.slice(0, -fraction)}.${text.slice(-fraction)}` : text;
}
function janisGroup(text) {
  const [integer, fraction] = text.split(".");
  const grouped = integer.replace(/\B(?=(\d{3})+$)/g, ",");
  return fraction === undefined ? grouped : `${grouped}.${fraction}`;
}
function janisFormatNumber(value, minimum, maximum, shift = 0) {
  let text = janisRoundDecimal(value, maximum, shift);
  if (text.includes(".")) {
    text = text.replace(/0+$/, "");
    const fraction = text.split(".")[1] ?? "";
    if (fraction.length < minimum) text += "0".repeat(minimum - fraction.length);
    text = text.replace(/\.$/, "");
  }
  return text;
}
function janisSignificant(value, digits, shift = 0) {
  if (value === 0) return "0";
  const magnitude = Math.floor(Math.log10(Math.abs(value))) + shift;
  return janisFormatNumber(value, 0, Math.max(0, digits - 1 - magnitude), shift);
}

class JanisNumberFormat {
  #style; #notation; #minimum; #maximum; #grouping; #explicitDigits;
  constructor(_locales = undefined, options = {}) {
    options ??= {};
    for (const key of Object.keys(options)) {
      if (!["style", "notation", "minimumFractionDigits", "maximumFractionDigits", "useGrouping", "compactDisplay"].includes(key) ||
          (key === "compactDisplay" && options[key] !== "short")) janisIntlUnsupported(`NumberFormat option ${key}`);
    }
    this.#style = options.style ?? "decimal";
    this.#notation = options.notation ?? "standard";
    if (!["decimal", "percent"].includes(this.#style)) janisIntlUnsupported(`NumberFormat style ${this.#style}`);
    if (!["standard", "compact"].includes(this.#notation)) janisIntlUnsupported(`NumberFormat notation ${this.#notation}`);
    const defaultMaximum = this.#style === "percent" ? 0 : 3;
    this.#minimum = options.minimumFractionDigits ?? 0;
    this.#maximum = Math.max(this.#minimum, options.maximumFractionDigits ?? (options.minimumFractionDigits !== undefined ? Math.max(this.#minimum, defaultMaximum) : defaultMaximum));
    this.#explicitDigits = options.minimumFractionDigits !== undefined || options.maximumFractionDigits !== undefined;
    this.#grouping = options.useGrouping ?? true;
  }
  format(value) {
    value = Number(value);
    if (!Number.isFinite(value)) return Number.isNaN(value) ? "NaN" : `${value < 0 ? "-" : ""}∞`;
    const negative = value < 0 || Object.is(value, -0);
    const magnitude = Math.abs(value), percent = this.#style === "percent" ? 2 : 0;
    let text, suffix = "";
    if (this.#notation === "compact") {
      const units = ["", "K", "M", "B", "T"];
      const scale = magnitude * 10 ** percent;
      let unit = Math.min(units.length - 1, scale >= 1000 ? Math.floor(Math.log10(scale) / 3) : 0);
      for (;;) {
        const shift = percent - 3 * unit;
        // ICU's compact rounding: integers from 10 up, otherwise two significant digits.
        text = this.#explicitDigits ? janisFormatNumber(magnitude, this.#minimum, this.#maximum, shift)
          : scale / 1000 ** unit >= 10 ? janisFormatNumber(magnitude, 0, 0, shift) : janisSignificant(magnitude, 2, shift);
        if (Number(text) < 1000 || unit === units.length - 1) break;
        unit++;
      }
      suffix = units[unit];
    } else text = janisFormatNumber(magnitude, this.#minimum, this.#maximum, percent);
    if (this.#grouping) text = janisGroup(text);
    return `${negative && Number(text.replaceAll(",", "")) !== 0 ? "-" : ""}${text}${suffix}${this.#style === "percent" ? "%" : ""}`;
  }
  resolvedOptions() {
    return { locale: "en-US", numberingSystem: "latn", style: this.#style, notation: this.#notation,
      minimumFractionDigits: this.#minimum, maximumFractionDigits: this.#maximum, useGrouping: this.#grouping ? "auto" : false };
  }
  static supportedLocalesOf() { return ["en-US"]; }
}

const janisWeekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
const janisMonths = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const janisDateFields = ["weekday", "year", "month", "day", "hour", "minute", "second"];
class JanisDateTimeFormat {
  #options;
  constructor(_locales = undefined, options = {}, defaults = "date") {
    options = { ...(options ?? {}) };
    for (const key of Object.keys(options)) {
      if (![...janisDateFields, "timeZone", "timeZoneName", "hour12", "hourCycle", "dateStyle", "timeStyle"].includes(key))
        janisIntlUnsupported(`DateTimeFormat option ${key}`);
    }
    const local = janisLocalZone();
    const zone = options.timeZone === undefined ? local : String(options.timeZone);
    if (zone !== local && !/^(UTC|Etc\/UTC|GMT|Etc\/GMT)$/i.test(zone)) janisIntlUnsupported(`time zone ${zone}`);
    const styles = { full: { weekday: "long", month: "long", day: "numeric", year: "numeric" },
      long: { month: "long", day: "numeric", year: "numeric" }, medium: { month: "short", day: "numeric", year: "numeric" },
      short: { month: "numeric", day: "numeric", year: "2-digit" } };
    const times = { full: { timeZoneName: "long" }, long: { timeZoneName: "short" }, medium: {}, short: { second: undefined } };
    if (options.dateStyle) Object.assign(options, styles[options.dateStyle] ?? janisIntlUnsupported(`dateStyle ${options.dateStyle}`));
    if (options.timeStyle) Object.assign(options, { hour: "numeric", minute: "2-digit", second: "2-digit" },
      times[options.timeStyle] ?? janisIntlUnsupported(`timeStyle ${options.timeStyle}`));
    if (!janisDateFields.some((field) => options[field] !== undefined)) {
      if (defaults !== "time") Object.assign(options, { year: "numeric", month: "numeric", day: "numeric" });
      if (defaults !== "date") Object.assign(options, { hour: "numeric", minute: "2-digit", second: "2-digit" });
    }
    options.utc = /^(UTC|Etc\/UTC|GMT|Etc\/GMT)$/i.test(zone);
    options.timeZone = options.utc ? "UTC" : zone;
    options.hour12 = options.hour12 ?? (options.hourCycle ? options.hourCycle === "h11" || options.hourCycle === "h12" : true);
    this.#options = options;
  }
  format(value = Date.now()) {
    const o = this.#options, date = new Date(value instanceof Date ? value.getTime() : Number(value));
    if (Number.isNaN(date.getTime())) throw new RangeError("Invalid time value");
    const get = (name) => o.utc ? date[`getUTC${name}`]() : date[`get${name}`]();
    const two = (number) => String(number).padStart(2, "0");
    const year = o.year === "2-digit" ? two(get("FullYear") % 100) : o.year ? String(get("FullYear")) : "";
    const month = get("Month"), day = o.day === "2-digit" ? two(get("Date")) : o.day ? String(get("Date")) : "";
    const weekday = o.weekday ? janisWeekdays[get("Day")].slice(0, o.weekday === "long" ? undefined : o.weekday === "short" ? 3 : 1) : "";
    let datePart;
    if (o.month === "numeric" || o.month === "2-digit") {
      const number = o.month === "2-digit" ? two(month + 1) : String(month + 1);
      datePart = [number, day, year].filter(Boolean).join("/");
    } else if (o.month) {
      const name = janisMonths[month].slice(0, o.month === "long" ? undefined : o.month === "short" ? 3 : 1);
      datePart = day && year ? `${name} ${day}, ${year}` : day ? `${name} ${day}` : year ? `${name} ${year}` : name;
    } else if (day || year) {
      if (day && year) janisIntlUnsupported("a day and year without a month");
      datePart = day || year;
    } else datePart = "";
    if (weekday && datePart) datePart = `${weekday}, ${datePart}`;
    let timePart = "";
    if (o.hour || o.minute || o.second) {
      if (!o.hour) janisIntlUnsupported("minutes or seconds without an hour");
      const hours = get("Hours");
      const hour = o.hour12 ? (hours % 12 || 12) : hours;
      const fields = [o.hour === "2-digit" || !o.hour12 ? two(hour) : String(hour)];
      if (o.minute) fields.push(two(get("Minutes")));
      if (o.second) fields.push(two(get("Seconds")));
      timePart = fields.join(":") + (o.hour12 ? (hours < 12 ? " AM" : " PM") : "");
      if (o.timeZoneName) timePart += ` ${o.timeZoneName === "long" ? (o.timeZone === "UTC" ? "Coordinated Universal Time" : janisZoneName(o.timeZone)) : janisZoneName(o.timeZone)}`;
    }
    if (!datePart) return weekday && timePart ? `${weekday} ${timePart}` : weekday || timePart;
    if (!timePart) return datePart;
    return o.dateStyle === "full" || o.dateStyle === "long" ? `${datePart} at ${timePart}` : `${datePart}, ${timePart}`;
  }
  resolvedOptions() {
    const { utc, ...options } = this.#options;
    return { locale: "en-US", calendar: "gregory", numberingSystem: "latn", ...options };
  }
  static supportedLocalesOf() { return ["en-US"]; }
}

class JanisRelativeTimeFormat {
  #style; #numeric;
  constructor(_locales = undefined, options = {}) {
    this.#style = options?.style ?? "long";
    this.#numeric = options?.numeric ?? "always";
    if (!["long", "short", "narrow"].includes(this.#style)) janisIntlUnsupported(`RelativeTimeFormat style ${this.#style}`);
  }
  format(value, unit) {
    value = Number(value);
    unit = String(unit).replace(/s$/, "");
    const names = { second: ["second", "sec.", "s"], minute: ["minute", "min.", "m"], hour: ["hour", "hr.", "h"], day: ["day", "day", "d"],
      week: ["week", "wk.", "w"], month: ["month", "mo.", "mo"], quarter: ["quarter", "qtr.", "q"], year: ["year", "yr.", "y"] };
    if (!names[unit]) throw new RangeError(`Invalid unit argument for format() '${unit}'`);
    const style = ["long", "short", "narrow"].indexOf(this.#style);
    if (this.#numeric === "auto") {
      const words = { day: ["yesterday", "today", "tomorrow"], second: [null, "now", null] };
      const named = words[unit]?.[value + 1] ?? (["week", "month", "quarter", "year"].includes(unit) && Math.abs(value) <= 1 && Number.isInteger(value)
        ? `${["last", "this", "next"][value + 1]} ${style === 0 ? unit : names[unit][1]}` : unit === "minute" || unit === "hour" ? (value === 0 ? `this ${unit}` : null) : null);
      if (named) return named;
    }
    const amount = janisGroup(janisFormatNumber(Math.abs(value), 0, 3));
    const name = names[unit][style];
    const plural = Math.abs(value) !== 1 && (style === 0 || (style === 1 && unit === "day")) ? "s" : "";
    const text = style === 2 ? `${amount}${name}` : `${amount} ${name}${plural}`;
    return value < 0 || Object.is(value, -0) ? `${text} ago` : `in ${text}`;
  }
  resolvedOptions() { return { locale: "en-US", style: this.#style, numeric: this.#numeric, numberingSystem: "latn" }; }
  static supportedLocalesOf() { return ["en-US"]; }
}

class JanisLocale {
  constructor(tag) {
    const match = /^([a-z]{2,3})(?:-([A-Z][a-z]{3}))?(?:-([A-Z]{2}|\d{3}))?$/i.exec(String(tag));
    if (!match) throw new RangeError(`Incorrect locale information provided: ${tag}`);
    this.language = match[1].toLowerCase();
    this.script = match[2] && match[2][0].toUpperCase() + match[2].slice(1).toLowerCase();
    this.region = match[3]?.toUpperCase();
    this.baseName = [this.language, this.script, this.region].filter(Boolean).join("-");
  }
  toString() { return this.baseName; }
}

// ECMA-402 lets DateTimeFormat and NumberFormat be called without new.
const janisEnglish = { supportedLocalesOf: (locales) => [locales ?? []].flat() };
const janisListFormat = Object.assign(class ListFormat {
  constructor(_locales, { type = "conjunction", style = "long" } = {}) { this.type = type; this.style = style; }
  format(values) {
    const items = [...values], word = this.type === "unit" ? "" : this.type === "disjunction" ? "or " : this.style === "short" ? "& " : this.style === "narrow" ? "" : "and ";
    const pair = this.type === "unit" ? ", " : word ? ` ${word}` : ", ";
    return items.length < 3 ? items.join(pair) : `${items.slice(0, -1).join(", ")}, ${word}${items.at(-1)}`;
  }
}, janisEnglish);
const janisPluralRules = Object.assign(class PluralRules {
  constructor(_locales, { type = "cardinal" } = {}) { this.type = type; }
  select(count) {
    if (this.type === "cardinal") return count === 1 ? "one" : "other";
    const tens = count % 100;
    return tens > 10 && tens < 14 ? "other" : ["other", "one", "two", "few"][count % 10] ?? "other";
  }
}, janisEnglish);
// The order of the Unicode root collation for Latin text: spaces, punctuation, digits, then letters;
// accents decide between equal letters, and then case, small letters first. Others go by code point.
const janisPunctuation = "\t\n\v\f\r _-,;:!?.'\"()[]{}@*/\\&#%`^+<=>|~$0123456789";
const janisWeight = (character) => {
  const index = janisPunctuation.indexOf(character);
  return (index < 0 ? character.codePointAt(0) + 128 : index) * 2 ** 40;
};
const janisAsciiWeights = Float64Array.from({ length: 128 }, (_, code) => janisWeight(String.fromCharCode(code).toLowerCase()));
function janisCollate(left, right, { numeric = false, sensitivity = "variant" } = {}) {
  // Plain ASCII, most of what is sorted, without taking the texts apart.
  if (!numeric && sensitivity === "variant" && !/[^\x00-\x7f]/.test(left) && !/[^\x00-\x7f]/.test(right)) {
    let sameLetters = 0;
    for (let index = 0; index < Math.min(left.length, right.length); index++) {
      const a = left.charCodeAt(index), b = right.charCodeAt(index);
      if (janisAsciiWeights[a] !== janisAsciiWeights[b]) return janisAsciiWeights[a] < janisAsciiWeights[b] ? -1 : 1;
      sameLetters ||= Math.sign(b - a);
    }
    return Math.sign(left.length - right.length) || sameLetters;
  }
  const keys = (text) => {
    const bases = [], accents = [], cases = [];
    for (const part of text.normalize("NFD").replaceAll("ß", "ss").match(numeric ? /\d+|[^]/gu : /[^]/gu) ?? []) {
      if (/^\p{Mark}$/u.test(part)) { accents[Math.max(0, bases.length - 1)] = (accents[Math.max(0, bases.length - 1)] ?? "") + part; continue; }
      const small = part.toLowerCase();
      cases[bases.length] = part === small ? 0 : 1;
      bases.push(numeric && /^\d/.test(part) ? janisWeight("0") + Number(part) : janisWeight(small));
    }
    return [bases, sensitivity === "base" || sensitivity === "case" ? [] : accents, sensitivity === "base" || sensitivity === "accent" ? [] : cases];
  };
  const a = keys(left), b = keys(right);
  for (let level = 0; level < 3; level++) for (let index = 0; index < Math.max(a[level].length, b[level].length); index++) {
    const [x, y] = [a[level][index], b[level][index]];
    if (x !== y) return x === undefined ? -1 : y === undefined ? 1 : x < y ? -1 : 1;
  }
  return 0;
}
String.prototype.localeCompare = function(other, _locales, options) {
  const text = String(this), against = String(other);
  return text === against ? 0 : janisCollate(text, against, options);
};
const janisCollator = Object.assign(class Collator {
  constructor(_locales, options) { this.compare = (left, right) => janisCollate(String(left), String(right), options); }
}, janisEnglish);
const janisCallable = (Class) => Object.assign(function(...args) { return new Class(...args); },
  { prototype: Class.prototype, supportedLocalesOf: Class.supportedLocalesOf });
globalThis.Intl = { Segmenter: JanisSegmenter, NumberFormat: janisCallable(JanisNumberFormat),
  DateTimeFormat: janisCallable(JanisDateTimeFormat), RelativeTimeFormat: JanisRelativeTimeFormat, Locale: JanisLocale,
  ListFormat: janisListFormat, PluralRules: janisPluralRules, Collator: janisCallable(janisCollator) };
// ECMA-402 defines the locale methods through Intl.
Date.prototype.toLocaleString = function(locales, options) { return new JanisDateTimeFormat(locales, options, "any").format(this); };
Date.prototype.toLocaleDateString = function(locales, options) { return new JanisDateTimeFormat(locales, options, "date").format(this); };
Date.prototype.toLocaleTimeString = function(locales, options) { return new JanisDateTimeFormat(locales, options, "time").format(this); };
Number.prototype.toLocaleString = function(locales, options) { return new JanisNumberFormat(locales, options).format(this); };

// Node's EventEmitter is a plain constructor that legacy code calls as
// EventEmitter.call(this). Listeners live beside the object, so neither that
// call nor a subclass constructor has anything to set up.
const janisListeners = new WeakMap();
function janisEvents(emitter) {
  let events = janisListeners.get(emitter);
  if (!events) janisListeners.set(emitter, events = new Map());
  return events;
}
const janisErrorMonitor = Symbol("events.errorMonitor");
function JanisEventEmitter() {}
function janisListen(emitter, name, listener, first) {
  if (typeof listener !== "function") {
    throw Object.assign(new TypeError(`The "listener" argument must be of type function. Received ${listener === null ? "null" : typeof listener}`), { code: "ERR_INVALID_ARG_TYPE" });
  }
  const events = janisEvents(emitter);
  if (events.has("newListener")) emitter.emit("newListener", name, listener.listener ?? listener);
  events.set(name, first ? [listener, ...events.get(name) ?? []] : [...events.get(name) ?? [], listener]);
  return emitter;
}
function janisOnce(emitter, name, listener) {
  if (typeof listener !== "function") return listener;
  const wrapped = (...args) => {
    emitter.removeListener(name, wrapped);
    return listener.apply(emitter, args);
  };
  wrapped.listener = listener;
  return wrapped;
}
Object.assign(JanisEventEmitter.prototype, {
  on(name, listener) { return janisListen(this, name, listener, false); },
  addListener(name, listener) { return this.on(name, listener); },
  prependListener(name, listener) { return janisListen(this, name, listener, true); },
  once(name, listener) { return this.on(name, janisOnce(this, name, listener)); },
  prependOnceListener(name, listener) { return this.prependListener(name, janisOnce(this, name, listener)); },
  off(name, listener) { return this.removeListener(name, listener); },
  // One registration at a time, the latest first.
  removeListener(name, listener) {
    const events = janisEvents(this), listeners = events.get(name) ?? [];
    const index = listeners.findLastIndex((candidate) => candidate === listener || candidate.listener === listener);
    if (index < 0) return this;
    if (listeners.length === 1) events.delete(name);
    else events.set(name, listeners.toSpliced(index, 1));
    if (events.has("removeListener")) this.emit("removeListener", name, listener.listener ?? listener);
    return this;
  },
  removeAllListeners(name = undefined) {
    const events = janisEvents(this), names = name === undefined ? [...events.keys()].filter((key) => key !== "removeListener") : [name];
    if (events.has("removeListener")) for (const key of names) for (const listener of this.rawListeners(key).reverse()) this.removeListener(key, listener);
    if (name === undefined) events.clear(); else events.delete(name);
    return this;
  },
  emit(name, ...args) {
    const listeners = janisEvents(this).get(name) ?? [];
    if (name === "error") {
      for (const listener of janisEvents(this).get(janisErrorMonitor) ?? []) listener.apply(this, args);
      if (listeners.length === 0) {
        throw args[0] instanceof Error || janisTypes.isNativeError(args[0]) ? args[0]
          : Object.assign(new Error(`Unhandled error. (${typeof args[0] === "string" ? args[0] : janisInspect(args[0])})`), { code: "ERR_UNHANDLED_ERROR", context: args[0] });
      }
    }
    for (const listener of listeners) listener.apply(this, args);
    return listeners.length !== 0;
  },
  listeners(name) { return this.rawListeners(name).map((listener) => listener.listener ?? listener); },
  rawListeners(name) { return [...(janisEvents(this).get(name) ?? [])]; },
  listenerCount(name) { return janisEvents(this).get(name)?.length ?? 0; },
  eventNames() { return [...janisEvents(this).keys()]; },
  // Janis never warns about how many there are; what is set is only told again.
  setMaxListeners(count) { Object.defineProperty(this, "_maxListeners", { value: count, configurable: true }); return this; },
  getMaxListeners() { return this._maxListeners ?? JanisEventEmitter.defaultMaxListeners; },
});
const janisIsTarget = (emitter) => typeof emitter.addEventListener === "function" && typeof emitter.on !== "function";
function janisAbortError(signal) {
  return Object.assign(new Error("The operation was aborted", { cause: signal.reason }), { name: "AbortError", code: "ABORT_ERR" });
}
// Enumerable, as Node assigns them: they are named exports of node:events.
Object.assign(JanisEventEmitter, {
  defaultMaxListeners: 10,
  errorMonitor: janisErrorMonitor,
  captureRejectionSymbol: Symbol.for("nodejs.rejection"),
  setMaxListeners(count, ...emitters) { for (const emitter of emitters) emitter.setMaxListeners?.(count); },
  getMaxListeners: (emitter) => emitter.getMaxListeners?.() ?? JanisEventEmitter.defaultMaxListeners,
  listenerCount: (emitter, name) => emitter.listenerCount(name),
  getEventListeners: (emitter, name) => emitter.listeners(name),
  addAbortListener(signal, listener) {
    if (signal.aborted) queueMicrotask(() => listener());
    else signal.addEventListener("abort", listener, { once: true });
    return { [Symbol.dispose ?? Symbol.for("Symbol.dispose")]() { signal.removeEventListener("abort", listener); } };
  },
  once: (emitter, name, { signal } = {}) => new Promise((resolve, reject) => {
    if (signal?.aborted) return reject(janisAbortError(signal));
    if (janisIsTarget(emitter)) return emitter.addEventListener(name, (event) => resolve([event]), { once: true });
    const settle = (answer) => (...args) => {
      emitter.removeListener(name, listener);
      emitter.removeListener("error", failed);
      signal?.removeEventListener("abort", aborted);
      answer(args);
    };
    const listener = settle(resolve), failed = settle(([error]) => reject(error)), aborted = settle(() => reject(janisAbortError(signal)));
    emitter.on(name, listener);
    if (name !== "error") emitter.on("error", failed);
    signal?.addEventListener("abort", aborted);
  }),
  // The events as they come, until one of those named close, an error or the signal.
  on(emitter, name, { signal, close = [] } = {}) {
    if (signal?.aborted) throw janisAbortError(signal);
    const queue = [], waiting = [], added = [];
    let ended;
    const listen = (event, listener) => {
      added.push([event, listener]);
      if (janisIsTarget(emitter)) emitter.addEventListener(event, listener); else emitter.on(event, listener);
    };
    const settle = () => {
      while (waiting.length && (queue.length || ended)) {
        const { resolve, reject } = waiting.shift();
        if (queue.length) resolve({ value: queue.shift(), done: false });
        else if (ended.error) { reject(ended.error); ended = {}; } else resolve({ value: undefined, done: true });
      }
    };
    const end = (error) => {
      if (ended) return;
      ended = { error };
      for (const [event, listener] of added) if (janisIsTarget(emitter)) emitter.removeEventListener(event, listener); else emitter.removeListener(event, listener);
      settle();
    };
    listen(name, (...args) => { queue.push(args); settle(); });
    if (name !== "error" && !janisIsTarget(emitter)) listen("error", (error) => end(error));
    for (const event of close) listen(event, () => end());
    signal?.addEventListener("abort", () => end(janisAbortError(signal)), { once: true });
    return {
      next: () => new Promise((resolve, reject) => { waiting.push({ resolve, reject }); settle(); }),
      return: async () => { end(); queue.length = 0; return { value: undefined, done: true }; },
      throw: async (error) => { end(error); throw error; },
      [Symbol.asyncIterator]() { return this; },
    };
  },
});

// node:stream is the legacy Stream constructor, also callable as
// Stream.call(this), with the stream classes as its properties.
function JanisStream() {}
Object.setPrototypeOf(JanisStream, JanisEventEmitter);
Object.setPrototypeOf(JanisStream.prototype, JanisEventEmitter.prototype);
JanisStream.prototype.pipe = function(destination) {
  this.on("data", (chunk) => destination.write(chunk));
  this.once("end", () => destination.end());
  return destination;
};

function unsupported(what, code = "ENOSYS") {
  return () => { throw Object.assign(new Error(`Janis does not support ${what}`), { code }); };
}

class JanisTimer {
  constructor(id) { this.id = id; }
  ref() { const timer = janisTimers.get(this.id); if (timer) timer.ref = true; return this; }
  unref() { const timer = janisTimers.get(this.id); if (timer) timer.ref = false; return this; }
  hasRef() { return janisTimers.get(this.id)?.ref ?? false; }
  refresh() {
    const timer = janisTimers.get(this.id);
    if (timer) timer.due = Date.now() + timer.delay;
    return this;
  }
  [Symbol.toPrimitive]() { return this.id; }
}

let janisNextTimerId = 1;
const janisTimers = new Map();
function janisCreateTimer(callback, delay, repeat, args) {
  if (typeof callback !== "function") throw new TypeError("callback must be a function");
  const milliseconds = Math.max(0, Number(delay) || 0);
  const id = janisNextTimerId++;
  janisTimers.set(id, {
    callback,
    args,
    delay: milliseconds,
    due: Date.now() + milliseconds,
    repeat,
    ref: true,
  });
  return new JanisTimer(id);
}
globalThis.setTimeout = (callback, delay = 0, ...args) =>
  janisCreateTimer(callback, delay, false, args);
globalThis.setInterval = (callback, delay = 0, ...args) =>
  janisCreateTimer(callback, delay, true, args);
globalThis.clearTimeout = (handle) => janisTimers.delete(Number(handle?.id ?? handle));
globalThis.clearInterval = globalThis.clearTimeout;
globalThis.setImmediate = (callback, ...args) => janisCreateTimer(callback, 0, false, args);
globalThis.clearImmediate = globalThis.clearTimeout;

// QuickJS frees an object with its last strong reference, so its WeakRef is empty at once. Programs
// written for a collector find the object still there in the next job: Pi keeps the parsed blocks of a
// streaming answer so. A target stays for a second or two after its last use.
const janisWeakRef = globalThis.WeakRef;
let janisWeakUsed = new Set(), janisWeakBefore = null;
function janisKeepWeakTarget(target) {
  janisWeakUsed.add(target);
  janisWeakBefore ?? janisTurnWeakTargets();
}
function janisTurnWeakTargets() {
  const before = janisWeakBefore;
  janisWeakBefore = janisWeakUsed.size || before?.size ? janisWeakUsed : null;
  janisWeakUsed = new Set();
  if (janisWeakBefore) janisCreateTimer(janisTurnWeakTargets, 1000, false, []).unref();
}
globalThis.WeakRef = class WeakRef extends janisWeakRef {
  constructor(target) {
    super(target);
    janisKeepWeakTarget(target);
  }
  deref() {
    const target = super.deref();
    if (target !== undefined) janisKeepWeakTarget(target);
    return target;
  }
};

function runDueTimers() {
  const now = Date.now();
  for (const [id, timer] of [...janisTimers]) {
    if (timer.due > now) continue;
    if (timer.repeat) timer.due = now + Math.max(1, timer.delay);
    else janisTimers.delete(id);
    timer.callback(...timer.args);
  }
}

function timerPromise(delay, value, options = {}) {
  return new Promise((resolve, reject) => {
    const signal = options.signal;
    if (signal?.aborted) { reject(abortError(signal.reason)); return; }
    const abort = () => { clearTimeout(timer); signal.removeEventListener("abort", abort); reject(abortError(signal.reason)); };
    const timer = setTimeout(() => { signal?.removeEventListener("abort", abort); resolve(value); }, delay);
    if (options.ref === false) timer.unref();
    signal?.addEventListener("abort", abort);
  });
}

class JanisStringDecoder {
  #decoder;
  constructor(encoding = "utf8") {
    this.#decoder = new TextDecoder(encoding, { ignoreBOM: true });
    this.encoding = "utf8";
  }
  write(bytes) { return typeof bytes === "string" ? bytes : this.#decoder.decode(bytes, { stream: true }); }
  end(bytes) {
    return typeof bytes === "string" ? bytes + this.#decoder.decode() : this.#decoder.decode(bytes);
  }
}

// Non-terminal line input for file scanners, pipes and simple questions.
class JanisReadline extends JanisEventEmitter {
  closed = false;
  constructor(options, output) {
    super();
    if (options?.on) options = { input: options, output };
    const { input, crlfDelay = 100 } = options;
    if (!input?.on) throw new TypeError("readline requires an input stream");
    if (options.terminal === true) throw new Error("Janis readline does not implement terminal editing");
    this.input = input;
    this.output = options.output;
    const decoder = new JanisStringDecoder();
    let pending = "", lastCR = null;
    const accept = text => {
      if (!text || this.closed) return;
      if (lastCR !== null && text[0] === "\n" && Date.now() - lastCR <= Math.max(100, crlfDelay)) text = text.slice(1);
      lastCR = null;
      let start = 0;
      for (let index = 0; index < text.length && !this.closed; index++) {
        const char = text[index];
        if (char !== "\r" && char !== "\n") continue;
        const line = pending + text.slice(start, index);
        pending = "";
        if (char === "\r") {
          if (text[index + 1] === "\n") index++;
          else if (index === text.length - 1) lastCR = Date.now();
        }
        start = index + 1;
        this.emit("line", line);
      }
      pending += text.slice(start);
    };
    const data = chunk => accept(decoder.write(chunk));
    const end = () => {
      accept(decoder.end());
      if (pending && !this.closed) this.emit("line", pending);
      this.close();
    };
    const error = value => { this.close(); this.emit("error", value); };
    const close = () => this.close();
    this.detach = () => {
      for (const [name, listener] of [["data", data], ["end", end], ["error", error], ["close", close]]) input.off(name, listener);
    };
    input.on("data", data).on("end", end).on("error", error).on("close", close);
    input.resume();
  }
  close() {
    if (this.closed) return;
    this.closed = true;
    this.detach();
    this.input.pause();
    this.emit("close");
  }
  question(text, callback) {
    if (this.closed) throw new Error("readline is closed");
    this.output?.write(text);
    this.once("line", callback);
  }
  [Symbol.asyncIterator]() {
    const lines = [];
    let done = this.closed, failure, wake;
    const line = value => { lines.push(value); wake?.(); };
    const close = () => { done = true; wake?.(); };
    const error = value => { failure = value; done = true; wake?.(); };
    this.on("line", line).on("close", close).on("error", error);
    const detach = () => this.off("line", line).off("close", close).off("error", error);
    return {
      next: async () => {
        while (!lines.length && !done) await new Promise(resolve => { wake = resolve; });
        if (failure) { detach(); throw failure; }
        if (lines.length) return { value: lines.shift(), done: false };
        detach();
        return { done: true };
      },
      return: async () => { this.close(); lines.length = 0; detach(); return { done: true }; },
      [Symbol.asyncIterator]() { return this; },
    };
  }
}

// readline/promises: the same lines, with question's answer a promise.
class JanisPromiseReadline extends JanisReadline {
  question(text) {
    return new Promise((resolve, reject) => {
      try { super.question(text, resolve); } catch (error) { reject(error); }
    });
  }
}

class JanisStdin extends JanisEventEmitter {
  get isTTY() { return Boolean(Dolly.isatty(0)); }
  isRaw = false;
  readable = true;
  readableEncoding = null;
  #resumed = null;
  #decoder;
  on(name, listener) {
    super.on(name, listener);
    if (name === "data" && this.#resumed !== false) this.#resumed = true;
    return this;
  }
  setEncoding(encoding) {
    this.#decoder = new JanisStringDecoder(encoding);
    this.readableEncoding = this.#decoder.encoding;
    return this;
  }
  setRawMode(value) {
    if (this.isTTY) Dolly.setRawMode(Boolean(value));
    this.isRaw = Boolean(value);
    return this;
  }
  resume() { this.#resumed = true; return this; }
  pause() { this.#resumed = false; return this; }
  // Leaves descriptor 0 open, for a child that inherits it.
  destroyed = false;
  destroy() {
    if (this.destroyed) return this;
    this.destroyed = true;
    this.readable = false;
    setImmediate(() => this.emit("close"));
    return this;
  }
  // An unreferenced stdin still reads while other work keeps the loop alive.
  refed = true;
  ref() { this.refed = true; return this; }
  unref() { this.refed = false; return this; }
  isActive() { return this.readable && (this.#resumed && this.listenerCount("data") > 0 || this.listenerCount("readable") > 0); }
  // Paused mode: 'readable' listeners pull buffered input with read().
  #queue = [];
  read() {
    if (!this.#queue.length) return null;
    const chunk = typeof this.#queue[0] === "string" ? this.#queue.join("") : Buffer.concat(this.#queue);
    this.#queue.length = 0;
    this.emit("data", chunk);
    return chunk;
  }
  publish(bytes) {
    if (!bytes.length || !this.isActive()) return;
    const chunk = this.#decoder ? this.#decoder.write(bytes) : Buffer.from(bytes);
    if (!chunk.length) return;
    if (this.listenerCount("readable") === 0) return void this.emit("data", chunk);
    this.#queue.push(chunk);
    this.emit("readable");
  }
  finish() {
    if (!this.readable) return;
    this.readable = false;
    this.#resumed = false;
    const tail = this.#decoder?.end();
    if (tail) this.emit("data", tail);
    this.emit("end");
  }
  pipe(destination) {
    this.on("data", (chunk) => destination.write(chunk));
    this.once("end", () => destination.end());
    return destination;
  }
}

class JanisOutput extends JanisEventEmitter {
  writable = true;
  writableLength = 0;
  constructor(error = false) { super(); this.fd = error ? 2 : 1; }
  get isTTY() { return Boolean(Dolly.isatty(this.fd)); }
  get columns() { return Dolly.terminalSize().columns || 80; }
  get rows() { return Dolly.terminalSize().rows || 24; }
  write(value, encoding, callback) {
    if (typeof encoding === "function") callback = encoding;
    const bytes = value instanceof Uint8Array ? value : String(value);
    let status;
    try { status = this.fd === 2 ? Dolly.stderr(bytes) : Dolly.stdout(bytes); }
    catch (error) {
      // As Node's: a write that fails, as one to a pipe nobody reads does, is the stream's error.
      if (typeof error.code !== "string") throw error;
      queueMicrotask(() => { callback?.(error); if (callback !== janisConsoleWritten) this.emit("error", error); });
      return false;
    }
    callback?.();
    return Boolean(status);
  }
  end(value, encoding, callback) {
    if (value !== undefined) this.write(value, encoding);
    callback?.();
    this.emit("finish");
  }
}

const janisStdin = new JanisStdin();
const janisStdout = new JanisOutput(false);
const janisStderr = new JanisOutput(true);
let janisTerminalSize = Dolly.terminalSize();

Object.assign(process, {
  stdin: janisStdin,
  stdout: janisStdout,
  stderr: janisStderr,
  platform: "wasm",
  arch: "wasm64",
  version: "v22.19.0-janis",
  versions: { node: "22.19.0", quickjs: "ng", janis: "0", dolly: "0" },
  features: {},
  release: { name: "janis" },
  execPath: "/usr/bin/janis",
  execArgv: [],
  argv0: "janis",
  // Node's exit: listeners see the code, then the process ends; no catch intercepts it.
  exit(code) {
    if (code !== undefined) process.exitCode = code;
    janisEmitExit();
    Dolly.exit(Number(process.exitCode ?? 0));
  },
  kill(pid, signal = "SIGTERM") {
    if (pid === process.pid && signal === "SIGWINCH") janisStdout.emit("resize");
    else Dolly.processKill(pid, childSignal(signal));
    return true;
  },
  hrtime(previous = undefined) {
    let elapsed = process.hrtime.bigint();
    if (previous) elapsed -= BigInt(previous[0]) * 1000000000n + BigInt(previous[1]);
    return [Number(elapsed / 1000000000n), Number(elapsed % 1000000000n)];
  },
  uptime: () => performance.now() / 1000,
  umask: () => 0o22,
  memoryUsage: unsupported("process.memoryUsage"),
  resourceUsage: unsupported("process.resourceUsage"),
});
process.hrtime.bigint = () => BigInt(Math.round(performance.now() * 1e6));
// Node's argv[1] is the script's absolute path ("-" for stdin).
if (globalThis.scriptPath && globalThis.scriptPath !== "-") process.argv[1] = resolvePath(globalThis.scriptPath);
const janisProcessEvents = new JanisEventEmitter();
for (const method of [
  "on", "addListener", "prependListener", "once", "prependOnceListener",
  "off", "removeListener", "removeAllListeners", "listeners", "rawListeners",
  "listenerCount", "eventNames", "setMaxListeners", "getMaxListeners",
]) {
  process[method] = (...args) => {
    const result = janisProcessEvents[method](...args);
    return result === janisProcessEvents ? process : result;
  };
}
process.emit = (name, ...args) => janisProcessEvents.emit(name, ...args);
let janisExiting = false;
function janisEmitExit() {
  if (janisExiting) return;
  janisExiting = true;
  process.emit("exit", Number(process.exitCode ?? 0));
}
// The native runner calls this when the event loop drains, as Node emits 'exit'.
globalThis.__janisExiting = janisEmitExit;

function normalizePath(...values) {
  const joined = values.filter((value) => value !== "").join("/");
  const absolute = joined.startsWith("/");
  const parts = [];
  for (const part of joined.split("/")) {
    if (!part || part === ".") continue;
    if (part === "..") {
      if (parts.length && parts.at(-1) !== "..") parts.pop();
      else if (!absolute) parts.push("..");
    }
    else parts.push(part);
  }
  return `${absolute ? "/" : ""}${parts.join("/")}` || (absolute ? "/" : ".");
}
function resolvePath(...values) {
  let resolved = "";
  for (let index = values.length - 1; index >= -1; index--) {
    const value = index >= 0 ? String(values[index]) : Dolly.cwd();
    if (!value) continue;
    resolved = `${value}/${resolved}`;
    if (value.startsWith("/")) break;
  }
  return normalizePath(resolved);
}
function pathToFileURL(path) {
  if (typeof path !== "string") throw new TypeError("file path must be a string");
  let resolved = resolvePath(path);
  if (path.endsWith("/") && !resolved.endsWith("/")) resolved += "/";
  return new URL(`file://${resolved.split("/").map(encodeURIComponent).join("/")}`);
}
function fileURLToPath(value) {
  const url = value instanceof URL ? value : new URL(value);
  if (url.protocol !== "file:" || (url.hostname && url.hostname !== "localhost") ||
      url.username || url.password || url.port || !url.pathname.startsWith("/") ||
      /%2f/i.test(url.pathname)) throw new TypeError("unsupported file URL");
  return decodeURIComponent(url.pathname);
}
function dirname(path) {
  path = normalizePath(String(path));
  if (path === "/") return "/";
  const index = path.lastIndexOf("/");
  return index < 0 ? "." : index === 0 ? "/" : path.slice(0, index);
}
function basename(path, suffix = "") {
  const value = normalizePath(String(path)).split("/").at(-1) ?? "";
  return suffix && value.endsWith(suffix) ? value.slice(0, -suffix.length) : value;
}
function extname(path) {
  const name = basename(path);
  const index = name.lastIndexOf(".");
  return index <= 0 ? "" : name.slice(index);
}
function relative(from, to) {
  const left = resolvePath(from).split("/").filter(Boolean);
  const right = resolvePath(to).split("/").filter(Boolean);
  while (left.length && right.length && left[0] === right[0]) { left.shift(); right.shift(); }
  return [...left.map(() => ".."), ...right].join("/") || "";
}
const janisPath = {
  sep: "/",
  delimiter: ":",
  normalize: normalizePath,
  resolve: resolvePath,
  join: (...values) => normalizePath(...values.map(String)),
  dirname,
  basename,
  extname,
  relative,
  isAbsolute: (path) => String(path).startsWith("/"),
  parse(path) {
    const dir = dirname(path); const base = basename(path); const ext = extname(path);
    return { root: String(path).startsWith("/") ? "/" : "", dir, base, ext, name: ext ? base.slice(0, -ext.length) : base };
  },
  format(parts) {
    const directory = parts.dir || parts.root || "";
    const base = parts.base || `${parts.name ?? ""}${parts.ext ?? ""}`;
    return directory === "/" ? `/${base}` : directory ? `${directory}/${base}` : base;
  },
  toNamespacedPath: (path) => path,
};
janisPath.posix = janisPath;
janisPath.win32 = janisPath;

class JanisStats {
  constructor(native) { Object.assign(this, native); }
  isFile() { return this.kind === "file"; }
  isDirectory() { return this.kind === "directory"; }
  isSymbolicLink() { return this.kind === "symlink"; }
  isBlockDevice() { return false; }
  isCharacterDevice() { return false; }
  isFIFO() { return false; }
  isSocket() { return false; }
  get mtime() { return new Date(this.mtimeMs); }
  get ctime() { return this.mtime; }
  get birthtime() { return this.mtime; }
}
class JanisDirent extends JanisStats {
  constructor(name, native) { super(native); this.name = name; this.parentPath = ""; this.path = ""; }
}
// Native Dolly filesystem errors carry errno code and syscall; add the path.
function fsNative(path, operation) {
  try { return operation(); }
  catch (error) { error.path ??= String(path); throw error; }
}
function fsStat(path) {
  return new JanisStats(fsNative(path, () => Dolly.fsStat(String(path))));
}
function fsLstat(path) {
  return new JanisStats(fsNative(path, () => Dolly.fsLstat(String(path))));
}
function fsFstat(descriptor) {
  return new JanisStats(Dolly.fsFstat(fsDescriptor(descriptor)));
}
function fsExists(path) { try { Dolly.fsAccess(String(path)); return true; } catch { return false; } }
function isFile(path) { try { return fsStat(path).isFile(); } catch { return false; } }
function fsMkdir(path, options = {}) {
  path = resolvePath(path);
  if (!(options === true || options?.recursive)) return void fsNative(path, () => Dolly.fsMkdir(path));
  let current = "";
  for (const part of path.split("/").filter(Boolean)) {
    current += `/${part}`;
    try { fsNative(current, () => Dolly.fsMkdir(current)); }
    catch (error) {
      if (error.code !== "EEXIST") throw error;
      if (!fsStat(current).isDirectory())
        throw Object.assign(new Error(`not a directory: ${current}`), { code: "ENOTDIR", path: current, syscall: "mkdir" });
    }
  }
}
function fsMkdtemp(prefix) {
  for (;;) {
    const path = `${prefix}${Math.random().toString(36).slice(2, 8).padEnd(6, "0")}`;
    try { fsNative(path, () => Dolly.fsMkdir(path)); return path; }
    catch (error) { if (error.code !== "EEXIST") throw error; }
  }
}
function fsRead(path, options = undefined) {
  const bytes = withFile(path, options?.flag ?? "r", (fd) => {
    const chunks = [];
    const block = Buffer.alloc(65536);
    for (;;) {
      const count = readSync(fd, block, 0, block.length);
      if (!count) return Buffer.concat(chunks);
      chunks.push(Buffer.from(block.subarray(0, count)));
    }
  });
  const encoding = typeof options === "string" ? options : options?.encoding;
  return encoding ? bytes.toString(encoding) : bytes;
}
function fsWrite(path, data, options = undefined) {
  const encoding = typeof options === "string" ? options : options?.encoding ?? "utf8";
  const bytes = ArrayBuffer.isView(data) ? fsBytes(data) : Buffer.from(String(data), encoding);
  withFile(path, options?.flag ?? "w", (fd) => {
    for (let offset = 0; offset < bytes.length;) {
      const count = writeSync(fd, bytes, offset, bytes.length - offset);
      if (!count) throw Object.assign(new Error("write made no progress"), { code: "EIO" });
      offset += count;
    }
  });
}
function fsAppend(path, data, options = undefined) {
  fsWrite(path, data, typeof options === "string"
    ? { encoding: options, flag: "a" } : { flag: "a", ...options });
}
function withFile(path, flags, operation) {
  if (typeof path === "number") return operation(fsDescriptor(path));
  const fd = openSync(path, flags);
  try { return operation(fd); } finally { closeSync(fd); }
}
function fsReaddir(path, options = undefined) {
  const names = fsNative(path, () => Dolly.fsReaddir(String(path)));
  if (!options?.withFileTypes) return names;
  return names.map((name) => Object.assign(new JanisDirent(name, fsLstat(janisPath.join(path, name))), {
    parentPath: String(path), path: String(path),
  }));
}
function fsRemove(path, options = {}) {
  path = String(path);
  let metadata;
  try { metadata = fsLstat(path); }
  catch (error) {
    if (options?.force && error.code === "ENOENT") return;
    throw error;
  }
  if (metadata.isDirectory()) {
    if (options?.recursive) for (const name of fsReaddir(path)) fsRemove(janisPath.join(path, name), options);
    fsNative(path, () => Dolly.fsRmdir(path));
  } else fsNative(path, () => Dolly.fsUnlink(path));
}
function fsRealpath(path) {
  return fsNative(path, () => Dolly.realpath(String(path)));
}

function janisGlobSegment(pattern, value) {
  if (value.startsWith(".") && !pattern.startsWith(".")) return false;
  let source = "^";
  for (let index = 0; index < pattern.length; index++) {
    const character = pattern[index];
    if (character === "*") source += ".*";
    else if (character === "?") source += ".";
    else if (character === "[") {
      const close = pattern.indexOf("]", index + 1);
      if (close < 0) source += "\\[";
      else {
        let body = pattern.slice(index + 1, close);
        if (body.startsWith("!")) body = `^${body.slice(1)}`;
        else if (body.startsWith("^")) body = `\\${body}`;
        source += `[${body.replaceAll("\\", "\\\\")}]`;
        index = close;
      }
    }
    else source += character.replace(/[\\^$.*+?(){}|]/g, "\\$&");
  }
  return new RegExp(`${source}$`, "u").test(value);
}

function janisGlobMatches(pattern, path) {
  const patternParts = pattern.split("/").filter((part) => part !== "");
  const pathParts = path.split("/").filter((part) => part !== "");
  const memo = new Map();
  const visit = (patternIndex, pathIndex) => {
    const key = `${patternIndex}:${pathIndex}`;
    if (memo.has(key)) return memo.get(key);
    let matched;
    if (patternIndex === patternParts.length) matched = pathIndex === pathParts.length;
    else if (patternParts[patternIndex] === "**") {
      while (patternParts[patternIndex + 1] === "**") patternIndex++;
      matched = visit(patternIndex + 1, pathIndex) ||
        (pathIndex < pathParts.length && !pathParts[pathIndex].startsWith(".") &&
          visit(patternIndex, pathIndex + 1));
    }
    else matched = pathIndex < pathParts.length &&
      janisGlobSegment(patternParts[patternIndex], pathParts[pathIndex]) &&
      visit(patternIndex + 1, pathIndex + 1);
    memo.set(key, matched);
    return matched;
  };
  return visit(0, 0);
}

function janisGlobWalk(root) {
  const entries = [];
  const walk = (directory, relativeDirectory) => {
    for (const name of fsReaddir(directory).sort()) {
      const relativePath = relativeDirectory ? `${relativeDirectory}/${name}` : name;
      const absolutePath = janisPath.join(directory, name);
      const metadata = fsLstat(absolutePath);
      entries.push({ relativePath, absolutePath, metadata });
      // Do not traverse symbolic links: glob walks must remain cycle-free.
      if (metadata.isDirectory()) walk(absolutePath, relativePath);
    }
  };
  walk(root, "");
  return entries;
}

function fsGlobSync(pattern, options = {}) {
  if (options.followSymlinks) {
    throw Object.assign(new Error("Janis glob does not follow symbolic links"), {
      code: "ERR_METHOD_NOT_IMPLEMENTED",
    });
  }
  const cwdValue = options.cwd instanceof URL
    ? decodeURIComponent(options.cwd.pathname)
    : options.cwd ?? Dolly.cwd();
  const cwd = resolvePath(String(cwdValue));
  const patterns = (Array.isArray(pattern) ? pattern : [pattern]).map(String);
  const found = new Map();
  for (let candidatePattern of patterns) {
    const absolute = candidatePattern.startsWith("/");
    while (candidatePattern.startsWith("./")) candidatePattern = candidatePattern.slice(2);
    const root = absolute ? "/" : cwd;
    const matchPattern = absolute ? candidatePattern.slice(1) : candidatePattern;
    for (const entry of janisGlobWalk(root)) {
      if (!janisGlobMatches(matchPattern, entry.relativePath)) continue;
      const value = absolute ? entry.absolutePath : entry.relativePath;
      found.set(value, entry);
    }
  }

  const excluded = options.exclude;
  const excludePatterns = Array.isArray(excluded) ? excluded.map(String) : [];
  return [...found.entries()].sort(([left], [right]) => left.localeCompare(right))
    .filter(([value, entry]) => {
      const visible = options.withFileTypes
        ? Object.assign(new JanisDirent(basename(value), entry.metadata), {
            parentPath: dirname(entry.absolutePath), path: dirname(entry.absolutePath),
          })
        : value;
      if (typeof excluded === "function" && excluded(visible)) return false;
      return !excludePatterns.some((excludedPattern) =>
        janisGlobMatches(excludedPattern, value));
    })
    .map(([value, entry]) => options.withFileTypes
      ? Object.assign(new JanisDirent(basename(value), entry.metadata), {
          parentPath: dirname(entry.absolutePath), path: dirname(entry.absolutePath),
        })
      : value);
}

function callbackResult(operation, callback) {
  queueMicrotask(() => {
    try { callback(null, operation()); } catch (error) { callback(error); }
  });
}
function fsDescriptor(descriptor) {
  if (!Number.isInteger(descriptor) || descriptor < 0 || descriptor > 0x7fffffff) {
    throw Object.assign(new Error("invalid file descriptor"), { code: "EBADF" });
  }
  return descriptor;
}
function fsBytes(buffer) {
  if (!ArrayBuffer.isView(buffer)) throw new TypeError("file I/O requires an ArrayBuffer view");
  return new Uint8Array(buffer.buffer, buffer.byteOffset, buffer.byteLength);
}
function fsIndex(value, name, limit = Number.MAX_SAFE_INTEGER) {
  if (!Number.isSafeInteger(value) || value < 0 || value > limit) {
    throw Object.assign(new RangeError(`${name} is out of range`), { code: "ERR_OUT_OF_RANGE" });
  }
  return value;
}
function fsMode(mode) {
  const value = typeof mode === "string" && /^[0-7]+$/.test(mode) ? Number.parseInt(mode, 8) : mode;
  if (!Number.isInteger(value) || value < 0 || value > 0xffffffff)
    throw Object.assign(new TypeError("mode must be an unsigned integer or an octal string"), { code: "ERR_INVALID_ARG_VALUE" });
  return value;
}
function fsCopyFile(from, to, mode = 0) {
  const { COPYFILE_EXCL, COPYFILE_FICLONE_FORCE } = janisFs.constants;
  if (fsIndex(mode, "mode", 7) & COPYFILE_FICLONE_FORCE)
    throw Object.assign(new Error("Dolly files cannot be cloned copy-on-write"), { code: "ENOTSUP", syscall: "copyfile" });
  fsWrite(to, fsRead(from), { flag: mode & COPYFILE_EXCL ? "wx" : "w" });
}
function openSync(path, flags = "r") {
  if (typeof flags === "string") {
    const c = Dolly.fsConstants;
    const modes = {
      r: c.O_RDONLY, "r+": c.O_RDWR,
      rs: c.O_RDONLY | c.O_SYNC, "rs+": c.O_RDWR | c.O_SYNC,
      w: c.O_WRONLY | c.O_CREAT | c.O_TRUNC, "w+": c.O_RDWR | c.O_CREAT | c.O_TRUNC,
      a: c.O_WRONLY | c.O_CREAT | c.O_APPEND, "a+": c.O_RDWR | c.O_CREAT | c.O_APPEND,
    };
    modes.wx = modes.w | c.O_EXCL; modes["wx+"] = modes["w+"] | c.O_EXCL;
    modes.ax = modes.a | c.O_EXCL; modes["ax+"] = modes["a+"] | c.O_EXCL;
    if (!Object.hasOwn(modes, flags)) throw new TypeError(`unsupported file flags: ${flags}`);
    flags = modes[flags];
  }
  fsIndex(flags, "flags", 0x7fffffff);
  const c = Dolly.fsConstants;
  const supported = c.O_WRONLY | c.O_RDWR | c.O_CREAT | c.O_EXCL | c.O_TRUNC |
    c.O_APPEND | c.O_DIRECTORY | c.O_NOFOLLOW | c.O_SYNC;
  if (flags & ~supported) {
    throw Object.assign(new Error("unsupported file flags"), { code: "ENOTSUP" });
  }
  return fsNative(path, () => Dolly.fsOpen(String(path), flags));
}
function closeSync(descriptor) { return Dolly.fsClose(fsDescriptor(descriptor)); }
function fileIo(writing, descriptor, buffer, offset, length, position) {
  descriptor = fsDescriptor(descriptor);
  const bytes = fsBytes(buffer);
  offset = fsIndex(offset ?? 0, "offset", bytes.length);
  length = fsIndex(length ?? bytes.length - offset, "length", bytes.length - offset);
  if (position != null) fsIndex(position, "position");
  return (writing ? Dolly.fsWrite : Dolly.fsRead)(descriptor, bytes, offset, length, position);
}
function writeSync(descriptor, data, offset, length, position = null) {
  if (typeof data === "string") {
    const bytes = Buffer.from(data, length ?? "utf8");
    return fileIo(true, descriptor, bytes, 0, bytes.length, offset);
  }
  if (offset && typeof offset === "object") ({ offset, length, position } = offset);
  return fileIo(true, descriptor, data, offset, length, position);
}
function readSync(descriptor, buffer, offset, length, position = null) {
  if (offset && typeof offset === "object") ({ offset, length, position } = offset);
  return fileIo(false, descriptor, buffer, offset, length, position);
}

class JanisReadable extends JanisStream {
  readable = true;
  readableEncoding = null;
  #decoder;
  setEncoding(encoding) {
    this.#decoder = new JanisStringDecoder(encoding);
    this.readableEncoding = this.#decoder.encoding;
    return this;
  }
  pipe(destination) { this.on("data", (chunk) => destination.write(chunk)); this.once("end", () => destination.end()); return destination; }
  push(chunk) {
    if (!this.readable) return false;
    if (chunk === null) {
      this.readable = false;
      const tail = this.#decoder?.end();
      if (tail) this.emit("data", tail);
      this.readableEnded = true;
      this.emit("end");
    } else {
      const value = this.#decoder ? this.#decoder.write(chunk) : chunk;
      if (!this.#decoder || value.length) this.emit("data", value);
    }
    return true;
  }
  resume() { return this; }
  pause() { return this; }
  destroy(error) { this.destroyed = true; if (error) this.emit("error", error); this.emit("close"); return this; }
  [Symbol.asyncIterator]() {
    const chunks = []; let done = false; let wake;
    this.on("data", (chunk) => { chunks.push(chunk); wake?.(); });
    this.on("end", () => { done = true; wake?.(); });
    return { next: async () => { while (!chunks.length && !done) await new Promise((resolve) => { wake = resolve; }); return chunks.length ? { value: chunks.shift(), done: false } : { done: true }; } };
  }
  static from(value) {
    const stream = new JanisReadable();
    queueMicrotask(async () => { for await (const chunk of value) stream.push(chunk); stream.push(null); });
    return stream;
  }
}
const endArguments = (chunk, encoding, callback) => typeof chunk === "function" ? [undefined, undefined, chunk]
  : typeof encoding === "function" ? [chunk, undefined, encoding] : [chunk, encoding, callback];
// A failed write destroys the stream with its error, as in Node.
function streamWrite(stream, chunk, encoding, callback) {
  if (typeof encoding === "function") [encoding, callback] = [undefined, encoding];
  const done = error => { if (error) stream.destroy(error); callback?.(error); };
  if (stream._write) stream._write(chunk, encoding, done);
  else done();
  return true;
}
class JanisWritable extends JanisStream {
  writable = true;
  writableLength = 0;
  constructor(options = {}) { super(); if (options.write) this._write = options.write; }
  write(chunk, encoding, callback) { return streamWrite(this, chunk, encoding, callback); }
  end(chunk, encoding, callback) {
    [chunk, encoding, callback] = endArguments(chunk, encoding, callback);
    if (chunk !== undefined) this.write(chunk, encoding);
    callback?.();
    this.writableFinished = true;
    this.emit("finish");
  }
  destroy(error) { this.destroyed = true; if (error) this.emit("error", error); this.emit("close"); return this; }
}
class JanisDuplex extends JanisReadable {
  write(chunk, encoding, callback) { return streamWrite(this, chunk, encoding, callback); }
  end(chunk, encoding, callback) {
    [chunk, encoding, callback] = endArguments(chunk, encoding, callback);
    if (chunk !== undefined) this.write(chunk, encoding);
    const finish = () => { callback?.(); this.writableFinished = true; this.emit("finish"); this.push(null); };
    if (!this._flush) return finish();
    this._flush((error, output) => {
      if (error) return void this.destroy(error);
      if (output !== undefined) this.push(output);
      finish();
    });
  }
}
class JanisTransform extends JanisDuplex {
  constructor(options = {}) {
    super();
    if (options.transform) this._transform = options.transform;
    if (options.flush) this._flush = options.flush;
  }
  _write(chunk, encoding, callback) {
    if (this._transform) this._transform(chunk, encoding, (error, output) => { if (output !== undefined) this.push(output); callback(error); });
    else { this.push(chunk); callback(); }
  }
}
class JanisPassThrough extends JanisTransform {}

function createReadStream(path, options = {}) {
  if (typeof options === "string") options = { encoding: options };
  const { start = 0, end = Number.MAX_SAFE_INTEGER } = options;
  fsIndex(end, "end");
  fsIndex(start, "start", end);
  const stream = new JanisReadable();
  if (options.encoding) stream.setEncoding(options.encoding);
  queueMicrotask(() => {
    try {
      withFile(path, options.flags ?? "r", (fd) => {
        const block = Buffer.alloc(65536);
        for (let position = start, count; position <= end; position += count) {
          count = readSync(fd, block, 0, Math.min(block.length, end - position + 1), position);
          if (!count) break;
          stream.push(Buffer.from(block.subarray(0, count)));
        }
      });
      stream.push(null);
      stream.emit("close");
    } catch (error) { stream.emit("error", error); }
  });
  return stream;
}
function createWriteStream(path, options = {}) {
  if (options.start !== undefined) unsupported("createWriteStream start; open the file and write at a position")();
  const chunks = [];
  const stream = new JanisWritable();
  stream._write = (chunk, _encoding, callback) => { chunks.push(Buffer.from(chunk)); callback(); };
  stream.end = (chunk, encoding, callback) => {
    [chunk, encoding, callback] = endArguments(chunk, encoding, callback);
    if (chunk !== undefined) stream.write(chunk, encoding);
    try { fsWrite(path, Buffer.concat(chunks), { flag: options.flags ?? "w" }); }
    catch (error) { return void stream.destroy(error); }
    callback?.();
    stream.writableFinished = true;
    stream.emit("finish");
    stream.emit("close");
  };
  return stream;
}

// Dolly has no change notification, so fs.watch compares metadata every
// second and fs.watchFile at its interval, both on unreferenced-able timers.
function janisWatchSnapshot(path, recursive) {
  const metadata = fsStat(path);
  if (!metadata.isDirectory()) return new Map([["", `${metadata.mtimeMs}:${metadata.size}`]]);
  const entries = new Map();
  const walk = (directory, prefix) => {
    for (const name of fsReaddir(directory)) {
      let child;
      try { child = fsLstat(janisPath.join(directory, name)); } catch { continue; }
      entries.set(prefix + name, `${child.kind}:${child.mtimeMs}:${child.size}`);
      if (recursive && child.isDirectory()) walk(janisPath.join(directory, name), `${prefix}${name}/`);
    }
  };
  walk(path, "");
  return entries;
}
class JanisFSWatcher extends JanisEventEmitter {
  #timer; #snapshot;
  constructor(path, options, listener) {
    super();
    path = String(path);
    const recursive = Boolean(options.recursive);
    this.#snapshot = fsNative(path, () => janisWatchSnapshot(path, recursive));
    if (listener) this.on("change", listener);
    this.#timer = setInterval(() => {
      let next;
      try { next = janisWatchSnapshot(path, recursive); } catch { next = new Map(); }
      for (const [name, value] of next) {
        const before = this.#snapshot.get(name);
        if (before !== value) this.emit("change", before === undefined ? "rename" : "change", name || basename(path));
      }
      for (const name of this.#snapshot.keys()) if (!next.has(name)) this.emit("change", "rename", name || basename(path));
      this.#snapshot = next;
    }, 1000);
    if (options.persistent === false) this.#timer.unref();
  }
  close() { clearInterval(this.#timer); this.emit("close"); }
  ref() { this.#timer.ref(); return this; }
  unref() { this.#timer.unref(); return this; }
}
const janisStatWatchers = new Map();
function janisWatchFile(path, options, listener) {
  if (typeof options === "function") [options, listener] = [{}, options];
  path = String(path);
  const current = () => { try { return fsStat(path); } catch { return new JanisStats({ size: 0, mode: 0, mtimeMs: 0, kind: "other" }); } };
  let watcher = janisStatWatchers.get(path);
  if (!watcher) {
    watcher = new JanisEventEmitter();
    let previous = current();
    const timer = setInterval(() => {
      const next = current();
      if (next.mtimeMs === previous.mtimeMs && next.size === previous.size && next.kind === previous.kind) return;
      [previous, next.previous] = [next, previous];
      watcher.emit("change", next, next.previous);
    }, options?.interval ?? 5007);
    if (options?.persistent === false) timer.unref();
    Object.assign(watcher, { timer, ref() { timer.ref(); return this; }, unref() { timer.unref(); return this; } });
    janisStatWatchers.set(path, watcher);
  }
  watcher.on("change", listener);
  return watcher;
}
function janisUnwatchFile(path, listener) {
  const watcher = janisStatWatchers.get(String(path));
  if (!watcher) return;
  if (listener) watcher.off("change", listener);
  else watcher.removeAllListeners("change");
  if (watcher.listenerCount("change")) return;
  clearInterval(watcher.timer);
  janisStatWatchers.delete(String(path));
}

const janisFs = {
  constants: { ...Dolly.fsConstants, F_OK: 0, R_OK: 4, W_OK: 2, X_OK: 1,
    COPYFILE_EXCL: 1, COPYFILE_FICLONE: 2, COPYFILE_FICLONE_FORCE: 4 },
  Stats: JanisStats,
  Dirent: JanisDirent,
  existsSync: fsExists,
  statSync: fsStat,
  lstatSync: fsLstat,
  fstatSync: fsFstat,
  readFileSync: fsRead,
  writeFileSync: fsWrite,
  appendFileSync: fsAppend,
  mkdirSync: fsMkdir,
  readdirSync: fsReaddir,
  globSync: fsGlobSync,
  glob(pattern, options, callback) {
    if (typeof options === "function") { callback = options; options = {}; }
    callbackResult(() => fsGlobSync(pattern, options), callback);
  },
  unlinkSync: (path) => fsNative(path, () => Dolly.fsUnlink(String(path))),
  rmdirSync: (path, options) => {
    if (options?.recursive) unsupported("the deprecated fs.rmdir recursive option; use fs.rm")();
    fsNative(path, () => Dolly.fsRmdir(String(path)));
  },
  rmSync: fsRemove,
  renameSync: (from, to) => Dolly.fsRename(String(from), String(to)),
  copyFileSync: fsCopyFile,
  realpathSync: fsRealpath,
  accessSync: (path, mode = 0) => fsNative(path, () => Dolly.fsAccess(String(path), fsIndex(mode ?? 0, "mode", 7))),
  utimesSync: (path, atime, mtime) => fsNative(path, () => Dolly.fsUtimes(
    String(path), atime instanceof Date ? atime.getTime() / 1000 : Number(atime),
    mtime instanceof Date ? mtime.getTime() / 1000 : Number(mtime))),
  chmodSync: (path, mode) => fsNative(path, () => Dolly.fsChmod(String(path), fsMode(mode))),
  symlinkSync: (target, path) => Dolly.fsSymlink(String(target), String(path)),
  linkSync: (existing, path) => Dolly.fsLink(String(existing), String(path)),
  readlinkSync: (path) => Dolly.fsReadlink(String(path)),
  truncateSync: (path, length = 0) => typeof path === "number"
    ? Dolly.fsFtruncate(fsDescriptor(path), fsIndex(length, "length")) : Dolly.fsTruncate(String(path), fsIndex(length, "length")),
  ftruncateSync: (descriptor, length = 0) => Dolly.fsFtruncate(fsDescriptor(descriptor), fsIndex(length, "length")),
  fsyncSync: (descriptor) => Dolly.fsFsync(fsDescriptor(descriptor)),
  openSync,
  closeSync,
  readSync,
  writeSync,
  createReadStream,
  createWriteStream,
  mkdtempSync: fsMkdtemp,
  watch: (path, options, listener) => {
    if (typeof options === "function") [options, listener] = [{}, options];
    return new JanisFSWatcher(path, typeof options === "string" ? {} : options ?? {}, listener);
  },
  watchFile: janisWatchFile,
  unwatchFile: janisUnwatchFile,
};

// Node takes a file: URL object wherever it takes a path: the first operand,
// and the second where an operation names two files.
for (const [name, paths] of Object.entries({
  existsSync: 1, statSync: 1, lstatSync: 1, readFileSync: 1, writeFileSync: 1, appendFileSync: 1,
  mkdirSync: 1, readdirSync: 1, unlinkSync: 1, rmdirSync: 1, rmSync: 1, renameSync: 2, copyFileSync: 2,
  realpathSync: 1, accessSync: 1, utimesSync: 1, chmodSync: 1, symlinkSync: 2, linkSync: 2, readlinkSync: 1,
  truncateSync: 1, openSync: 1, createReadStream: 1, createWriteStream: 1, mkdtempSync: 1, watch: 1,
  watchFile: 1, unwatchFile: 1 })) {
  const operation = janisFs[name];
  janisFs[name] = (...operands) => operation(...operands.map((operand, index) =>
    index < paths && operand instanceof URL ? fileURLToPath(operand) : operand));
}
janisFs.realpathSync.native = janisFs.realpathSync;
if (janisFs.realpath) janisFs.realpath.native = janisFs.realpath;

const janisFsPromises = {
  open: async (path, flags) => {
    let fd = janisFs.openSync(path, flags);
    const current = () => fsDescriptor(fd);
    return {
      get fd() { return fd; },
      read: async (buffer, offset, length, position) => ({ bytesRead: readSync(current(), buffer, offset, length, position), buffer }),
      write: async (buffer, offset, length, position) => ({ bytesWritten: writeSync(current(), buffer, offset, length, position), buffer }),
      readFile: async (options) => fsRead(current(), options),
      // Pi's read tool streams a file through its handle (autoClose: false keeps the handle open).
      createReadStream(options = {}) {
        const stream = createReadStream(current(), options);
        if (options.autoClose !== false) stream.once("close", () => { if (fd !== -1) { closeSync(fd); fd = -1; } });
        return stream;
      },
      writeFile: async (data, options) => fsWrite(current(), data, options),
      appendFile: async (data, options) => fsAppend(current(), data, options),
      close: async () => { if (fd !== -1) { closeSync(fd); fd = -1; } },
      stat: async () => fsFstat(current()),
      truncate: async (length) => janisFs.ftruncateSync(current(), length),
      sync: async () => janisFs.fsyncSync(current()),
      datasync: async () => janisFs.fsyncSync(current()),
    };
  },
};
for (const name of ["access", "stat", "lstat", "fstat", "readFile", "writeFile", "appendFile", "mkdir",
  "readdir", "unlink", "rmdir", "rm", "rename", "copyFile", "realpath", "utimes", "mkdtemp", "chmod",
  "symlink", "link", "readlink", "truncate"]) {
  const sync = janisFs[`${name}Sync`];
  janisFsPromises[name] = async (...args) => sync(...args);
  janisFs[name] = (...args) => {
    const callback = typeof args.at(-1) === "function" ? args.pop() : undefined;
    if (!callback) return janisFsPromises[name](...args);
    callbackResult(() => sync(...args), callback);
  };
}
janisFsPromises.constants = janisFs.constants;
janisFs.promises = janisFsPromises;
// Descriptors with a callback, which graceful-fs and what builds on it use.
janisFs.open = (path, ...rest) => { const callback = rest.pop(); callbackResult(() => janisFs.openSync(path, ...rest), callback); };
janisFs.close = (descriptor, callback = () => {}) => callbackResult(() => closeSync(descriptor), callback);
for (const [name, operation] of [["read", readSync], ["write", writeSync]]) {
  janisFs[name] = (descriptor, data, ...rest) => {
    const callback = rest.pop();
    queueMicrotask(() => {
      let count;
      try { count = operation(descriptor, data, ...rest); } catch (error) { return callback(error); }
      callback(null, count, data);
    });
  };
}
janisFs.exists = (path, callback) => queueMicrotask(() => callback(janisFs.existsSync(path)));
janisFs.fsync = (descriptor, callback) => callbackResult(() => janisFs.fsyncSync(descriptor), callback);
janisFs.ftruncate = (descriptor, length, callback) => {
  if (typeof length === "function") [length, callback] = [0, length];
  callbackResult(() => janisFs.ftruncateSync(descriptor, length), callback);
};

const janisChildren = new Map();
const childSignals = { SIGINT: 2, SIGKILL: 9, SIGTERM: 15 };
function unsupportedChild(message) { return Object.assign(new Error(message), { code: "ENOTSUP" }); }
function childSignal(signal = "SIGTERM") {
  const number = typeof signal === "string" ? childSignals[signal] : signal;
  if (![0, 2, 9, 15].includes(number)) throw unsupportedChild("Dolly supports signal 0, SIGINT, SIGKILL and SIGTERM");
  return number;
}
function abortError(reason) {
  return Object.assign(new Error("The operation was aborted", { cause: reason }), { name: "AbortError", code: "ABORT_ERR" });
}
function childString(value) {
  const text = String(value);
  if (text.includes("\0")) throw new TypeError("process strings cannot contain NUL");
  return text;
}
function childOptions(command, args, options) {
  if (options.uid !== undefined || options.gid !== undefined ||
      options.serialization !== undefined || options.windowsVerbatimArguments)
    throw unsupportedChild("Dolly does not support identities or IPC");
  if (options.timeout !== undefined && (!Number.isInteger(options.timeout) || options.timeout < 0 || options.timeout > 86400000))
    throw new RangeError("child timeout is out of range");
  if (options.maxBuffer !== undefined && (!Number.isSafeInteger(options.maxBuffer) || options.maxBuffer < 0))
    throw new RangeError("maxBuffer must be a nonnegative integer");
  const killSignal = childSignal(options.killSignal);
  if (killSignal === 0) throw unsupportedChild("a child kill signal must terminate");
  let stdio = options.stdio ?? "pipe";
  if (typeof stdio === "string") stdio = [stdio, stdio, stdio];
  if (!Array.isArray(stdio) || stdio.length > 3) throw unsupportedChild("Dolly only inherits stdin, stdout and stderr");
  stdio = [0, 1, 2].map(index => stdio[index] ?? "pipe");
  if (stdio.some(value => !["pipe", "ignore", "inherit"].includes(value) &&
      !(Number.isInteger(value) && value >= 0) && !(Number.isInteger(value?.fd) && value.fd >= 0)))
    throw unsupportedChild("unsupported child stdio");
  const cwd = resolvePath(childString(options.cwd ?? Dolly.cwd()));
  const env = Object.entries(options.env ?? process.env).filter(([, value]) => value !== undefined)
    .map(([key, value]) => {
      if (!key || key.includes("=")) throw new TypeError("invalid environment name");
      return childString(key) + "=" + childString(value);
    });
  const environment = Object.fromEntries(env.map(entry => { const index = entry.indexOf("="); return [entry.slice(0, index), entry.slice(index + 1)]; }));
  let path = childString(command);
  let argv = [childString(options.argv0 ?? path), ...args.map(childString)];
  if (options.shell) {
    const text = [path, ...args.map(childString)].join(" ");
    path = typeof options.shell === "string" ? childString(options.shell) : "/bin/slop";
    argv = [path, "-c", text];
  }
  if (!path.includes("/")) {
    path = (environment.PATH ?? "/bin:/usr/bin").split(":")
      .map(directory => janisPath.resolve(cwd, directory, path)).find(candidate => {
        try { return fsStat(candidate).isFile(); } catch (error) { if (error.code === "ENOENT" || error.code === "ENOTDIR") return false; throw error; }
      });
    if (!path) throw Object.assign(new Error(`executable not found: ${command}`), { code: "ENOENT", path: String(command), syscall: "spawn" });
  } else path = janisPath.resolve(cwd, path);
  return { path, argv, env, cwd, stdio, killSignal, detached: Boolean(options.detached) };
}
function closeChildFd(record, index) {
  if (record.fds[index] !== null) Dolly.fsClose(record.fds[index]);
  record.fds[index] = null;
}
function childInput(record) {
  const stream = new JanisWritable();
  stream.write = (chunk, encoding, callback) => {
    if (typeof encoding === "function") { callback = encoding; encoding = undefined; }
    if (record.inputEnded || record.fds[0] === null) {
      const error = Object.assign(new Error("child stdin is closed"), { code: "EPIPE" });
      queueMicrotask(() => { callback?.(error); stream.emit("error", error); });
      return false;
    }
    const bytes = Buffer.from(chunk, encoding);
    if (bytes.length === 0) { queueMicrotask(() => callback?.()); return true; }
    record.input.push({ bytes, offset: 0, callback });
    stream.writableLength += bytes.length;
    return stream.writableLength < 65536;
  };
  stream.end = (chunk, encoding, callback) => {
    if (typeof chunk === "function") { callback = chunk; chunk = undefined; }
    if (typeof encoding === "function") { callback = encoding; encoding = undefined; }
    if (chunk !== undefined) stream.write(chunk, encoding);
    if (callback) stream.once("finish", callback);
    record.inputEnded = true;
    stream.writable = false;
    return stream;
  };
  stream.destroy = error => {
    closeChildFd(record, 0);
    record.input.length = 0;
    stream.writableLength = 0;
    stream.writable = false;
    if (error) stream.emit("error", error);
    stream.emit("close");
    return stream;
  };
  return stream;
}
function childOutput(record, index) {
  const stream = new JanisReadable();
  stream.pause = () => { record.paused[index] = true; return stream; };
  stream.resume = () => { record.paused[index] = false; return stream; };
  stream.destroy = error => {
    closeChildFd(record, index);
    stream.readable = false;
    if (error) stream.emit("error", error);
    stream.emit("close");
    return stream;
  };
  return stream;
}
class JanisChildProcess extends JanisEventEmitter {}
function spawn(command, args = [], options = {}) {
  if (!Array.isArray(args)) { options = args ?? {}; args = []; }
  // Invalid arguments throw; unavailable process facilities and executables
  // fail through the ChildProcess error event without starting a child.
  let config, startError;
  try { config = childOptions(command, args, options); }
  catch (error) { if (error.code !== "ENOENT" && error.code !== "ENOTSUP") throw error; startError = error; }
  const child = new JanisChildProcess();
  const record = { child, fds: [null, null, null], paused: [false, false, false], input: [], inputEnded: false, waited: false,
    closed: false, pumping: false, ref: true, timer: null, abort: null, signal: options.signal };
  child.pid = undefined;
  child.exitCode = null;
  child.signalCode = null;
  child.killed = false;
  child.stdin = child.stdout = child.stderr = null;
  child.kill = (signal = "SIGTERM") => {
    const number = childSignal(signal);
    if (!child.pid || record.waited || record.closed) return false;
    try { Dolly.processKill(child.pid, number); }
    catch (error) { if (error.code === "ESRCH") return false; throw error; }
    if (number !== 0) child.killed = true;
    return true;
  };
  child.ref = () => { record.ref = true; return child; };
  child.unref = () => { record.ref = false; return child; };
  const owned = [];
  try {
    if (startError) throw startError;
    const descriptors = config.stdio.map((mode, index) => {
      if (mode === "inherit") return index;
      if (mode === "pipe") {
        const pair = Dolly.fsPipe();
        owned.push(...pair);
        record.fds[index] = pair[index === 0 ? 1 : 0];
        return pair[index === 0 ? 0 : 1];
      }
      if (mode === "ignore") {
        const descriptor = Dolly.fsOpen("/dev/null", index === 0 ? Dolly.fsConstants.O_RDONLY : Dolly.fsConstants.O_WRONLY);
        owned.push(descriptor);
        return descriptor;
      }
      return typeof mode === "number" ? mode : mode.fd;
    });
    child.pid = Dolly.processSpawn(config.path, config.argv, config.env, config.cwd, descriptors, -1, config.detached);
    record.detached = config.detached;
    child.spawnfile = config.path;
    child.spawnargs = config.argv;
    for (const descriptor of owned) if (!record.fds.includes(descriptor)) Dolly.fsClose(descriptor);
    owned.length = 0;
    child.stdin = record.fds[0] === null ? null : childInput(record);
    child.stdout = record.fds[1] === null ? null : childOutput(record, 1);
    child.stderr = record.fds[2] === null ? null : childOutput(record, 2);
    janisChildren.set(child, record);
    if (options.timeout > 0) record.timer = setTimeout(() => { record.timedOut = true; child.kill(config.killSignal); }, options.timeout);
    record.abort = () => { if (child.kill(config.killSignal)) child.emit("error", abortError(options.signal.reason)); };
    options.signal?.addEventListener("abort", record.abort);
    queueMicrotask(() => {
      child.emit("spawn");
      if (options.signal?.aborted) record.abort();
    });
  } catch (error) {
    for (const descriptor of owned) Dolly.fsClose(descriptor);
    record.closed = true;
    queueMicrotask(() => { child.emit("error", error); child.emit("close", null, null); });
  }
  child.stdio = [child.stdin, child.stdout, child.stderr];
  return child;
}
function pumpChildren() {
  let completed = false;
  for (const record of [...janisChildren.values()]) {
    if (record.pumping || record.closed) continue;
    record.pumping = true;
    const { child } = record;
    try {
      const queries = record.fds.map((fd, index) => [fd ?? -1, index === 0 ? Dolly.fsConstants.POLLOUT : Dolly.fsConstants.POLLIN]);
      const ready = Dolly.fsPoll(queries, 0);
      // A pump drains what the child has written, up to 1 MiB a stream: one
      // chunk a pump left a reply queued behind a large event for seconds.
      for (const index of [1, 2]) {
        if (record.fds[index] === null || !ready[index] || record.paused[index] ||
            (!record.waited && child.stdio[index].listenerCount("data") === 0)) continue;
        for (let reads = 0; reads < 64; ++reads) {
          if (reads && !Dolly.fsPoll([[record.fds[index], Dolly.fsConstants.POLLIN]], 0)[0]) break;
          const bytes = Buffer.alloc(16384);
          const count = Dolly.fsRead(record.fds[index], bytes, 0, bytes.length);
          if (count) child.stdio[index].push(bytes.subarray(0, count));
          else { closeChildFd(record, index); child.stdio[index].push(null); break; }
          if (count < bytes.length) break;
        }
      }
      if (record.fds[0] !== null) {
        let closed = (ready[0] & (Dolly.fsConstants.POLLERR | Dolly.fsConstants.POLLHUP)) !== 0;
        if (!closed && record.input.length && ready[0]) {
          const entry = record.input[0];
          let count = 0;
          // The child may have closed its end since the poll.
          try { count = Dolly.fsWrite(record.fds[0], entry.bytes, entry.offset, Math.min(16384, entry.bytes.length - entry.offset)); }
          catch (error) { if (error.code !== "EPIPE") throw error; closed = true; }
          entry.offset += count;
          child.stdin.writableLength -= count;
          if (entry.offset === entry.bytes.length) { record.input.shift(); entry.callback?.(); }
          if (!record.input.length) child.stdin.emit("drain");
        }
        if (closed) child.stdin.destroy(record.input.length ? Object.assign(new Error("child closed stdin"), { code: "EPIPE" }) : undefined);
        if (record.fds[0] !== null && record.inputEnded && !record.input.length) {
          closeChildFd(record, 0);
          child.stdin.emit("finish");
          child.stdin.emit("close");
        }
      }
      if (!record.waited) {
        const result = Dolly.processWait(child.pid);
        if (result !== null) {
          record.waited = true;
          child.exitCode = result.status;
          child.signalCode = Object.keys(childSignals).find(name => childSignals[name] === result.signal) ?? null;
          clearTimeout(record.timer);
          record.signal?.removeEventListener("abort", record.abort);
          if (record.fds[0] !== null) child.stdin.destroy();
          child.emit("exit", child.exitCode, child.signalCode);
        }
      }
      if (record.waited && record.fds.every(fd => fd === null)) {
        completed = true;
        record.closed = true;
        janisChildren.delete(child);
        child.emit("close", child.exitCode, child.signalCode);
      }
    } finally { record.pumping = false; }
  }
  return completed;
}
function spawnSync(command, args = [], options = {}) {
  if (!Array.isArray(args)) { options = args ?? {}; args = []; }
  const child = spawn(command, args, options);
  const record = janisChildren.get(child);
  let closed = false, error;
  const chunks = [[], []];
  const lengths = [0, 0];
  const maxBuffer = options.maxBuffer ?? 1024 * 1024;
  child.on("error", value => { error = value; });
  child.once("close", () => { closed = true; });
  for (const [index, stream] of [[0, child.stdout], [1, child.stderr]]) {
    stream?.on("data", bytes => {
      lengths[index] += bytes.length;
      if (lengths[index] > maxBuffer) {
        error = Object.assign(new Error("child output exceeded maxBuffer"), { code: "ENOBUFS" });
        child.kill("SIGKILL");
      } else chunks[index].push(Buffer.from(bytes));
    });
  }
  child.stdin?.end(options.input ?? Buffer.alloc(0));
  try {
    while (!closed) {
      Dolly.pumpJobs();
      if (!closed) globalThis.__janisPump();
    }
  } catch (failure) {
    child.kill("SIGKILL");
    child.stdout?.removeAllListeners("data");
    child.stderr?.removeAllListeners("data");
    while (!closed) { pumpChildren(); if (!closed) Dolly.fsPoll([], 1); }
    throw failure;
  }
  const output = chunks.map(parts => Buffer.concat(parts));
  if (record?.timedOut && !error) error = Object.assign(new Error("child timed out"), { code: "ETIMEDOUT" });
  const decode = bytes => options.encoding && options.encoding !== "buffer" ? bytes.toString(options.encoding) : bytes;
  return { pid: child.pid, status: child.exitCode, signal: child.signalCode, error,
    stdout: decode(output[0]), stderr: decode(output[1]), output: [null, ...output.map(decode)] };
}
function execFileSync(command, args, options = {}) {
  if (!Array.isArray(args)) { options = args ?? {}; args = []; }
  const result = spawnSync(command, args, options);
  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw Object.assign(new Error(String(result.stderr) || `command exited ${result.status ?? result.signal}`),
      { status: result.status, signal: result.signal, stdout: result.stdout, stderr: result.stderr });
  }
  return result.stdout;
}
function execResult(child, options, callback) {
  const buffers = [[], []], lengths = [0, 0];
  const maximum = options.maxBuffer ?? 1024 * 1024;
  let failure;
  for (const [index, stream] of [[0, child.stdout], [1, child.stderr]]) {
    stream?.on("data", chunk => {
      const bytes = Buffer.from(chunk);
      lengths[index] += bytes.length;
      if (lengths[index] <= maximum) buffers[index].push(bytes);
      else if (!failure) {
        failure = Object.assign(new Error("child output exceeded maxBuffer"), { code: "ERR_CHILD_PROCESS_STDIO_MAXBUFFER" });
        child.kill(options.killSignal);
      }
    });
  }
  child.once("error", error => { failure = error; });
  child.once("close", (status, signal) => {
    const output = buffers.map(parts => {
      const bytes = Buffer.concat(parts);
      return options.encoding === "buffer" ? bytes : bytes.toString(options.encoding ?? "utf8");
    });
    if (!failure && (status !== 0 || signal !== null))
      failure = Object.assign(new Error("command exited " + (signal ?? status)), { code: status, signal, killed: child.killed });
    if (failure) Object.assign(failure, { stdout: output[0], stderr: output[1] });
    callback?.(failure ?? null, ...output);
  });
  child.stdin?.end();
  return child;
}
function exec(command, options, callback) {
  if (typeof options === "function") { callback = options; options = {}; }
  options ??= {};
  return execResult(spawn(command, [], { ...options, shell: options.shell ?? true }), options, callback);
}
function execFile(command, args, options, callback) {
  if (typeof args === "function") {
    callback = args; args = []; options = {};
  } else if (!Array.isArray(args)) {
    if (typeof options === "function") callback = options;
    options = args ?? {}; args = [];
  } else if (typeof options === "function") {
    callback = options; options = {};
  }
  options ??= {};
  return execResult(spawn(command, args, options), options, callback);
}
const janisChildProcess = {
  ChildProcess: JanisChildProcess,
  spawn,
  spawnSync,
  exec,
  execSync: (command, options = {}) => execFileSync(command, [], { ...options, shell: true }),
  execFile,
  execFileSync,
};

function rotateRight(value, count) {
  return value >>> count | value << 32 - count;
}

function sha256(input) {
  const bytes = Buffer.from(input);
  const paddedLength = Math.ceil((bytes.length + 9) / 64) * 64;
  const padded = Buffer.alloc(paddedLength);
  padded.set(bytes);
  padded[bytes.length] = 0x80;
  const bitLength = BigInt(bytes.length) * 8n;
  for (let index = 0; index < 8; index++)
    padded[paddedLength - 1 - index] = Number(bitLength >> BigInt(index * 8) & 0xffn);

  const constants = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];
  const state = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19];
  const words = new Uint32Array(64);

  for (let offset = 0; offset < padded.length; offset += 64) {
    for (let index = 0; index < 16; index++) {
      const at = offset + index * 4;
      words[index] = (padded[at] << 24 | padded[at + 1] << 16 |
        padded[at + 2] << 8 | padded[at + 3]) >>> 0;
    }
    for (let index = 16; index < 64; index++) {
      const s0 = rotateRight(words[index - 15], 7) ^
        rotateRight(words[index - 15], 18) ^ words[index - 15] >>> 3;
      const s1 = rotateRight(words[index - 2], 17) ^
        rotateRight(words[index - 2], 19) ^ words[index - 2] >>> 10;
      words[index] = (words[index - 16] + s0 + words[index - 7] + s1) >>> 0;
    }
    let [a, b, c, d, e, f, g, h] = state;
    for (let index = 0; index < 64; index++) {
      const sum1 = rotateRight(e, 6) ^ rotateRight(e, 11) ^ rotateRight(e, 25);
      const choice = e & f ^ ~e & g;
      const first = (h + sum1 + choice + constants[index] + words[index]) >>> 0;
      const sum0 = rotateRight(a, 2) ^ rotateRight(a, 13) ^ rotateRight(a, 22);
      const majority = a & b ^ a & c ^ b & c;
      const second = (sum0 + majority) >>> 0;
      h = g; g = f; f = e; e = (d + first) >>> 0;
      d = c; c = b; b = a; a = (first + second) >>> 0;
    }
    [a, b, c, d, e, f, g, h].forEach((value, index) => {
      state[index] = (state[index] + value) >>> 0;
    });
  }
  const output = Buffer.alloc(32);
  state.forEach((value, index) => output.writeUInt32BE(value, index * 4));
  return output;
}

function sha1(input) {
  const bytes = Buffer.from(input);
  const paddedLength = Math.ceil((bytes.length + 9) / 64) * 64;
  const padded = Buffer.alloc(paddedLength);
  padded.set(bytes);
  padded[bytes.length] = 0x80;
  const bitLength = BigInt(bytes.length) * 8n;
  for (let index = 0; index < 8; index++)
    padded[paddedLength - 1 - index] = Number(bitLength >> BigInt(index * 8) & 0xffn);
  const state = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476, 0xc3d2e1f0];
  const words = new Uint32Array(80);
  for (let offset = 0; offset < padded.length; offset += 64) {
    for (let index = 0; index < 16; index++) words[index] = padded.readUInt32BE(offset + index * 4);
    for (let index = 16; index < 80; index++)
      words[index] = rotateRight(words[index - 3] ^ words[index - 8] ^ words[index - 14] ^ words[index - 16], 31);
    let [a, b, c, d, e] = state;
    for (let index = 0; index < 80; index++) {
      const [mix, constant] = index < 20 ? [b & c | ~b & d, 0x5a827999] : index < 40 ? [b ^ c ^ d, 0x6ed9eba1]
        : index < 60 ? [b & c | b & d | c & d, 0x8f1bbcdc] : [b ^ c ^ d, 0xca62c1d6];
      const next = (rotateRight(a, 27) + mix + e + constant + words[index]) >>> 0;
      e = d; d = c; c = rotateRight(b, 2) >>> 0; b = a; a = next;
    }
    [a, b, c, d, e].forEach((value, index) => { state[index] = (state[index] + value) >>> 0; });
  }
  const output = Buffer.alloc(20);
  state.forEach((value, index) => output.writeUInt32BE(value, index * 4));
  return output;
}

function md5(input) {
  const bytes = Buffer.from(input);
  const paddedLength = Math.ceil((bytes.length + 9) / 64) * 64;
  const padded = Buffer.alloc(paddedLength);
  padded.set(bytes);
  padded[bytes.length] = 0x80;
  const bitLength = BigInt(bytes.length) * 8n;
  for (let index = 0; index < 8; index++)
    padded[paddedLength - 8 + index] = Number(bitLength >> BigInt(index * 8) & 0xffn);

  const shifts = [
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
  ];
  const constants = Array.from({ length: 64 }, (_, index) =>
    Math.floor(Math.abs(Math.sin(index + 1)) * 0x100000000) >>> 0);
  const state = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476];
  const words = new Uint32Array(16);

  for (let offset = 0; offset < padded.length; offset += 64) {
    for (let index = 0; index < 16; index++) {
      const at = offset + index * 4;
      words[index] = (padded[at] | padded[at + 1] << 8 |
        padded[at + 2] << 16 | padded[at + 3] << 24) >>> 0;
    }
    let [a, b, c, d] = state;
    for (let index = 0; index < 64; index++) {
      let value;
      let word;
      if (index < 16) { value = b & c | ~b & d; word = index; }
      else if (index < 32) { value = d & b | ~d & c; word = (5 * index + 1) % 16; }
      else if (index < 48) { value = b ^ c ^ d; word = (3 * index + 5) % 16; }
      else { value = c ^ (b | ~d); word = 7 * index % 16; }
      const sum = (a + value + constants[index] + words[word]) >>> 0;
      const rotated = sum << shifts[index] | sum >>> 32 - shifts[index];
      a = d; d = c; c = b; b = (b + rotated) >>> 0;
    }
    state[0] = (state[0] + a) >>> 0;
    state[1] = (state[1] + b) >>> 0;
    state[2] = (state[2] + c) >>> 0;
    state[3] = (state[3] + d) >>> 0;
  }
  const output = Buffer.alloc(16);
  state.forEach((value, index) => output.writeUInt32LE(value, index * 4));
  return output;
}
function createHash(algorithm) {
  algorithm = String(algorithm).toLowerCase().replaceAll("-", "");
  const digests = { sha256, sha1, md5 };
  if (!Object.hasOwn(digests, algorithm))
    throw Object.assign(new Error(`Janis does not implement hash '${algorithm}'`), { code: "ERR_OSSL_EVP_UNSUPPORTED" });
  const chunks = [];
  return {
    update(value, encoding) { chunks.push(Buffer.from(value, encoding)); return this; },
    digest(encoding) {
      const input = Buffer.concat(chunks);
      const bytes = digests[algorithm](input);
      return encoding ? bytes.toString(encoding) : bytes;
    },
    copy() { const copy = createHash(algorithm); copy.update(Buffer.concat(chunks)); return copy; },
  };
}
function createHmac(algorithm, key) {
  const blockSize = 64;
  let normalized = Buffer.from(key);
  if (normalized.length > blockSize)
    normalized = createHash(algorithm).update(normalized).digest();
  const padded = Buffer.alloc(blockSize);
  padded.set(normalized);
  const inner = Buffer.from(padded);
  const outer = Buffer.from(padded);
  for (let index = 0; index < blockSize; index++) {
    inner[index] ^= 0x36;
    outer[index] ^= 0x5c;
  }
  const chunks = [];
  return {
    update(value, encoding) { chunks.push(Buffer.from(value, encoding)); return this; },
    digest(encoding) {
      const inside = createHash(algorithm).update(inner)
        .update(Buffer.concat(chunks)).digest();
      const bytes = createHash(algorithm).update(outer).update(inside).digest();
      return encoding ? bytes.toString(encoding) : bytes;
    },
  };
}

// QuickJS exposes entropy helpers on the global crypto object but not Web
// Crypto's digest API. PKCE and similar upstream protocols only need this
// small, deterministic operation; keep it in-Wasm beside Janis's measured
// Node hash implementation instead of importing browser crypto authority.
crypto.subtle ??= {
  async digest(algorithm, data) {
    const name = String(
      typeof algorithm === "string" ? algorithm : algorithm?.name ?? "",
    ).toLowerCase().replaceAll("-", "");
    if (name !== "sha256" && name !== "sha1") {
      throw new DOMException(`Janis Web Crypto does not implement digest '${name}'`, "NotSupportedError");
    }
    const digest = (name === "sha1" ? sha1 : sha256)(Buffer.from(data));
    const output = new Uint8Array(digest.length);
    output.set(digest);
    return output.buffer;
  },
};
const janisCrypto = {
  getRandomValues: (array) => crypto.getRandomValues(array),
  hash: (algorithm, data, encoding = "hex") => createHash(algorithm).update(data).digest(encoding === "buffer" ? undefined : encoding),
  getHashes: () => ["md5", "sha1", "sha256"],
  randomInt(low, high, callback) {
    if (typeof high !== "number") [low, high, callback] = [0, low, high];
    const range = high - low, limit = 2 ** 48 - 2 ** 48 % range;  // past which a remainder would favour the low ones
    let value;
    do value = Buffer.from(Dolly.random(6)).readUIntBE(0, 6); while (value >= limit);
    if (!callback) return low + value % range;
    queueMicrotask(() => callback(null, low + value % range));
  },
  randomBytes: (size, callback) => { const bytes = Buffer.from(Dolly.random(size)); if (callback) queueMicrotask(() => callback(null, bytes)); return bytes; },
  randomFillSync: (buffer, offset = 0, size = buffer.length - offset) => { buffer.set(Dolly.random(size), offset); return buffer; },
  randomUUID: crypto.randomUUID,
  createHash,
  createHmac,
  timingSafeEqual: (left, right) => {
    if (left.length !== right.length)
      throw new RangeError("Input buffers must have the same byte length");
    let difference = 0;
    for (let index = 0; index < left.length; index++)
      difference |= left[index] ^ right[index];
    return difference === 0;
  },
  webcrypto: crypto,
  subtle: crypto.subtle,
  createPrivateKey: unsupported("crypto key objects"),
  createPublicKey: unsupported("crypto key objects"),
  constants: {},
};

const janisOs = {
  EOL: "\n",
  devNull: "/dev/null",
  homedir: () => process.env.HOME || "/home/dolly",
  tmpdir: () => process.env.TMPDIR || "/tmp",
  platform: () => "wasm",
  arch: () => "wasm64",
  type: () => "Dolly",
  release: () => "0",
  hostname: () => "dolly",
  version: () => "Dolly",
  machine: () => "wasm64",
  uptime: () => performance.now() / 1000,
  loadavg: () => [0, 0, 0],
  networkInterfaces: () => ({}),
  userInfo: () => ({ username: "dolly", uid: 0, gid: 0, shell: "/bin/slop", homedir: process.env.HOME || "/home/dolly" }),
  // Node's answer where the platform tells it nothing; a program has one thread.
  cpus: () => [],
  availableParallelism: () => 1,
  totalmem: unsupported("os.totalmem"),
  freemem: unsupported("os.freemem"),
  endianness: () => "LE",
  // Only the signals a Dolly child can report.
  constants: { signals: { ...childSignals }, errno: { EPERM: 1, ENOENT: 2, EINTR: 4, EIO: 5, EBADF: 9, ECHILD: 10, EAGAIN: 11, ENOMEM: 12, EACCES: 13,
    EBUSY: 16, EEXIST: 17, EXDEV: 18, ENOTDIR: 20, EISDIR: 21, EINVAL: 22, EMFILE: 24, EFBIG: 27, ENOSPC: 28, ESPIPE: 29, EROFS: 30, EPIPE: 32,
    ENAMETOOLONG: 36, ENOSYS: 38, ENOTEMPTY: 39, ELOOP: 40, ENOTSUP: 95 } },
};

// util.types: what a value is by its own slots, not by its name or realm.
const janisHas = (method, ...args) => (value) => { try { method.call(value, ...args); return true; } catch { return false; } };
const janisGetter = (prototype, name) => Object.getOwnPropertyDescriptor(prototype, name).get;
const janisTag = (name) => (value) => value !== null && typeof value === "object" && Object.prototype.toString.call(value) === `[object ${name}]`;
const janisTypedArrayName = janisGetter(Object.getPrototypeOf(Uint8Array.prototype), Symbol.toStringTag);
const janisTypes = {
  isMap: janisHas(janisGetter(Map.prototype, "size")),
  isSet: janisHas(janisGetter(Set.prototype, "size")),
  isWeakMap: janisHas(WeakMap.prototype.has, {}),
  isWeakSet: janisHas(WeakSet.prototype.has, {}),
  isDate: janisHas(Date.prototype.getTime),
  isRegExp: (value) => janisTag("RegExp")(value) && value !== RegExp.prototype,
  isPromise: (value) => { try { Dolly.promiseState(value); return true; } catch { return false; } },
  isNativeError: (value) => value instanceof Error || janisTag("Error")(value),
  isArrayBuffer: janisHas(janisGetter(ArrayBuffer.prototype, "byteLength")),
  isSharedArrayBuffer: janisHas(janisGetter(SharedArrayBuffer.prototype, "byteLength")),
  isAnyArrayBuffer: (value) => janisTypes.isArrayBuffer(value) || janisTypes.isSharedArrayBuffer(value),
  isDataView: janisHas(janisGetter(DataView.prototype, "byteLength")),
  isArrayBufferView: (value) => ArrayBuffer.isView(value),
  isTypedArray: (value) => janisTypedArrayName.call(value) !== undefined,
  isModuleNamespaceObject: (value) => janisTag("Module")(value) && Object.getPrototypeOf(value) === null,
  isArgumentsObject: janisTag("Arguments"),
  isMapIterator: janisTag("Map Iterator"),
  isSetIterator: janisTag("Set Iterator"),
  isGeneratorObject: janisTag("Generator"),
  isAsyncFunction: (value) => typeof value === "function" && /^Async/.test(Object.prototype.toString.call(value).slice(8)),
  isGeneratorFunction: (value) => typeof value === "function" && /Generator/.test(Object.prototype.toString.call(value)),
  isBoxedPrimitive: (value) => value !== null && typeof value === "object" &&
    [Number, String, Boolean, Symbol, BigInt].some((type) => janisHas(type.prototype.valueOf)(value)),
};
for (const name of ["Int8Array", "Uint8Array", "Uint8ClampedArray", "Int16Array", "Uint16Array", "Int32Array", "Uint32Array",
  "Float32Array", "Float64Array", "BigInt64Array", "BigUint64Array"])
  janisTypes[`is${name}`] = (value) => janisTypedArrayName.call(value) === name;

// util.inspect, with Node's layout: three inner levels on a line of 72 columns, long arrays in
// columns, two levels below the first, circular references by number.
const janisInspectCustom = Symbol.for("nodejs.util.inspect.custom");
const janisInspectDefaults = { depth: 2, colors: false, customInspect: true, showHidden: false, maxArrayLength: 100,
  maxStringLength: 10000, breakLength: 128, compact: 3, sorted: false, getters: false };
const janisAnsi = { reset: [0, 0], bold: [1, 22], dim: [2, 22], italic: [3, 23], underline: [4, 24], blink: [5, 25], inverse: [7, 27],
  hidden: [8, 28], strikethrough: [9, 29], doubleunderline: [21, 24], framed: [51, 54], overlined: [53, 55],
  black: [30, 39], red: [31, 39], green: [32, 39], yellow: [33, 39], blue: [34, 39], magenta: [35, 39], cyan: [36, 39], white: [37, 39] };
for (const name of ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]) {
  const [code] = janisAnsi[name], title = name[0].toUpperCase() + name.slice(1);
  janisAnsi[`bg${title}`] = [code + 10, 49];
  janisAnsi[`${name}Bright`] = [code + 60, 39];
  janisAnsi[`bg${title}Bright`] = [code + 70, 49];
}
janisAnsi.gray = janisAnsi.grey = janisAnsi.blackBright;
const janisInspectStyles = { special: "cyan", number: "yellow", bigint: "yellow", boolean: "yellow", undefined: "grey", null: "bold",
  string: "green", symbol: "green", date: "magenta", regexp: "red" };
const janisPaint = (text, name) => `\x1b[${janisAnsi[name][0]}m${text}\x1b[${janisAnsi[name][1]}m`;
const janisPlain = (text) => String(text).replace(/\x1b\[[0-?]*[ -/]*[@-~]/g, "");
const janisEscapes = { "\b": "\\b", "\t": "\\t", "\n": "\\n", "\f": "\\f", "\r": "\\r", "\\": "\\\\", "'": "\\'" };
function janisQuote(text) {
  const quote = !text.includes("'") ? "'" : !text.includes('"') ? '"' : !text.includes("`") && !text.includes("${") ? "`" : "'";
  return quote + text.replace(quote === "'" ? /[\x00-\x1f'\\\x7f-\x9f]|\p{Surrogate}/gu : /[\x00-\x1f\\\x7f-\x9f]|\p{Surrogate}/gu, (character) =>
    janisEscapes[character] ?? (character > "\xff" ? `\\u${character.charCodeAt(0).toString(16)}` : undefined) ?? `\\x${character.charCodeAt(0).toString(16).toUpperCase().padStart(2, "0")}`) + quote;
}
const janisMore = (count, what = "item") => `... ${count} more ${what}${count > 1 ? "s" : ""}`;

function janisConstructorName(value) {
  for (let object = value; object !== null; object = Object.getPrototypeOf(object)) {
    const descriptor = Object.getOwnPropertyDescriptor(object, "constructor");
    if (typeof descriptor?.value === "function" && descriptor.value.name !== "") return descriptor.value.name;
  }
  return null;
}
function janisPrefix(name, tag, fallback, size = "") {
  if (name === null) return `[${fallback}${size}: null prototype] ${tag && tag !== fallback ? `[${tag}] ` : ""}`;
  return `${name}${size} ${tag && !name.includes(tag) ? `[${tag}] ` : ""}`;
}
// Six or more short entries of an array go into columns, numbers aligned to the right.
function janisColumns(context, output, value, extra) {
  const count = output.length - (extra ? 1 : 0), widths = output.slice(0, count).map((entry) => janisPlain(entry).length);
  const total = widths.reduce((sum, width) => sum + width + 2, 0), widest = Math.max(...widths) + 2;
  if (widest * 3 + context.indentation >= context.breakLength || !(total / widest > 5 || widest <= 8)) return output;
  const biased = Math.max(widest - 3 - Math.sqrt(widest - total / output.length), 1);
  const columns = Math.min(Math.round(Math.sqrt(2.5 * biased * count) / biased),
    Math.floor((context.breakLength - context.indentation) / widest), context.compact * 4, 15);
  if (columns <= 1) return output;
  const size = Array.from({ length: columns }, (_, column) => Math.max(...widths.filter((_, index) => index % columns === column)) + 2);
  const right = value !== undefined && Array.prototype.every.call(value, (entry) => typeof entry === "number" || typeof entry === "bigint");
  const rows = [];
  for (let start = 0; start < count; start += columns) {
    const row = output.slice(start, Math.min(start + columns, count));
    rows.push(row.map((entry, index) => {
      const last = index === row.length - 1, text = last ? entry : `${entry}, `, padding = " ".repeat(size[index] - 2 - widths[start + index]);
      return right ? padding + text : last ? text : text + padding;
    }).join(""));
  }
  return extra ? [...rows, output[count]] : rows;
}
function janisLayout(context, output, base, [open, close], isArray, level, value, extra) {
  const entries = output.length, head = base ? `${base} ` : "";
  if (typeof context.compact === "number" && context.compact >= 1) {
    if (isArray && entries > 6) output = janisColumns(context, output, value, extra);
    if (context.currentDepth - level < context.compact && entries === output.length) {
      const length = output.reduce((sum, entry) => sum + janisPlain(entry).length, 0) + output.length;
      if (length + output.length + context.indentation + open.length + base.length + 10 <= Math.min(context.breakLength, 80) &&
          !base.includes("\n") && !output.some((entry) => entry.includes("\n")))
        return `${head}${open} ${output.join(", ")} ${close}`;
    }
  }
  const line = `\n${" ".repeat(context.indentation)}`;
  return `${head}${open}${line}  ${output.join(`,${line}  `)}${line}${close}`;
}

function janisInspectError(error, keys) {
  let stack = error.stack ? String(error.stack) : Error.prototype.toString.call(error);
  for (const name of ["name", "message", "stack"]) {
    const index = keys.indexOf(name);
    if (index >= 0 && (name === "stack" || stack.includes(String(error[name])))) keys.splice(index, 1);
  }
  for (const name of ["cause", "errors"]) if (Object.hasOwn(error, name) && !keys.includes(name)) keys.push(name);
  return /\n    at/.test(stack) ? stack.trimEnd() : `[${stack}]`;
}

function janisInspectValue(context, value, level, typed = true) {
  const style = context.colors ? (text, kind) => janisInspectStyles[kind] ? janisPaint(text, janisInspectStyles[kind]) : text : (text) => text;
  if (value === null) return style("null", "null");
  if (typeof value === "string") {
    const cut = value.length > context.maxStringLength, text = cut ? value.slice(0, context.maxStringLength) : value;
    const quoted = text.length > 16 && text.length > context.breakLength - context.indentation - 4
      ? text.split(/(?<=\n)/).map((part) => style(janisQuote(part), "string")).join(` +\n${" ".repeat(context.indentation + 2)}`)
      : style(janisQuote(text), "string");
    return cut ? `${quoted}${janisMore(value.length - text.length, "character")}` : quoted;
  }
  if (typeof value === "number") return style(Object.is(value, -0) ? "-0" : String(value), "number");
  if (typeof value === "bigint") return style(`${value}n`, "bigint");
  if (typeof value !== "object" && typeof value !== "function") return style(String(value), typeof value);

  const custom = context.customInspect && value[janisInspectCustom];
  if (typeof custom === "function" && custom !== janisInspect) {
    const { seen, currentDepth, indentation, ...options } = context;
    const result = custom.call(value, context.depth - level, { ...options, stylize: style }, janisInspect);
    if (result !== value)
      return typeof result === "object" ? janisInspectValue(context, result, level) : String(result).replaceAll("\n", `\n${" ".repeat(context.indentation)}`);
  }
  if (context.seen.includes(value)) {
    if (!context.circular.has(value)) context.circular.set(value, context.circular.size + 1);
    return style(`[Circular *${context.circular.get(value)}]`, "special");
  }

  const name = janisConstructorName(value), types = janisTypes;
  let tag = value[Symbol.toStringTag];
  if (typeof tag !== "string" || Object.prototype.propertyIsEnumerable.call(value, Symbol.toStringTag) || tag === name) tag = "";
  const isArray = Array.isArray(value), isTyped = types.isTypedArray(value);
  let keys = (context.showHidden ? Object.getOwnPropertyNames(value) : Object.keys(value))
    .filter((key) => !(isArray || isTyped) || !/^(?:0|[1-9][0-9]*)$/.test(key));
  keys.push(...Object.getOwnPropertySymbols(value).filter((key) => context.showHidden || Object.prototype.propertyIsEnumerable.call(value, key)));
  if (context.showHidden && (isArray || typeof value === "function")) keys = keys.filter((key) => key !== "prototype");
  let base = "", braces = ["{", "}"], entries = () => [], extra = false;
  const inner = (entry) => {
    context.indentation += 2;
    try { return janisInspectValue(context, entry, level + 1); } finally { context.indentation -= 2; }
  };
  const limited = (count, entry) => {
    const shown = Math.min(count, Math.max(0, context.maxArrayLength));
    const output = [];
    for (let index = 0; index < shown; index++) output.push(entry(index));
    if (count > shown) { output.push(janisMore(count - shown)); extra = true; }
    return output;
  };
  if (isArray) {
    braces = [`${name !== "Array" || tag ? janisPrefix(name, tag, "Array", `(${value.length})`) : ""}[`, "]"];
    if (value.length === 0 && keys.length === 0) return `${braces[0]}]`;
    entries = () => {
      const present = [];  // a run of holes is one entry
      for (let index = 0; index < value.length && present.length <= context.maxArrayLength; index++) {
        if (index in value) present.push(index);
        else if (present.at(-1)?.holes) present.at(-1).holes++;
        else present.push({ holes: 1 });
      }
      const output = limited(present.length, (at) => typeof present[at] === "object"
        ? style(`<${present[at].holes} empty item${present[at].holes > 1 ? "s" : ""}>`, "undefined") : janisInspectProperty(context, value, present[at], level, style, true));
      if (extra) output[output.length - 1] = janisMore(value.length - context.maxArrayLength);
      return output;
    };
  } else if (isTyped) {
    braces = [`${janisPrefix(name, tag, janisTypedArrayName.call(value), `(${value.length})`)}[`, "]"];
    if (value.length === 0 && keys.length === 0) return `${braces[0]}]`;
    entries = () => limited(value.length, (index) => janisInspectValue(context, value[index], level + 1));
  } else if (types.isSet(value)) {
    braces[0] = `${janisPrefix(name, tag, "Set", `(${value.size})`)}{`;
    const members = [...Set.prototype.values.call(value)];
    entries = () => limited(members.length, (index) => inner(members[index]));
  } else if (types.isMap(value)) {
    braces[0] = `${janisPrefix(name, tag, "Map", `(${value.size})`)}{`;
    const members = [...Map.prototype.entries.call(value)];
    entries = () => limited(members.length, (index) => `${inner(members[index][0])} => ${inner(members[index][1])}`);
  } else if (typeof value === "function") {
    const source = Function.prototype.toString.call(value);
    if (/^class\b/.test(source)) {
      const parent = Object.getPrototypeOf(value)?.name;
      base = `[class ${Object.hasOwn(value, "name") && value.name ? value.name : "(anonymous)"}${name !== "Function" && name !== null ? ` [${name}]` : ""}${parent ? ` extends ${parent}` : ""}]`;
    } else {
      const kind = Object.prototype.toString.call(value).slice(8, -1);
      base = `[${kind}${value.name ? `: ${value.name}` : " (anonymous)"}]${name === null ? " [null prototype]" : ""}`;
    }
    if (keys.length === 0) return style(base, "special");
  } else if (types.isArgumentsObject(value)) {
    braces[0] = "[Arguments] {";
  } else if (types.isRegExp(value) || types.isDate(value)) {
    const kind = types.isDate(value) ? "Date" : "RegExp", prefix = janisPrefix(name, tag, kind);
    base = `${prefix === `${kind} ` ? "" : prefix}${kind === "RegExp" ? RegExp.prototype.toString.call(value) : Number.isNaN(value.getTime()) ? "Invalid Date" : value.toISOString()}`;
    if (keys.length === 0 || level > context.depth) return style(base, kind.toLowerCase());
  } else if (types.isNativeError(value)) {
    base = janisInspectError(value, keys).replaceAll("\n", `\n${" ".repeat(context.indentation)}`);
    if (keys.length === 0) return base;
  } else if (types.isAnyArrayBuffer(value)) {
    braces[0] = `${janisPrefix(name, tag, "ArrayBuffer")}{`;
    const bytes = new Uint8Array(value), shown = Math.min(bytes.length, 50);
    entries = () => [`[Uint8Contents]: <${Array.from(bytes.subarray(0, shown), (byte) => byte.toString(16).padStart(2, "0")).join(" ")}${bytes.length > shown ? ` ... ${janisMore(bytes.length - shown, "byte").slice(4)}` : ""}>`,
      `[byteLength]: ${style(String(value.byteLength), "number")}`];
  } else if (types.isPromise(value)) {
    braces[0] = `${janisPrefix(name, tag, "Promise")}{`;
    entries = () => {
      const [state, result] = Dolly.promiseState(value);
      return state === "pending" ? [style("<pending>", "special")] : [state === "rejected" ? `${style("<rejected>", "special")} ${inner(result)}` : inner(result)];
    };
  } else if (types.isWeakSet(value) || types.isWeakMap(value)) {
    braces[0] = `${janisPrefix(name, tag, types.isWeakSet(value) ? "WeakSet" : "WeakMap")}{`;
    entries = () => [style("<items unknown>", "special")];
  } else if (types.isModuleNamespaceObject(value)) {
    braces[0] = "[Module: null prototype] {";
  } else if (types.isBoxedPrimitive(value)) {
    const primitive = value.valueOf(), kind = Object(primitive).constructor.name;
    if (kind === "String") keys = keys.filter((key) => !/^[0-9]+$/.test(String(key)));
    base = style(`[${kind}${name === kind ? "" : name === null ? " (null prototype)" : ` (${name})`}: ${janisInspectValue({ ...context, colors: false }, primitive, level)}]`, kind.toLowerCase());
    if (keys.length === 0) return base;
  } else {
    if (name !== "Object" || tag) braces[0] = `${janisPrefix(name, tag, "Object")}{`;
    if (keys.length === 0) return `${braces[0]}}`;
  }
  if (level > context.depth) return style(`[${isArray ? "Array" : (name ?? "Object: null prototype")}${tag ? ` [${tag}]` : ""}]`, "special");

  context.seen.push(value);
  context.currentDepth = level;
  const output = entries();
  if (context.sorted) keys.sort(typeof context.sorted === "function" ? context.sorted : undefined);
  for (const key of keys) output.push(janisInspectProperty(context, value, key, level, style, false));
  context.seen.pop();
  if (context.circular.has(value)) {
    const reference = style(`<ref *${context.circular.get(value)}>`, "special");
    if (base === "") braces[0] = `${reference} ${braces[0]}`; else base = `${reference} ${base}`;
  }
  if (output.length === 0) return `${base ? `${base} ` : ""}${braces[0]}${braces[1]}`;
  return janisLayout(context, output, base, braces, isArray || isTyped, level, value, extra);
}
function janisInspectProperty(context, object, key, level, style, isEntry) {
  const descriptor = Object.getOwnPropertyDescriptor(object, key) ?? { value: object[key], enumerable: true };
  let text;
  context.indentation += 2;
  if (!descriptor.get && !descriptor.set) text = janisInspectValue(context, descriptor.value, level + 1);
  else if (context.getters && descriptor.get) text = `${style("[Getter]", "special")} ${janisInspectValue(context, object[key], level + 1)}`;
  else text = style(descriptor.get ? descriptor.set ? "[Getter/Setter]" : "[Getter]" : "[Setter]", "special");
  context.indentation -= 2;
  if (isEntry) return text;
  const label = typeof key === "symbol" ? `[${style(String(key), "symbol")}]` : key === "__proto__" ? "['__proto__']"
    : !descriptor.enumerable ? `[${key}]` : /^[A-Za-z_][A-Za-z_0-9]*$/.test(key) ? key : style(janisQuote(key), "string");
  return `${label}: ${text}`;
}
function janisInspect(value, options, depth, colors) {
  const given = options !== null && typeof options === "object" ? options
    : { showHidden: options, ...(depth !== undefined && { depth }), ...(colors !== undefined && { colors }) };
  const context = { ...janisInspectDefaults };
  for (const name of Object.keys(janisInspectDefaults)) if (given[name] !== undefined) context[name] = given[name];
  for (const name of ["depth", "maxArrayLength", "maxStringLength", "breakLength"]) context[name] = given[name] === null ? Infinity : context[name];
  if (context.compact === true) context.compact = 3; else if (context.compact === false) context.compact = 0;
  return janisInspectValue(Object.assign(context, { seen: [], circular: new Map(), indentation: 0, currentDepth: 0 }), value, 0);
}
Object.assign(janisInspect, { custom: janisInspectCustom, defaultOptions: janisInspectDefaults, colors: janisAnsi, styles: janisInspectStyles });

Object.defineProperty(URL.prototype, janisInspectCustom, { value(depth, options, inspect) {
  if (depth < 0) return this;
  const shown = new class URL {};
  for (const name of ["href", "origin", "protocol", "username", "password", "host", "hostname", "port", "pathname", "search", "searchParams", "hash"]) shown[name] = this[name];
  return inspect(shown, options);
} });
Object.defineProperty(URLSearchParams.prototype, janisInspectCustom, { value(depth, options, inspect) {
  const entries = [...this].map(([name, value]) => `${inspect(name, options)} => ${inspect(value, options)}`);
  return entries.length ? `URLSearchParams { ${entries.join(", ")} }` : "URLSearchParams {}";
} });

Object.defineProperty(Buffer.prototype, janisInspectCustom, { value() {
  const shown = Array.from(this.subarray(0, 50), (byte) => byte.toString(16).padStart(2, "0")).join(" ");
  return `<${this.constructor === Buffer ? "Buffer" : this.constructor.name} ${shown}${this.length > 50 ? ` ... ${janisMore(this.length - 50, "byte").slice(4)}` : ""}>`;
} });

// Whether an object's text is the language's own, which %s shows inspected instead.
function janisBuiltInText(value) {
  let object = value;
  while (object !== null && !Object.hasOwn(object, "toString")) object = Object.getPrototypeOf(object);
  const maker = object !== null && Object.hasOwn(object, "constructor") ? object.constructor : undefined;
  return object === null || (typeof maker === "function" && globalThis[maker.name] === maker);
}
function janisFormatWithOptions(options, ...args) {
  const inspected = (value) => typeof value === "string" ? value : janisInspect(value, options);
  if (typeof args[0] !== "string" || args.length === 1) return args.map(inspected).join(" ");
  const format = args.shift();
  let index = 0;
  const text = format.replace(/%[sdijoOfc%]/g, (token) => {
    if (token === "%%") return "%";
    if (index === args.length) return token;
    const value = args[index++], number = (convert) => typeof value === "symbol" ? "NaN" : janisInspect(convert(value));
    switch (token) {
      case "%s": return typeof value === "bigint" || typeof value === "number" ? janisInspect(value)
        : typeof value === "object" && value !== null && janisBuiltInText(value) ? janisInspect(value, { ...options, depth: 0, colors: false }) : String(value);
      case "%d": return number((given) => typeof given === "bigint" ? given : Number(given));
      case "%i": return number((given) => typeof given === "bigint" ? given : Number.parseInt(given, 10));
      case "%f": return number(Number.parseFloat);
      case "%j": try { return JSON.stringify(value); } catch { return "[Circular]"; }
      case "%o": return janisInspect(value, { ...options, showHidden: true, depth: 4 });
      case "%O": return janisInspect(value, options);
      default: return "";
    }
  });
  return [text, ...args.slice(index).map(inspected)].join(" ");
}
// util.styleText: text in one style or several, plain where the stream is no terminal unless told otherwise.
function janisStyleText(styles, text, { validateStream = true, stream = process.stdout } = {}) {
  const names = [styles].flat();
  for (const name of names) if (name !== "none" && !janisAnsi[name])
    throw Object.assign(new TypeError(`The argument 'format' must be one of: ${Object.keys(janisAnsi).join(", ")}. Received ${janisInspect(name)}`), { code: "ERR_INVALID_ARG_VALUE" });
  if (validateStream && !janisColors(stream)) return text;
  return names.filter((name) => name !== "none").reduceRight((painted, name) => janisPaint(painted, name), text);
}
const janisColors = (stream) => Boolean(process.env.FORCE_COLOR && process.env.FORCE_COLOR !== "0") ||
  Boolean(stream?.isTTY) && !process.env.NO_COLOR && process.env.TERM !== "dumb";

// util.parseArgs: long and short options of type "string" or "boolean", with
// multiple and default; --name=value, grouped short flags, "--"; strict unless
// told otherwise. No tokens.
function janisParseArgs({ args = process.argv.slice(2), options = {}, strict = true, allowPositionals = !strict } = {}) {
  const fail = (code, message) => { throw Object.assign(new TypeError(message), { code }); };
  const values = Object.create(null), positionals = [];
  const longOf = (short) => Object.keys(options).find((name) => options[name].short === short) ?? short;
  const store = (name, value, given) => {
    const option = options[name];
    if (strict) {
      if (!option) fail("ERR_PARSE_ARGS_UNKNOWN_OPTION", `Unknown option '${given}'`);
      if ((option.type === "string") !== (typeof value === "string")) {
        fail("ERR_PARSE_ARGS_INVALID_OPTION_VALUE", option.type === "string"
          ? `Option '${given} <value>' argument missing` : `Option '${given}' does not take an argument`);
      }
    }
    if (option?.multiple) (values[name] ??= []).push(value);
    else values[name] = value;
  };
  const queue = [...args].map(String);
  while (queue.length) {
    const arg = queue.shift();
    if (arg === "--") {
      if (queue.length && !allowPositionals) fail("ERR_PARSE_ARGS_UNEXPECTED_POSITIONAL", `Unexpected argument '${queue[0]}'. This command does not take positional arguments`);
      positionals.push(...queue.splice(0));
      break;
    }
    let name, value, given;
    if (arg.startsWith("--") && arg.length > 2) {
      const equals = arg.indexOf("=");
      name = equals < 0 ? arg.slice(2) : arg.slice(2, equals);
      given = `--${name}`;
      if (equals >= 0) value = arg.slice(equals + 1);
    } else if (arg.startsWith("-") && arg.length > 1) {
      // A group: every flag but the last is boolean; the last may take the value.
      for (const short of arg.slice(1, -1)) {
        if (options[longOf(short)]?.type === "string") { queue.unshift(arg.slice(arg.indexOf(short) + 1)); name = longOf(short); given = `-${short}`; break; }
        store(longOf(short), true, `-${short}`);
      }
      if (name === undefined) { name = longOf(arg.at(-1)); given = `-${arg.at(-1)}`; }
    } else {
      if (!allowPositionals) fail("ERR_PARSE_ARGS_UNEXPECTED_POSITIONAL", `Unexpected argument '${arg}'. This command does not take positional arguments`);
      positionals.push(arg);
      continue;
    }
    if (value === undefined && options[name]?.type === "string" && queue.length) {
      value = queue.shift();
      if (strict && value.startsWith("-") && value.length > 1) fail("ERR_PARSE_ARGS_INVALID_OPTION_VALUE", `Option '${given}' argument is ambiguous`);
    }
    store(name, value ?? true, given);
  }
  for (const [name, option] of Object.entries(options)) {
    if (option.default !== undefined && values[name] === undefined) values[name] = option.default;
  }
  return { values, positionals };
}
const janisUtil = {
  parseArgs: janisParseArgs,
  parseEnv: (text) => janisParseEnv(text),
  isDeepStrictEqual: (left, right) => janisDeepEqual(left, right, true),
  inspect: janisInspect,
  format: (...args) => janisFormatWithOptions({}, ...args),
  formatWithOptions: (options, ...args) => janisFormatWithOptions(options, ...args),
  styleText: janisStyleText,
  promisify: (fn) => (...args) => new Promise((resolve, reject) => fn(...args, (error, value) => error ? reject(error) : resolve(value))),
  callbackify: (fn) => (...args) => { const callback = args.pop(); Promise.resolve(fn(...args)).then((value) => callback(null, value), callback); },
  inherits: (constructor, superConstructor) => { Object.setPrototypeOf(constructor.prototype, superConstructor.prototype); Object.setPrototypeOf(constructor, superConstructor); },
  types: janisTypes,
  isArray: Array.isArray,
  TextEncoder,
  TextDecoder,
  deprecate: (fn) => fn,
  debuglog: () => () => {},
  stripVTControlCharacters: janisPlain,
};

// Calls back once: when the stream ends or finishes, errors, or closes early.
function streamFinished(stream, options, callback = options) {
  const prematureClose = () => Object.assign(new Error("Premature close"), { code: "ERR_STREAM_PREMATURE_CLOSE" });
  const listeners = { end: () => settle(), finish: () => settle(), error: settle, close: () => settle(prematureClose()) };
  const cleanup = () => { for (const name in listeners) stream.off(name, listeners[name]); };
  function settle(error) { cleanup(); callback(error); }
  if (stream.readableEnded || stream.writableFinished) queueMicrotask(settle);
  else if (stream.destroyed) queueMicrotask(() => settle(prematureClose()));
  else for (const name in listeners) stream.on(name, listeners[name]);
  return cleanup;
}
function streamPipeline(...streams) {
  const callback = streams.pop();
  let settled = false;
  const settle = error => {
    if (settled) return;
    settled = true;
    if (error) for (const stream of streams) stream.destroy?.();
    callback(error);
  };
  streams.forEach((stream, index) => {
    if (index + 1 < streams.length) stream.pipe(streams[index + 1]);
    stream.on("error", settle);
  });
  streamFinished(streams.at(-1), settle);
  return streams.at(-1);
}
const janisStream = Object.assign(JanisStream, {
  Stream: JanisStream,
  Readable: JanisReadable,
  Writable: JanisWritable,
  Duplex: JanisDuplex,
  Transform: JanisTransform,
  PassThrough: JanisPassThrough,
  pipeline: streamPipeline,
  finished: streamFinished,
  getDefaultHighWaterMark: (objectMode) => objectMode ? 16 : 65536,
  isReadable: (stream) => Boolean(stream) && stream.readable !== false && !stream.destroyed && !stream.readableEnded,
  isWritable: (stream) => Boolean(stream) && stream.writable !== false && !stream.destroyed && !stream.writableEnded,
});
const settledBy = operation => (...args) => new Promise((resolve, reject) =>
  operation(...args, error => error ? reject(error) : resolve()));
const janisStreamPromises = { pipeline: settledBy(streamPipeline), finished: settledBy(streamFinished) };
janisStream.promises = janisStreamPromises;
async function streamBuffer(stream) {
  const chunks = [];
  for await (const chunk of stream) chunks.push(Buffer.from(chunk));
  return Buffer.concat(chunks);
}
const janisStreamConsumers = {
  buffer: streamBuffer,
  text: async (stream) => (await streamBuffer(stream)).toString(),
  json: async (stream) => JSON.parse((await streamBuffer(stream)).toString()),
  arrayBuffer: async (stream) => (await streamBuffer(stream)).slice().buffer,
};

function janisDiagnosticChannel(name) {
  return {
    name,
    hasSubscribers: false,
    publish() {},
    subscribe() {},
    unsubscribe() {},
    bindStore() {},
    unbindStore() {},
    runStores(_context, callback, thisArg, ...args) {
      return callback.apply(thisArg, args);
    },
  };
}
const janisDiagnosticsChannel = {
  channel: janisDiagnosticChannel,
  hasSubscribers: () => false,
  subscribe() {},
  unsubscribe() {},
  tracingChannel(name) {
    const tracing = {
      start: janisDiagnosticChannel(`${name}:start`),
      end: janisDiagnosticChannel(`${name}:end`),
      asyncStart: janisDiagnosticChannel(`${name}:asyncStart`),
      asyncEnd: janisDiagnosticChannel(`${name}:asyncEnd`),
      error: janisDiagnosticChannel(`${name}:error`),
      hasSubscribers: false,
      traceSync(callback, context, thisArg, ...args) {
        return callback.apply(thisArg, args);
      },
      tracePromise(callback, context, thisArg, ...args) {
        return Promise.resolve(callback.apply(thisArg, args));
      },
      traceCallback(callback, position, context, thisArg, ...args) {
        return callback.apply(thisArg, args);
      },
    };
    return tracing;
  },
};

const janisQuerystring = {
  stringify(value = {}) {
    const parameters = new URLSearchParams();
    for (const [name, item] of Object.entries(value)) {
      if (Array.isArray(item)) for (const entry of item) parameters.append(name, entry);
      else parameters.append(name, item ?? "");
    }
    return parameters.toString();
  },
  parse(value = "") {
    const result = Object.create(null);
    for (const [name, item] of new URLSearchParams(String(value))) {
      if (!(name in result)) result[name] = item;
      else if (Array.isArray(result[name])) result[name].push(item);
      else result[name] = [result[name], item];
    }
    return result;
  },
  escape: encodeURIComponent,
  unescape: decodeURIComponent,
};
janisQuerystring.encode = janisQuerystring.stringify;
janisQuerystring.decode = janisQuerystring.parse;

class JanisUndiciDispatcher extends JanisEventEmitter {
  close() { return Promise.resolve(); }
  destroy() { return Promise.resolve(); }
  dispatch() { throw new Error("Janis dispatches HTTP through global fetch"); }
}
class JanisUndiciAgent extends JanisUndiciDispatcher {}
let janisGlobalDispatcher = new JanisUndiciAgent();
const janisUndici = {
  Dispatcher: JanisUndiciDispatcher,
  Agent: JanisUndiciAgent,
  Client: JanisUndiciAgent,
  Pool: JanisUndiciAgent,
  ProxyAgent: JanisUndiciAgent,
  EnvHttpProxyAgent: JanisUndiciAgent,
  setGlobalDispatcher(dispatcher) { janisGlobalDispatcher = dispatcher; },
  getGlobalDispatcher() { return janisGlobalDispatcher; },
  // Pi calls install() to keep Node's global fetch and its dispatcher paired.
  // Janis fetch has no socket dispatcher: it already terminates at Dolly.http.
  install() {},
  fetch: (...args) => globalThis.fetch(...args),
  Headers,
  Response,
  FormData,
};

class JanisAsyncLocalStorage {
  #store;
  disable() { this.#store = undefined; }
  enterWith(store) { this.#store = store; }
  getStore() { return this.#store; }
  run(store, callback, ...args) {
    const previous = this.#store;
    this.#store = store;
    try { return callback(...args); } finally { this.#store = previous; }
  }
  exit(callback, ...args) { return this.run(undefined, callback, ...args); }
  static bind(callback) { return callback; }
  static snapshot() { return (callback, ...args) => callback(...args); }
}
class JanisAsyncResource {
  runInAsyncScope(callback, thisArg, ...args) { return callback.apply(thisArg, args); }
  emitDestroy() { return this; }
  asyncId() { return 1; }
  triggerAsyncId() { return 0; }
  static bind(callback) { return callback; }
}
const janisAsyncHooks = {
  AsyncLocalStorage: JanisAsyncLocalStorage,
  AsyncResource: JanisAsyncResource,
  createHook: () => ({ enable() { return this; }, disable() { return this; } }),
  executionAsyncId: () => 1,
  triggerAsyncId: () => 0,
  executionAsyncResource: () => ({}),
};

// Node's console: util.format's text, a line each, to the streams a program may replace.
// Its write to a pipe nobody reads is dropped, where the stream's own reports it.
const janisConsoleWritten = () => {};
class JanisConsole {
  #indentation = "";
  #counts = new Map();
  #timers = new Map();
  constructor(stdout, stderr = stdout) {
    if (stdout?.stdout) ({ stdout, stderr = stdout } = stdout);
    const print = (stream, values) => {
      const target = stream(), text = janisFormatWithOptions({ colors: janisColors(target) }, ...values);
      target.write(`${this.#indentation}${this.#indentation ? text.replaceAll("\n", `\n${this.#indentation}`) : text}\n`, undefined, janisConsoleWritten);
    };
    const out = (...values) => print(() => stdout ?? process.stdout, values), error = (...values) => print(() => stderr ?? process.stderr, values);
    const elapsed = (label) => {
      const spent = performance.now() - this.#timers.get(label);
      return `${label}: ${spent < 1000 ? `${Number(spent.toFixed(3))}ms` : `${(spent / 1000).toFixed(3)}s`}`;
    };
    // Bound, since programs pass console.log on as a function.
    Object.assign(this, {
      log: out, info: out, debug: out, warn: error, error,
      dir: (value, options) => out(janisInspect(value, { customInspect: false, colors: janisColors(stdout ?? process.stdout), ...options })),
      dirxml: out,
      trace: (...values) => error(`Trace${values.length ? `: ${janisFormatWithOptions({}, ...values)}` : ""}\n${new Error().stack.split("\n").slice(2).join("\n")}`),
      assert: (value, ...values) => {
        if (!value) error(...(typeof values[0] === "string" ? [`Assertion failed: ${values.shift()}`, ...values] : ["Assertion failed", ...values]));
      },
      count: (label = "default") => {
        this.#counts.set(label, (this.#counts.get(label) ?? 0) + 1);
        out(`${label}: ${this.#counts.get(label)}`);
      },
      countReset: (label = "default") => { this.#counts.delete(label); },
      group: (...values) => { if (values.length) out(...values); this.#indentation += "  "; },
      groupEnd: () => { this.#indentation = this.#indentation.slice(2); },
      time: (label = "default") => { this.#timers.set(label, performance.now()); },
      timeLog: (label = "default", ...values) => { if (this.#timers.has(label)) out(elapsed(label), ...values); },
      timeEnd: (label = "default") => { if (this.#timers.has(label)) out(elapsed(label)); this.#timers.delete(label); },
      table: (value, columns) => out(value !== null && typeof value === "object" ? janisTable(value, columns) : value),
    });
    this.groupCollapsed = this.group;
  }
}
function janisTable(value, columns) {
  const isMap = value instanceof Map, rows = isMap || value instanceof Set
    ? [...value.entries()].map(([key, entry], index) => [index, isMap ? { Key: key, Values: entry } : entry]) : Object.entries(value);
  const names = columns ?? [...new Set(rows.flatMap(([, row]) => row !== null && typeof row === "object" ? Object.keys(row) : []))];
  const plain = columns === undefined && rows.some(([, row]) => row === null || typeof row !== "object");
  const cell = (entry) => janisInspect(entry, { depth: entry !== null && typeof entry === "object" && Object.keys(entry).length > 2 ? -1 : 0 });
  const lines = [[isMap || value instanceof Set ? "(iteration index)" : "(index)", ...names, ...(plain ? ["Values"] : [])],
    ...rows.map(([index, row]) => {
      const isObject = row !== null && typeof row === "object";
      return [String(index), ...names.map((name) => isObject && Object.hasOwn(row, name) ? cell(row[name]) : ""), ...(plain ? [isObject ? "" : cell(row)] : [])];
    })];
  const widths = lines[0].map((_, column) => Math.max(...lines.map((line) => line[column].length)) + 2);
  const rule = (left, middle, right) => left + widths.map((width) => "─".repeat(width)).join(middle) + right;
  const drawn = lines.map((line) => `│${line.map((text, column) => ` ${text.padEnd(widths[column] - 1)}`).join("│")}│`);
  return [rule("┌", "┬", "┐"), drawn[0], rule("├", "┼", "┤"), ...drawn.slice(1), rule("└", "┴", "┘")].join("\n");
}
globalThis.console = new JanisConsole();
console.Console = JanisConsole;

class JanisReadableStream {
  constructor(source = {}) {
    this.source = source;
    this.queue = [];
    this.done = false;
    this.waiters = [];
    const controller = {
      enqueue: (value) => { this.queue.push(value); this.#wake(); },
      close: () => { this.done = true; this.#wake(); },
      error: (error) => { this.error = error; this.done = true; this.#wake(); },
      desiredSize: 1,
    };
    this.controller = controller;
    source.start?.(controller);
  }
  #wake() { for (const wake of this.waiters.splice(0)) wake(); }
  getReader() {
    return {
      read: async () => {
        if (!this.queue.length && !this.done) {
          this.source.pull?.(this.controller);
          if (!this.queue.length && !this.done) {
            await new Promise((resolve) => this.waiters.push(resolve));
          }
        }
        if (this.error) throw this.error;
        return this.queue.length
          ? { value: this.queue.shift(), done: false }
          : { value: undefined, done: true };
      },
      cancel: async (reason) => this.cancel(reason),
      releaseLock() {},
    };
  }
  async cancel(reason) { this.done = true; await this.source.cancel?.(reason); this.#wake(); }
  // A failed source or sink aborts the other side and rejects, as in Node.
  async pipeTo(destination) {
    const writer = destination.getWriter();
    try {
      for await (const chunk of this) await writer.write(chunk);
      await writer.close();
    } catch (error) {
      await writer.abort(error);
      throw error;
    }
  }
  pipeThrough({ writable, readable }) {
    this.pipeTo(writable).catch(() => {});
    return readable;
  }
  [Symbol.asyncIterator]() {
    const reader = this.getReader();
    return { next: () => reader.read(), return: async () => { await reader.cancel(); return { done: true }; } };
  }
}
// Sink calls run one at a time, each after the previous settled.
class JanisWritableStream {
  constructor(sink = {}) {
    this.sink = sink;
    this.queue = Promise.resolve().then(() => sink.start?.());
  }
  getWriter() {
    const run = (operation) => {
      const result = this.queue.then(operation);
      this.queue = result.catch(() => {});
      return result;
    };
    return {
      write: (chunk) => run(() => this.sink.write?.(chunk)),
      close: () => run(() => this.sink.close?.()),
      abort: (reason) => run(() => this.sink.abort?.(reason)),
      ready: Promise.resolve(),
      closed: Promise.resolve(),
      releaseLock() {},
    };
  }
}
class JanisTransformStream {
  constructor(transformer = {}) {
    let output;
    this.readable = new JanisReadableStream({ start(controller) { output = controller; } });
    const controller = {
      enqueue: (chunk) => output.enqueue(chunk),
      error: (reason) => output.error(reason),
      terminate: () => output.close(),
      desiredSize: 1,
    };
    this.writable = new JanisWritableStream({
      start: () => transformer.start?.(controller),
      write: (chunk) => transformer.transform ? transformer.transform(chunk, controller) : controller.enqueue(chunk),
      close: async () => { await transformer.flush?.(controller); output.close(); },
      abort: (reason) => output.error(reason),
    });
  }
}
globalThis.ReadableStream ??= JanisReadableStream;
globalThis.WritableStream ??= JanisWritableStream;
globalThis.TransformStream ??= JanisTransformStream;
const janisStreamWeb = {
  ReadableStream: globalThis.ReadableStream,
  WritableStream: globalThis.WritableStream,
  TransformStream: globalThis.TransformStream,
};

// node:vm: a context is another realm, and its object's properties are that realm's globals.
// The two are brought together before and after each script, not while one runs.
const janisContexts = new WeakMap();
function janisSyncContext({ global, seen, names }, sandbox) {
  for (const [from, to] of [[sandbox, global], [global, sandbox]]) {
    for (const name of Reflect.ownKeys(from)) {
      const descriptor = Object.getOwnPropertyDescriptor(from, name);
      if (from === global && names.has(name) && !seen.has(name)) {
        if (names.get(name) === descriptor.value) continue;
        names.delete(name);
      }
      if ("value" in descriptor ? seen.has(name) && Object.is(seen.get(name), descriptor.value) : Object.hasOwn(to, name)) continue;
      Object.defineProperty(to, name, { ...descriptor, configurable: true });
      seen.set(name, descriptor.value);
    }
  }
  for (const name of seen.keys()) if (!Object.hasOwn(global, name) || !Object.hasOwn(sandbox, name)) {
    delete global[name];
    delete sandbox[name];
    seen.delete(name);
  }
}
const janisScriptName = (options) => String((typeof options === "string" ? options : options?.filename) ?? "evalmachine.<anonymous>");
const janisVm = {
  runInThisContext: (source, options) => Dolly.evaluate(String(source), janisScriptName(options)),
  runInNewContext: (source, sandbox, options) => janisVm.runInContext(source, janisVm.createContext(sandbox), options),
  runInContext(source, sandbox, options) {
    const context = janisContexts.get(sandbox);
    if (!context) throw Object.assign(new TypeError('The "contextifiedObject" argument must be an vm.Context'), { code: "ERR_INVALID_ARG_TYPE" });
    janisSyncContext(context, sandbox);
    try { return context.evaluate(String(source), janisScriptName(options)); }
    finally { janisSyncContext(context, sandbox); }
  },
  createContext(sandbox = {}) {
    if (!janisContexts.has(sandbox)) {
      const evaluate = Dolly.createRealm(), global = evaluate("this", "node:vm");
      janisStackTraces(global.Error);
      janisContexts.set(sandbox, { evaluate, global, seen: new Map(), names: new Map(Reflect.ownKeys(global).map((name) => [name, global[name]])) });
    }
    return sandbox;
  },
  isContext: (sandbox) => janisContexts.has(sandbox),
  compileFunction(source, parameters = [], options = {}) {
    const text = `(function (${parameters.join(", ")}) {${source}\n})`;
    return options.parsingContext ? janisVm.runInContext(text, options.parsingContext, options) : janisVm.runInThisContext(text, options);
  },
};
janisVm.Script = class Script {
  #source; #options;
  constructor(source, options) { this.#source = String(source); this.#options = options; }
  runInThisContext() { return janisVm.runInThisContext(this.#source, this.#options); }
  runInContext(context) { return janisVm.runInContext(this.#source, context, this.#options); }
  runInNewContext(context) { return janisVm.runInNewContext(this.#source, context, this.#options); }
  createCachedData() { return Buffer.alloc(0); }
};

const janisV8 = {
  getCachedDataVersionTag: () => 0,
  getHeapStatistics: () => ({}),
  getHeapSpaceStatistics: () => [],
  getHeapSnapshot: unsupported("heap snapshots"),
  setFlagsFromString() {},
  serialize: (value) => Buffer.from(Dolly.serialize(value)),
  deserialize: (value) => Dolly.deserialize(new Uint8Array(value.buffer, value.byteOffset, value.byteLength)),
};

const janisDns = {
  lookup(_hostname, options, callback) {
    if (typeof options === "function") callback = options;
    queueMicrotask(() => callback?.(Object.assign(new Error("Janis has no DNS socket API"), { code: "ENOSYS" })));
  },
  promises: {
    lookup: async () => { throw Object.assign(new Error("Janis has no DNS socket API"), { code: "ENOSYS" }); },
  },
};

class JanisModule {
  constructor(id = "", parent = null) {
    this.id = String(id);
    this.filename = this.id;
    this.path = dirname(this.filename);
    this.exports = {};
    this.loaded = false;
    this.parent = parent;
    this.children = [];
    this.paths = JanisModule._nodeModulePaths(this.path);
    parent?.children?.push(this);
    this.require = createJanisRequire(this.filename, this);
  }
  load(filename) {
    const extension = Object.keys(janisExtensions).filter((name) => filename.endsWith(name)).sort((a, b) => b.length - a.length)[0];
    janisExtensions[extension ?? ".js"](this, filename);
    this.loaded = true;
  }
  _compile(source, filename) {
    const detected = janisDetectedCommonJs.get(filename);
    janisDetectedCommonJs.delete(filename);
    const compiled = detected?.source === source ? detected.compiled : janisCompileCommonJs(source, filename);
    compiled.call(this.exports, this.exports, this.require, this, filename, filename.startsWith("/") ? dirname(filename) : ".");
  }
  // require() goes through these two, which programs replace to answer for a module or to map its name.
  static _load(specifier, parent) {
    if (janisIsBuiltin(String(specifier))) return globalThis.__janisBuiltin(specifier);
    const resolved = JanisModule._resolveFilename(String(specifier), parent);
    const cached = janisRequireCache[resolved];
    if (cached) return cached.exports;
    const child = new JanisModule(resolved, parent);
    janisRequireCache[resolved] = child;
    try { child.load(resolved); }
    catch (error) {
      delete janisRequireCache[resolved];
      throw error;
    }
    return child.exports;
  }
  static _resolveFilename(specifier, parent) { return janisResolveRequire(String(specifier), parent?.filename ?? resolvePath("index.js")); }
  static _nodeModulePaths(from) {
    const paths = [];
    let directory = resolvePath(from);
    for (;;) {
      paths.push(janisPath.join(directory, "node_modules"));
      const parent = dirname(directory);
      if (parent === directory) break;
      directory = parent;
    }
    return paths;
  }
}

const janisBuiltinModuleNames = [
  "assert", "assert/strict", "async_hooks", "buffer", "child_process",
  "cluster", "console", "constants", "crypto", "diagnostics_channel", "dns", "dns/promises", "events",
  "fs", "fs/promises", "http", "http2", "https", "inspector", "module", "net", "os",
  "path", "path/posix", "path/win32", "perf_hooks", "process", "querystring", "readline", "readline/promises", "repl", "sqlite",
  "stream", "stream/consumers", "stream/promises", "stream/web", "string_decoder", "timers",
  "timers/promises", "tls", "tty", "url", "util", "util/types", "v8", "vm",
  "worker_threads", "zlib", "undici",
];

// "test" alone is a package's name: only node:test is built in.
const janisIsBuiltin = (specifier) => specifier === "node:test" || janisBuiltinModuleNames.includes(specifier.replace(/^node:/, ""));

function janisModuleFile(candidate) {
  return [candidate, `${candidate}.js`, `${candidate}.mjs`, `${candidate}.cjs`,
    `${candidate}/index.js`, `${candidate}/index.mjs`].find(isFile);
}

// Matching conditions are tried in the exports object's own key order.
function janisExportTarget(value, conditions) {
  if (typeof value === "string") return value;
  const candidates = Array.isArray(value) ? value : value && typeof value === "object"
    ? Object.keys(value).filter((key) => conditions.includes(key)).map((key) => value[key]) : [];
  for (const candidate of candidates) {
    const target = janisExportTarget(candidate, conditions);
    if (target !== undefined) return target;
  }
  return undefined;
}

function janisMappedTarget(map, key, conditions) {
  if (Object.hasOwn(map, key)) return janisExportTarget(map[key], conditions);
  let best;
  for (const pattern of Object.keys(map)) {
    const star = pattern.indexOf("*");
    if (star < 0 || pattern.indexOf("*", star + 1) >= 0) continue;
    const prefix = pattern.slice(0, star);
    const suffix = pattern.slice(star + 1);
    if (!key.startsWith(prefix) || !key.endsWith(suffix) ||
        key.length < prefix.length + suffix.length) continue;
    const target = janisExportTarget(map[pattern], conditions);
    if (target === undefined || (best && prefix.length <= best.prefix.length)) continue;
    best = {
      prefix,
      match: key.slice(prefix.length, key.length - suffix.length),
      target,
    };
  }
  return best?.target?.replaceAll("*", () => best.match);
}

const janisConditions = (forRequire) => [forRequire ? "require" : "import", "node", "default"];

function janisPackageExport(exportsValue, subpath, conditions) {
  const key = subpath ? `./${subpath}` : ".";
  if (typeof exportsValue === "string" || Array.isArray(exportsValue))
    return subpath ? undefined : janisExportTarget(exportsValue, conditions);
  if (!exportsValue || typeof exportsValue !== "object") return undefined;
  if (!Object.keys(exportsValue).some((entry) => entry.startsWith(".")))
    return subpath ? undefined : janisExportTarget(exportsValue, conditions);
  return janisMappedTarget(exportsValue, key, conditions);
}

function janisPackageImport(specifier, baseName, forRequire = false) {
  if (specifier === "#" || specifier.startsWith("#/")) {
    throw Object.assign(new Error(`Invalid package import specifier '${specifier}'`), {
      code: "ERR_INVALID_MODULE_SPECIFIER",
    });
  }
  let directory = String(baseName).startsWith("/") ? dirname(baseName) : Dolly.cwd();
  for (;;) {
    const manifestPath = janisPath.join(directory, "package.json");
    if (fsExists(manifestPath)) {
      let manifest;
      try { manifest = JSON.parse(fsRead(manifestPath, "utf8")); }
      catch (error) {
        throw Object.assign(new Error(`Invalid package manifest '${manifestPath}': ${error.message}`), {
          code: "ERR_INVALID_PACKAGE_CONFIG",
        });
      }
      const target = manifest.imports && typeof manifest.imports === "object"
        ? janisMappedTarget(manifest.imports, specifier, janisConditions(forRequire))
        : undefined;
      if (target === undefined) {
        throw Object.assign(new Error(`Package import '${specifier}' is not defined by '${manifestPath}'`), {
          code: "ERR_PACKAGE_IMPORT_NOT_DEFINED",
        });
      }
      if (!target.startsWith("./"))
        return janisResolveModule(target, manifestPath, forRequire);
      const candidate = normalizePath(directory, target);
      if (candidate !== directory && !candidate.startsWith(`${directory}/`)) {
        throw Object.assign(new Error(`Package import '${specifier}' escapes its package root`), {
          code: "ERR_INVALID_PACKAGE_TARGET",
        });
      }
      const resolved = janisModuleFile(candidate);
      if (resolved !== undefined) return resolved;
      throw Object.assign(new Error(`Cannot find package import '${specifier}'`), {
        code: "ERR_MODULE_NOT_FOUND",
      });
    }
    const parent = dirname(directory);
    if (parent === directory) break;
    directory = parent;
  }
  throw Object.assign(new Error(`Package import '${specifier}' has no package scope`), {
    code: "ERR_PACKAGE_IMPORT_NOT_DEFINED",
  });
}

// Node's format rules: the extension, then the nearest package.json "type". A
// file with neither is ambiguous: CommonJS unless it only parses as an ES module.
function janisModuleFormat(path) {
  if (path.endsWith(".mjs")) return "module";
  if (path.endsWith(".cjs")) return "commonjs";
  let directory = dirname(path);
  for (;;) {
    const manifestPath = janisPath.join(directory, "package.json");
    if (fsExists(manifestPath)) {
      let type;
      try { type = JSON.parse(fsRead(manifestPath, "utf8")).type; }
      catch (error) {
        throw Object.assign(new Error(`Invalid package manifest '${manifestPath}': ${error.message}`), {
          code: "ERR_INVALID_PACKAGE_CONFIG",
        });
      }
      return type === "module" || type === "commonjs" ? type : "ambiguous";
    }
    const parent = dirname(directory);
    if (parent === directory) return "ambiguous";
    directory = parent;
  }
}

// The wrapper detection compiled stays ready for the require that follows.
const janisDetectedCommonJs = new Map();
function janisCompileCommonJs(source, filename) {
  if (source.charCodeAt(0) === 0xfeff) source = source.slice(1);
  return Dolly.compileCommonJs(source.startsWith("#!") ? `//${source.slice(2)}` : source, filename);
}
function janisIsCommonJs(path) {
  const format = janisModuleFormat(path);
  if (format !== "ambiguous" || janisDetectedCommonJs.has(path)) return format !== "module";
  const source = Dolly.readFile(path);
  try { janisDetectedCommonJs.set(path, { source, compiled: janisCompileCommonJs(source, path) }); }
  catch (error) { if (error instanceof SyntaxError) return false; throw error; }
  return true;
}

// What Node's modules export and Janis's lack. An import statement that names one links, and
// finds undefined, as a program that asks for it does; it would otherwise stop at the import.
const janisAbsent = {
  async_hooks: "asyncWrapProviders",
  buffer: "Blob File resolveObjectURL transcode",
  child_process: "fork",
  crypto: "Certificate Cipher Cipheriv Decipher Decipheriv DiffieHellman DiffieHellmanGroup ECDH Hash Hmac KeyObject Sign Verify X509Certificate checkPrime " +
    "checkPrimeSync createCipheriv createDecipheriv createDiffieHellman createDiffieHellmanGroup createECDH createSecretKey createSign createVerify " +
    "diffieHellman generateKey generateKeyPair generateKeyPairSync generateKeySync generatePrime generatePrimeSync getCipherInfo getCiphers getCurves " +
    "getDiffieHellman getFips getHashes getRandomValues hash hkdf hkdfSync pbkdf2 pbkdf2Sync privateDecrypt privateEncrypt publicDecrypt publicEncrypt " +
    "randomFill randomInt scrypt scryptSync secureHeapUsed setEngine setFips sign verify",
  diagnostics_channel: "Channel",
  dns: "ADDRCONFIG ADDRGETNETWORKPARAMS ALL BADFAMILY BADFLAGS BADHINTS BADNAME BADQUERY BADRESP BADSTR CANCELLED CONNREFUSED DESTRUCTION EOF FILE FORMERR " +
    "LOADIPHLPAPI NODATA NOMEM NONAME NOTFOUND NOTIMP NOTINITIALIZED REFUSED Resolver SERVFAIL TIMEOUT V4MAPPED getDefaultResultOrder getServers " +
    "lookupService resolve resolve4 resolve6 resolveAny resolveCaa resolveCname resolveMx resolveNaptr resolveNs resolvePtr resolveSoa resolveSrv " +
    "resolveTlsa resolveTxt reverse setDefaultResultOrder setServers",
  events: "EventEmitterAsyncResource captureRejections init usingDomains",
  fs: "Dir F_OK FileReadStream FileWriteStream R_OK ReadStream W_OK WriteStream X_OK chown chownSync close cp cpSync exists fchmod fchmodSync fchown " +
    "fchownSync fdatasync fdatasyncSync futimes futimesSync lchmod lchmodSync lchown lchownSync lutimes lutimesSync open openAsBlob opendir opendirSync " +
    "read readv readvSync statfs statfsSync write writev writevSync",
  "fs/promises": "chown cp glob lchmod lchown lutimes opendir statfs watch",
  http: "CloseEvent MessageEvent WebSocket globalAgent maxHeaderSize setMaxIdleHTTPParsers validateHeaderName validateHeaderValue",
  http2: "Http2ServerRequest Http2ServerResponse createSecureServer createServer getDefaultSettings getPackedSettings getUnpackedSettings performServerHandshake " +
    "sensitiveHeaders",
  https: "globalAgent",
  module: "SourceMap findPackageJSON findSourceMap flushCompileCache getCompileCacheDir getSourceMapsSupport globalPaths register registerHooks runMain " +
    "setSourceMapsSupport stripTypeScriptTypes syncBuiltinESMExports",
  net: "SocketAddress Stream getDefaultAutoSelectFamily getDefaultAutoSelectFamilyAttemptTimeout setDefaultAutoSelectFamily " +
    "setDefaultAutoSelectFamilyAttemptTimeout",
  os: "getPriority loadavg machine networkInterfaces setPriority uptime",
  path: "matchesGlob",
  perf_hooks: "Performance PerformanceEntry PerformanceMark PerformanceMeasure PerformanceObserver PerformanceObserverEntryList PerformanceResourceTiming constants " +
    "createHistogram monitorEventLoopDelay",
  process: "abort allowedNodeEnvironmentFlags assert availableMemory binding config constrainedMemory cpuUsage debugPort dlopen domain execve finalization " +
    "getActiveResourcesInfo getegid geteuid getgid getgroups getuid hasUncaughtExceptionCaptureCallback initgroups moduleLoadList openStdin " +
    "reallyExit ref report setSourceMapsEnabled setUncaughtExceptionCaptureCallback setegid seteuid setgid setgroups setuid sourceMapsEnabled " +
    "threadCpuUsage umask unref",
  readline: "Interface clearScreenDown promises",
  stream: "addAbortSignal compose destroy duplexPair isDestroyed isDisturbed isErrored setDefaultHighWaterMark",
  "stream/consumers": "blob",
  "stream/web": "ByteLengthQueuingStrategy CompressionStream CountQueuingStrategy DecompressionStream ReadableByteStreamController ReadableStreamBYOBReader " +
    "ReadableStreamBYOBRequest ReadableStreamDefaultController ReadableStreamDefaultReader TextDecoderStream TextEncoderStream " +
    "TransformStreamDefaultController WritableStreamDefaultController WritableStreamDefaultWriter",
  timers: "active enroll unenroll",
  tls: "CLIENT_RENEG_LIMIT CLIENT_RENEG_WINDOW DEFAULT_CIPHERS DEFAULT_ECDH_CURVE DEFAULT_MAX_VERSION DEFAULT_MIN_VERSION SecureContext Server " +
    "convertALPNProtocols createSecurePair createServer getCACertificates getCiphers setDefaultCACertificates",
  url: "Url fileURLToPathBuffer resolve resolveObject",
  util: "MIMEParams MIMEType aborted debug diff getCallSite getCallSites getSystemErrorMap getSystemErrorMessage getSystemErrorName isBoolean isBuffer isDate " +
    "isError isFunction isNull isNullOrUndefined isNumber isObject isPrimitive isRegExp isString isSymbol isUndefined log setTraceSigInt " +
    "toUSVString transferableAbortController transferableAbortSignal",
  "util/types": "isBigIntObject isBooleanObject isCryptoKey isExternal isFloat16Array isKeyObject isNumberObject isProxy isStringObject isSymbolObject",
  v8: "DefaultDeserializer DefaultSerializer Deserializer GCProfiler Serializer cachedDataVersionTag getCppHeapStatistics getHeapCodeStatistics " +
    "isStringOneByteRepresentation promiseHooks queryObjects setHeapSnapshotNearHeapLimit startupSnapshot stopCoverage takeCoverage writeHeapSnapshot",
  vm: "constants createScript measureMemory",
  worker_threads: "BroadcastChannel MessageChannel MessagePort SHARE_ENV getEnvironmentData isInternalThread isMarkedAsUntransferable markAsUncloneable " +
    "markAsUntransferable moveMessagePortToContext postMessageToThread receiveMessageOnPort resourceLimits setEnvironmentData threadName",
  zlib: "ZstdCompress ZstdDecompress brotliCompress brotliCompressSync brotliDecompress brotliDecompressSync createBrotliCompress createBrotliDecompress " +
    "createDeflateRaw createInflateRaw createUnzip createZstdCompress createZstdDecompress deflate deflateRaw gunzip gzip inflate inflateRaw inflateRawSync " +
    "unzip unzipSync zstdCompress zstdCompressSync zstdDecompress zstdDecompressSync",
};

// An ES module view of a value, its default export plus its identifier keys.
function janisModuleView(expression, value, absent = "") {
  const names = value !== null && (typeof value === "object" || typeof value === "function")
    ? [...new Set([...Object.keys(value), ...absent.split(" ")])].filter((key) => key !== "default" && /^[A-Za-z_$][A-Za-z0-9_$]*$/.test(key)).sort()
    : [];
  return [`const value = ${expression};`, "export default value;",
    ...names.map((key) => `export const ${key} = value[${JSON.stringify(key)}];`), ""].join("\n");
}

// Synthetic module sources for the native loader: node: built-ins, and
// CommonJS files imported from ESM. Others load from their files.
globalThis.__janisModuleSource = (name) => {
  if (name.startsWith("node:")) {
    const builtin = name.slice("node:".length);
    return janisModuleView(`globalThis.__janisBuiltin(${JSON.stringify(builtin)})`, globalThis.__janisBuiltin(builtin), janisAbsent[builtin]);
  }
  if (!isFile(name)) throw Object.assign(new Error(`Cannot find module '${name}'`), { code: "ERR_MODULE_NOT_FOUND" });
  if (name.endsWith(".json") || !janisIsCommonJs(name)) return undefined;
  return janisModuleView(`globalThis.__janisRequireCjs(${JSON.stringify(name)})`, globalThis.__janisRequireCjs(name));
};

function janisResolveModule(specifier, baseName, forRequire = false) {
  specifier = String(specifier);
  if (specifier.startsWith("#"))
    return janisPackageImport(specifier, baseName, forRequire);
  if (specifier.startsWith("node:") && !janisIsBuiltin(specifier))
    throw Object.assign(new Error(`No such built-in module: ${specifier}`), { code: "ERR_UNKNOWN_BUILTIN_MODULE" });
  // import() of a file URL, as a program does with a path it resolved itself.
  if (specifier.startsWith("file:")) return fileURLToPath(specifier);
  if (janisIsBuiltin(specifier)) return `node:${specifier.replace(/^node:/, "")}`;
  // A relative import from text with no file of its own, "[eval]" or a Function's: from the
  // program's directory, or the working one.
  if (/^\.\.?\//.test(specifier)) {
    const program = globalThis.scriptPath;
    return resolvePath(program && !String(baseName).startsWith("[") ? dirname(resolvePath(program)) : Dolly.cwd(), specifier);
  }
  const parts = specifier.split("/");
  const packageParts = specifier.startsWith("@") ? 2 : 1;
  if (parts.length < packageParts || parts.slice(0, packageParts).some((part) =>
    !part || part === "." || part === ".." || part.includes("\\"))) {
    throw Object.assign(new Error(`Invalid bare module specifier '${specifier}'`), {
      code: "ERR_INVALID_MODULE_SPECIFIER",
    });
  }
  const packageName = parts.slice(0, packageParts).join("/");
  const subpath = parts.slice(packageParts).join("/");
  if (subpath.split("/").some((part) => part === "." || part === ".." || part.includes("\\"))) {
    throw Object.assign(new Error(`Invalid bare module specifier '${specifier}'`), {
      code: "ERR_INVALID_MODULE_SPECIFIER",
    });
  }

  // Programs tell an optional package that is absent by the code.
  const missing = () => forRequire
    ? Object.assign(new Error(`Cannot find module '${specifier}'\nRequire stack:\n- ${baseName}`), { code: "MODULE_NOT_FOUND", requireStack: [baseName] })
    : Object.assign(new Error(`Cannot find package '${specifier}' imported from ${baseName}`), { code: "ERR_MODULE_NOT_FOUND" });
  let directory = String(baseName).startsWith("/")
    ? dirname(baseName)
    : Dolly.cwd();
  const roots = [];
  for (;;) {
    roots.push(janisPath.join(directory, "node_modules"));
    const parent = dirname(directory);
    if (parent === directory) break;
    directory = parent;
  }
  roots.push("/usr/lib/node_modules");

  for (const root of roots) {
    const packageRoot = janisPath.join(root, packageName);
    const manifestPath = janisPath.join(packageRoot, "package.json");
    if (!fsExists(manifestPath)) continue;
    let manifest;
    try { manifest = JSON.parse(fsRead(manifestPath, "utf8")); }
    catch (error) {
      throw Object.assign(new Error(`Invalid package manifest '${manifestPath}': ${error.message}`), {
        code: "ERR_INVALID_PACKAGE_CONFIG",
      });
    }

    let target;
    if (manifest.exports !== undefined) {
      target = janisPackageExport(manifest.exports, subpath, janisConditions(forRequire));
      if (target === undefined) {
        throw Object.assign(new Error(`Package '${packageName}' does not export './${subpath}'`), {
          code: "ERR_PACKAGE_PATH_NOT_EXPORTED",
        });
      }
    } else {
      const resolved = janisRequireFile(janisPath.join(packageRoot, subpath));
      if (resolved !== undefined) return resolved;
      throw missing();
    }
    if (typeof target !== "string" || !target.startsWith("./")) {
      throw Object.assign(new Error(`Package '${packageName}' has an unsupported export target`), {
        code: "ERR_INVALID_PACKAGE_TARGET",
      });
    }
    const candidate = normalizePath(packageRoot, target);
    if (candidate !== packageRoot && !candidate.startsWith(`${packageRoot}/`)) {
      throw Object.assign(new Error(`Package '${packageName}' export escapes its package root`), {
        code: "ERR_INVALID_PACKAGE_TARGET",
      });
    }
    const resolved = janisModuleFile(candidate);
    if (resolved !== undefined) return resolved;
    throw missing();
  }
  throw missing();
}
globalThis.__janisResolveModule = janisResolveModule;

// Node's LOAD_AS_FILE and LOAD_AS_DIRECTORY: a directory's package.json "main" comes before its index.js.
function janisRequireFile(path) {
  const extended = (file) => [file, ...[".js", ".cjs", ...Object.keys(janisExtensions)].map((extension) => file + extension)].find(isFile);
  const found = extended(path);
  if (found) return found;
  const manifest = `${path}/package.json`, main = isFile(manifest) && JSON.parse(fsRead(manifest, "utf8")).main;
  const target = typeof main === "string" && main && resolvePath(path, main);
  return (target && (extended(target) ?? extended(`${target}/index`))) || extended(`${path}/index`);
}

const janisRequireCache = Object.create(null);
let janisMainModule;
// As in Node, require() of an ES module gives its namespace (or its export named "module.exports"),
// marked __esModule when it has a default export, which compiled import statements look for.
globalThis.__janisNamespaces = new Map();
function janisRequireEsm(module, filename) {
  const name = JSON.stringify(filename);
  const evaluated = Dolly.evalModule(`import * as namespace from ${name}; globalThis.__janisNamespaces.set(${name}, namespace);`);
  if (!evaluated) {
    throw Object.assign(new Error(`require() cannot be used on an ES module with top-level await: '${filename}'; import it`), {
      code: "ERR_REQUIRE_ASYNC_MODULE",
    });
  }
  const namespace = globalThis.__janisNamespaces.get(filename);
  if ("module.exports" in namespace) module.exports = namespace["module.exports"];
  else if (!("default" in namespace) || "__esModule" in namespace) module.exports = namespace;
  else {
    Object.defineProperty(module.exports, "__esModule", { value: true, enumerable: true });
    for (const name of Object.keys(namespace))
      Object.defineProperty(module.exports, name, { get: () => namespace[name], enumerable: true });
  }
}
// How require() loads a file, by its extension: a program may add one, or wrap ".js", to
// translate what it loads, as ts-node and coverage tools do.
const janisExtensions = {
  ".js"(module, filename) {
    if (janisIsCommonJs(filename)) module._compile(Dolly.readFile(filename), filename);
    else janisRequireEsm(module, filename);
  },
  ".json"(module, filename) { module.exports = JSON.parse(fsRead(filename, "utf8")); },
};
function janisResolveRequire(specifier, filename) {
  if (janisIsBuiltin(specifier)) return specifier;
  // "." and ".." are the directory and its parent, as "./" and "../" are.
  if (!specifier.startsWith("/") && !specifier.startsWith("./") && !specifier.startsWith("../") && specifier !== "." && specifier !== "..")
    return janisResolveModule(specifier, filename, true);
  const resolved = janisRequireFile(specifier.startsWith("/") ? normalizePath(specifier) : resolvePath(dirname(filename), specifier));
  if (resolved) return resolved;
  throw Object.assign(new Error(`Cannot find module '${specifier}'\nRequire stack:\n- ${filename}`), { code: "MODULE_NOT_FOUND", requireStack: [filename] });
}
function createJanisRequire(filename = "/usr/lib/janis/index.js", module = { filename, id: filename }) {
  const base = dirname(filename);
  const require = (specifier) => JanisModule._load(specifier, module);
  require.resolve = (specifier, { paths } = {}) => {
    if (!paths) return JanisModule._resolveFilename(specifier, module);
    for (const [index, path] of paths.entries()) {
      try { return janisResolveRequire(String(specifier), resolvePath(path, "index.js")); }
      catch (error) { if (error.code !== "MODULE_NOT_FOUND" || index === paths.length - 1) throw error; }
    }
  };
  require.resolve.paths = (specifier) =>
    janisIsBuiltin(String(specifier))
      ? null
      : JanisModule._nodeModulePaths(base);
  require.cache = janisRequireCache;
  require.extensions = janisExtensions;
  Object.defineProperty(require, "main", { get: () => janisMainModule, enumerable: true });
  return require;
}
globalThis.__janisRequireCjs = (path) => JanisModule._load(String(path));

// The entry: CommonJS runs here; true asks the native runner for an ES module.
// -e and stdin are named [eval] and [stdin] and resolve from the cwd, as in Node.
// A .env file: NAME=VALUE lines, quoted values over several, and comments.
function janisParseEnv(text) {
  const values = {}, line = /^[ \t]*(?:export[ \t]+)?([\w.-]+)[ \t]*=[ \t]*("[^"]*"|'[^']*'|`[^`]*`|[^\n#]*)/gm;
  for (const [, name, value] of text.replaceAll("\r\n", "\n").matchAll(line)) {
    const quoted = /^(["'`])([^]*)\1$/.exec(value);
    values[name] = !quoted ? value.trim() : quoted[1] === '"' ? quoted[2].replaceAll("\\n", "\n") : quoted[2];
  }
  return values;
}
// What the environment has already stays, as in Node.
process.loadEnvFile = (path = ".env") => {
  for (const [name, value] of Object.entries(janisParseEnv(fsRead(path, "utf8")))) if (!(name in process.env)) process.env[name] = value;
};

// What is given before the program's name: options Node has and Janis follows, and those that
// change nothing here. Any other is refused, before anything runs.
const janisOptions = { require: [], envFiles: [] };
for (let index = 0, given = globalThis.scriptOptions ?? []; index < given.length; index++) {
  const [, option, joined] = /^(--?[^=]*)=?([^]*)$/.exec(given[index]), value = () => given[index].includes("=") ? joined : given[++index];
  if (["-r", "--require", "--import"].includes(option)) janisOptions.require.push(value());
  else if (option === "--env-file") janisOptions.envFiles.push(value());
  else if (["-p", "--print", "-pe"].includes(option)) janisOptions.print = true;
  else if (option === "--input-type" && ["module", "commonjs"].includes(joined)) janisOptions.type = joined;
  else if (option === "--test") janisOptions.test = true;
  else if (option === "--test-only") (globalThis.__janisTestOptions ??= {}).only = true;
  else if (option === "--test-timeout") (globalThis.__janisTestOptions ??= {}).timeout = Number(value());
  else if (option === "--test-name-pattern") ((globalThis.__janisTestOptions ??= {}).patterns ??= []).push(value());
  else if (!["-m", "--module", "-e", "--eval", "--no-warnings", "--no-deprecation", "--enable-source-maps", "--expose-gc", "--max-old-space-size", "--stack-size",
    "--experimental-vm-modules", "--experimental-require-module", "--trace-warnings", "--trace-deprecation", "--trace-uncaught", "--test-reporter=spec",
    "--test-concurrency"].some((known) => known === option || known === given[index])) {
    console.error(`janis: unsupported option: ${given[index]}`);
    Dolly.exit(64);
  }
}
process.execArgv = [...globalThis.scriptOptions ?? []];
for (const file of janisOptions.envFiles) process.loadEnvFile(file);

globalThis.__janisMain = (source, name) => {
  if (janisOptions.require.length) {
    const load = createJanisRequire(resolvePath("[preload]"));
    for (const module of janisOptions.require.splice(0)) load(module);
  }
  if (name === "[eval]" && janisOptions.test) {
    globalThis.__janisBuiltin("test");
    globalThis.__janisTestFiles(globalThis.scriptArgs);
    return false;
  }
  if (name === "[eval]" && janisOptions.print) source = `console.log(eval(${JSON.stringify(source)}))`;
  if (name === "[eval]" && janisOptions.type) { if (janisOptions.type === "module") return true; }
  const file = name !== "[eval]" && name !== "[stdin]";
  const filename = file ? resolvePath(name) : name;
  const format = file ? janisModuleFormat(filename) : "ambiguous";
  if (format === "module") return true;
  try { janisDetectedCommonJs.set(filename, { source, compiled: janisCompileCommonJs(source, filename) }); }
  catch (error) {
    if (format === "ambiguous" && error instanceof SyntaxError) return true;
    throw error;
  }
  janisMainModule = new JanisModule(file ? filename : resolvePath(name));
  janisMainModule.id = ".";
  if (file) janisRequireCache[filename] = janisMainModule;
  process.mainModule = janisMainModule;
  janisMainModule._compile(source, filename);
  janisMainModule.loaded = true;
  return false;
};
globalThis.__janisImportMetaResolve = (specifier, baseName) => {
  specifier = String(specifier);
  if (specifier.startsWith("node:")) return specifier;
  if (janisIsBuiltin(specifier)) return `node:${specifier}`;
  if (specifier.startsWith("file:")) return new URL(specifier).href;
  if (specifier.startsWith("/")) return `file://${normalizePath(specifier)}`;
  if (specifier.startsWith("./") || specifier.startsWith("../")) {
    return `file://${normalizePath(dirname(String(baseName)), specifier)}`;
  }
  return `file://${janisResolveModule(specifier, baseName)}`;
};

const janisTls = {
  connect: () => { throw new Error("Janis has no TLS sockets; use fetch"); },
  createSecureContext: () => ({}),
  checkServerIdentity: () => undefined,
  rootCertificates: [],
  TLSSocket: class TLSSocket extends JanisEventEmitter {},
};

function janisIPv4(value) {
  const parts = `${value}`.split(".");
  return parts.length === 4 && parts.every(part => /^(0|[1-9][0-9]{0,2})$/.test(part) && Number(part) <= 255);
}

function janisIPv6(value) {
  let address = `${value}`;
  const zone = address.indexOf("%");
  if (zone !== -1) {
    if (!/^[0-9a-zA-Z.:-]+$/.test(address.slice(zone + 1))) return false;
    address = address.slice(0, zone);
  }
  const groups = address.split(":");
  if (groups.at(-1).includes(".")) {
    if (!janisIPv4(groups.at(-1))) return false;
    groups.splice(-1, 1, "0", "0");
    address = groups.join(":");
  }
  const halves = address.split("::");
  if (halves.length > 2) return false;
  const parts = halves.flatMap(part => part === "" ? [] : part.split(":"));
  return parts.every(part => /^[0-9a-fA-F]{1,4}$/.test(part)) &&
    (halves.length === 2 ? parts.length < 8 : parts.length === 8);
}

// node:assert as tests use it: comparisons, throws, rejects and match, failing with an
// AssertionError that carries actual, expected and operator. Deep equality compares own
// enumerable keys, Maps, Sets, dates, regular expressions and typed arrays; strict also prototypes.
const janisShown = (value) => janisInspect(value, { compact: false, customInspect: false, depth: 1000, maxArrayLength: Infinity, breakLength: Infinity, sorted: true });
// The lines of two shown values against each other: "+" is the actual one's, "-" the expected one's.
function janisLineDifference(actual, expected) {
  const left = actual.split("\n"), right = expected.split("\n"), same = (x, y) => x === y || x.replace(/,$/, "") === y.replace(/,$/, "");
  let head = 0, tail = 0;
  while (head < left.length && head < right.length && same(left[head], right[head])) head++;
  while (tail < left.length - head && tail < right.length - head && same(left.at(-1 - tail), right.at(-1 - tail))) tail++;
  const a = left.slice(head, left.length - tail), b = right.slice(head, right.length - tail), lines = [];
  // The longest common lines of what is left, when that is not too much to compare.
  const table = a.length * b.length <= 250000 && Array.from({ length: a.length + 1 }, () => new Uint32Array(b.length + 1));
  if (table) for (let x = a.length - 1; x >= 0; x--) for (let y = b.length - 1; y >= 0; y--)
    table[x][y] = same(a[x], b[y]) ? table[x + 1][y + 1] + 1 : Math.max(table[x + 1][y], table[x][y + 1]);
  for (let x = 0, y = 0; x < a.length || y < b.length;) {
    if (table && x < a.length && y < b.length && same(a[x], b[y])) { lines.push(`  ${b[y++]}`); x++; }
    else if (x < a.length && (!table || y >= b.length || table[x + 1][y] >= table[x][y + 1])) lines.push(`+ ${a[x++]}`);
    else lines.push(`- ${b[y++]}`);
  }
  lines.unshift(...right.slice(0, head).map((line) => `  ${line}`));
  lines.push(...right.slice(right.length - tail).map((line) => `  ${line}`));
  // Far from a difference, equal lines are left out of a long one.
  const near = lines.map((line, index) => lines.length <= 40 || index < 3 || lines.slice(Math.max(0, index - 3), index + 4).some((other) => other[0] !== " "));
  const shown = lines.filter((_, index) => near[index] || near[index - 1]).map((line) => near[lines.indexOf(line)] ? line : "...");
  return `+ actual - expected${near.includes(false) ? "\n... Skipped lines" : ""}\n\n${(near.includes(false) ? shown : lines).join("\n")}\n`;
}
function janisAssertionMessage(actual, expected, operator) {
  const [a, b] = [janisShown(actual), janisShown(expected)];
  switch (operator) {
    case "strictEqual": case "deepStrictEqual": {
      if (operator === "strictEqual" && typeof actual === "object" && actual !== null && a === b) return `Values have same structure but are not reference-equal:\n\n${a}\n`;
      const title = operator === "strictEqual" ? "Expected values to be strictly equal:" : "Expected values to be strictly deep-equal:";
      const simple = [actual, expected].every((value) => (typeof value !== "object" || value === null) && typeof value !== "function");
      return simple && !a.includes("\n") && !b.includes("\n") && a.length + b.length <= 60 ? `${title}\n\n${a} !== ${b}\n` : `${title}\n${janisLineDifference(a, b)}`;
    }
    case "deepEqual": return `Expected values to be loosely deep-equal:\n\n${a}\n\nshould loosely deep-equal\n\n${b}`;
    case "notStrictEqual": return `Expected "actual" to be strictly unequal to:${b.includes("\n") ? "\n\n" : " "}${b}`;
    case "notDeepStrictEqual": case "notDeepEqual":
      return `Expected "actual" not to be ${operator === "notDeepEqual" ? "loosely" : "strictly"} deep-equal to:${b.includes("\n") ? `\n\n${b}\n` : ` ${b}`}`;
    case "match": return `The input did not match the regular expression ${b}. Input:\n\n${a}\n`;
    case "doesNotMatch": return `The input was expected to not match the regular expression ${b}. Input:\n\n${a}\n`;
    default: return `${a} ${operator} ${b}`;
  }
}
class JanisAssertionError extends Error {
  constructor({ message, actual, expected, operator }) {
    super(message instanceof Error ? message.message : message ?? janisAssertionMessage(actual, expected, operator));
    Object.defineProperty(this, "name", { value: "AssertionError", writable: true, configurable: true, enumerable: false });
    Object.assign(this, { generatedMessage: message === undefined, code: "ERR_ASSERTION", actual, expected, operator });
    this.stack = this.stack.replace(/^Error/, "AssertionError [ERR_ASSERTION]");
  }
}
const janisIsRegExp = value => Object.prototype.toString.call(value) === "[object RegExp]";
function janisDeepEqual(a, b, strict, seen = new Map()) {
  if (strict ? Object.is(a, b) : a == b || (a !== a && b !== b)) return true;
  if (typeof a !== "object" || typeof b !== "object" || a === null || b === null) return false;
  if (strict && Object.getPrototypeOf(a) !== Object.getPrototypeOf(b)) return false;
  const tag = Object.prototype.toString.call(a);
  if (tag !== Object.prototype.toString.call(b)) return false;
  if (seen.get(a) === b) return true;
  seen.set(a, b);
  const equal = (x, y) => janisDeepEqual(x, y, strict, seen);
  if (tag === "[object Date]") return a.getTime() === b.getTime();
  if (tag === "[object RegExp]") return String(a) === String(b);
  if (ArrayBuffer.isView(a)) return a.byteLength === b.byteLength &&
    new Uint8Array(a.buffer, a.byteOffset, a.byteLength).every((byte, index) => byte === new Uint8Array(b.buffer, b.byteOffset, b.byteLength)[index]);
  if (tag === "[object Error]" && (a.name !== b.name || a.message !== b.message)) return false;
  // Members are matched one to one by deep equality, keys of a Map as its values.
  if (tag === "[object Map]" || tag === "[object Set]") {
    if (a.size !== b.size) return false;
    const unmatched = [...b];
    return [...a].every(entry => {
      const index = unmatched.findIndex(candidate => tag === "[object Map]"
        ? equal(entry[0], candidate[0]) && equal(entry[1], candidate[1]) : equal(entry, candidate));
      return index >= 0 && unmatched.splice(index, 1);
    });
  }
  const keys = Object.keys(a);
  return keys.length === Object.keys(b).length &&
    keys.every(key => Object.prototype.hasOwnProperty.call(b, key) && equal(a[key], b[key]));
}
function janisAssertions(strict) {
  const fail = (actual, expected, operator, message) => {
    throw new JanisAssertionError({ message, actual, expected, operator });
  };
  // Whether an error is what throws or rejects expect: a class, a validating function, a
  // regular expression for its text, or an object whose every property it matches.
  const matches = (error, expected) => {
    if (expected === undefined) return true;
    if (janisIsRegExp(expected)) return expected.test(String(error));
    if (typeof expected === "function") {
      if (expected.prototype !== undefined && error instanceof expected) return true;
      return expected !== Error && !Error.isPrototypeOf(expected) && expected.call({}, error) === true;
    }
    return Object.keys(expected).every(key => janisIsRegExp(expected[key]) && typeof error?.[key] === "string"
      ? expected[key].test(error[key]) : janisDeepEqual(error?.[key], expected[key], true));
  };
  const caught = (error, expected, message) => {
    if (typeof expected === "string") [message, expected] = [expected, undefined];
    if (!matches(error, expected)) fail(error, expected, "throws", message ?? (
      janisIsRegExp(expected) ? janisAssertionMessage(String(error), expected, "match")
        : typeof expected === "object" ? `Expected values to be strictly deep-equal:\n${janisLineDifference(...[error, expected].map((value) =>
          janisShown(Object.fromEntries(Object.keys(expected).map((key) => [key, value?.[key]])))))}`
          : expected.prototype !== undefined ? `The error is expected to be an instance of "${expected.name}". Received "${error?.constructor?.name ?? janisInspect(error)}"\n\nError message:\n\n${error?.message}`
            : `The ${expected.name ? `"${expected.name}"` : ""} validation function is expected to return "true". Received something else\n\nCaught error:\n\n${janisInspect(error)}`));
  };
  const ok = (value, message) => { if (!value) fail(value, true, "==", message ?? "The expression evaluated to a falsy value"); };
  const assertions = {
    ok,
    fail: message => fail(undefined, undefined, "fail", message ?? "Failed"),
    ifError: value => { if (value !== null && value !== undefined) fail(value, null, "ifError", `ifError got unwanted exception: ${value?.message ?? janisInspect(value)}`); },
    equal: (a, b, message) => { if (!(strict ? Object.is(a, b) : a == b || (a !== a && b !== b))) fail(a, b, strict ? "strictEqual" : "==", message); },
    notEqual: (a, b, message) => { if (strict ? Object.is(a, b) : a == b) fail(a, b, strict ? "notStrictEqual" : "!=", message); },
    strictEqual: (a, b, message) => { if (!Object.is(a, b)) fail(a, b, "strictEqual", message); },
    notStrictEqual: (a, b, message) => { if (Object.is(a, b)) fail(a, b, "notStrictEqual", message); },
    deepEqual: (a, b, message) => { if (!janisDeepEqual(a, b, strict)) fail(a, b, strict ? "deepStrictEqual" : "deepEqual", message); },
    notDeepEqual: (a, b, message) => { if (janisDeepEqual(a, b, strict)) fail(a, b, strict ? "notDeepStrictEqual" : "notDeepEqual", message); },
    deepStrictEqual: (a, b, message) => { if (!janisDeepEqual(a, b, true)) fail(a, b, "deepStrictEqual", message); },
    notDeepStrictEqual: (a, b, message) => { if (janisDeepEqual(a, b, true)) fail(a, b, "notDeepStrictEqual", message); },
    match: (text, pattern, message) => { if (typeof text !== "string" || !pattern.test(text)) fail(text, pattern, "match", message); },
    doesNotMatch: (text, pattern, message) => { if (typeof text !== "string" || pattern.test(text)) fail(text, pattern, "doesNotMatch", message); },
    throws(run, expected, message) {
      try { run(); } catch (error) { return caught(error, expected, message); }
      fail(undefined, expected, "throws", typeof expected === "string" ? `Missing expected exception: ${expected}` : message ?? `Missing expected exception${expected?.name ? ` (${expected.name}).` : "."}`);
    },
    doesNotThrow(run, message) {
      try { run(); } catch (error) { fail(error, undefined, "doesNotThrow", typeof message === "string" ? message : `Got unwanted exception.\nActual message: "${error?.message}"`); }
    },
    async rejects(promise, expected, message) {
      try { await (typeof promise === "function" ? promise() : promise); }
      catch (error) { return caught(error, expected, message); }
      fail(undefined, expected, "rejects", typeof expected === "string" ? `Missing expected rejection: ${expected}` : message ?? `Missing expected rejection${expected?.name ? ` (${expected.name}).` : "."}`);
    },
    async doesNotReject(promise, message) {
      try { await (typeof promise === "function" ? promise() : promise); }
      catch (error) { fail(error, undefined, "doesNotReject", typeof message === "string" ? message : `Got unwanted rejection.\nActual message: "${error?.message}"`); }
    },
    AssertionError: JanisAssertionError,
  };
  return Object.assign((value, message) => ok(value, message), assertions);
}
const janisAssert = janisAssertions(false);
janisAssert.strict = janisAssertions(true);
janisAssert.strict.strict = janisAssert.strict;

const janisCompileCacheStatus = { FAILED: 0, ENABLED: 1, ALREADY_ENABLED: 2, DISABLED: 3 };
const janisBuiltinModules = {
  "assert/strict": undefined,
  async_hooks: janisAsyncHooks,
  assert: janisAssert,
  // QuickJS-ng's limits: an ArrayBuffer of INT32_MAX bytes, a string of JS_STRING_LEN_MAX.
  buffer: { Buffer, SlowBuffer: Buffer, INSPECT_MAX_BYTES: 50, atob, btoa, kMaxLength: 2 ** 31 - 1, kStringMaxLength: 2 ** 30 - 1,
    isAscii: (bytes) => bytes.every((byte) => byte < 0x80), isUtf8(bytes) { try { new TextDecoder("utf-8", { fatal: true }).decode(bytes); return true; } catch { return false; } }, constants: { MAX_LENGTH: 2 ** 31 - 1, MAX_STRING_LENGTH: 2 ** 30 - 1 } },
  child_process: janisChildProcess,
  console,
  constants: janisFs.constants,
  crypto: janisCrypto,
  diagnostics_channel: janisDiagnosticsChannel,
  dns: janisDns,
  events: Object.assign(JanisEventEmitter, { EventEmitter: JanisEventEmitter }),
  fs: janisFs,
  "fs/promises": janisFsPromises,
  module: Object.assign(JanisModule, {
    Module: JanisModule, _extensions: janisExtensions, _cache: janisRequireCache,
    createRequire: (filename) => createJanisRequire(
      filename instanceof URL || String(filename).startsWith("file:") ? fileURLToPath(filename) : String(filename),
    ),
    builtinModules: [...janisBuiltinModuleNames, ...janisBuiltinModuleNames.map((name) => `node:${name}`), "node:test"],
    isBuiltin: (name) => janisIsBuiltin(String(name)),
    // Janis compiles a module each time it loads one: there is no cache to enable.
    enableCompileCache: () => ({ status: janisCompileCacheStatus.FAILED, message: "Janis has no compile cache" }),
    constants: { compileCacheStatus: janisCompileCacheStatus },
  }),
  os: janisOs,
  path: janisPath,
  "path/posix": janisPath,
  "path/win32": janisPath.win32,
  perf_hooks: { performance },
  process,
  querystring: janisQuerystring,
  readline: {
    createInterface: (options, output) => new JanisReadline(options, output),
    emitKeypressEvents: unsupported("readline keypress events"),
    clearLine: unsupported("readline terminal editing"),
    cursorTo: unsupported("readline terminal editing"),
    moveCursor: unsupported("readline terminal editing"),
  },
  "readline/promises": {
    Interface: JanisPromiseReadline,
    createInterface: (options, output) => new JanisPromiseReadline(options, output),
  },
  stream: janisStream,
  "stream/consumers": janisStreamConsumers,
  "stream/promises": janisStreamPromises,
  "stream/web": janisStreamWeb,
  string_decoder: { StringDecoder: JanisStringDecoder },
  "timers/promises": { setTimeout: timerPromise, setImmediate: (value) => new Promise((resolve) => setImmediate(resolve, value)),
    async *setInterval(delay, value, options) { for (;;) { await timerPromise(delay, undefined, options); yield value; } },
    scheduler: { wait: (delay, options) => timerPromise(delay, undefined, options), yield: () => new Promise((resolve) => setImmediate(resolve)) } },
  timers: { get promises() { return janisBuiltinModules["timers/promises"]; }, setTimeout, clearTimeout, setInterval, clearInterval, setImmediate, clearImmediate },
  tls: janisTls,
  tty: { isatty: (fd) => Boolean(Dolly.isatty(Number(fd))), ReadStream: JanisStdin, WriteStream: JanisOutput },
  undici: janisUndici,
  url: {
    URL,
    URLSearchParams,
    pathToFileURL,
    fileURLToPath,
    urlToHttpOptions: (url) => ({ protocol: url.protocol, hostname: url.hostname.replace(/^\[|\]$/g, ""), hash: url.hash, search: url.search, pathname: url.pathname,
      path: `${url.pathname}${url.search}`, href: url.href, ...(url.port !== "" && { port: Number(url.port) }),
      ...((url.username || url.password) && { auth: `${decodeURIComponent(url.username)}:${decodeURIComponent(url.password)}` }) }),
    domainToASCII: (value) => String(value),
    domainToUnicode: (value) => String(value),
    format: (url) => String(url),
    parse: (value) => new URL(value),
  },
  util: janisUtil,
  "util/types": janisUtil.types,
  v8: janisV8,
  vm: janisVm,
  // One thread. Worker stays a named export, since static imports of it must
  // link (Pi's codemode imports it); constructing one fails with ENOSYS.
  worker_threads: { isMainThread: true, parentPort: null, threadId: 0, workerData: null,
    Worker: class Worker { constructor() { unsupported("worker threads")(); } } },
};

janisBuiltinModules["assert/strict"] = janisAssert.strict;
janisBuiltinModules["dns/promises"] = janisDns.promises;
// Present for the programs that name them where they start and use them only when asked to.
janisBuiltinModules.cluster = { isPrimary: true, isMaster: true, isWorker: false, workers: {}, fork: unsupported("cluster workers") };
janisBuiltinModules.inspector = { open: unsupported("the inspector"), close() {}, url: () => undefined,
  Session: class Session { constructor() { unsupported("the inspector")(); } } };
janisBuiltinModules.repl = { start: unsupported("an interactive prompt"), REPLServer: class REPLServer { constructor() { unsupported("an interactive prompt")(); } } };
janisBuiltinModules.http2 = {
  constants: {},
  connect: () => { throw new Error("Janis has no HTTP/2 sockets; use fetch"); },
};
janisBuiltinModules.sqlite = {
  DatabaseSync: class DatabaseSync {
    constructor() { throw new Error("Janis does not provide SQLite yet"); }
  },
};

const janisStatusCodes = { 200: "OK", 201: "Created", 202: "Accepted", 204: "No Content", 206: "Partial Content", 301: "Moved Permanently", 302: "Found",
  303: "See Other", 304: "Not Modified", 307: "Temporary Redirect", 308: "Permanent Redirect", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
  404: "Not Found", 405: "Method Not Allowed", 406: "Not Acceptable", 408: "Request Timeout", 409: "Conflict", 410: "Gone", 411: "Length Required",
  412: "Precondition Failed", 413: "Payload Too Large", 414: "URI Too Long", 415: "Unsupported Media Type", 416: "Range Not Satisfiable", 418: "I'm a Teapot",
  422: "Unprocessable Entity", 425: "Too Early", 426: "Upgrade Required", 428: "Precondition Required", 429: "Too Many Requests", 431: "Request Header Fields Too Large",
  500: "Internal Server Error", 501: "Not Implemented", 502: "Bad Gateway", 503: "Service Unavailable", 504: "Gateway Timeout", 505: "HTTP Version Not Supported" };
for (const name of ["http", "https", "net"]) {
  class SocketLike extends JanisEventEmitter { setTimeout() { return this; } setNoDelay() { return this; } destroy() { this.emit("close"); } }
  class ServerLike extends JanisEventEmitter {
    listening = false;
    listen() {
      // Node reports bind failures asynchronously. Keeping that shape lets
      // applications such as Pi fall back to a displayed/manual OAuth code
      // without pretending Dolly can open a host or browser socket.
      queueMicrotask(() => {
        const error = Object.assign(
          new Error("Janis has no listening socket API"),
          { code: "ENOSYS", syscall: "listen" },
        );
        this.emit("error", error);
      });
      return this;
    }
    address() { return null; }
    close(callback) {
      this.listening = false;
      queueMicrotask(() => {
        callback?.();
        this.emit("close");
      });
      return this;
    }
  }
  janisBuiltinModules[name] = {
    Agent: class extends JanisEventEmitter { destroy() {} },
    ClientRequest: SocketLike,
    IncomingMessage: class IncomingMessage extends JanisReadable {},
    OutgoingMessage: class OutgoingMessage extends JanisWritable {},
    ServerResponse: class ServerResponse extends JanisWritable {},
    Server: ServerLike,
    createServer: (listener) => {
      const server = new ServerLike();
      if (typeof listener === "function") server.on("request", listener);
      return server;
    },
    Socket: SocketLike,
    request: () => { throw new Error("Janis has no sockets; use fetch"); },
    get: () => { throw new Error("Janis has no sockets; use fetch"); },
    isIP: value => janisIPv4(value) ? 4 : janisIPv6(value) ? 6 : 0,
    isIPv4: janisIPv4,
    isIPv6: janisIPv6,
    METHODS: ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"],
    STATUS_CODES: janisStatusCodes,
  };
}
// Addresses as integers; an IPv4 address and its ::ffff: mapping are the same.
function janisAddressValue(address, type = "ipv4") {
  address = String(address);
  if (type === "ipv4") {
    if (!janisIPv4(address)) throw Object.assign(new Error(`Invalid IPv4 address: ${address}`), { code: "ERR_INVALID_ADDRESS" });
    return { family: 4, value: address.split(".").reduce((sum, part) => sum << 8n | BigInt(part), 0n) };
  }
  if (!janisIPv6(address) || address.includes("%"))
    throw Object.assign(new Error(`Invalid IPv6 address: ${address}`), { code: "ERR_INVALID_ADDRESS" });
  let groups = address.split(":");
  if (groups.at(-1).includes(".")) {
    const low = janisAddressValue(groups.at(-1)).value;
    groups.splice(-1, 1, (low >> 16n).toString(16), (low & 0xffffn).toString(16));
  }
  const gap = groups.indexOf("");
  if (gap >= 0) {
    const parts = groups.filter((group) => group !== "");
    groups = [...parts.slice(0, gap), ...Array(8 - parts.length).fill("0"), ...parts.slice(gap)];
    if (groups.length > 8) groups = groups.slice(0, 8);
  }
  const value = groups.reduce((sum, group) => sum << 16n | BigInt(`0x${group || 0}`), 0n);
  return value >> 32n === 0xffffn ? { family: 4, value: value & 0xffffffffn } : { family: 6, value };
}
class JanisBlockList {
  #rules = [];
  #add(type, start, end, text) {
    const first = janisAddressValue(start, type), last = janisAddressValue(end, type);
    if (first.family !== last.family || first.value > last.value)
      throw Object.assign(new RangeError("The start address must be at or before the end address"), { code: "ERR_INVALID_ARG_VALUE" });
    this.#rules.unshift({ family: first.family, start: first.value, end: last.value, text });
  }
  addAddress(address, type = "ipv4") { this.#add(type, address, address, `Address: ${type === "ipv4" ? "IPv4" : "IPv6"} ${address}`); }
  addRange(start, end, type = "ipv4") { this.#add(type, start, end, `Range: ${type === "ipv4" ? "IPv4" : "IPv6"} ${start}-${end}`); }
  addSubnet(network, prefix, type = "ipv4") {
    const bits = type === "ipv4" ? 32n : 128n;
    if (!Number.isInteger(prefix) || prefix < 0 || BigInt(prefix) > bits)
      throw Object.assign(new RangeError(`The prefix must be between 0 and ${bits}`), { code: "ERR_OUT_OF_RANGE" });
    const { family, value } = janisAddressValue(network, type);
    const span = (1n << (bits - BigInt(prefix))) - 1n;
    const [start, end] = family === 4 && type === "ipv6"
      ? [value & ~span, value | span].map((part) => part & 0xffffffffn) : [value & ~span, value | span];
    this.#rules.unshift({ family, start, end, text: `Subnet: ${type === "ipv4" ? "IPv4" : "IPv6"} ${network}/${prefix}` });
  }
  check(address, type = "ipv4") {
    const { family, value } = janisAddressValue(address, type);
    return this.#rules.some((rule) => rule.family === family && rule.start <= value && value <= rule.end);
  }
  get rules() { return this.#rules.map((rule) => rule.text); }
}
Object.assign(janisBuiltinModules.net, {
  connect: unsupported("TCP sockets; use fetch"),
  createConnection: unsupported("TCP sockets; use fetch"),
  BlockList: JanisBlockList,
});
const unavailableZlib = unsupported("zlib", "ERR_METHOD_NOT_IMPLEMENTED");
janisBuiltinModules.zlib = {
  constants: {},
  codes: {},
  gzipSync: unavailableZlib,
  gunzipSync: unavailableZlib,
  deflateSync: unavailableZlib,
  deflateRawSync: unavailableZlib,
  inflateSync: unavailableZlib,
  crc32: unavailableZlib,
  createGunzip: unavailableZlib,
  createGzip: unavailableZlib,
  createInflate: unavailableZlib,
  createDeflate: unavailableZlib,
};
// The classes exist for modules that subclass them at load; constructing fails.
for (const name of ["Deflate", "Inflate", "Gzip", "Gunzip", "DeflateRaw", "InflateRaw", "Unzip", "BrotliCompress", "BrotliDecompress"])
  janisBuiltinModules.zlib[name] = function() { unavailableZlib(); };

// node:test, which only tests load, is a script of its own.
let janisTestModule;
Object.defineProperty(janisBuiltinModules, "test", { get: () => janisTestModule ??= Dolly.evaluate(fsRead("/usr/lib/janis/test.js", "utf8"), "node:internal/test") });

globalThis.__janisBuiltin = (name) => {
  name = String(name).replace(/^node:/, "");
  const module = janisBuiltinModules[name];
  if (module === undefined) throw new Error(`Janis does not provide module '${name}'`);
  return module;
};
// Node returns undefined for names that are not built in. Keep the strict
// throwing lookup for statically bundled imports, but expose Node's probing
// behavior through process.getBuiltinModule().
process.getBuiltinModule = (name) =>
  janisBuiltinModules[String(name).replace(/^node:/, "")];

function janisStreamPump() {
  runDueTimers();
  return pumpChildren();
}

// Node's error paths: an escaped error goes to 'uncaughtException' listeners;
// a rejection still unhandled after microtasks drain goes to
// 'unhandledRejection' listeners, otherwise it is uncaught.
globalThis.__janisUncaught = (error, origin = "uncaughtException") => {
  if (!process.listenerCount("uncaughtException")) return false;
  process.emit("uncaughtException", error, origin);
  return true;
};
const janisRejections = new Map();
globalThis.__janisRejection = (promise, reason, handled) => {
  if (handled) janisRejections.delete(promise);
  else janisRejections.set(promise, reason);
};
function janisReportRejections() {
  for (const [promise, reason] of janisRejections) {
    janisRejections.delete(promise);
    if (process.listenerCount("unhandledRejection")) process.emit("unhandledRejection", reason, promise);
    else if (!globalThis.__janisUncaught(reason, "unhandledRejection")) throw reason;
  }
}

// Called by quickjs-main.c after draining each microtask batch. It blocks only
// inside the Wasm worker and keeps the runtime alive exactly while referenced
// timers or resumed stdin listeners exist.
globalThis.__janisPump = () => {
  janisReportRejections();
  if (janisStreamPump()) return true;
  const pumpedHttp = Boolean(globalThis.__dollyHttpPump?.());
  const referenced = [...janisTimers.values()].filter((timer) => timer.ref);
  const wantsInput = janisStdin.isActive();
  const activeChildren = [...janisChildren.values()].some(record => record.ref);
  if (!(wantsInput && janisStdin.refed) && referenced.length === 0 && !pumpedHttp && !activeChildren) return false;
  const nextDue = referenced.length
    ? Math.max(0, Math.min(...referenced.map((timer) => timer.due)) - Date.now())
    : 1000;
  // The worker has one deliberately synchronous event pump. A short timed
  // input wait yields to the browser broker while an HTTP request is active;
  // this preserves timer-driven TUI animation and consumes response chunks as
  // they arrive without adding threads or host async authority.
  const wait = Math.min(pumpedHttp || activeChildren ? 10 : 1000, nextDue);
  let bytes = new Uint8Array(0);
  if (!wantsInput) Dolly.fsPoll([], wait);
  else if (!janisStdin.isTTY) {
    if (Dolly.fsPoll([[0, Dolly.fsConstants.POLLIN]], wait)[0]) bytes = Dolly.readStdin(4096);
    else { janisStreamPump(); return true; }
  } else bytes = Dolly.readRaw(wait);
  const size = Dolly.terminalSize();
  if (size.columns !== janisTerminalSize.columns || size.rows !== janisTerminalSize.rows) {
    janisTerminalSize = size;
    janisStdout.emit("resize");
  }
  janisStdin.publish(bytes);
  if (wantsInput && !janisStdin.isTTY && bytes.length === 0) janisStdin.finish();
  janisStreamPump();
  globalThis.__dollyHttpPump?.();
  return true;
};

globalThis.__janisCleanup = () => {
  for (const record of janisChildren.values()) {
    // A detached child outlives this process, as in Node.
    if (!record.detached) {
      record.child.kill("SIGKILL");
      if (!record.waited) Dolly.processWait(record.child.pid);
    }
    clearTimeout(record.timer);
    record.signal?.removeEventListener("abort", record.abort);
    for (let index = 0; index < 3; ++index) closeChildFd(record, index);
  }
  janisChildren.clear();
};
