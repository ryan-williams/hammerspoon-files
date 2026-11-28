-- `hs` CLI access (`hs -c 'hs.reload()'`), so scripts/agents can reload + test.
require("hs.ipc")

hs.application.enableSpotlightForNameSearches(true)

hs.hotkey.bind({"alt"}, "r", function() hs.reload() end)

hs.hotkey.bind({"alt","shift"}, "h", function() hs.hints.windowHints() end)

hs.hotkey.bind({"alt","cmd"}, "h", function()
  local console = hs.console.hswindow()
  if console and console:isVisible() then
    console:close()
  else
    hs.openConsole()
  end
end)
hs.hints.style = "vimperator"

function frame(fn)
  return function()
    local win = hs.window.focusedWindow()
    local f = win:frame()
    local screen = win:screen()
    local s = screen:frame()
    fn(f, s)
    win:setFrame(f)
  end
end

for i = 1,9 do
  -- Skip alt-1 (reserved for 1Password), but keep other alt-1 combinations
  if i ~= 1 then
    hs.hotkey.bind(
        { "alt" }, tostring(i),
        frame(
            function(f, s)
              f.x = s.x + s.w * (10 - i) / 10
              f.w = s.w * i / 10
              f.y = s.y
              f.h = s.h
            end
        )
    )
  end

  hs.hotkey.bind(
      { "alt", "shift" }, tostring(i),
      frame(
          function(f, s)
            f.x = s.x
            f.w = s.w * i / 10
            f.y = s.y
            f.h = s.h
          end
      )
  )
  hs.hotkey.bind(
      { "alt", "ctrl" }, tostring(i),
      frame(
          function(f, s)
            f.h = s.h * i / 10
            f.y = min(f.y, s.y + s.h - f.h)
          end
      )
  )
  hs.hotkey.bind(
      { "alt", "ctrl", "shift" }, tostring(i),
      frame(
          function(f, s)
            f.x = s.x
            f.w = s.w
            f.y = s.y
            f.h = s.h * i / 10
          end
      )
  )
end

hs.hotkey.bind(
    {'alt'}, '0',
    frame(
        function(f, s)
          f.x = s.x
          f.w = s.w
          f.y = s.y
          f.h = s.h
        end
    )
)

M = 10
N = 10

-- Create canvases for on-screen indicators (one per monitor)
local resizeModeIndicators = {}

k = hs.hotkey.modal.new('alt', 'a')

-- Rapid-fire safety: eject WM mode when the user is clearly typing, not WMing.
-- Watches ALL keyDown events (not just bound-key firings) so unbound keys that
-- pass through to the focused app still register as "typing" — otherwise the
-- vowels in "hello" leak into a text field silently while h/l fire WM actions,
-- and we never notice you weren't in WM on purpose.
--   - two DIFFERENT keys within RAPID_MS ejects
--   - same key repeat is always fine (nudge chaining like `h h h h h`)
--   - first key of any sequence still fires; only subsequent rapid keys eject
--     (we can't cancel a key event that's already in-flight)
local RAPID_MS = 0.150
local lastKeyCode, lastKeyAt = nil, 0
local wmRapidTap = hs.eventtap.new({ hs.eventtap.event.types.keyDown }, function(event)
  local now  = hs.timer.secondsSinceEpoch()
  local code = event:getKeyCode()
  if lastKeyCode and code ~= lastKeyCode and (now - lastKeyAt) < RAPID_MS then
    hs.alert.show("🛑 WM mode canceled (rapid input)", 1.5)
    k:exit()
  end
  lastKeyCode = code
  lastKeyAt   = now
  return false  -- pass through
end)

function k:entered()
  hs.alert 'Resize mode'
  lastKeyCode, lastKeyAt = nil, 0
  wmRapidTap:start()

  -- Show indicator on all screens
  local allScreens = hs.screen.allScreens()
  for i, screen in ipairs(allScreens) do
    local screenFrame = screen:frame()
    local indicator = hs.canvas.new({
      x = screenFrame.x + screenFrame.w - 200,
      y = screenFrame.y + 30,
      w = 180,
      h = 40
    })
    indicator:appendElements({
      type = "rectangle",
      fillColor = { red = 0.2, green = 0.2, blue = 0.2, alpha = 0.9 },
      roundedRectRadii = { xRadius = 10, yRadius = 10 }
    }, {
      type = "text",
      text = "🔧 WINDOW MGMT MODE",
      textAlignment = "center",
      textColor = { white = 1 },
      textSize = 16,
      frame = { x = 0, y = 10, w = 180, h = 20 }
    })
    indicator:show()
    resizeModeIndicators[i] = indicator
  end
end

function k:exited()
  hs.alert 'Exited resize mode'
  wmRapidTap:stop()

  -- Hide all on-screen indicators
  for _, indicator in ipairs(resizeModeIndicators) do
    indicator:delete()
  end
  resizeModeIndicators = {}
end
k:bind('alt', 'a', function() k:exit() end)
k:bind('', 'escape', function() k:exit() end)
k:bind('', 'J', 'Pressed J',function() print 'let the record show that J was pressed' end)

max = math.max
min = math.min

function bind(mods, keys, fn)
  for i,key in ipairs(keys) do
    k:bind(mods, key, frame(fn))
  end
end

