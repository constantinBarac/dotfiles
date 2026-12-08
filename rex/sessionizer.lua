-- Sessionizer for Rex: fuzzy-switch sessions and jump to agents.
-- Port of ~/dotfiles/herdr-sessionizer (herdr workspace = Rex session).
--
--   sessionizer  open sessions (most recently switched first, current last),
--                then zoxide git roots without a session. Picking a directory
--                creates a session there named after it, with one "main" tab.
--   agents       every pane with a program status record (pi, kimchi, Claude
--                Code report it natively), most urgent first.
--
-- Recency only counts switches made through these two pickers: Rex has no
-- "session shown" event a config file can hook.

local M = {}

local HOME = os.getenv("HOME")
local TERMINAL = "com.superlogical.terminal"
local SHELL = "com.superlogical.terminal.shell"

local config = {
  first_tab = "main",
  git_roots_only = true,
  extra_dirs = {}, -- e.g. { HOME .. "/notes" }
}

local state_dir = HOME .. "/.local/state/rex-sessionizer"
local history_file = state_dir .. "/history"

local function fail(err) error(err, 0) end

local function must(result, err)
  if result == nil then fail(err) end
  return result
end

local function display_path(p)
  if p == HOME then return "~" end
  if p:sub(1, #HOME + 1) == HOME .. "/" then return "~" .. p:sub(#HOME + 1) end
  return p
end

local function basename(p) return (p:gsub("/+$", ""):match("([^/]+)$")) or p end

-- file://host/Users/x -> /Users/x, with %XX decoded.
local function url_path(u)
  if type(u) ~= "string" then return nil end
  local p = u:match("^file://[^/]*(/.*)$") or u
  return (p:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- History: one session id per line, newest last. Written only by this file.
local function read_history()
  local rank, n = {}, 0
  local f = io.open(history_file, "r")
  if not f then return rank end
  for line in f:lines() do
    n = n + 1
    rank[line] = n
  end
  f:close()
  return rank
end

local function record_switch(from, to)
  rex.exec({ "mkdir", "-p", state_dir })
  local lines = {}
  local f = io.open(history_file, "r")
  if f then
    for line in f:lines() do lines[#lines + 1] = line end
    f:close()
  end
  if from then lines[#lines + 1] = from end
  lines[#lines + 1] = to
  local start = math.max(1, #lines - 499)
  local out = io.open(history_file .. ".tmp", "w")
  if not out then return end
  for i = start, #lines do out:write(lines[i], "\n") end
  out:close()
  os.rename(history_file .. ".tmp", history_file)
end

local function block_call(session_id, block_id, method)
  return rex.call("block.method", { session_id = session_id, block_id = block_id, method = method })
end

-- Every session with its windows and terminal blocks, plus each block's
-- program status and the session's directory (first block's pwd).
local function scan()
  local list = must(rex.call("session.list"))
  local sessions = {}
  for _, s in ipairs(list.sessions or {}) do
    local view = rex.call("session.view", { session_id = s.session_id })
    local entry = { id = s.session_id, label = s.label or s.session_id, windows = {}, blocks = {} }
    if view then
      for wi, w in ipairs(view.windows or {}) do
        entry.windows[#entry.windows + 1] = w
        for _, layer in ipairs(w.layers or {}) do
          for _, b in ipairs(layer.blocks or {}) do
            if b.creator_name == TERMINAL then
              local st = block_call(s.session_id, b.block_id, "program_status")
              entry.blocks[#entry.blocks + 1] = {
                id = b.block_id,
                label = b.label,
                window_id = w.window_id,
                window_label = w.label,
                window_index = wi,
                records = (st and st.records) or {},
              }
            end
          end
        end
      end
      local first = entry.blocks[1]
      if first then
        local pwd = block_call(s.session_id, first.id, "pwd")
        entry.dir = pwd and url_path(pwd.pwd)
      end
    end
    sessions[#sessions + 1] = entry
  end
  return sessions
end

local URGENCY = { blocked = 0, error = 1, done = 2, working = 3, idle = 4 }

-- The record that best describes a block: the most urgent one.
local function top_record(records)
  local best
  for _, r in ipairs(records) do
    if not best or (URGENCY[r.state] or 9) < (URGENCY[best.state] or 9) then best = r end
  end
  return best
end

local function status_summary(entry)
  local counts, order = {}, { "blocked", "error", "done", "working" }
  for _, b in ipairs(entry.blocks) do
    local r = top_record(b.records)
    if r then counts[r.state] = (counts[r.state] or 0) + 1 end
  end
  local parts = {}
  for _, st in ipairs(order) do
    if counts[st] then parts[#parts + 1] = counts[st] .. " " .. st end
  end
  return table.concat(parts, " · ")
end

local function zoxide_dirs()
  local script = [[
PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
command -v zoxide >/dev/null || exit 0
zoxide query -l | while IFS= read -r d; do
  [ -d "$d" ] || continue
  if [ "$1" = 1 ] && [ ! -e "$d/.git" ]; then continue; fi
  printf '%s\n' "$d"
done]]
  local r = rex.exec({ "/bin/sh", "-c", script, "sh", config.git_roots_only and "1" or "0" }, { timeout = 10 })
  local dirs = {}
  if r and r.ok then
    for line in r.stdout:gmatch("[^\n]+") do dirs[#dirs + 1] = line end
  end
  for _, d in ipairs(config.extra_dirs) do dirs[#dirs + 1] = d end
  return dirs
end

local function show_session(session_id, window_id)
  rex.client.queue("session.select", { session_id = session_id, window_id = window_id })
end

local function create_session(dir)
  local created = must(rex.call("session.create", {
    label = basename(dir),
    initial_windows = {
      {
        window_label = config.first_tab,
        layout = rex.layout.block{ flavor = SHELL, options = { cwd = dir } },
      },
    },
  }))
  return created.session_id
end

function M.sessionizer(ctx)
  local sessions = scan()
  local rank = read_history()
  local open_dirs = {}
  for _, s in ipairs(sessions) do
    if s.dir then open_dirs[s.dir] = true end
  end

  table.sort(sessions, function(a, b)
    local ac, bc = a.id == ctx.session_id, b.id == ctx.session_id
    if ac ~= bc then return bc end
    local ar, br = rank[a.id] or 0, rank[b.id] or 0
    if ar ~= br then return ar > br end
    return a.label < b.label
  end)

  local items = {}
  for _, s in ipairs(sessions) do
    items[#items + 1] = {
      id = "s:" .. s.id,
      title = s.label,
      subtitle = s.dir and display_path(s.dir) or nil,
      detail = status_summary(s),
      icon = "terminal",
    }
  end
  local seen = {}
  for _, d in ipairs(zoxide_dirs()) do
    if not open_dirs[d] and not seen[d] then
      seen[d] = true
      items[#items + 1] = { id = "d:" .. d, title = basename(d), subtitle = display_path(d), icon = "folder" }
    end
  end

  local choice = rex.ui.pick{ title = "Switch session", placeholder = "Session or directory", items = items }
  if choice == nil then return end

  local target
  if choice:sub(1, 2) == "s:" then
    target = choice:sub(3)
  else
    target = create_session(choice:sub(3))
  end
  if target ~= ctx.session_id then record_switch(ctx.session_id, target) end
  show_session(target)
end

function M.agents(ctx)
  local rows = {}
  for _, s in ipairs(scan()) do
    for _, b in ipairs(s.blocks) do
      local r = top_record(b.records)
      if r then
        rows[#rows + 1] = { session = s, block = b, record = r }
      end
    end
  end
  table.sort(rows, function(a, b)
    local af, bf = a.block.id == ctx.block_id, b.block.id == ctx.block_id
    if af ~= bf then return bf end
    local au, bu = URGENCY[a.record.state] or 9, URGENCY[b.record.state] or 9
    if au ~= bu then return au < bu end
    if a.session.label ~= b.session.label then return a.session.label < b.session.label end
    return a.block.window_index < b.block.window_index
  end)

  local items, by_id = {}, {}
  for _, row in ipairs(rows) do
    local r, b = row.record, row.block
    local custom_label = b.label ~= "" and b.label ~= "shell" and b.label
    local custom_window = b.window_label and not b.window_label:match("^Window %x+$") and b.window_label
    local name = custom_label or r.msg or custom_window or r.effective_app or r.app or b.id
    items[#items + 1] = {
      id = b.id,
      title = name,
      subtitle = row.session.label .. " · " .. (b.window_label or ""),
      detail = r.state .. "  " .. (r.effective_app or r.app or ""),
      icon = "person",
    }
    by_id[b.id] = row
  end
  if #items == 0 then
    items[1] = { id = "none", title = "No agents are reporting status" }
  end

  local choice = rex.ui.pick{ title = "Jump to agent", placeholder = "Agent", items = items }
  local row = choice and by_id[choice]
  if not row then return end

  must(rex.call("session.focus_block", { session_id = row.session.id, block_id = row.block.id }))
  if row.session.id ~= ctx.session_id then record_switch(ctx.session_id, row.session.id) end
  show_session(row.session.id, row.block.window_id)
end

return M
