import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Bar label: the focused window's title, only for listed apps, with the
// " - AppName" suffix trimmed. When no listed app is focused it shows a small
// icon instead (optional), so the card is always reachable.
// Left-click: details card. Right-click: the Apps tab. No click closes a window.
Panel {
  id: root
  moduleName: "io.github.elwoodradley.window-lens"
  ipcTarget: "window-lens"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string idleGlyph: ""   // nf-fa-eye
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal

  readonly property var toplevel: ToplevelManager.activeToplevel
  readonly property string liveTitle: toplevel ? Model.clip(toplevel.title || "", 1024) : ""
  readonly property string liveClass: toplevel ? Model.clip(toplevel.appId || "", 256) : ""

  readonly property var allowlist: Model.parseAllowlist(setting("apps", "xournalpp"))
  readonly property bool allApps: Model.allAppsFrom(setting("apps", ""), setting("allApps", false))
  readonly property bool stripSuffix: setting("stripSuffix", true) !== false
  readonly property bool showIdleIcon: setting("showIdleIcon", true) !== false
  readonly property int maxLabelWidth: Math.max(80, Math.min(800, Number(setting("maxWidth", 280)) || 280))

  // Snapshot taken on open. While the card is open the bar holds still, even
  // if focus moves to the card's layer surface.
  property var snapshot: null
  property var windowInfo: null
  property var resolution: null
  property bool resolving: false
  property var openWindows: []
  property string saveError: ""

  readonly property string shownTitle: opened && snapshot ? snapshot.title : liveTitle
  readonly property string shownClass: opened && snapshot ? snapshot.appClass : liveClass
  readonly property bool active: shownTitle !== "" && Model.isAllowed(shownClass, allowlist, allApps)
  readonly property string label: Model.displayTitle(shownTitle, stripSuffix)
  readonly property bool idle: !active

  readonly property string pluginDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/+$/, "")

  visible: !vertical && (active || showIdleIcon || opened)
  implicitWidth: !visible ? 0
    : idle ? Style.bar.iconSlot
    : Math.min(maxLabelWidth, labelText.implicitWidth) + Style.space(16)
  implicitHeight: barSize

  Behavior on implicitWidth {
    NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
  }

  function appName(appClass) {
    var cls = String(appClass || "")
    if (cls === "") return ""
    var entry = null
    try { entry = DesktopEntries.heuristicLookup(cls) } catch (e) { entry = null }
    return Model.clip(entry && entry.name ? entry.name : cls, 80)
  }

  function collectWindows() {
    var list = []
    var tops = ToplevelManager.toplevels ? ToplevelManager.toplevels.values : []
    for (var i = 0; i < tops.length && i < 128; i++) {
      var cls = Model.clip(tops[i].appId || "", 256)
      if (cls !== "") list.push({ appClass: cls, name: appName(cls) })
    }
    openWindows = list
  }

  // Called by the base Panel's IPC and by the bar for summon/toggle.
  function open() { prepare("details"); controller.show() }

  function prepare(view) {
    snapshot = { title: liveTitle, appClass: liveClass }
    windowInfo = null
    resolution = null
    saveError = ""
    collectWindows()
    detail.view = view
    windowProc.running = false
    resolveProc.running = false
    resolving = liveClass !== ""
    if (resolving) windowProc.running = true
  }

  function openView(view) {
    prepare(view)
    controller.show()
  }

  function save(values) {
    var next = Object.assign({}, settings, values)
    if (JSON.stringify(next) === JSON.stringify(settings)) { saveError = ""; return }
    var api = bar ? bar.shell : null
    if (api && typeof api.updateEntryInline === "function" && api.updateEntryInline(moduleName, next)) saveError = ""
    else saveError = strings.t("apps.saveFailed")
  }

  function saveApps(list, all) {
    save({ apps: Model.serializeAllowlist(list), allApps: all === true })
  }

  // The value goes over stdin, never argv, so titles and paths don't show
  // up in /proc/<pid>/cmdline for other local users.
  function copy(text) {
    var value = String(text || "")
    if (value === "") return
    copyProc.running = false
    copyProc.pending = value
    copyProc.running = true
  }

  Process {
    id: copyProc
    property string pending: ""
    command: ["wl-copy"]
    stdinEnabled: true
    onStarted: {
      write(pending)
      pending = ""
      stdinEnabled = false   // closes stdin so wl-copy sees EOF
    }
    onRunningChanged: if (!running) stdinEnabled = true
  }

  function openFolder(path) {
    var dir = String(path || "")
    if (dir.charAt(0) !== "/") return
    Quickshell.execDetached(["xdg-open", dir])
  }

  Process {
    id: windowProc
    command: ["hyprctl", "activewindow", "-j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var info = Model.parseWindow(String(text || "").substring(0, 65536))
        root.windowInfo = info
        if (info && info.pid > 0) {
          // Only the pid goes in argv; title and class go over stdin.
          resolveProc.command = ["python3", "-I", root.pluginDir + "/bin/resolve-path.py", String(info.pid)]
          resolveProc.request = JSON.stringify({
            title: info.title || (root.snapshot ? root.snapshot.title : ""),
            "class": info.appClass
          }) + "\n"
          resolveProc.running = true
        } else {
          root.resolving = false
        }
      }
    }
    onExited: function(code) { if (code !== 0) root.resolving = false }
  }

  Process {
    id: resolveProc
    property string request: ""
    stdinEnabled: true
    onStarted: {
      write(request)
      request = ""
      stdinEnabled = false
    }
    onRunningChanged: if (!running) stdinEnabled = true
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.resolution = Model.parseResolution(String(text || "").substring(0, 65536))
        root.resolving = false
      }
    }
    onExited: function(code) { if (code !== 0) root.resolving = false }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.idle ? root.idleGlyph : root.label
    labelVisible: root.idle
    dimmed: root.idle
    tooltipText: root.opened ? ""
      : root.idle ? strings.t("tooltip.idle")
      : strings.t("tooltip").arg(root.shownTitle)
    onPressed: function(b) {
      if (b === Qt.RightButton) {
        if (root.opened && detail.view === "apps") root.close()
        else if (root.opened) detail.view = "apps"
        else root.openView("apps")
      } else if (b === Qt.LeftButton) {
        if (root.opened) root.close()
        else root.openView("details")
      }
    }

    Text {
      id: labelText
      visible: !root.idle
      textFormat: Text.PlainText
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.space(8)
      width: Math.min(implicitWidth, root.maxLabelWidth)
      text: root.label
      color: root.barForeground
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
      opacity: 0.85
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: detail
    contentWidth: fittedContentWidth(Style.space(440))
    contentHeight: fittedContentHeight(detail.implicitHeight, Style.space(680))

    Detail {
      id: detail
      anchors.left: parent.left
      anchors.right: parent.right
      strings: strings
      homeDir: Quickshell.env("HOME") || ""
      title: root.windowInfo && root.windowInfo.title ? root.windowInfo.title : (root.snapshot ? root.snapshot.title : "")
      appClass: root.windowInfo && root.windowInfo.appClass ? root.windowInfo.appClass : (root.snapshot ? root.snapshot.appClass : "")
      appName: root.appName(appClass)
      workspace: root.windowInfo ? root.windowInfo.workspace : ""
      filePath: root.resolution ? root.resolution.path : ""
      source: root.resolution ? root.resolution.source : ""
      workingDir: root.resolution ? root.resolution.cwd : ""
      resolving: root.resolving
      allowlist: root.allowlist
      allApps: root.allApps
      showIdleIcon: root.showIdleIcon
      choices: Model.openAppChoices(root.openWindows, root.allowlist)
      saveError: root.saveError
      appListed: Model.isAllowed(appClass, root.allowlist, false)

      onCloseRequested: root.close()
      onCopyRequested: function(text) { root.copy(text) }
      onOpenFolderRequested: function(path) { root.openFolder(path) }
      onSetAppListed: function(appClass, listed) {
        root.saveApps(listed ? Model.addApp(root.allowlist, appClass) : Model.removeApp(root.allowlist, appClass), root.allApps)
      }
      onAddEntry: function(text) { root.saveApps(Model.addApp(root.allowlist, text), root.allApps) }
      onRemoveEntry: function(entry) { root.saveApps(Model.removeEntry(root.allowlist, entry), root.allApps) }
      onSetAllApps: function(on) { root.saveApps(root.allowlist, on) }
      onSetIdleIcon: function(on) { root.save({ showIdleIcon: on }) }
    }
  }
}