function resizeBindings(base, far, k, sk, S)

  function extendBase(f, s)
    local cur = f[k]
    f[k] = max(s[k], f[k] - s[sk] / S)
    local increase = cur - f[k]
    f[sk] = f[sk] + increase
  end

  function shrinkBase(f, s)
    local cur = f[k]
    f[k] = min(s[k] + s[sk], f[k] + s[sk] / S)
    local decrease = f[k] - cur
    f[sk] = f[sk] - decrease
  end

  function throwBase(f, s)
    local cur = f[k]
    f[k] = s[k]
    local increase = cur - f[k]
    f[sk] = f[sk] + increase
  end

  function extendFar(f, s) f[sk] = min(s[sk] - (f[k] - s[k]), f[sk] + s[sk] / S) end
  function shrinkFar(f, s) f[sk] = max(0, f[sk] - s[sk] / S) end
  function throwFar(f, s) f[sk] = s[sk] - (f[k] - s[k]) end

  function nudgeBase(f, s) f[k] = max(s[k], f[k] - s[sk] / S) end
  function flushBase(f, s) f[k] = s[k] end

  function nudgeFar(f, s) f[k] = min(s[sk] - f[sk] + s[k], f[k] + s[sk] / S) end
  function flushFar(f, s) f[k] = s[sk] - f[sk] + s[k] end

  -- Direction-centric: arrow = direction of movement, shift = other edge
  -- base direction (left/up): default extends base edge, shift shrinks far edge
  bind('', base, extendBase)
  bind('shift', base, shrinkFar)
  bind('ctrl', base, throwBase)

  -- far direction (right/down): default extends far edge, shift shrinks base edge
  bind('', far, extendFar)
  bind('shift', far, shrinkBase)
  bind('ctrl', far, throwFar)

  -- cmd: "nudge" in the "base" direction
  -- cmd+ctrl: move all the way to "base" edge
  bind("cmd", base, nudgeBase)
  bind({"cmd", "ctrl"}, base, flushBase)

  -- Same two "move" bindings, but toward the "far" edge
  bind("cmd", far, nudgeFar)
  bind({"cmd", "ctrl"}, far, flushFar)
end

resizeBindings({ 'h', 'left' }, { 'l', 'right' }, 'x', 'w', M)
resizeBindings({ 'k',   'up' }, { 'j',  'down' }, 'y', 'h', N)

-- Helper function to check if screen is laptop/small
local function isSmallScreen(screen)
  local name = screen:name():lower()
  return name:find("color lcd") or name:find("built%-in retina display")
end

-- Helper function to determine default window sizing for a screen and app
local function getDefaultSizing(screen, win)
  local app = win:application()
  if not app then return { x = 0, y = 0, w = 1, h = 1 } end

  local appName = app:name()
  local isSmall = isSmallScreen(screen)

  -- Define app-specific sizing preferences
  local appSizing = {
    -- Apps that should always be fullscreen
    ["iTerm2"] = { small = { x = 0, y = 0, w = 1, h = 1 }, big = { x = 0, y = 0, w = 1, h = 1 } },
    ["Signal"] = { small = { x = 0, y = 0, w = 1, h = 1 }, big = { x = 0.5, y = 0, w = 0.5, h = 1 } },
    ["WhatsApp"] = { small = { x = 0, y = 0, w = 1, h = 1 }, big = { x = 0.5, y = 0, w = 0.5, h = 1 } },

    -- Apps that go half-screen on big monitors
    ["Google Chrome"] = { small = { x = 0, y = 0, w = 1, h = 1 }, big = { x = 0, y = 0, w = 0.5, h = 1 } },
    ["IntelliJ IDEA"] = { small = { x = 0.1, y = 0, w = 0.9, h = 1 }, big = { x = 0.5, y = 0, w = 0.5, h = 1 } },
    ["Code"] = { small = { x = 0.1, y = 0, w = 0.9, h = 1 }, big = { x = 0.5, y = 0, w = 0.5, h = 1 } },
    ["Slack"] = { small = { x = 0.1, y = 0, w = 0.9, h = 1 }, big = { x = 0.5, y = 0, w = 0.5, h = 1 } },
    ["Safari"] = { small = { x = 0.1, y = 0, w = 0.9, h = 1 }, big = { x = 0.5, y = 0, w = 0.5, h = 1 } },
    ["Calendar"] = { small = { x = 0.1, y = 0, w = 0.9, h = 1 }, big = { x = 0.5, y = 0, w = 0.5, h = 1 } },
  }

  local sizing = appSizing[appName]
  if sizing then
    return isSmall and sizing.small or sizing.big
  end

  -- Default sizing for unknown apps
  if isSmall then
    return { x = 0.1, y = 0, w = 0.9, h = 1 }  -- Almost full on laptop
  else
    return { x = 0.5, y = 0, w = 0.5, h = 1 }  -- Right half on big screen
  end
end

-- Show monitor information (bind to 'd' for "display" in window mode)
k:bind('', 'd', function()
  local screens = hs.screen.allScreens()
  local info = "=== Monitor Information ===\n"
  local namesOnly = {}
  for i, screen in ipairs(screens) do
    local name = screen:name()
    local frame = screen:frame()
    local isSmall = isSmallScreen(screen)
    info = info .. string.format("%d. %s\n   Size: %dx%d\n   Type: %s\n",
      i, name, frame.w, frame.h, isSmall and "Small/Laptop" or "Big/External")
    table.insert(namesOnly, name)
  end

  -- Copy monitor names to clipboard
  local namesList = table.concat(namesOnly, "\n")
  hs.pasteboard.setContents(namesList)

  hs.alert(info .. "\n📋 Names copied to clipboard!", 5)  -- Show for 5 seconds
  print(info)  -- Also print to console
  print("Copied to clipboard:\n" .. namesList)
end)

-- Throw window to other monitor with default sizing
k:bind('', 't', function()
  local win = hs.window.focusedWindow()
  if not win then
    hs.alert("No focused window")
    return
  end

  local currentScreen = win:screen()
  local allScreens = hs.screen.allScreens()

  if #allScreens <= 1 then
    hs.alert("Only one screen available")
    return
  end

  -- Find current screen index
  local currentIndex = nil
  for i, screen in ipairs(allScreens) do
    if screen == currentScreen then
      currentIndex = i
      break
    end
  end

  -- Calculate next screen index (cycle)
  local nextIndex = currentIndex % #allScreens + 1
  local targetScreen = allScreens[nextIndex]

  -- Move window to target screen
  win:moveToScreen(targetScreen)

  -- Apply default sizing for this app and screen
  local targetFrame = targetScreen:frame()
  local sizing = getDefaultSizing(targetScreen, win)
  win:setFrame({
    x = targetFrame.x + targetFrame.w * sizing.x,
    y = targetFrame.y + targetFrame.h * sizing.y,
    w = targetFrame.w * sizing.w,
    h = targetFrame.h * sizing.h
  })
end)

