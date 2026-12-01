// Run: node tests/model.test.js
const fs = require("fs")
const path = require("path")
const assert = require("assert")

const src = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8").replace(/^\.pragma library\s*/, "")
const M = new Function(src + "\nreturn { parseAllowlist, serializeAllowlist, allAppsFrom, sanitizeEntry, isAllowed, addApp, removeApp, removeEntry, openAppChoices, stripSuffix, displayTitle, isValidPid, parentDir, homeRelative, parseWindow, parseResolution }")()

// Suffix stripping
assert.strictEqual(M.stripSuffix("DSC520.xopp - Xournal++"), "DSC520.xopp")
assert.strictEqual(M.stripSuffix("a - b - Firefox"), "a - b")
assert.strictEqual(M.stripSuffix("Notes — Obsidian"), "Notes")
assert.strictEqual(M.stripSuffix("No suffix here"), "No suffix here")
assert.strictEqual(M.stripSuffix(" - Xournal++"), " - Xournal++")
assert.strictEqual(M.displayTitle("x - App", false), "x - App")

// Allowlist
const list = M.parseAllowlist(" Xournalpp , ,org.gnome.Papers, xournalpp")
assert.deepStrictEqual(list, ["xournalpp", "org.gnome.papers"])
assert.strictEqual(M.serializeAllowlist(list), "xournalpp, org.gnome.papers")
assert.ok(M.isAllowed("com.github.xournalpp.xournalpp", list, false))
assert.ok(!M.isAllowed("firefox", list, false))
assert.ok(!M.isAllowed("firefox", [], false), "empty list shows nothing")
assert.ok(M.isAllowed("firefox", [], true))
assert.ok(!M.isAllowed("", list, true), "no focused window")
assert.ok(M.allAppsFrom("xournalpp, *", false), "legacy * still means all apps")
assert.deepStrictEqual(M.parseAllowlist("*"), [])

// Editing the list from the GUI
assert.deepStrictEqual(M.addApp(["xournalpp"], "Firefox"), ["xournalpp", "firefox"])
assert.deepStrictEqual(M.addApp(["xournalpp"], "xournalpp"), ["xournalpp"])
assert.deepStrictEqual(M.addApp([], "a,b"), [], "commas would split the stored list")
assert.deepStrictEqual(M.addApp([], "<b>x</b>"), [])
assert.deepStrictEqual(M.removeApp(["xournalpp", "firefox"], "com.github.xournalpp.xournalpp"), ["firefox"])
assert.deepStrictEqual(M.removeEntry(["a", "b"], "a"), ["b"])
const choices = M.openAppChoices([
  { appClass: "firefox", name: "Firefox" },
  { appClass: "Firefox", name: "Firefox" },
  { appClass: "com.github.xournalpp.xournalpp", name: "Xournal++" },
  { appClass: "", name: "nothing" },
  { appClass: "Alacritty", name: "Alacritty" }
], ["xournalpp"])
assert.deepStrictEqual(choices.map(c => c.appClass), ["Alacritty", "firefox"])

// PID validation
assert.ok(M.isValidPid(1234))
assert.ok(!M.isValidPid("12; rm -rf ~"))
assert.ok(!M.isValidPid(-1))
assert.ok(!M.isValidPid(1))

// Untrusted input: markup-shaped titles pass through as literal text, bounded
const markup = '<img src="https://example.invalid/tracker">'
assert.strictEqual(M.stripSuffix(markup + " - App"), markup)
assert.strictEqual(M.stripSuffix("x".repeat(5000)).length, 1024)
const w = M.parseWindow(JSON.stringify({ title: markup, class: "c", workspace: { name: "2" }, pid: "1; reboot" }))
assert.strictEqual(w.title, markup)
assert.strictEqual(w.pid, 0)
assert.strictEqual(M.parseWindow("not json"), null)
assert.strictEqual(M.parseWindow("[]"), null)

// Resolver output validation
assert.deepStrictEqual(M.parseResolution('{"path":"relative/x","source":"evil","cwd":"/home"}'), { path: "", source: "", cwd: "/home" })
assert.strictEqual(M.parseResolution('{"path":"/a/b.xopp","source":"recent-files","cwd":""}').path, "/a/b.xopp")
assert.strictEqual(M.parentDir("/a/b.xopp"), "/a")
assert.strictEqual(M.parentDir("/b"), "/")
assert.strictEqual(M.homeRelative("/home/me/Notes/a.xopp", "/home/me"), "~/Notes/a.xopp")
assert.strictEqual(M.homeRelative("/home/me", "/home/me/"), "~")
assert.strictEqual(M.homeRelative("/home/meow/a", "/home/me"), "/home/meow/a")
assert.strictEqual(M.homeRelative("/srv/a", ""), "/srv/a")

console.log("model tests passed")
