-- Move the focused pane: to tab N, or to the "dump" session.
-- Port of ~/dotfiles/herdr/move-pane.sh. Moving to a new tab is the built-in
-- pane.move_to_new_tab client action.

local M = {}

local SHELL = "com.superlogical.terminal.shell"
local DUMP = "dump"

local function fail(err) error(err, 0) end

local function must(result, err)
  if result == nil then fail(err) end
  return result
end

local function window_of(view, block_id)
  for i, w in ipairs(view.windows or {}) do
    for _, layer in ipairs(w.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == block_id then return w, i end
      end
    end
  end
end

local function block_count(window)
  local n = 0
  for _, layer in ipairs(window.layers or {}) do n = n + #(layer.blocks or {}) end
  return n
end

-- Split the focused pane into the right half of tab N (tab-bar order, as alt+N).
function M.to_tab(ctx, args)
  if not ctx.block_id then fail("no focused pane") end
  local view = must(rex.session.view{})
  local target = (view.windows or {})[args.index]
  if not target then fail("this session has no tab " .. args.index) end
  local _, current = window_of(view, ctx.block_id)
  if current == args.index then return end
  must(rex.session.move_block{
    block_id = ctx.block_id,
    anchor_block_id = target.focused_block_id,
    direction = "horizontal",
    side = "after",
  })
end

-- Move the focused pane into its own tab in the "dump" session, keeping focus here.
function M.to_dump(ctx)
  if not ctx.block_id then fail("no focused pane") end
  local list = must(rex.call("session.list"))
  local dump
  for _, s in ipairs(list.sessions or {}) do
    if s.label == DUMP then dump = s.session_id break end
  end
  if dump == ctx.session_id then fail("this pane is already in the " .. DUMP .. " session") end

  local view = must(rex.session.view{})
  local window = window_of(view, ctx.block_id)
  if not window then fail("focused pane is not in a tab") end

  local window_id = window.window_id
  if block_count(window) > 1 then
    -- A window can only be created with new blocks, so give the pane a
    -- placeholder tab, move it in, and drop the placeholder.
    local w = must(rex.session.new_window{
      focus = false,
      window_label = DUMP,
      layout = rex.layout.block{ flavor = SHELL },
    })
    local placeholder = w.block_ids[1]
    must(rex.session.move_block{ block_id = ctx.block_id, anchor_block_id = placeholder })
    must(rex.call("block.close", { session_id = ctx.session_id, block_id = placeholder }))
    window_id = w.window_id
  end

  if not dump then
    dump = must(rex.call("session.create", { label = DUMP })).session_id
  end
  must(rex.call("session.transfer_window", {
    session_id = ctx.session_id, window_id = window_id, to_session_id = dump,
  }))
end

return M