-- Open Hammerspoon console (bind to 'c' for "console")
k:bind('', 'c', function()
  hs.toggleConsole()
end)

-- Apply laptop-only layout (bind to 'o' for "only laptop")
k:bind('', 'o', function()
  local laptop = findscreen('Color LCD') or findscreen('Built-in Retina Display')
  if laptop == nil then
    hs.alert("Laptop screen not found")
    return nil
  end
  layout(laptopOnly(laptop))
end)

-- Apply multi-monitor layout (same as cmd-ctrl-m)
k:bind('', 'm', function()
  local laptop = findscreen({'Color LCD', 'Built%-in Retina Display'})
  local external = findExternalScreen(laptop)

  if laptop == nil or external == nil then
    -- Show detailed debug info when screens aren't found
    local screens = hs.screen.allScreens()
    local screenList = ""
    for _, s in ipairs(screens) do
      screenList = screenList .. "\n  - " .. s:name()
    end
    hs.alert('Missing screen!\nLaptop: '..(laptop and laptop:name() or 'NOT FOUND')..
            '\nExternal: '..(external and external:name() or 'NOT FOUND')..
            '\n\nAvailable screens:' .. screenList, 5)
    return nil
  end

  positionITerm2OnBig(external)
  layout(bigsmall(external, laptop))
end)

-- Throw window to other monitor - left half
k:bind('shift', 't', function()
  local win = hs.window.focusedWindow()
  if not win then
    hs.alert("No focused window")
    return
  end

  local currentScreen = win:screen()
  local allScreens = hs.screen.allScreens()

  if #allScreens <= 1 then
    hs.alert("Only one screen available")
    return
  end

  -- Find current screen index
  local currentIndex = nil
  for i, screen in ipairs(allScreens) do
    if screen == currentScreen then
      currentIndex = i
      break
    end
  end

  -- Calculate next screen index (cycle)
  local nextIndex = currentIndex % #allScreens + 1
  local targetScreen = allScreens[nextIndex]

  -- Move window to target screen
  win:moveToScreen(targetScreen)

  -- Apply left half sizing
  local targetFrame = targetScreen:frame()
  win:setFrame({
    x = targetFrame.x,
    y = targetFrame.y,
    w = targetFrame.w * 0.5,
    h = targetFrame.h
  })
end)

-- Number keys in WM mode: width/height sizing
for i = 1, 9 do
  -- \d: set width i/10, keep position (clamp right edge)
  k:bind('', tostring(i), function()
    local win = hs.window.focusedWindow()
    if not win then return end
    local s = win:screen():frame()
    local f = win:frame()
    f.w = s.w * i / 10
    f.x = min(f.x, s.x + s.w - f.w)
    win:setFrame(f)
  end)

  -- shift-\d: full height, left-aligned, width = i/10 (like alt-shift-\d)
  k:bind('shift', tostring(i), function()
    local win = hs.window.focusedWindow()
    if not win then return end
    local s = win:screen():frame()
    local f = win:frame()
    f.x = s.x
    f.w = s.w * i / 10
    f.y = s.y
    f.h = s.h
    win:setFrame(f)
  end)

  -- ctrl-\d: set height i/10, keep position (clamp bottom edge)
  k:bind('ctrl', tostring(i), function()
    local win = hs.window.focusedWindow()
    if not win then return end
    local s = win:screen():frame()
    local f = win:frame()
    f.h = s.h * i / 10
    f.y = min(f.y, s.y + s.h - f.h)
    win:setFrame(f)
  end)

  -- ctrl-shift-\d: pin to top, height = i/10, keep width
  k:bind({'ctrl', 'shift'}, tostring(i), function()
    local win = hs.window.focusedWindow()
    if not win then return end
    local s = win:screen():frame()
    local f = win:frame()
    f.y = s.y
    f.h = s.h * i / 10
    win:setFrame(f)
  end)
end

-- 0: full screen (width)
k:bind('', '0', function()
  local win = hs.window.focusedWindow()
  if not win then return end
  local s = win:screen():frame()
  local f = win:frame()
  f.x = s.x
  f.w = s.w
  f.y = s.y
  f.h = s.h
  win:setFrame(f)
end)

-- shift-0: full width, keep height/y
k:bind('shift', '0', function()
  local win = hs.window.focusedWindow()
  if not win then return end
  local s = win:screen():frame()
  local f = win:frame()
  f.x = s.x
  f.w = s.w
  win:setFrame(f)
end)

-- ctrl-0 / ctrl-shift-0: full height, keep width/x
k:bind('ctrl', '0', function()
  local win = hs.window.focusedWindow()
  if not win then return end
  local s = win:screen():frame()
  local f = win:frame()
  f.y = s.y
  f.h = s.h
  win:setFrame(f)
end)

k:bind({'ctrl', 'shift'}, '0', function()
  local win = hs.window.focusedWindow()
  if not win then return end
  local s = win:screen():frame()
  local f = win:frame()
  f.y = s.y
  f.h = s.h
  win:setFrame(f)
end)

function map(tbl, f)
  local t = {}
  for k,v in pairs(tbl) do
    t[k] = f(v)
  end
  return t
end

function mapToArr(tbl, f)
  local t = {}
  local i = 1
  for k,v in pairs(tbl) do
    t[i] = f(k, v)
    i = i + 1
  end
  return t
