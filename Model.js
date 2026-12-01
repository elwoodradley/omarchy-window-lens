.pragma library

// Pure helpers, kept free of QML so tests/model.test.js can run them in node.

var MAX_TITLE = 1024
var MAX_APPS = 64
var SUFFIX_SEPARATORS = [" - ", " — ", " – ", " | "]

function clip(text, max) {
  var s = String(text === undefined || text === null ? "" : text)
  return s.length > max ? s.substring(0, max) : s
}

// One allowlist entry: lowercase, bounded, and limited to characters that
// appear in app classes. Anything else is rejected rather than repaired.
function sanitizeEntry(value) {
  var s = String(value === undefined || value === null ? "" : value).trim().toLowerCase()
  if (s === "" || s.length > 128) return ""
  return /^[a-z0-9._+\-]+$/.test(s) ? s : ""
}

// "xournalpp, Org.Gnome.Papers" -> ["xournalpp", "org.gnome.papers"].
// A legacy "*" entry is dropped here and read by allAppsFrom() instead.
function parseAllowlist(value) {
  var out = []
  var parts = String(value === undefined || value === null ? "" : value).split(",")
  for (var i = 0; i < parts.length && out.length < MAX_APPS; i++) {
    var e = sanitizeEntry(parts[i])
    if (e !== "" && out.indexOf(e) === -1) out.push(e)
  }
  return out
}

function serializeAllowlist(list) {
  return (list || []).join(", ")
}

function allAppsFrom(appsValue, allAppsSetting) {
  if (allAppsSetting === true) return true
  return String(appsValue || "").split(",").some(function(s) { return s.trim() === "*" })
}

// An entry matches when it is contained in the window's class, so
// "xournalpp" matches com.github.xournalpp.xournalpp.
function entryMatches(entry, appClass) {
  var cls = String(appClass || "").toLowerCase()
  return cls !== "" && entry !== "" && cls.indexOf(entry) !== -1
}

function isAllowed(appClass, list, allApps) {
  if (String(appClass || "") === "") return false
  if (allApps) return true
  for (var i = 0; i < (list || []).length; i++)
    if (entryMatches(list[i], appClass)) return true
  return false
}

function addApp(list, appClass) {
  var e = sanitizeEntry(appClass)
  var cur = (list || []).slice()
  if (e === "" || cur.indexOf(e) !== -1 || cur.length >= MAX_APPS) return cur
  cur.push(e)
  return cur
}

// Remove every entry that would match this class, so turning an app off
// works even when it was listed by a shorter name.
function removeApp(list, appClass) {
  return (list || []).filter(function(e) { return !entryMatches(e, appClass) })
}

function removeEntry(list, entry) {
  return (list || []).filter(function(e) { return e !== entry })
}

// Distinct open-app classes, minus the ones already listed, sorted by name.
// `windows` is [{appClass, name}] built in QML from the toplevel list.
function openAppChoices(windows, list) {
  var seen = {}
  var out = []
  for (var i = 0; i < (windows || []).length && out.length < 32; i++) {
    var w = windows[i] || {}
    var cls = clip(w.appClass, 256)
    var key = cls.toLowerCase()
    if (key === "" || seen[key] || sanitizeEntry(key) === "") continue
    seen[key] = true
    if (isAllowed(cls, list, false)) continue
    out.push({ appClass: cls, name: clip(w.name || cls, 80) })
  }
  out.sort(function(a, b) { return a.name.toLowerCase() < b.name.toLowerCase() ? -1 : 1 })
  return out
}

// "DSC520.xopp - Xournal++" -> "DSC520.xopp". Only the last separator is cut,
// and only when both sides are non-empty and the suffix is name-sized.
function stripSuffix(title) {
  var t = clip(title, MAX_TITLE)
  var best = -1
  var sepLen = 0
  for (var i = 0; i < SUFFIX_SEPARATORS.length; i++) {
    var idx = t.lastIndexOf(SUFFIX_SEPARATORS[i])
    if (idx > best) { best = idx; sepLen = SUFFIX_SEPARATORS[i].length }
  }
  if (best <= 0) return t
  var head = t.substring(0, best).trim()
  var tail = t.substring(best + sepLen).trim()
  if (head === "" || tail === "" || tail.length > 40) return t
  return head
}

function displayTitle(title, strip) {
  return strip ? stripSuffix(title) : clip(title, MAX_TITLE)
}

function isValidPid(pid) {
  var n = Number(pid)
  return Number.isInteger(n) && n > 1 && n < 4194304
}

// "/home/me/Notes/a.xopp" -> "~/Notes/a.xopp" for display, so screenshots
// don't show the username. Copy actions still use the full path.
function homeRelative(path, home) {
  var p = String(path || "")
  var h = String(home || "").replace(/\/+$/, "")
  if (h === "" || h.charAt(0) !== "/") return p
  if (p === h) return "~"
  return p.indexOf(h + "/") === 0 ? "~" + p.substring(h.length) : p
}

function parentDir(path) {
  var p = String(path || "")
  var idx = p.lastIndexOf("/")
  return idx > 0 ? p.substring(0, idx) : (idx === 0 ? "/" : "")
}

// Validate `hyprctl activewindow -j` output into a small bounded record.
function parseWindow(text) {
  var o
  try { o = JSON.parse(String(text || "")) } catch (e) { return null }
  if (!o || typeof o !== "object" || Array.isArray(o)) return null
  var ws = o.workspace && typeof o.workspace === "object" ? o.workspace : {}
  return {
    title: clip(o.title, MAX_TITLE),
    appClass: clip(o["class"], 256),
    initialClass: clip(o.initialClass, 256),
    workspace: clip(ws.name !== undefined ? ws.name : (ws.id !== undefined ? ws.id : ""), 64),
    pid: isValidPid(o.pid) ? Number(o.pid) : 0,
    floating: o.floating === true,
    xwayland: o.xwayland === true
  }
}

// Validate the resolver's JSON line.
function parseResolution(text) {
  var o
  try { o = JSON.parse(String(text || "").trim()) } catch (e) { return { path: "", source: "", cwd: "" } }
  if (!o || typeof o !== "object") return { path: "", source: "", cwd: "" }
  var path = clip(o.path, 4096)
  var cwd = clip(o.cwd, 4096)
  var sources = ["open-file", "command-line", "recent-files"]
  return {
    path: path.charAt(0) === "/" ? path : "",
    source: sources.indexOf(o.source) !== -1 ? o.source : "",
    cwd: cwd.charAt(0) === "/" ? cwd : ""
  }
}
