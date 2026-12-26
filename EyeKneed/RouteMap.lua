-- EyeKneed: a see-through map of the farming route you run, drawn over the game while you're on it.
-- User 2026-12-24: "Can we add an overlay map like we do for dungeon for farming routes on eyekneed, so the user can track the route easier, only
-- show it when near the route." The same thing as EverArrow's see-through dungeon map, with the same options (the cog under it, /eyekneed overlay):
-- size, transparency, a key, hidden in fights. It takes no clicks. North is up.
--   the loop: what's ahead of you in gold, what you've passed this lap dim; the stop you're on in green, the next ones numbered; creatures of a
--   camp as red dots; the green line is EverArrow's real way there (round walls); you, turned the way you look.
-- A route that is readable whole is shown whole, else the part round you ("Always the whole route" for the other way).
-- Built by the EverArrow chat; it only reads the run (I.Run) and the routes (I.Routes).
local I = EyeKneed
local D, T, R, U = I.Data, I.T, I.Routes, I.Run
local X = {}
I.RouteMap = X

local CMD = "EYEKNEED_ROUTEMAP"
_G["BINDING_NAME_" .. CMD] = "Show or hide the see-through farming route map"
local EMEDIA = "Interface\\AddOns\\EverArrow\\Media\\"
local DOT = "Interface\\COMMON\\Indicator-Gray"
local MINS, MAXS = 40, 160                      -- the size, in percent
X.NEAR, X.FAR = 150, 200                        -- yards from the route: shown within the first, gone past the second
X.WHOLE = 3.2                                   -- yards a pixel: a route that fits at that is shown whole
X.ROUND = 2                                     -- else this, round you
local GREEN, GOLD = { 0.25, 1, 0.54 }, { 1, 0.8, 0.32 }

local function cfg()
  I.db.routeMap = type(I.db.routeMap) == "table" and I.db.routeMap or {}
  return I.db.routeMap
end
X.Cfg = cfg
local function size() return math.max(MINS, math.min(MAXS, tonumber(cfg().size) or 100)) end
local function clear() return math.max(0, math.min(90, tonumber(cfg().clear) or 25)) end
local function screen()
  local w, h = UIParent:GetWidth(), UIParent:GetHeight()
  if type(w) ~= "number" or w < 300 then w = 1365 end
  if type(h) ~= "number" or h < 300 then h = 768 end
  return w, h
end
local function base() local _, h = screen(); return h * 0.42 end      -- (a square)

local V, opts, near = nil, nil, false
local function editing() return opts ~= nil and opts:IsShown() end
function X.On() return I.db ~= nil and cfg().off ~= true end