end

function reduce(tbl, f)
  local t = nil
  for k,v in pairs(tbl) do
    if t == nil then
      t = v
    else
      t = f(t, v)
    end
  end
  return t
end

function foldLeft(tbl, z, f)
  local t = z
  for k,v in pairs(tbl) do
    t = f(t, v)
  end
  return t
end

function str(o)
  if type(o) == 'table' then
    return '{ '..table.concat(mapToArr(o, function(k, v) return k..': '..str(v) end), ', ')..' }'
  else
    return tostring(o)
  end
end

function bigsmall(big, sml)
  return {
  [   "Google Chrome" ] = { screen = big, shape = { x=0  , y=0, w=0.5, h=1 } },
  -- iTerm2 handled specially by positionITerm2OnBig (multi-window aware)
  [   "IntelliJ IDEA" ] = { screen = big, shape = { x=0.5, y=0, w=0.5, h=1 } },
  [            "Code" ] = { screen = big, shape = { x=0.5, y=0, w=0.5, h=1 } },
  [           "Slack" ] = { screen = big, shape = { x=0.5, y=0, w=0.5, h=1 } },
  [          "Safari" ] = { screen = big, shape = { x=0.5, y=0, w=0.5, h=1 } },
  [          "Signal" ] = { screen = sml, shape = { x=0  , y=0, w=1  , h=1 } },
  [        "WhatsApp" ] = { screen = sml, shape = { x=0  , y=0, w=1  , h=1 } },
}
end

function laptopOnly(laptop)
  local right = { x=0.1, y=0, w=0.9, h=1 }
  local  full = { x=0  , y=0, w=1  , h=1 }
  return {
    [   "Google Chrome" ] = { screen = laptop, shape = right },
    [          "iTerm2" ] = { screen = laptop, shape =  full },
    [   "IntelliJ IDEA" ] = { screen = laptop, shape = right },
    [            "Code" ] = { screen = laptop, shape = right },
    [           "Slack" ] = { screen = laptop, shape = right },
    [          "Safari" ] = { screen = laptop, shape = right },
    [          "Signal" ] = { screen = laptop, shape =  full },
    [        "WhatsApp" ] = { screen = laptop, shape =  full },
  }
end

-- Position iTerm2 windows on the big screen:
--   2 windows already L/R → leave alone
--   2 windows otherwise   → tile L/R
--   1 window              → fullscreen on big
--   3+ windows            → focused (or first) on L, rest on R
function positionITerm2OnBig(bigScreen)
  local iterm = hs.application.find("iTerm2")
  if not iterm then return end

  local windows = {}
  for _, w in ipairs(iterm:allWindows()) do
    if w:isStandard() then table.insert(windows, w) end
  end
  if #windows == 0 then return end

  local f = bigScreen:frame()
  local leftRect  = { x = f.x,             y = f.y, w = f.w / 2, h = f.h }
  local rightRect = { x = f.x + f.w / 2,   y = f.y, w = f.w / 2, h = f.h }

  local function approxEqual(a, b)
    local tol = 30
    return math.abs(a.x - b.x) < tol and math.abs(a.y - b.y) < tol
       and math.abs(a.w - b.w) < tol and math.abs(a.h - b.h) < tol
  end

  if #windows == 1 then
    windows[1]:setFrame(f)
    return
  end

  if #windows == 2 then
    local w1, w2 = windows[1], windows[2]
    if w1:screen() == bigScreen and w2:screen() == bigScreen then
      local f1, f2 = w1:frame(), w2:frame()
      if (approxEqual(f1, leftRect)  and approxEqual(f2, rightRect)) or
         (approxEqual(f1, rightRect) and approxEqual(f2, leftRect))  then
        return  -- already L/R, leave alone
      end
    end
    w1:setFrame(leftRect)
    w2:setFrame(rightRect)
    return
  end

  -- 3+ windows: focused iTerm window (else first) on L, rest on R
  local focused = hs.window.focusedWindow()
  local leftWin = nil
  if focused then
    for _, w in ipairs(windows) do
      if w:id() == focused:id() then leftWin = w; break end
    end
  end
  if not leftWin then leftWin = windows[1] end

  for _, w in ipairs(windows) do
    if w:id() == leftWin:id() then w:setFrame(leftRect)
    else                           w:setFrame(rightRect) end
  end
end

-- Find a running app by name, case-insensitively, also accepting its `.app`
-- bundle basename (VS Code runs as "Code" from "Visual Studio Code.app").
-- Unlike `hs.application.find`, a miss never falls back to `hs.window.find`,
-- which walks every window of every app via AX and stalls on slow apps.
function findApp(name)
  local lname = name:lower()
  for _, app in ipairs(hs.application.runningApplications()) do
    -- kind -1 = background-only; some have no bundle, and `:path()` throws.
    if app:kind() >= 0 then
      local aname = app:name()
      if aname and aname:lower() == lname then return app end
      local ok, path = pcall(app.path, app)
      local base = ok and path and path:match('([^/]+)%.app$')
      if base and base:lower() == lname then return app end
    end
  end
end

function layout(map)
  -- Filter out applications that aren't currently running
  local layoutTable = {}
  for appName, config in pairs(map) do
    local app = findApp(appName)
    if app then
      table.insert(layoutTable, { app, nil, config.screen, config.shape, nil, nil })
    end
  end

  if #layoutTable > 0 then
    hs.layout.apply(layoutTable)
  else
    hs.alert("No applications to layout")
  end
end

function screenstrs()
  local screens = hs.screen.allScreens()
  local names = map(screens, function(s) return s:name() end)
  print("screens: "..str(names))
  return table.concat(names, ',')
end

function msg(m)
  print(m)
  hs.alert(m)
end

