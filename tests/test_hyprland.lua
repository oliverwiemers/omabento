-- libexec/hyprland.lua against a stand-in for Hyprland's Lua.

local folder = arg[1]
local binds, events, dispatched, timers, listeners, down, window, cursor

local function hyprland()
  binds, events, dispatched, timers, listeners, down = {}, {}, {}, {}, {}, {}
  window, cursor = { address = "0x1", class = "foot" }, { x = 10.4, y = 20 }
  omabento = nil
  local function dispatcher(name) return function(value) return { name = name, value = value } end end
  hl = {
    dsp = { event = dispatcher("event"), window = { close = dispatcher("close") } },
    dispatch = function(what)
      if what.name == "event" then events[#events + 1] = what.value else dispatched[#dispatched + 1] = what.name .. ":" .. tostring(what.value or "") end
    end,
    bind = function(keys, action, options)
      if keys == "BAD" then error("no such key") end
      local made = { keys = keys, action = action, options = options or {} }
      function made:remove() for at, one in ipairs(binds) do if one == made then table.remove(binds, at) end end end
      binds[#binds + 1] = made
      return made
    end,
    unbind = function(keys) for at = #binds, 1, -1 do if binds[at].keys == keys then table.remove(binds, at) end end end,
    on = function(name, call)
      local made = { name = name, call = call }
      function made:remove() for at, one in ipairs(listeners) do if one == made then table.remove(listeners, at) end end end
      listeners[#listeners + 1] = made
      return made
    end,
    timer = function(call, options) timers[#timers + 1] = { call = call, options = options } end,
    is_key_down = function(code) return down[code] or false end,
    get_active_window = function() return window end,
    get_cursor_pos = function() return cursor end
  }
  -- The user's own.
  for _, keys in ipairs({ "SUPER + W", "ALT + TAB", "ALT + TAB" }) do hl.bind(keys, { name = "mine" }, { description = "Mine" }) end
end

local function eq(got, want, what)
  if got ~= want then error(string.format("%s: expected %s, got %s", what, tostring(want), tostring(got)), 2) end
end
local function run(call) return dofile(folder .. "/hyprland.lua")[call] end
local function press(keys, release)
  for _, made in ipairs({ table.unpack(binds) }) do
    if made.keys == keys and (made.options.release or false) == (release or false) then
      if type(made.action) == "function" then made.action() else hl.dispatch(made.action) end
    end
  end
end
local function key(code, state)
  down[code] = state == 1 or nil
  for _, one in ipairs({ table.unpack(listeners) }) do one.call(code, 0, state) end
end
local function fire()
  local due = timers
  timers = {}
  for _, one in ipairs(due) do one.call() end
end
local function named(keys)
  local count = 0
  for _, made in ipairs(binds) do if made.keys == keys then count = count + 1 end end
  return count
end
local function entry(name, trigger, more)
  local made = { name = name, trigger = trigger, description = "Omabento: x", replaces = {}, mods = {}, follow = false }
  for k, v in pairs(more or {}) do made[k] = v end
  return made
end
local function guard(mode, more)
  local made = { mode = mode, all = false, apps = { foot = true }, keys = { { keys = "SUPER + W", description = "Close" } } }
  for k, v in pairs(more or {}) do made[k] = v end
  return made
end
local function want(keys, with, owner) return { owner = owner or "a", keys = keys, guard = with } end

-- A key next to what is there, and gone again.
hyprland()
eq(run("apply")(want({ entry("F5", "F5"), entry("BAD", "BAD") })), "ok", "a key")
press("F5")
eq(events[1], "omabento,pressed,F5", "it tells the shell")
eq(#binds, 4, "a bad key is left out")
eq(run("apply")(want({ entry("F6", "F6") })), "ok", "another instead")
eq(named("F5"), 0, "the former is gone")
eq(run("clear")("someone else"), "ok", "not theirs")
eq(named("F6"), 1, "stays for its owner")
eq(run("clear")("a"), "ok", "nothing to bring back")
eq(#binds, 3, "nothing is left")
eq(omabento, nil, "not even the global")

-- One in the place of the user's, held like Alt+Tab.
hyprland()
local tab = entry("ALT_TAB", "ALT + TAB", { replaces = { "ALT + TAB" }, mods = { 64, 108 } })
eq(run("apply")(want({ tab })), "ok", "taken over")
eq(named("ALT + TAB"), 1, "only ours")
key(64, 1)
press("ALT + TAB")
key(23, 0)
eq(#events, 1, "Tab up is not the end")
key(108, 1)
key(108, 0)
eq(#events, 1, "the other Alt is still down")
key(64, 0)
eq(table.concat(events, " "), "omabento,pressed,ALT_TAB omabento,released,ALT_TAB", "Alt up is")
key(64, 1)
key(64, 0)
eq(#events, 2, "once")
eq(run("apply")(want({ tab, entry("F5", "F5") })), "ok", "more keys leave it taken over")
eq(run("apply")(want({ entry("F5", "F5") })), "reload", "given back, the user's config has to be read")
eq(#listeners, 0, "nothing listens")
hyprland()
run("apply")(want({ tab }))
-- As the shell says it when it goes, without this file.
eq(omabento.clear("b"), "ok", "not someone else's")
eq(omabento.clear("a"), "reload", "leaving, too")
eq(omabento, nil, "nothing is left")

-- The pointer, while the ring's button is down.
hyprland()
run("apply")(want({ entry("mouse_276", "mouse:276", { follow = true }) }))
press("mouse:276")
eq(table.concat(events, " "), "omabento,pressed,mouse_276 omabento,at,mouse_276,10,20", "the button, and where the pointer is")
fire()
eq(#events, 2, "at rest, nothing new")
cursor = { x = 11, y = 25 }
fire()
eq(events[3], "omabento,at,mouse_276,11,25", "it moved")
press("mouse:276", true)
eq(events[4], "omabento,released,mouse_276", "the button is up")
fire()
eq(#timers, 0, "and nobody looks any more")

-- Twice.
hyprland()
eq(run("apply")(want({}, guard("twice"))), "ok", "guarded")
press("SUPER + W")
eq(#dispatched, 0, "once isn't enough")
eq(events[1], "omabento,guard,twice,foot", "the shell says so")
press("SUPER + W")
eq(dispatched[1], "close:", "twice is")
press("SUPER + W")
fire()
press("SUPER + W")
eq(#dispatched, 1, "too slow")
window = { address = "0x2", class = "foot" }
press("SUPER + W")
eq(#dispatched, 1, "another window starts again")
window = { address = "0x3", class = "mpv" }
press("SUPER + W")
eq(#dispatched, 2, "others close at once")
omabento.close()
eq(#dispatched, 3, "so they do for a mouse button")
window = nil
press("SUPER + W")
eq(#dispatched, 3, "no window, nothing")
eq(run("apply")(want({}, guard("twice", { all = true, keys = {} }))), "ok", "asked again, Hyprland has only ours")
eq(named("SUPER + W"), 1, "and it stays")
eq(run("apply")(want({})), "reload", "switched off")

-- One of the guard's keys, given to something else.
hyprland()
local taken = entry("SUPER_W", "SUPER + W", { replaces = { "SUPER + W" } })
eq(run("apply")(want({ taken }, guard("twice"))), "ok", "both at once")
eq(named("SUPER + W"), 1, "the key wins")
press("SUPER + W")
eq(events[1], "omabento,pressed,SUPER_W", "and does what it is for")
taken.replaces = {}
eq(run("apply")(want({ taken }, guard("twice", { keys = {} }))), "ok", "once more")
eq(named("SUPER + W"), 1, "still")
eq(run("apply")(want({}, guard("twice", { keys = {} }))), "reload", "then the guard needs the user's config again")

-- Held.
hyprland()
run("apply")(want({}, guard("hold")))
press("SUPER + W")
eq(events[1], "omabento,guard,hold,foot", "said")
press("SUPER + W", true)
fire()
eq(#dispatched, 0, "let go too soon")
press("SUPER + W")
fire()
eq(dispatched[1], "close:", "long enough")
press("SUPER + W")
window = { address = "0x9", class = "foot" }
fire()
eq(#dispatched, 1, "never another window")

print("hyprland.lua: all as expected")