-- ------------------------------------------------------------------ how near
-- yards from a spot to the route's loop (nil: another continent, no route)
function X.Dist(route, here)
  if not (route and here and here.i == route.inst) then return nil end
  local st, best = route.stops, nil
  local n = #st
  for k = 1, n do
    local a, b = st[k], st[k % n + 1]
    local dx, dy = b.x - a.x, b.y - a.y
    local l2 = dx * dx + dy * dy
    local u = l2 > 0 and math.max(0, math.min(1, ((here.x - a.x) * dx + (here.y - a.y) * dy) / l2)) or 0
    local d = (a.x + u * dx - here.x) ^ 2 + (a.y + u * dy - here.y) ^ 2
    if not best or d < best then best = d end
  end
  -- (a camp's creatures can stand off its loop)
  for _, m in ipairs(route.mobs or {}) do
    local d = (m[1] - here.x) ^ 2 + (m[2] - here.y) ^ 2
    if not best or d < best then best = d end
  end
  return best and math.sqrt(best) or nil
end

-- ------------------------------------------------------------------ drawing
local function toPx(x, y) return (V.cy - y) / V.s, (x - V.cx) / V.s end
local function line(n, c, a, w, x1, y1, x2, y2, sub)
  local h = V.w / 2 + 20
  if math.max(x1, x2) < -h or math.min(x1, x2) > h or math.max(y1, y2) < -h or math.min(y1, y2) > h then return n end
  n = n + 1
  local t = V.lines[n]
  if not t then t = V.canvas:CreateLine(nil, "ARTWORK"); V.lines[n] = t end
  -- (told only what is new: most lines stay as they were)
  if t.sub ~= sub then t.sub = sub; if t.SetDrawLayer then t:SetDrawLayer("ARTWORK", sub) end end
  if t.c ~= c or t.a ~= a then t.c, t.a = c, a; t:SetColorTexture(c[1], c[2], c[3], a) end
  if t.w ~= w then t.w = w; t:SetThickness(w) end
  t:SetStartPoint("CENTER", V.canvas, x1, y1); t:SetEndPoint("CENTER", V.canvas, x2, y2)
  t:Show()
  return n
end
local function dot(n, c, a, d, px, py, tex)
  local h = V.w / 2
  if math.abs(px) > h or math.abs(py) > h then return n end
  n = n + 1
  local t = V.dots[n]
  if not t then t = V.over:CreateTexture(nil, "ARTWORK"); V.dots[n] = t end
  tex = tex or DOT
  if t.tex ~= tex then t.tex = tex; t:SetTexture(tex) end
  if t.c ~= c or t.a ~= a then t.c, t.a = c, a; t:SetVertexColor(c[1], c[2], c[3], a) end
  if t.d ~= d then t.d = d; t:SetSize(d, d) end
  t:ClearAllPoints(); t:SetPoint("CENTER", V.canvas, "CENTER", px, py)
  t:Show()
  return n
end
local BLACK, RED = { 0, 0, 0 }, { 1, 0.25, 0.2 }
local function view(route, here)
  V.w = V.frame:GetWidth()
  if type(V.w) ~= "number" or V.w < 50 then V.w = 300 end
  local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
  local function take(x, y) x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y) end
  for _, s in ipairs(route.stops) do take(s.x, s.y) end
  for _, m in ipairs(route.mobs or {}) do take(m[1], m[2]) end
  -- (whole or not is the route's own size: with you in it, it flipped between the two as you stepped off the loop)
  local own = math.max(x1 - x0, y1 - y0, 60) / (V.w * 0.88)
  if here then take(here.x, here.y) end
  local s = math.max(x1 - x0, y1 - y0, 60) / (V.w * 0.88)
  if own <= X.WHOLE or cfg().whole == true or not here then V.cx, V.cy, V.s = (x0 + x1) / 2, (y0 + y1) / 2, s
  else V.cx, V.cy, V.s = here.x, here.y, X.ROUND * 300 / V.w end
end
-- EverArrow's way to the stop you're on (only when that is where it leads)
local function wayTo(here, pt)
  local TK = EverArrow and EverArrow.Track
  local ok, tg = pcall(function() return EverArrow:GetTarget() end)
  if not (ok and type(tg) == "table" and tg.source == "EyeKneed" and tg.pt and here) then return nil end
  if pt and (math.abs(tg.pt.x - pt.x) > 5 or math.abs(tg.pt.y - pt.y) > 5) then return nil end
  local okP, p = pcall(function() return TK:Path(here) end)
  if okP and type(p) == "table" and #p > 0 and not p.pending then return p end
end
function X.Draw()
  if not V then return end
  local r = U.Current()
  local route = r and r.route
  if not (route and route.stops and #route.stops > 0) then return end
  local here = D:PlayerPos()
  if here and here.i ~= route.inst then here = nil end
  -- (standing still: nothing to draw again - but once a second, for the way EverArrow leads)
  do
    local now, f = GetTime and GetTime() or 0, GetPlayerFacing and GetPlayerFacing()
    if type(f) ~= "number" or I.Secret(f) then f = 0 end
    local w, last = V.frame:GetWidth(), V.last
    if last and now - last.t < 1 and now >= last.t and last.r == r and last.st == route.stops and last.n == #route.stops and last.idx == (r and r.idx) and last.first == (r and r.first)
      and last.phase == (r and r.phase) and last.lap == (r and r.lap) and last.x == (here and here.x) and last.y == (here and here.y) and last.f == f and last.w == w
      and last.clear == clear() and last.whole == cfg().whole then return end
    V.last = { t = now, r = r, st = route.stops, n = #route.stops, idx = r and r.idx, first = r and r.first, phase = r and r.phase, lap = r and r.lap,
      x = here and here.x, y = here and here.y, f = f, w = w, clear = clear(), whole = cfg().whole }
  end
  view(route, here)
  V.over:SetAlpha(1 - clear() / 100); V.canvas:SetAlpha(1 - clear() / 100)
  local z = math.max(0.7, math.min(1.4, V.w / 320))
  local st = route.stops
  local n = #st
  local running = r and r.phase == "run"
  local spots = r and r.spots
  local idx, first = running and r.idx or nil, running and r.first or 1
  local passed = idx and (idx - first) % n or 0
  -- the stop you're really on your way to (the points between two stops only lead round things), and how far along the loop
  local goal, left = idx, nil
  if idx and not spots then
    left = here and D.Dist(here, R.Pt(route, idx)) or nil
    for _ = 1, n - 1 do
      if not st[goal].via then break end
      local a = st[goal]
      goal = goal % n + 1
      if left then left = left + math.sqrt((st[goal].x - a.x) ^ 2 + (st[goal].y - a.y) ^ 2) end
    end
  end
  local nl, nd = 0, 0
  -- the loop
  -- (bends closer together than you can see are one line)
  local seg, m = V.seg, 0
  if n > 1 then
    local x1, y1 = toPx(st[1].x, st[1].y)
    for k = 1, n == 2 and 1 or n do
      local b = st[k % n + 1]
      local x2, y2 = toPx(b.x, b.y)
      -- (behind you this lap: the legs between stops you've been to)
      local gone = idx and not spots and (k - first) % n < passed or false
      local nextGone = idx and not spots and k < n and (k + 1 - first) % n < passed or false
      if not (b.via and k < n and nextGone == gone and (x2 - x1) ^ 2 + (y2 - y1) ^ 2 < 6) then
        seg[m + 1], seg[m + 2], seg[m + 3], seg[m + 4], seg[m + 5] = x1, y1, x2, y2, gone
        m = m + 5
        x1, y1 = x2, y2
      end
    end
  end
  for k = 1, m, 5 do nl = line(nl, BLACK, seg[k + 4] and 0.2 or 0.5, 5 * z, seg[k], seg[k + 1], seg[k + 2], seg[k + 3], 0) end
  for k = 1, m, 5 do nl = line(nl, GOLD, (seg[k + 4] or spots) and 0.3 or 0.95, 2.4 * z, seg[k], seg[k + 1], seg[k + 2], seg[k + 3], 1) end
  -- the way to the stop you're on
  local cur = idx and st[idx] or nil
  if here and cur and not spots then
    local p = wayTo(here, cur)
    local x1, y1 = toPx(here.x, here.y)
    for _, q in ipairs(p or { cur }) do
      if q.x and q.y and (q.i == nil or q.i == route.inst) then
        local x2, y2 = toPx(q.x, q.y)
        nl = line(nl, GREEN, 0.95, 3 * z, x1, y1, x2, y2, 2)
        x1, y1 = x2, y2
      end
    end
  end
  for k = nl + 1, #V.lines do V.lines[k]:Hide() end
  -- the creatures of a camp, the stops
  for _, m in ipairs(route.mobs or {}) do local px, py = toPx(m[1], m[2]); nd = dot(nd, RED, 0.9, 7 * z, px, py) end
  local num = 0
  for k, s in ipairs(st) do
    if not s.via then
      if not (spots and route.mobs) then
        local px, py = toPx(s.x, s.y)
        local gone = idx and (k - first) % n < passed
        if goal == k then nd = dot(nd, BLACK, 0.8, 20 * z, px, py); nd = dot(nd, GREEN, 1, 16 * z, px, py)
        else nd = dot(nd, BLACK, gone and 0.3 or 0.7, 12 * z, px, py); nd = dot(nd, GOLD, gone and 0.35 or 1, 9 * z, px, py) end
      end
    end
  end
  for k = nd + 1, #V.dots do V.dots[k]:Hide() end
  -- (which way round: the next three stops say 1, 2, 3)
  if idx and not spots and n > 2 then
    for j = 1, n - 1 do
      local s = st[(goal - 1 + j) % n + 1]
      if not s.via then
        local px, py = toPx(s.x, s.y)
        num = num + 1
        local f = V.nums[num]
        f:SetFont(T.FONT, math.floor(12 * z + 0.5), "OUTLINE")
        f:ClearAllPoints(); f:SetPoint("BOTTOM", V.canvas, "CENTER", px, py + 7 * z)
        f:SetText(tostring(num)); f:SetShown(math.abs(px) < V.w / 2 and math.abs(py) < V.w / 2)
        if num == 3 then break end
      end
    end
  end
  for k = num + 1, 3 do V.nums[k]:Hide() end
  -- you
  if here then
    local px, py = toPx(here.x, here.y)
    local f = GetPlayerFacing and GetPlayerFacing()
    if type(f) ~= "number" or I.Secret(f) then f = nil end
    V.you:SetTexture(f and (EMEDIA .. "arrow") or DOT)
    V.you:SetSize((f and 24 or 13) * z, (f and 24 or 13) * z)
    if V.you.SetRotation then V.you:SetRotation(f or 0) end
    V.you:ClearAllPoints(); V.you:SetPoint("CENTER", V.canvas, "CENTER", px, py)
    V.you:SetShown(math.abs(px) <= V.w / 2 and math.abs(py) <= V.w / 2)
  else V.you:Hide() end
  -- in words
  local text
  if spots then text = #(route.mobs or {}) .. " creatures"
  elseif idx then
    -- (counted without the points that only lead round things)
    local at, of = 0, 0
    for k = 1, n do if not st[k].via then of = of + 1; if k <= goal then at = at + 1 end end end
    text = "Stop " .. at .. " of " .. of
    if left then text = text .. "  -  " .. I.Yards(left) end
  else text = "To the route" end
  V.dist:SetText(tostring(route.zone or "") .. ": " .. text)
end

-- ------------------------------------------------------------------ its frame
local function place()
  local c, sw, sh = cfg(), screen()
  local w = base() * size() / 100
  V.frame:SetSize(w, w)
  V.frame:ClearAllPoints()
  local x = tonumber(c.x) or (sw - w) / 2 + sw * 0.02
  local y = tonumber(c.y) or sh * 0.1
  x = math.max(0, math.min(math.max(0, sw - w), x)); y = math.max(0, math.min(math.max(0, sh - w - 20), y))
  V.frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -y)
  V.x, V.y = x, y
end
local function cursor()
  local x, y = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  return x / s, y / s
end
local function build()
  if V then return V end
  local f = CreateFrame("Frame", "EyeKneedRouteMap", UIParent)
  f:SetFrameStrata("LOW")
  f:EnableMouse(false)
  f:Hide()
  local canvas = CreateFrame("Frame", nil, f)
  canvas:SetAllPoints(f); canvas:EnableMouse(false)
  if canvas.SetClipsChildren then canvas:SetClipsChildren(true) end
  local over = CreateFrame("Frame", nil, f)
  over:SetAllPoints(f); over:EnableMouse(false)
  over:SetFrameLevel((canvas:GetFrameLevel() or 1) + 3)
  V = { frame = f, canvas = canvas, over = over, lines = {}, dots = {}, nums = {}, seg = {}, s = 1, cx = 0, cy = 0, w = 300 }
  V.you = over:CreateTexture(nil, "OVERLAY", nil, 7); V.you:SetVertexColor(GREEN[1], GREEN[2], GREEN[3], 1)
  for k = 1, 3 do V.nums[k] = T.Text(over, 12, { 1, 0.95, 0.8, 1 }, "OUTLINE") end
  V.dist = T.Text(over, 12, { 0.5, 1, 0.7, 1 }, "OUTLINE"); V.dist:SetPoint("TOP", f, "BOTTOM", 0, -3); V.dist:SetJustifyH("CENTER")
  local cog = CreateFrame("Button", nil, f)
  V.cog = cog
  cog:SetSize(18, 18); cog:SetPoint("LEFT", V.dist, "RIGHT", 6, 0)
  cog.icon = cog:CreateTexture(nil, "ARTWORK"); cog.icon:SetAllPoints(); cog.icon:SetTexture(EMEDIA .. "cog"); cog.icon:SetVertexColor(0.9, 0.75, 0.45, 0.8)
  cog:SetScript("OnEnter", function(s)
    s.icon:SetVertexColor(1, 1, 1, 1)
    GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText("Route map: size, transparency, its key, on or off", 1, 1, 1, 1, true); GameTooltip:Show()
  end)
  cog:SetScript("OnLeave", function(s) s.icon:SetVertexColor(0.9, 0.75, 0.45, 0.8); GameTooltip:Hide() end)
  cog:SetScript("OnClick", function() X.Options() end)
  -- moving and sizing it, while its options are open
  local edit = CreateFrame("Frame", nil, f)
  V.edit = edit
  edit:SetAllPoints(f); edit:SetFrameLevel((f:GetFrameLevel() or 1) + 8); edit:EnableMouse(true)
  local bg = edit:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.88, 0.66, 0.5, 0.07)
  T.Border(edit, T.c.gold)
  edit:SetScript("OnMouseDown", function(_, b) if b == "LeftButton" then local x, y = cursor(); V.drag = { x = x, y = y, fx = V.x, fy = V.y } end end)
  edit:SetScript("OnMouseUp", function() V.drag = nil end)
  local grip = CreateFrame("Button", nil, edit)
  V.grip = grip
  grip:SetSize(24, 24); grip:SetPoint("BOTTOMRIGHT", 6, -6)
  T.RFill(grip, "bg2"); T.Border(grip, T.c.gold)
  grip.icon = grip:CreateTexture(nil, "ARTWORK"); grip.icon:SetSize(14, 14); grip.icon:SetPoint("CENTER"); grip.icon:SetTexture(EMEDIA .. "grip")
  grip:SetScript("OnMouseDown", function() local x, y = cursor(); V.drag = { x = x, y = y, size = size() } end)
  grip:SetScript("OnMouseUp", function() V.drag = nil end)
  edit:SetScript("OnUpdate", function()
    local d = V.drag
    if not d then return end
    local x, y = cursor()
    local c = cfg()
    if d.size then
      c.x, c.y = V.x, V.y
      c.size = math.floor(math.max(MINS, math.min(MAXS, d.size + ((x - d.x) + (d.y - y)) / 2 / base() * 100)) + 0.5)
      if opts and opts.size then opts.size.Refresh() end
    else c.x, c.y = d.fx + x - d.x, d.fy - (y - d.y) end
    place()
    c.x, c.y = V.x, V.y
    X.Draw()
  end)
  edit:Hide()
  place()
  return V
end
X.View = function() return V end

-- ------------------------------------------------------------------ on and off
-- is it wanted now? near the route you run (not in a dungeon, on a flight; in a fight as you set it)
local function wanted()
  if editing() then return U.Current() ~= nil end
  if not X.On() then near = false return false end
  local r = U.Current()
  if not r or I.OnTaxi() then near = false return false end
  local d = X.Dist(r.route, D:PlayerPos())
  near = d ~= nil and d <= (near and X.FAR or X.NEAR)
  return near and not (cfg().fights == true and I.InCombat())
end
function X.Sync()
  if not wanted() then
    if V then V.frame:Hide(); V.drag = nil end
    return
  end
  build()
  V.edit:SetShown(editing())
  -- (placed each time it comes up: the interface's size may be another one now)
  if not V.frame:IsShown() then place(); V.frame:Show() end
  X.Draw()
end
function X.Set(on)
  cfg().off = (not on) or nil
  if opts and opts:IsShown() then opts.Refresh() end
  X.Sync()
end
function X.Toggle()
  X.Set(not X.On())
  if X.On() and not U.Current() then I:Print("Route map: on. You'll see it when you run a farming route and are near it.")
  else I:Print("Route map: " .. (X.On() and "on." or "off.")) end
end
_G.EyeKneed_ToggleRouteMap = function() X.Toggle() end

-- ------------------------------------------------------------------ its key
function X.Key() local k = GetBindingKey and GetBindingKey(CMD); return k end
local function saveKeys()
  local set = GetCurrentBindingSet and GetCurrentBindingSet()
  if SaveBindings then pcall(SaveBindings, (set == 1 or set == 2) and set or 1) end
end
function X.ClearKey()
  if I.InCombat() then return false end
  for _, old in ipairs({ GetBindingKey(CMD) }) do SetBinding(old) end
  saveKeys()
  return true
end
local MODS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, LMETA = 1, RMETA = 1, UNKNOWN = 1 }
local function catchKey(b, say)
  if I.InCombat() then say("Not in a fight - try again after it.") return end
  local function stop(msg) b.catching = nil; b:EnableKeyboard(false); b:SetScript("OnKeyDown", nil); say(msg) end
  if b.catching then stop() return end
  b.catching = stop
  b:EnableKeyboard(true)
  if b.SetPropagateKeyboardInput then b:SetPropagateKeyboardInput(false) end
  b:SetScript("OnKeyDown", function(_, k)
    if MODS[k] then return end
    if k == "ESCAPE" then stop() return end
    if I.InCombat() then stop("Not in a fight - try again after it.") return end
    if IsShiftKeyDown() then k = "SHIFT-" .. k end
    if IsControlKeyDown() then k = "CTRL-" .. k end
    if IsAltKeyDown() then k = "ALT-" .. k end
    -- (a key that does something already isn't taken from it)
    local has = GetBindingAction and GetBindingAction(k)
    if type(has) == "string" and has ~= "" and has ~= CMD then
      stop(k .. " is already used for " .. ((GetBindingName and GetBindingName(has)) or has) .. ".")
      return
    end
    for _, old in ipairs({ GetBindingKey(CMD) }) do SetBinding(old) end
    SetBinding(k, CMD)
    saveKeys()
    stop()
  end)
  say("Press a key (Esc: leave it)")
end
X.CatchKey = catchKey

-- ------------------------------------------------------------------ its options (EverArrow's window parts: they look like its see-through map's)
local function buildOptions()
  local E = EverArrow and EverArrow.T
  if not (E and E.Window and E.Slider and E.Check and E.Button) then return nil end
  I.db.routeMapWin = type(I.db.routeMapWin) == "table" and I.db.routeMapWin or {}
  local f = E.Window("EyeKneedRouteMapOptions", 290, 336, "Route map", I.db.routeMapWin)
  if not I.db.routeMapWin.at then f:ClearAllPoints(); f:SetPoint("LEFT", UIParent, "LEFT", 40, 60) end
  f:SetFrameStrata("DIALOG")
  f.note = E.Text(f, 11, E.c.dim); f.note:SetPoint("TOPLEFT", 16, -36); f.note:SetWidth(258)
  f.show = E.Check(f, "Show it when I'm near my farming route", X.On, function(v) X.Set(v) end); f.show:SetPoint("TOPLEFT", 16, -68)
  f.size = E.Slider(f, "Size", MINS, MAXS, 5, size, function(v)
    if V then cfg().x, cfg().y = V.x, V.y end
    cfg().size = v; if V then place(); X.Draw() end
  end, "%d%%", "How big it is - or drag its corner.")
  f.size:SetPoint("TOPLEFT", 16, -98)
  f.clear = E.Slider(f, "Transparency", 0, 90, 5, clear, function(v) cfg().clear = v; X.Draw() end, "%d%%", "How much of the game shows through it.")
  f.clear:SetPoint("TOPLEFT", 16, -140)
  local kl = E.Text(f, 12, E.c.text); kl:SetPoint("TOPLEFT", 16, -191); kl:SetText("Its key")
  f.key = E.Button(f, "Not set", 120, 22); f.key:SetPoint("TOPLEFT", 88, -186)
  f.unkey = E.Button(f, "Clear", 54, 22); f.unkey:SetPoint("LEFT", f.key, "RIGHT", 6, 0)
  f.said = E.Text(f, 11, E.c.dim); f.said:SetPoint("TOPLEFT", 16, -212); f.said:SetWidth(258)
  local function keyText(msg)
    f.said:SetText(msg or "")
    f.key:SetText(f.key.catching and "..." or X.Key() or "Not set")
    f.unkey:SetShown(X.Key() ~= nil)
  end
  f.key:SetScript("OnClick", function(b) catchKey(b, keyText) end)
  f.unkey:SetScript("OnClick", function() if X.ClearKey() then keyText() else keyText("Not in a fight - try again after it.") end end)
  f.whole = E.Check(f, "Always the whole route", function() return cfg().whole == true end, function(v) cfg().whole = v or nil; X.Draw() end)
  f.whole:SetPoint("TOPLEFT", 16, -244)
  f.fights = E.Check(f, "Hide it during fights", function() return cfg().fights == true end, function(v) cfg().fights = v or nil; X.Sync() end)
  f.fights:SetPoint("TOPLEFT", 16, -268)
  f.reset = E.Button(f, "Reset", 76, 22); f.reset:SetPoint("BOTTOMLEFT", 14, 12)
  f.reset:SetScript("OnClick", function()
    local c = cfg()
    c.size, c.clear, c.x, c.y, c.whole, c.fights = nil, nil, nil, nil, nil, nil
    if V then place() end
    f.Refresh(); X.Sync()
  end)
  f.done = E.Button(f, "Done", 76, 22); f.done:SetPoint("BOTTOMRIGHT", -14, 12)
  f.done:SetScript("OnClick", function() f:Hide() end)
  function f.Refresh()
    f.show:Refresh(); f.whole:Refresh(); f.fights:Refresh(); f.size.Refresh(); f.clear.Refresh(); keyText()
    f.note:SetText(U.Current() and "Drag the map to move it, its corner to size it." or "You'll see it when you run a farming route and are near it.")
  end
  f:SetScript("OnShow", function() f.Refresh(); X.Sync() end)
  f:SetScript("OnHide", function() if V then V.drag = nil end; if f.key.catching then f.key.catching() end; X.Sync() end)
  f:Hide()
  return f
end
function X.Options(on)
  if not opts then opts = buildOptions() end
  if not opts then I:Print("The route map's options need the newest EverArrow.") return end
  if on == nil then on = not opts:IsShown() end
  opts:SetShown(on and true or false)
  return opts
end

-- ------------------------------------------------------------------ kept up to date
-- (its button on the run's panel: Run.lua's own, made the first time a route runs)
local function panelButton()
  local P = _G.EyeKneedRun
  if not (P and P.map) or P.overlay then return end
  P.overlay = T.Button(P, "Overlay", 62, 20)
  P.overlay:SetPoint("RIGHT", P.map, "LEFT", -4, 0)
  P.overlay.tip = "The see-through map of the route: click to show or hide it, right-click for its options."
  P.overlay:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  P.overlay:SetScript("OnClick", function(_, b) if b == "RightButton" then X.Options(true) else X.Toggle() end end)
end
local acc = 0
local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(_, el)
  acc = acc + el
  local shown = V and V.frame:IsShown()
  if acc < (shown and 0.1 or 0.5) then return end
  acc = 0
  if not shown and not U.Current() then return end
  panelButton()
  local ok, err = pcall(X.Sync)
  if not ok and I.Debug then I:Debug(err) end
end)
I:On("PLAYER_REGEN_DISABLED", function()
  if opts and opts.key.catching then opts.key.catching("Not in a fight - try again after it.") end
  if cfg().fights == true then pcall(X.Sync) end
end)

I:Command("overlay", "the see-through map of the farming route you run: on / off; 'options': size, transparency, its key", function(arg)
  if (arg or ""):lower():find("option") then X.Options(true) return end
  X.Toggle()
end)