-- Choose the largest external screen when more than one is connected.
function findExternalScreen(laptop)
  local selected, largestArea = nil, -1
  for _, screen in ipairs(hs.screen.allScreens()) do
    if (not laptop or screen:id() ~= laptop:id()) and not isSmallScreen(screen) then
      local f = screen:frame()
      local area = f.w * f.h
      if area > largestArea then
        selected, largestArea = screen, area
      end
    end
  end
  return selected
end

function findscreen(...)
  if type(...) == 'string' then
    local screen = hs.screen.find(...)
    if screen ~= nil then
      return screen
    end
  elseif type(...) == 'array' then
    for s in ... do
      local screen = hs.screen.find(name)
      if screen ~= nil then
        return screen
      end
    end
  else
    for _, name in pairs(...) do
      print('\tchecking name: '..name)
      local screen = hs.screen.find(name:lower())
      if screen ~= nil then
        print('\t\tfound screen: '..name)
        return screen
      end
    end
  end
  msg("Couldn't find screens: "..str(...).." ("..type(...).."; available: "..screenstrs()..")")
end

hs.hotkey.bind(
    { 'cmd', 'ctrl' }, 'm',
    function()
      local laptop = findscreen({'Color LCD', 'Built%-in Retina Display'})
      local external = findExternalScreen(laptop)

      if laptop == nil or external == nil then
        -- Show detailed debug info when screens aren't found
        local screens = hs.screen.allScreens()
        local screenList = ""
        for _, s in ipairs(screens) do
          screenList = screenList .. "\n  - " .. s:name()
        end
        hs.alert('Missing screen!\nLaptop: '..(laptop and laptop:name() or 'NOT FOUND')..
                '\nExternal: '..(external and external:name() or 'NOT FOUND')..
                '\n\nAvailable screens:' .. screenList, 5)
        return nil
      end

      positionITerm2OnBig(external)
      layout(bigsmall(external, laptop))
    end
)

hs.hotkey.bind(
    { 'cmd', 'ctrl' }, 'o',
    function()
      local laptop = findscreen('Color LCD') or findscreen('Built-in Retina Display')
      if laptop == nil then return nil end
      layout(laptopOnly(laptop))
    end
)

-- Focus mode state: when focusBlocked[appName] is true, focusApp(appName) no-ops.
focusBlocked = {}

function focusApp(name)
  if focusBlocked[name] then
    hs.alert(name..' blocked (focus mode)', 1)
    return
  end

  local app = findApp(name)
  if app == nil then
    -- App not running, open it
    hs.alert('Opening '..name)
    hs.application.open(name, 0, true)
    return
  end

  -- Try to get a window to focus
  local windows = app:allWindows()
  if #windows > 0 then
    -- Has windows, focus the first one
    windows[1]:focus()
    return
  end

  -- App is running but has no windows
  -- For 1Password and similar apps, just re-open them
  if name == "1Password" then
    -- 1Password is a menu bar app, re-opening it should show the window
    hs.application.open(name)
  else
    -- For other apps, try activate first
    app:activate()
    -- If still no windows after a brief delay, try opening
    hs.timer.doAfter(0.5, function()
      if #app:allWindows() == 0 then
        hs.application.open(name)
      end
    end)
  end
end

function bindFocusApp(name, modifiers, hotkey)
  hs.hotkey.bind(modifiers, hotkey, function() focusApp(name) end)
end

-- App shortcuts table: defines global hotkeys and WM mode shortcuts
-- wmKey: single char in WM mode (or {modifiers, key} for modified keys)
appShortcuts = {
  [       "Activity Monitor" ] = { modifiers = { 'alt', 'cmd'   }, key = 'a' },
  [          "Google Chrome" ] = { modifiers = { 'alt', 'cmd'   }, key = 'c' },
  [                "Discord" ] = { modifiers =   'alt'           , key = 'd', wmKey = 'd', focusable = true },
  [         "Docker Desktop" ] = { modifiers = { 'alt', 'shift' }, key = 'd', wmKey = {'shift', 'd'} },
  [              "1Password" ] = { modifiers =   'alt'           , key = '1' },
  [                "Granola" ] = { modifiers =   'alt'           , key = 'g', wmKey = 'g' },
  [                "Ghostty" ] = { modifiers = { 'alt', 'shift' }, key = 'g', wmKey = {'shift', 'g'} },
  [                  "Slack" ] = { modifiers =   'alt'           , key = 'k', wmKey = {'shift', 'k'}, focusable = true },  -- shift-k in WM (k conflicts with resize)
  [                 "Signal" ] = { modifiers =   'alt'           , key = 'n', wmKey = 'n', focusable = true },
  [     "Visual Studio Code" ] = { modifiers =   'alt'           , key = 'o' },  -- `o` already bound in WM mode ("only laptop" layout)
  [          "Final Cut Pro" ] = { modifiers =   'alt'           , key = 'p', wmKey = 'p' },
  [       "Quicktime Player" ] = { modifiers =   'alt'           , key = 'q', wmKey = 'q' },
  [        "System Settings" ] = { modifiers =   'alt'           , key = 's', wmKey = 's' },
  [                 "Safari" ] = { modifiers = { 'alt', 'cmd'   }, key = 's' },
  [                  "iTerm" ] = { modifiers =   'alt'           , key = 't', wmKey = 'i' },  -- 'i' in WM mode (t conflicts with throw)
  [                "Preview" ] = { modifiers =   'alt'           , key = 'v', wmKey = 'v' },
  [               "WhatsApp" ] = { modifiers =   'alt'           , key = 'w', wmKey = 'w', focusable = true },
  [                "zoom.us" ] = { modifiers =   'alt'           , key = 'z', wmKey = 'z' },
}

