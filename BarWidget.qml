import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Hyprland
import qs.Commons
import qs.Ui

// Workspace switcher that doubles as a drop target for windows.
//
// Clicking a pill still focuses that workspace, exactly like the stock
// omarchy.workspaces widget this replaces. What's added is that a window being
// dragged with Super + left mouse can be released over a pill to send it there.
//
// The bar cannot notice that drop on its own. While Hyprland is moving a window
// it holds the pointer grab, so no layer-shell surface -- this bar included --
// sees a single pointer event for the whole drag. MouseArea and DropArea are
// both dead ends here. So the pointer half lives outside, in the
// drag-to-workspace script, which reads the cursor from Hyprland and calls in
// over IPC. This widget answers only "which pill is at this point?", because it
// is the one thing that actually knows where its pills are, and it draws the
// feedback. Geometry never has to be guessed or hardcoded that way, so the
// targets stay correct across themes, bar positions and layout changes.
BarWidget {
  id: root
  moduleName: "amorey.workspaces"

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }

    return null
  }

  function workspaceIds() {
    var ids = [1, 2, 3, 4, 5]
    var values = Hyprland.workspaces.values

    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id > 0 && id <= 10 && ids.indexOf(id) === -1) ids.push(id)
    }

    ids.sort(function(left, right) { return left - right })
    return ids
  }

  function focusWorkspace(id) {
    if (!root.bar) return
    root.bar.run("hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ workspace = \"" + id + "\" })"))
  }

  // True while a Super + left-mouse window drag is in flight, so the pills can
  // advertise themselves as targets. Set by the script, not by pointer events.
  property bool dragging: false
  // Workspace id under the pointer during that drag, or -1 for none.
  property int hoveredId: -1

  readonly property bool showHighlight: root.settings.highlight !== false

  // Horizontal slack so the gaps between pills are not dead ground: half the
  // column spacing on each side means every x inside the widget belongs to
  // whichever pill is nearest.
  readonly property real hitPadX: Style.space(1) / 2
  // The bar is only about as tall as one pill, and a window being dragged is
  // under the cursor, so demanding pixel-accurate vertical aim would make this
  // frustrating. Anywhere in the bar row counts.
  readonly property real hitPadY: 12

  // Point is in bar-window coordinates. Returns the workspace id, or -1.
  function zoneIdAt(x, y) {
    for (var i = 0; i < repeater.count; i++) {
      var pill = repeater.itemAt(i)
      if (!pill) continue

      var origin = pill.mapToItem(null, 0, 0)
      if (x >= origin.x - root.hitPadX && x < origin.x + pill.width + root.hitPadX
          && y >= origin.y - root.hitPadY && y < origin.y + pill.height + root.hitPadY) {
        return pill.modelData
      }
    }

    return -1
  }

  IpcHandler {
    target: "amorey.workspaces"

    // Which workspace is at this point? Empty string means "not over a pill",
    // which the script treats as "leave the window where the user dropped it".
    function zoneAt(x: string, y: string): string {
      var id = root.zoneIdAt(Number(x), Number(y))
      return id < 0 ? "" : String(id)
    }

    function dragStart(): void {
      root.dragging = true
    }

    function hover(x: string, y: string): void {
      root.hoveredId = root.zoneIdAt(Number(x), Number(y))
    }

    function dragEnd(): void {
      root.dragging = false
      root.hoveredId = -1
    }
  }

  // A drag that dies without a release -- the script killed, the shell
  // restarted mid-drag -- would otherwise leave the pills lit forever.
  Timer {
    running: root.dragging
    interval: 30000
    onTriggered: {
      root.dragging = false
      root.hoveredId = -1
    }
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)

  implicitWidth: grid.implicitWidth + trailingGap
  implicitHeight: grid.implicitHeight

  GridLayout {
    id: grid
    anchors.fill: parent
    anchors.rightMargin: root.trailingGap
    columns: root.vertical ? 1 : root.workspaceIds().length
    columnSpacing: root.vertical ? 0 : Style.space(1)
    rowSpacing: root.vertical ? Style.space(2) : 0

    Repeater {
      id: repeater
      model: root.workspaceIds()

      WidgetButton {
        required property int modelData

        readonly property var workspace: root.workspaceById(modelData)
        readonly property bool occupied: workspace !== null && workspace.toplevels.values.length > 0
        readonly property bool focused: Hyprland.focusedWorkspace !== null && Hyprland.focusedWorkspace.id === modelData

        readonly property bool soliciting: root.dragging && root.showHighlight
        readonly property bool dropHovered: soliciting && root.hoveredId === modelData

        bar: root.bar
        text: focused ? "󱓻" : (modelData === 10 ? "0" : String(modelData))
        // While dragging, every pill steps forward as a target and the one
        // under the pointer takes the accent colour, so there is never any
        // doubt about where the window is about to land.
        active: dropHovered
        opacity: soliciting ? (dropHovered ? 1 : 0.65) : (occupied || focused ? 1 : 0.5)
        horizontalMargin: 6
        verticalPadding: 6
        fixedWidth: root.vertical ? root.barSize : Style.space(20)
        fixedHeight: root.barSize
        onPressed: function() { root.focusWorkspace(modelData) }

        Behavior on opacity { NumberAnimation { duration: 90 } }
      }
    }
  }
}
