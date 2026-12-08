-- Migrated from tmux, Herdr, Ghostty and iTerm2.

-- Prefix passthrough: ctrl+a twice sends ctrl+a to the program.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- Repeat mode (tmux bind -r): ctrl+a then alt+r enters, enter or escape leaves.
rex.mode("repeat", { exclusive = true })
rex.bind("ctrl+a>alt+r", "client.mode.enter", { name = "repeat" })
rex.bind("repeat/enter", "client.mode.exit")
rex.bind("repeat/escape", "client.mode.exit")

-- tmux (~/.tmux.conf)
rex.bind("ctrl+a>ctrl+e", "client.tab.new")
rex.bind("ctrl+a>c", "client.tab.new")
rex.bind("ctrl+a>ctrl+[", "client.tab.previous")
rex.bind("repeat/ctrl+[", "client.tab.previous")
rex.bind("ctrl+a>ctrl+]", "client.tab.next")
rex.bind("repeat/ctrl+]", "client.tab.next")
rex.bind("ctrl+a>ctrl+o", "pane.move", { direction = "down" })
rex.bind("repeat/ctrl+o", "pane.move", { direction = "down" })
rex.bind("ctrl+a>shift+=", "pane.zoom")
rex.bind("ctrl+a>x", "pane.close")
rex.bind("ctrl+a>shift+x", "client.tab.close")
rex.bind("alt+1", "client.tab.goto", { index = 1 })
rex.bind("alt+2", "client.tab.goto", { index = 2 })
rex.bind("alt+3", "client.tab.goto", { index = 3 })
rex.bind("alt+4", "client.tab.goto", { index = 4 })
rex.bind("alt+5", "client.tab.goto", { index = 5 })
rex.bind("alt+6", "client.tab.goto", { index = 6 })
rex.bind("alt+7", "client.tab.goto", { index = 7 })
rex.bind("alt+8", "client.tab.goto", { index = 8 })
rex.bind("alt+9", "client.tab.goto", { index = 9 })

-- Herdr (~/.config/herdr/config.toml)
rex.bind("ctrl+a>r", "client.tab.rename")
rex.bind("ctrl+a>shift+r", "session.rename")
rex.bind("ctrl+a>shift+\\", "pane.split", { direction = "right" })
rex.bind("ctrl+a>shift+-", "pane.split", { direction = "down" })
rex.bind("ctrl+a>shift+q", "session.close")
rex.bind("ctrl+a>ctrl+r", "client.config.reload")

-- Sessionizer (port of ~/dotfiles/herdr-sessionizer): sessionizer.lua
local sessionizer = require("sessionizer")
rex.action{
  name = "sessionizer",
  title = "Sessionizer: Switch Session…",
  description = "Open sessions by recency, then zoxide git roots. A directory gets a new session.",
  category = "Sessionizer",
  run = sessionizer.sessionizer,
}
rex.action{
  name = "agents",
  title = "Sessionizer: Jump to Agent…",
  description = "Panes reporting program status, most urgent first.",
  category = "Sessionizer",
  run = sessionizer.agents,
}
rex.bind("ctrl+a>f", "sessionizer")
rex.bind("ctrl+a>a", "agents")

-- Move the focused pane (port of ~/dotfiles/herdr/move-pane.sh): panes.lua
local panes = require("panes")
rex.action{
  name = "move_pane_to_tab",
  title = "Move Pane to Tab N",
  args = { index = "integer" },
  category = "Panes",
  run = panes.to_tab,
}
rex.action{
  name = "move_pane_to_dump",
  title = "Move Pane to Dump Session",
  category = "Panes",
  run = panes.to_dump,
}
for i = 1, 9 do
  rex.bind("ctrl+a>alt+" .. i, "move_pane_to_tab", { index = i })
end
rex.bind("ctrl+a>m", "pane.move_to_new_tab")
rex.bind("ctrl+a>shift+m", "move_pane_to_dump")

-- Ghostty
rex.bind("cmd+c", "pane.copy")
rex.bind("cmd+v", "pane.paste")

-- iTerm2 (GlobalKeyMap)
rex.bind("shift+cmd+left", "client.tab.move", { direction = "backward" })
rex.bind("shift+cmd+right", "client.tab.move", { direction = "forward" })