-- Handle Finder specially; open a new window if none exist
hs.hotkey.bind({ 'cmd', 'alt' }, 'f',
    function()
      local finder = hs.application.find('Finder')
      local window = finder:focusedWindow()
      if window == nil then
        print 'applescript…'
        hs.applescript([[
tell application "System Events"
  tell process "Finder"
    set frontmost to true
    click menu item "New Finder Window" of menu "File" of menu bar 1
  end tell
end tell
        ]])
      else
        window:focus()
      end
    end
)

-- Open Finder at a specific path
local function openFinderAt(path)
  hs.execute('open ' .. path)
end

hs.hotkey.bind({ 'alt', 'shift' }, 'f', function() openFinderAt('~/Downloads') end)
hs.hotkey.bind({ 'alt', 'cmd', 'shift' }, 'f', function() openFinderAt('~/Screenshots') end)

-- Finder mode: alt-f, then follow-up key(s) opens Finder at a path
local finderPaths = {
  ['d']   = '~/Downloads',
  ['a']   = '/Applications',
  ['s']   = '~/Screenshots',
  ['rw']  = '~',
  ['oa']  = '~/c/oa',
  ['c']   = '~/c',
  ['h']   = '~/c/hccs',
  ['rac'] = '~/c/rac',
  ['rc']  = '~/.rc',
}

