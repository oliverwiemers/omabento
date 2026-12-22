-- Omabento's half inside Hyprland: the keys and mouse buttons given to its
-- actions, and the second thought before a window closes.
--
--   hyprctl repl 'return dofile("<here>/hyprland.lua").apply({ ... })'
--
-- What is wanted comes as { owner, keys = { { name, trigger, description,
-- replaces, mods, follow } }, guard = { mode, all, apps, keys } }. The answer is "ok",
-- or "reload" when a binding of the user's has to come back: only their own
-- config knows it, so that has to be read again, and then this once more.
--
-- A config reload starts Lua afresh and takes everything here along.
-- `omabento` is the one global, and holds what is there to be undone.

local M = {}

-- How long a second press counts, and how long to hold, in milliseconds.
local AGAIN = 1500
local HOLD = 600

local function tell(...)
  hl.dispatch(hl.dsp.event((table.concat({ "omabento", ... }, ","):gsub("%c", " "))))
end

local function undo(state)
  state.following, state.holding = nil, nil
  for _, item in ipairs(state.live or {}) do
    pcall(function() item:remove() end)
  end
  state.live = {}
end

local function bind(state, keys, dispatcher, options)
  local ok, made = pcall(hl.bind, keys, dispatcher, options)
  if ok and made then state.live[#state.live + 1] = made end
  return ok
end

-- --- keys and buttons -------------------------------------------------------

-- Everything is said the same way, so that a key's release never overtakes
-- its press.

-- Where the pointer is, for as long as the key is down. A window doesn't hear
-- that itself: while a mouse button is down, every movement still belongs to
-- the window it went down on.
local function follow(state, key)
  local x, y
  local function look()
    if state.following ~= key.name then return end
    local at = hl.get_cursor_pos()
    if at and (at.x ~= x or at.y ~= y) then
      x, y = at.x, at.y
      tell("at", key.name, string.format("%.0f", x), string.format("%.0f", y))
    end
    hl.timer(look, { timeout = 16, type = "oneshot" })
  end
  state.following = key.name
  look()
end

local function give(state, key)
  bind(state, key.trigger, function()
    tell("pressed", key.name)
    if #key.mods > 0 then state.holding = key end
    if key.follow then follow(state, key) end
  end, { description = key.description })
  if not key.follow then return end
  -- As in Omarchy's o.bind_hold: only so does a release always arrive.
  bind(state, key.trigger, function()
    state.following = nil
    tell("released", key.name)
  end, { release = true, transparent = true, ignore_mods = true, non_consuming = true })
end

-- A key that is held for as long as something is open: the shell hears when
-- the last of its modifiers is up, whichever window has the keyboard by then.
local function watch(state)
  state.live[#state.live + 1] = hl.on("input.keyboard.key", function(code, _, pressed)
    local key = state.holding
    if not key or pressed ~= 0 then return end
    for _, modifier in ipairs(key.mods) do
      if modifier ~= code and hl.is_key_down(modifier) then return end
    end
    state.holding = nil
    tell("released", key.name)
  end)
end

-- --- the second thought -----------------------------------------------------

local function guarding(state, guard)
  local pending, turn = nil, 0

  local function guarded(window)
    return guard.all or guard.apps[window.class] or false
  end
  local function close() hl.dispatch(hl.dsp.window.close()) end

  local function twice()
    local window = hl.get_active_window()
    if not window then return end
    if not guarded(window) or pending == window.address then
      pending = nil
      close()
      return
    end
    pending, turn = window.address, turn + 1
    local mine = turn
    tell("guard", "twice", window.class)
    hl.timer(function() if turn == mine then pending = nil end end, { timeout = AGAIN, type = "oneshot" })
  end

  local function press()
    local window = hl.get_active_window()
    if not window then return end
    if not guarded(window) then
      close()
      return
    end
    pending, turn = window.address, turn + 1
    local mine = turn
    tell("guard", "hold", window.class)
    hl.timer(function()
      local now = hl.get_active_window()
      if turn == mine and pending and now and now.address == pending then
        pending = nil
        close()
      end
    end, { timeout = HOLD, type = "oneshot" })
  end

  for keys, description in pairs(state.closers) do
    if guard.mode == "hold" then
      bind(state, keys, press, { description = description })
      bind(state, keys, function() pending = nil end,
        { release = true, transparent = true, ignore_mods = true, non_consuming = true })
    else
      bind(state, keys, twice, { description = description })
    end
  end
  -- For a mouse button, which has nothing to hold.
  state.close = twice
end

-- --- both -------------------------------------------------------------------

function M.apply(want)
  local before = omabento or {}
  undo(before)

  local wanted = {}
  for _, key in ipairs(want.keys) do wanted[key.name] = true end
  if want.guard then wanted["guard"] = true end

  -- [the user's keys whose own binding is gone] = what took its place
  local replaced = {}
  for keys, name in pairs(before.replaced or {}) do
    if not wanted[name] then
      omabento = nil
      return "reload"
    end
    replaced[keys] = name
  end

  -- With the way back: by the time it is needed, this file may be gone.
  local state = { owner = want.owner, live = {}, replaced = replaced, closers = {}, clear = M.clear }
  omabento = state

  -- First, so that a key of the user's can take one of its keys over.
  if want.guard then
    for keys, description in pairs(before.closers or {}) do state.closers[keys] = description end
    for _, closer in ipairs(want.guard.keys) do
      hl.unbind(closer.keys)
      replaced[closer.keys] = "guard"
      state.closers[closer.keys] = closer.description
    end
    guarding(state, want.guard)
  end

  local any_held = false
  for _, key in ipairs(want.keys) do
    for _, keys in ipairs(key.replaces) do
      hl.unbind(keys)
      replaced[keys] = key.name
      state.closers[keys] = nil
    end
    give(state, key)
    any_held = any_held or #key.mods > 0
  end
  if any_held then watch(state) end

  return "ok"
end

-- Leaves nothing behind, unless a newer Omabento has taken over by now.
function M.clear(owner)
  local state = omabento
  if not state or state.owner ~= owner then return "ok" end
  undo(state)
  omabento = nil
  return next(state.replaced) and "reload" or "ok"
end

return M
