import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The card: a Details tab for the focused window and an Apps tab for choosing
// which apps show their title. Every dynamic string here comes from a window,
// a desktop entry, or the filesystem, so every Text is PlainText.
PanelKeyCatcher {
  id: root

  property var strings: null
  property string view: "details"   // "details" | "apps"

  property string title: ""
  property string appClass: ""
  property string appName: ""
  property string workspace: ""
  property string filePath: ""
  property string source: ""
  property string workingDir: ""
  property bool resolving: false

  property var allowlist: []
  property bool allApps: false
  property bool showIdleIcon: true
  property var choices: []
  property bool appListed: false
  property string saveError: ""

  property string flash: ""
  property string homeDir: ""

  readonly property string folder: Model.parentDir(filePath)
  readonly property color fg: Commons.Color.popups.text

  signal copyRequested(string text)
  signal openFolderRequested(string path)
  signal setAppListed(string appClass, bool listed)
  signal addEntry(string text)
  signal removeEntry(string entry)
  signal setAllApps(bool on)
  signal setIdleIcon(bool on)

  function t(key) { return strings ? strings.t(key) : key }

  function copied(text) {
    copyRequested(text)
    flash = t("detail.copied")
    flashTimer.restart()
  }

  function submitEntry() {
    var e = Model.sanitizeEntry(addField.text)
    if (e === "") { addError = addField.text.trim() !== ""; return }
    addError = false
    addEntry(e)
    addField.text = ""
  }

  property bool addError: false

  implicitHeight: column.implicitHeight
  blocked: addField.activeFocus

  onViewChanged: { addError = false; root.forceActiveFocus() }
  onTabRequested: function(direction) { view = view === "details" ? "apps" : "details" }
  onTextKey: function(text, modifiers) {
    if (view !== "details") return
    if (text === "c" && filePath !== "") copied(filePath)
    else if (text === "o" && folder !== "") openFolderRequested(folder)
  }

  Timer { id: flashTimer; interval: 1400; onTriggered: root.flash = "" }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.fg
    opacity: 0.6
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
  }

  component Value: Text {
    textFormat: Text.PlainText
    width: parent ? parent.width : 0
    color: root.fg
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    wrapMode: Text.WrapAnywhere
    maximumLineCount: 4
    elide: Text.ElideRight
  }

  // One app row: name, class underneath, and a single action glyph.
  component AppRow: Item {
    id: row
    property string name: ""
    property string detail: ""
    property string actionGlyph: ""
    property string actionTip: ""
    signal action()
    width: parent ? parent.width : 0
    implicitHeight: Math.max(rowText.implicitHeight, actionButton.height) + Style.space(4)

    Column {
      id: rowText
      anchors.left: parent.left
      anchors.right: actionButton.left
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      Text {
        textFormat: Text.PlainText
        width: parent.width
        text: row.name
        color: root.fg
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
      }
      Text {
        textFormat: Text.PlainText
        width: parent.width
        visible: row.detail !== "" && row.detail !== row.name
        text: row.detail
        color: root.fg
        opacity: 0.55
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        elide: Text.ElideMiddle
      }
    }
    PanelActionButton {
      id: actionButton
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      iconText: row.actionGlyph
      tooltipText: row.actionTip
      foreground: root.fg
      onClicked: row.action()
    }
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(10)

    // Tabs
    Row {
      spacing: Style.space(6)
      Button {
        text: root.t("tab.details")
        selected: root.view === "details"
        onClicked: root.view = "details"
      }
      Button {
        text: root.t("tab.apps")
        selected: root.view === "apps"
        onClicked: root.view = "apps"
      }
    }

    // ---------------------------------------------------------------- Details
    Column {
      width: parent.width
      spacing: Style.space(10)
      visible: root.view === "details"

      Value {
        visible: root.appClass === ""
        text: root.t("detail.noWindow")
        opacity: 0.6
      }

      Toggle {
        width: parent.width
        visible: root.appClass !== ""
        label: root.t("detail.showFor").arg(root.appName !== "" ? root.appName : root.appClass)
        description: root.allApps ? root.t("detail.showForAll") : root.t("detail.showForHint")
        checked: root.allApps || root.appListed
        enabled: !root.allApps
        onClicked: root.setAppListed(root.appClass, !root.appListed)
      }

      Column {
        width: parent.width
        spacing: Style.space(2)
        visible: root.appClass !== ""
        Label { text: root.t("detail.title") }
        Value { text: root.title }
      }

      Row {
        width: parent.width
        spacing: Style.space(16)
        visible: root.appClass !== ""
        Column {
          width: (parent.width - parent.spacing) * 0.7
          spacing: Style.space(2)
          Label { text: root.t("detail.app") }
          Value { text: root.appClass }
        }
        Column {
          width: (parent.width - parent.spacing) * 0.3
          spacing: Style.space(2)
          Label { text: root.t("detail.workspace") }
          Value { text: root.workspace !== "" ? root.workspace : "—" }
        }
      }

      PanelSeparator { width: parent.width; visible: root.appClass !== "" }

      Column {
        width: parent.width
        spacing: Style.space(2)
        visible: root.appClass !== ""
        Label {
          text: root.filePath !== "" && root.source !== ""
            ? root.t("detail.file") + " · " + root.t("detail.source." + root.source)
            : root.t("detail.file")
        }
        Value {
          text: root.resolving ? root.t("detail.looking")
            : root.filePath !== "" ? Model.homeRelative(root.filePath, root.homeDir) : root.t("detail.noFile")
          opacity: root.filePath !== "" ? 1 : 0.6
        }
      }

      Column {
        width: parent.width
        spacing: Style.space(2)
        visible: root.appClass !== "" && !root.resolving && root.filePath === "" && root.workingDir !== ""
        Label { text: root.t("detail.workingFolder") }
        Value { text: Model.homeRelative(root.workingDir, root.homeDir) }
      }

      Flow {
        width: parent.width
        spacing: Style.space(6)
        visible: root.appClass !== ""
        Button {
          text: root.t("detail.copyPath")
          bordered: true
          visible: root.filePath !== ""
          onClicked: root.copied(root.filePath)
        }
        Button {
          text: root.t("detail.openFolder")
          bordered: true
          visible: root.folder !== "" || (root.filePath === "" && root.workingDir !== "")
          onClicked: root.openFolderRequested(root.folder !== "" ? root.folder : root.workingDir)
        }
        Button {
          text: root.t("detail.copyTitle")
          bordered: true
          visible: root.title !== ""
          onClicked: root.copied(root.title)
        }
        Text {
          textFormat: Text.PlainText
          height: Style.space(28)
          verticalAlignment: Text.AlignVCenter
          text: root.flash
          color: root.fg
          opacity: 0.7
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }

    // ------------------------------------------------------------------- Apps
    Column {
      width: parent.width
      spacing: Style.space(10)
      visible: root.view === "apps"

      Toggle {
        width: parent.width
        label: root.t("apps.all")
        description: root.t("apps.allHint")
        checked: root.allApps
        onClicked: root.setAllApps(!root.allApps)
      }

      PanelSectionHeader { text: root.t("apps.listed") }

      Value {
        visible: root.allowlist.length === 0
        text: root.t("apps.none")
        opacity: 0.6
      }

      Column {
        width: parent.width
        opacity: root.allApps ? 0.5 : 1
        Repeater {
          model: root.allowlist
          AppRow {
            required property string modelData
            name: modelData
            actionGlyph: ""   // nf-fa-times
            actionTip: root.t("apps.remove")
            onAction: root.removeEntry(modelData)
          }
        }
      }

      PanelSectionHeader {
        text: root.t("apps.open")
        visible: root.choices.length > 0
      }

      Column {
        width: parent.width
        visible: root.choices.length > 0
        Repeater {
          model: root.choices.slice(0, 10)
          AppRow {
            required property var modelData
            name: modelData.name
            detail: modelData.appClass
            actionGlyph: ""   // nf-fa-plus
            actionTip: root.t("apps.add")
            onAction: root.setAppListed(modelData.appClass, true)
          }
        }
      }

      PanelSectionHeader { text: root.t("apps.byName") }

      Row {
        width: parent.width
        spacing: Style.space(6)
        TextField {
          id: addField
          width: parent.width - addButton.width - parent.spacing
          placeholderText: root.t("apps.placeholder")
          maximumLength: 128
          onAccepted: root.submitEntry()
          Keys.onEscapePressed: root.forceActiveFocus()
        }
        Button {
          id: addButton
          anchors.verticalCenter: addField.verticalCenter
          text: root.t("apps.add")
          bordered: true
          onClicked: root.submitEntry()
        }
      }

      Label {
        width: parent.width
        wrapMode: Text.Wrap
        text: root.addError ? root.t("apps.invalid") : root.t("apps.byNameHint")
        opacity: root.addError ? 1 : 0.6
      }

      PanelSeparator { width: parent.width }

      Toggle {
        width: parent.width
        label: root.t("apps.idleIcon")
        description: root.t("apps.idleIconHint")
        checked: root.showIdleIcon
        onClicked: root.setIdleIcon(!root.showIdleIcon)
      }
    }

    Label {
      width: parent.width
      visible: root.saveError !== ""
      wrapMode: Text.Wrap
      text: root.saveError
      opacity: 1
      color: Commons.Color.urgent
    }
  }
}