local function finderHasLongerPrefix(p)
  for k, _ in pairs(finderPaths) do
    if k ~= p and k:sub(1, #p) == p then return true end
  end
  return false
end

local finderMode = hs.hotkey.modal.new({ 'alt' }, 'f')
local finderBuf = ""
local finderTimer = nil

function finderMode:entered()
  finderBuf = ""
  hs.alert('Finder mode', 1)
end
function finderMode:exited()
  if finderTimer then finderTimer:stop(); finderTimer = nil end
  finderBuf = ""
end

local function finderFire(path)
  if finderTimer then finderTimer:stop(); finderTimer = nil end
  finderMode:exit()
  openFinderAt(path)
end

finderMode:bind({ 'alt' }, 'f', function() finderMode:exit() end)
finderMode:bind('', 'escape',  function() finderMode:exit() end)

-- Collect every distinct character used in any trigger
local finderChars = {}
for k, _ in pairs(finderPaths) do
  for i = 1, #k do finderChars[k:sub(i, i)] = true end
end

for char, _ in pairs(finderChars) do
  finderMode:bind('', char, function()
    if finderTimer then finderTimer:stop(); finderTimer = nil end
    finderBuf = finderBuf .. char
    local exact = finderPaths[finderBuf]
    local hasLonger = finderHasLongerPrefix(finderBuf)
    if exact and not hasLonger then
      finderFire(exact)
    elseif exact and hasLonger then
      local buf = finderBuf
      finderTimer = hs.timer.doAfter(0.3, function()
        if finderBuf == buf then finderFire(exact) end
      end)
    elseif hasLonger then
      -- not an exact match yet but could extend — keep listening
    else
      hs.alert('Finder mode: unknown "' .. finderBuf .. '"', 1)
      finderMode:exit()
    end
  end)
end

-- Chrome mode: alt-c, then a key jumps to that Chrome profile; shift+key moves
-- the current tab there instead (for links that opened in the wrong profile).
-- Chrome's AppleScript hides each window's profile, but its AX window title
-- (what `hs.window:title()` returns) ends in " - Ryan (<profile name>)", so a
-- jump focuses the frontmost matching window directly. With no window open, it
-- falls back to `open --profile-directory <url>` (which adds a tab to that
-- profile's most recent window, or opens one) with a throwaway `data:` marker.
local chromeProfiles = {
  ['r'] = { name = 'RACx',    dir = 'Default'    },
  ['h'] = { name = 'HCCSx',   dir = 'Profile 4'  },
  ['o'] = { name = 'OAx',     dir = 'Profile 3'  },
  ['n'] = { name = 'NBDx',    dir = 'Profile 1'  },
  ['w'] = { name = 'RBW',     dir = 'Profile 2'  },
  ['e'] = { name = 'EPC',     dir = 'Profile 14' },  -- ryan@embankment.org (not Profile 12)
  ['b'] = { name = 'BJCx',    dir = 'Profile 7'  },
  ['s'] = { name = 'SPNJ',    dir = 'Profile 16' },
  ['3'] = { name = '380NWKx', dir = 'Profile 13' },  -- ryan@380nwk.org (not Profile 10)
}

local function chromeOpenInProfile(dir, url)
  hs.task.new('/usr/bin/open', nil,
    { '-na', 'Google Chrome', '--args', '--profile-directory=' .. dir, url }):start()
end

local function chromeScript(script)
  local ok, result, err = hs.osascript.applescript(script)
  if not ok then hs.alert('Chrome: ' .. tostring(err and err.NSAppleScriptErrorMessage or err), 2) end
  return ok, result
end

-- Close the marker tab once Chrome has opened it (polls; launch latency varies).
-- If it landed in a fresh window (profile had none open), keep the window and
-- point it at a new tab page instead.
local function chromeCloseMarker(marker, tries, onClosed)
  local script = string.format([[
    tell application "Google Chrome"
      repeat with w in windows
        repeat with t in tabs of w
          if URL of t is "%s" then
            if (count tabs of w) is 1 then
              set URL of t to "chrome://newtab/"
            else
              close t
            end if
            return true
          end if
        end repeat
      end repeat
      return false
    end tell
  ]], marker)
  local ok, found = hs.osascript.applescript(script)
  if ok and found then
    if onClosed then onClosed() end
  elseif tries > 1 then
    hs.timer.doAfter(0.2, function() chromeCloseMarker(marker, tries - 1, onClosed) end)
  end
end

-- Frontmost window of `profile` (minimized / other-Space windows as fallback).
local function chromeWindowFor(profile)
  local suffix = ' - Ryan (' .. profile.name .. ')'
  local function matches(w)
    local app = w:application()
    local title = w:title() or ''
    return app and app:bundleID() == 'com.google.Chrome' and title:sub(-#suffix) == suffix
  end
  for _, w in ipairs(hs.window.orderedWindows()) do
    if matches(w) then return w end
  end
  local chrome = hs.application.get('com.google.Chrome')
  for _, w in ipairs(chrome and chrome:allWindows() or {}) do
    if matches(w) then return w end
  end
end

local function chromeJump(profile)
  local w = chromeWindowFor(profile)
  if w then
    if w:isMinimized() then w:unminimize() end
    w:focus()
    return
  end
  local marker = 'data:text/html,hs-jump-' .. hs.timer.absoluteTime()
  chromeOpenInProfile(profile.dir, marker)
  -- A background `open` doesn't activate Chrome, so raise the window ourselves.
  hs.timer.doAfter(0.3, function()
    chromeCloseMarker(marker, 15, function()
      local win = chromeWindowFor(profile)
      if win then win:focus() end
    end)
  end)
end

local function chromeMoveTab(profile)
  if hs.application.frontmostApplication():name() ~= 'Google Chrome' then
    hs.alert('Chrome mode: Chrome not frontmost', 1)
    return
  end
  local ok, res = chromeScript([[
    tell application "Google Chrome"
      set w to front window
      set t to active tab of w
      return {URL of t, id of t, id of w}
    end tell
  ]])
  if not ok then return end
  local url, tabId, winId = res[1], res[2], res[3]
  chromeOpenInProfile(profile.dir, url)
  chromeScript(string.format([[
    tell application "Google Chrome" to close (tab id %d of window id %d)
  ]], tabId, winId))
  hs.alert('→ ' .. profile.name, 1)
end

local chromeMode = hs.hotkey.modal.new({ 'alt' }, 'c')
function chromeMode:entered() hs.alert('Chrome mode', 1) end
chromeMode:bind({ 'alt' }, 'c', function() chromeMode:exit() end)
chromeMode:bind('', 'escape',  function() chromeMode:exit() end)
for key, profile in pairs(chromeProfiles) do
  chromeMode:bind('', key, function() chromeMode:exit(); chromeJump(profile) end)
  chromeMode:bind({ 'shift' }, key, function() chromeMode:exit(); chromeMoveTab(profile) end)
end

-- SuperWhisper mode: alt-shift-w, then a key for an action
local function clickSuperWhisperMenuItem(item)
  local script = string.format([[
    tell application "System Events"
      tell process "superwhisper"
        click menu bar item 1 of menu bar 2
        delay 0.1
        click menu item "%s" of menu 1 of menu bar item 1 of menu bar 2
      end tell
    end tell
  ]], item)
  local ok, _, err = hs.osascript.applescript(script)
  if not ok then
    hs.alert.show("SuperWhisper '" .. item .. "' failed: " .. tostring(err))
  end
end

sw = hs.hotkey.modal.new({ 'alt', 'shift' }, 'w')
function sw:entered() hs.alert('SuperWhisper mode', 1) end
sw:bind({ 'alt', 'shift' }, 'w', function() sw:exit() end)
sw:bind('', 'escape', function() sw:exit() end)
sw:bind('', 'o', function() sw:exit(); hs.application.launchOrFocus("superwhisper") end)
sw:bind('', 'h', function() sw:exit(); clickSuperWhisperMenuItem("History") end)

-- Bind global app shortcuts and WM mode shortcuts from the table
mapToArr(
    appShortcuts,
    function(name, shortcut)
      -- Bind global hotkey
      bindFocusApp(name, shortcut.modifiers, shortcut.key)

      -- Bind WM mode hotkey if specified
      if shortcut.wmKey then
        if type(shortcut.wmKey) == 'string' then
          -- Simple single key
          k:bind('', shortcut.wmKey, function() focusApp(name) end)
        elseif type(shortcut.wmKey) == 'table' then
          -- Modified key (e.g., {'shift', 'k'})
          local mods = {}
          local key = nil
          for i, v in ipairs(shortcut.wmKey) do
            if i == #shortcut.wmKey then
              key = v
            else
              table.insert(mods, v)
            end
          end
          k:bind(mods, key, function() focusApp(name) end)
        end
      end
    end
)

-- Focus mode: alt-x opens a modal listing apps marked `focusable` in appShortcuts.
-- Pressing an app's hotkey letter toggles whether its global launch hotkey is blocked.
local focusableApps = {}
for name, sc in pairs(appShortcuts) do
  if sc.focusable then
    table.insert(focusableApps, { name = name, key = sc.key })
  end
end
table.sort(focusableApps, function(a, b) return a.key < b.key end)

local focusMode = hs.hotkey.modal.new({ 'alt' }, 'x')
local focusAlertId = nil

local function focusStatusText()
  local lines = { 'Focus mode (alt-x to exit)' }
  for _, app in ipairs(focusableApps) do
    local mark = focusBlocked[app.name] and 'X' or ' '
    table.insert(lines, ('[%s] %s  %s'):format(mark, app.key, app.name))
  end
  return table.concat(lines, '\n')
end

local function focusRedraw()
  if focusAlertId then hs.alert.closeSpecific(focusAlertId) end
  focusAlertId = hs.alert.show(focusStatusText(), 99999)
end

function focusMode:entered() focusRedraw() end
function focusMode:exited()
  if focusAlertId then hs.alert.closeSpecific(focusAlertId); focusAlertId = nil end
  -- Brief reminder of what's still blocked
  local blocked = {}
  for _, app in ipairs(focusableApps) do
    if focusBlocked[app.name] then table.insert(blocked, app.name) end
  end
  if #blocked > 0 then
    hs.alert('Blocked: ' .. table.concat(blocked, ', '), 2)
  end
end

focusMode:bind({ 'alt' }, 'x', function() focusMode:exit() end)
focusMode:bind('', 'escape',  function() focusMode:exit() end)

for _, app in ipairs(focusableApps) do
  focusMode:bind('', app.key, function()
    focusBlocked[app.name] = not focusBlocked[app.name]
    focusRedraw()
  end)
end

function listAllWindows()
  local windows = hs.window.allWindows()
  print("=== All Windows ===")
  for i, win in ipairs(windows) do
    local app = win:application()
    local title = win:title() or "No Title"
    local bundleID = app:bundleID() or "No Bundle ID"
    local pid = app:pid()

    print(string.format("%d. App: %s (PID: %d)", i, app:name(), pid))
    print(string.format("   Bundle ID: %s", bundleID))
    print(string.format("   Window: %s", title))
    print(string.format("   Visible: %s", win:isVisible()))
    print("---")
  end
end

-- Bind to a hotkey for easy access
hs.hotkey.bind({'alt'}, 'y', listAllWindows)

function focusIntelliJ(isRemote)
  local apps = hs.application.applicationsForBundleID("com.jetbrains.intellij")

  for _, app in ipairs(apps) do
    local windows = app:allWindows()
    for _, win in ipairs(windows) do
      local title = win:title() or ""
      local hasHomePath = string.find(title, "/home/") ~= nil

      if isRemote == hasHomePath then
        win:focus()
        return
      end
    end
  end

  -- If no IntelliJ found, open it
  if not isRemote then
    hs.alert("Opening IntelliJ IDEA")
    hs.application.open("IntelliJ IDEA", 0, true)
  else
    hs.alert("IntelliJ Remote not found")
  end
end

-- Debug function to inspect IntelliJ windows
function debugIntelliJWindows()
  local apps = hs.application.applicationsForBundleID("com.jetbrains.intellij")
  print("=== IntelliJ Debug Info ===")

  for _, app in ipairs(apps) do
    local windows = app:allWindows()
    print("App PID: " .. app:pid())
    for i, win in ipairs(windows) do
      local title = win:title() or "(no title)"
      local hasHomePath = string.find(title, "/home/") ~= nil
      print(string.format("  Window %d: '%s'", i, title))
      print(string.format("    Has /home/: %s", hasHomePath))
      print("    ---")
    end
  end
end

-- IntelliJ hotkeys disabled — opening reflexively when not needed, IJ OOMs the machine
-- hs.hotkey.bind({'alt'}, 'u', debugIntelliJWindows) -- Debug hotkey
-- hs.hotkey.bind({'alt'}, 'i', function() focusIntelliJ(false) end) -- Local
-- hs.hotkey.bind({'alt', 'shift'}, 'i', function() focusIntelliJ(true) end) -- Remote

-- Unicode text expander
package.path = package.path .. ";" .. os.getenv("HOME") .. "/.rc/hammerspoon/?.lua"
local unicodeOk, unicode = pcall(require, "unicode")
if unicodeOk then
  unicode.setup()
  hs.hotkey.bind({"ctrl", "shift"}, "u", function() unicode.toggle_debug() end)
  hs.hotkey.bind({"alt"}, ";", function() unicode.show_picker() end)
  hs.hotkey.bind({"alt", "shift"}, ";", function() unicode.insert_last() end)
else
  print("Unicode module failed: " .. tostring(unicode))
end

-- Action registry + omnibar palette (alt-p).
-- Existing bindings above are left alone; new actions can register through
-- `actions.register` to bind AND become searchable in one place. Migration is
-- opt-in — for a legacy binding you want to show in the palette without
-- rebinding, pass `hotkey_label` instead of `hotkey`.
local actionsOk, actions = pcall(require, "actions")
if actionsOk then
  actions.register("actions.palette", {
    name     = "Show Action Palette",
    group    = "Hammerspoon",
    keywords = "commands omnibar search",
    hotkey   = { "alt", "p" },
  }, actions.show_palette)

  actions.register("hs.debug.toggle", {
    name     = "Toggle HS Debug Logging",
    group    = "Debug",
    keywords = "logger verbose console",
    hotkey   = { { "ctrl", "shift" }, "l" },
  }, actions.toggle_hs_debug_logging)

  -- Palette-only entries for actions already bound elsewhere. Add more as we
  -- decide which legacy bindings are worth surfacing.
  actions.register("hs.reload", {
    name = "Reload Hammerspoon", group = "Hammerspoon",
    keywords = "restart config",
    hotkey_label = actions.hotkey_label("alt", "r"),
  }, hs.reload)
  actions.register("hs.console", {
    name = "Toggle HS Console", group = "Hammerspoon",
    keywords = "logs repl",
    hotkey_label = "⌥A → C",
  }, hs.toggleConsole)
  actions.register("hs.hints", {
    name = "Show Window Hints", group = "Windows",
    keywords = "jump focus",
    hotkey_label = actions.hotkey_label({ "alt", "shift" }, "h"),
  }, hs.hints.windowHints)
  actions.register("unicode.picker", {
    name = "Unicode Picker", group = "Text",
    keywords = "emoji character symbol arrow",
    hotkey_label = actions.hotkey_label("alt", ";"),
  }, function() if unicodeOk then unicode.show_picker() end end)
  actions.register("unicode.insert_last", {
    name = "Insert Last Picked Character", group = "Text",
    keywords = "emoji unicode repeat again previous",
    hotkey_label = actions.hotkey_label({ "alt", "shift" }, ";"),
  }, function() if unicodeOk then unicode.insert_last() end end)
  actions.register("unicode.debug.toggle", {
    name = "Toggle Unicode Expander Debug", group = "Debug",
    keywords = "unicode logger trigger",
    hotkey_label = actions.hotkey_label({ "ctrl", "shift" }, "u"),
  }, function() if unicodeOk then unicode.toggle_debug() end end)
else
  print("Actions module failed: " .. tostring(actions))
end

hs.alert.show("Config loaded: "..hs.screen.mainScreen():name())
