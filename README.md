# omarchy-drag-to-workspace

Throw a window onto a workspace. Hold <kbd>Super</kbd>, drag a window up over
one of the numbered pills in your Omarchy bar, let go, and the window lands on
that workspace.

```
   [menu]  [1] [2] [3] [4] [5]        ← drop a dragged window on a pill
                    ▲
              the pills light up while you drag,
              and the one under the pointer takes
              the accent colour
```

It replaces the stock `omarchy.workspaces` bar widget. Clicking still focuses a
workspace exactly as before, so nothing you already do changes — this only adds
a way to get a window somewhere without reaching for
<kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>number</kbd>.

## Requirements

- Omarchy with the Quickshell bar (`omarchy-shell`) and a Lua Hyprland config
  (`~/.config/hypr/*.lua`). Developed against Hyprland 0.56 and Quickshell 0.3.
- `jq`, which Omarchy already installs.

## Install

Copy the plugin into place and turn it on:

```bash
git clone https://github.com/chromedot/omarchy-drag-to-workspace
mkdir -p ~/.config/omarchy/plugins/amorey.workspaces
cp omarchy-drag-to-workspace/{manifest.json,BarWidget.qml,drag-to-workspace} \
   ~/.config/omarchy/plugins/amorey.workspaces/
omarchy plugin enable amorey.workspaces
```

Then swap it in for the stock widget in `~/.config/omarchy/shell.json`, so you
have one workspace widget rather than two:

```bash
jq '.bar.layout.left |= (map(if .id == "omarchy.workspaces"
                            then .id = "amorey.workspaces" else . end)
                         | reduce .[] as $w ([];
                             if any(.[]; .id == $w.id) then . else . + [$w] end))' \
   ~/.config/omarchy/shell.json > /tmp/shell.json && \
mv /tmp/shell.json ~/.config/omarchy/shell.json
```

The bar picks that up live. Finally add the bindings to
`~/.config/hypr/bindings.lua`:

```lua
-- The `drag` and `click` flags are release-time binds, and both are inert
-- while binds.drag_threshold is 0 — Hyprland's default. It must be set or
-- nothing here ever fires.
hl.config({ binds = { drag_threshold = 8 } })

local drop_to_workspace = "~/.config/omarchy/plugins/amorey.workspaces/drag-to-workspace"

-- Non-consuming, so Omarchy's own SUPER + left-mouse binding still receives
-- the event and keeps doing the actual window dragging.
o.bind("SUPER + mouse:272", "Show workspace drop targets", drop_to_workspace .. " start", { non_consuming = true })
o.bind("SUPER + mouse:272", "Drop window on a workspace", drop_to_workspace .. " drop", { drag = true, non_consuming = true })
o.bind("SUPER + mouse:272", "Clear workspace drop targets", drop_to_workspace .. " cancel", { click = true, non_consuming = true })
```

`hyprctl reload`, and you're done.

## Settings

Both live inline on the widget's entry in `shell.json`, or in the widget's
settings panel in the bar:

| Setting | Default | What it does |
|---|---|---|
| `follow` | `false` | Follow the window to its new workspace. Off means the window goes and you stay where you are. |
| `highlight` | `true` | Light the pills up while a window is being dragged. |

## How it works, and why it is in two halves

The obvious implementation — a `DropArea` on the bar widget — cannot work.
While Hyprland is moving a window it holds the pointer grab, so no layer-shell
surface, the bar included, receives a single pointer event for the entire drag.
`MouseArea`, `DropArea` and `hoverEnabled` are all dead ends here, and Wayland
gives a client no way to ask where the pointer is.

So the work is split:

- **`BarWidget.qml`** owns the geometry. It exposes an IPC hit-test — "which
  pill is at this point?" — because it is the only thing that actually knows
  where its pills are. Nothing is hardcoded, so the targets stay right across
  themes, bar positions, vertical bars and layout changes.
- **`drag-to-workspace`** owns the pointer. Hyprland keybinds drive it: press
  starts it, release ends it. It reads the cursor from `hyprctl`, converts to
  bar-window coordinates, asks the widget what is there, and dispatches the
  move.

The three bindings map onto Hyprland's plain, `drag` and `click` bind flags —
press, release-after-moving, and release-without-moving respectively.

The window that moves is the one noted under the pointer at press, not the
focused window at release. Focus is not reliably still on the dragged window by
the time the button comes up, and moving the wrong window is worse than doing
nothing.

## Troubleshooting

Trace what it is doing:

```bash
DRAG_TO_WORKSPACE_DEBUG=/tmp/drag.log \
  ~/.config/omarchy/plugins/amorey.workspaces/drag-to-workspace drop
tail -f /tmp/drag.log
```

**Nothing happens at all.** Check `hyprctl getoption binds:drag_threshold` is
not `0`. The `drag` and `click` flags do nothing while it is.

**The window stops being draggable.** Hyprland's `binds:pass_mouse_when_bound`
decides whether a bound mouse button still reaches the drag. If binding the
press interferes on your setup, set it:

```lua
hl.config({ binds = { pass_mouse_when_bound = true } })
```

**Dropping does nothing, but the pills light up.** The hit-test is fine and the
dispatch is not. Note that Omarchy configures Hyprland in Lua, so
`hyprctl dispatch movetoworkspacesilent 4,address:0x…` is a parse error, not a
fallback — the dispatch has to be the Lua form this script uses.

**Aim it by hand** to separate the pointer half from the rest, by passing
explicit global coordinates:

```bash
~/.config/omarchy/plugins/amorey.workspaces/drag-to-workspace drop 134 16
```

## Limitations

- One bar. The widget registers a single IPC target, so on a multi-monitor
  setup put the widget on one bar rather than every bar.
- Workspaces 1–10 only, matching the stock widget.

## Related

- [omarchy-config](https://github.com/chromedot/omarchy-config) — wires this into
  my own setup, and is where the Hyprland side of it is kept.

## Licence

MIT. See [LICENSE](LICENSE).
