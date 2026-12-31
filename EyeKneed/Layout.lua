-- EyeKneed layout mode (settings -> "Edit layout"; /eyekneed layout).
-- Everything EyeKneed puts on the screen - the button, the list, the detail
-- window - shows as a box you can drag about on a grid, with a grip in its bottom right corner to
-- resize it. The real thing shows under its box (the arrow and the step card with an example on them,
-- the list open) and follows the box while you drag or resize it. Click a box: that thing's own settings
-- open beside it (Menu.lua M:ElementOptions) and change it while you watch - the same way as EverArrow.
-- A small panel holds the grid switches and "Done". Going in and out plays the logo:
-- it grows in the middle of the screen, then flies into the panel (as CCUnitFrames' edit mode does).
local I = EyeKneed
local T = I.T
local L = {}
I.Layout = L

local movers, grid, box, intro = {}, nil, nil, nil
local active = false
local LOGO = I.MEDIA .. "logo"
local function look() return I.db.look end

-- ------------------------------------------------------------------ what can be moved
-- store() = the saved spot { point, x, y } (nil = the default), scale get / set, the size it has at
-- scale 1, and how to put the change on the real thing
local function listSize()
  local rows, rowH, w = 7, 50, 340
  if I.Menu and I.Menu.Measures then rows, rowH, w = I.Menu.Measures() end
  return w, (I.Menu.BarOn() and I.db.button.shown and 8 or 40) + rows * rowH + 30
end
local ELEMS = {
  { key = "button", label = "Button", w = 46, h = 46, point = "CENTER", x = 320, y = -140, min = 0.6, max = 2.5,
    get = function() return I.db.button.at end, set = function(v) I.db.button.at = v end,
    scale = function() return I.db.button.scale or 1 end, setScale = function(s) I.db.button.scale = s end,
    frame = function() return _G.EyeKneedButton end, preview = true,
    hidden = function() return I.Menu.BarOn() end },
  { key = "menu", label = "List", point = "CENTER", x = 0, y = 80, min = 0.6, max = 1.8,
    size = listSize,
    get = function() return I.Menu.ListSpot() end, set = function(v) I.Menu.SetListSpot(v) end,
    scale = function() return look().menuScale or 1 end, setScale = function(s) look().menuScale = s end,
    frame = function() return _G.EyeKneedMenu end, preview = true,
    note = "Right-click: back to opening at the button / search bar" },
  { key = "win", label = "Detail window", w = 400, h = 438, point = "CENTER", x = 0, y = 40, min = 0.6, max = 1.6,
    get = function() return look().winAt end, set = function(v) look().winAt = v end,
    scale = function() return look().winScale or 1 end, setScale = function(s) look().winScale = s end,
    frame = function() return _G.EyeKneedTeach end },
  -- (the search bar in the button's place: its grip sets the width too)
  { key = "bar", label = "Search bar", point = "CENTER", x = 0, y = -180, min = 0.8, max = 2.5,
    size = function() return I.Menu.BarSize() end,
    get = function() return I.db.bar.at end, set = function(v) I.db.bar.at = v end,
    scale = function() return I.db.bar.scale or 1 end, setScale = function(s) I.db.bar.scale = s end,
    resize = function(left, top, w, h) I.Menu:BarResize(left, top, w, h) end,
    reset = function() I.db.bar.w = 340 end,
    frame = function() return _G.EyeKneedBar end, preview = true,
    hidden = function() return not I.Menu.BarOn() end },
}
L.ELEMS = ELEMS

-- the saved spot and size onto the real frame (when it exists)
local applyTo
applyTo = function(e)
  local f = e.frame()
  if f and e.key == "bar" and I.Menu.Docked() then return end          -- (it's on a data bar)
  if f then
    pcall(function()
      f:SetScale(e.scale())
      if e.key == "menu" then
        if e.get() then T.Place(f, e.get(), e.point, e.x, e.y) end
      else
        T.Place(f, e.get(), e.point, e.x, e.y)
      end
    end)
  end
end

-- while the mode is on the real thing rides on its box (same size, same scale), so it moves and grows
-- with it; leaving puts it back on its own saved spot
local function attach(e)
  if not e.preview then return end
  local f, m = e.frame(), movers[e.key]
  if not (f and m and m:IsShown() and f:IsShown()) then return end
  pcall(function()
    f:SetScale(e.scale())
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
  end)
end
local plainApply = applyTo
applyTo = function(e)
  if active and not L.leaving and L.previewing and e.preview then attach(e) else plainApply(e) end
end

-- ------------------------------------------------------------------ the grid
local function drawGrid()
  if not grid then
    grid = CreateFrame("Frame", "EyeKneedGrid", UIParent)
    grid:SetAllPoints(UIParent)
    grid:SetFrameStrata("BACKGROUND")
    grid.lines = {}
  end
  for _, t in ipairs(grid.lines) do t:Hide() end
  if not (active and look().grid ~= false) then grid:Hide() return end
  local g = math.max(8, look().gridSize or 32)
  local w, h = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  local n = 0
  local function line(vertical, off, strong)
    n = n + 1
    local t = grid.lines[n]
    if not t then t = grid:CreateTexture(nil, "BACKGROUND"); grid.lines[n] = t end
    t:ClearAllPoints()
    t:SetColorTexture(1, 1, 1, strong and 0.32 or 0.1)
    if vertical then
      t:SetSize(1, h)
      t:SetPoint("TOP", UIParent, "TOP", off, 0)
    else
      t:SetSize(w, 1)
      t:SetPoint("LEFT", UIParent, "LEFT", 0, off)
    end
    t:Show()
  end
  -- (from the middle of the screen outwards, the two middle lines stronger)
  for off = 0, w / 2, g do line(true, off, off == 0); if off > 0 then line(true, -off) end end
  for off = 0, h / 2, g do line(false, off, off == 0); if off > 0 then line(false, -off) end end
  grid:Show()
end

-- a point of the screen (UIParent units) onto the nearest grid line
local function snap(v, mid)
  if not look().snap then return v end
  local g = math.max(8, look().gridSize or 32)
  return mid + math.floor((v - mid) / g + 0.5) * g
end

-- ------------------------------------------------------------------ the boxes
local function sizeOf(e)
  if e.size then return e.size() end
  return e.w, e.h
end
local function paintMover(m)
  local e = m.elem
  local w, h = sizeOf(e)
  m:SetSize(w, h)
  m:SetScale(e.scale())
  m.label:SetText(e.label)
  m.pct:SetText(math.floor(e.scale() * 100 + 0.5) .. "%")
end
local function placeMover(m)
  local e = m.elem
  paintMover(m)
  local at = e.get()
  if not at and e.key == "menu" then
    -- (the list opens at the button until you give it a spot of its own: shown hanging under it)
    local b = movers[I.Menu.BarOn() and "bar" or "button"]
    m:ClearAllPoints()
    if b and I.Menu.BarOn() and b:GetLeft() then
      I.Menu.HangOnBar(m, b)
    elseif b then
      local s = b:GetEffectiveScale() / m:GetEffectiveScale()
      m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (b:GetLeft() or 0) * s, ((b:GetBottom() or 0) - 6) * s)
    else
      m:SetPoint("CENTER", UIParent, "CENTER", e.x, e.y)
    end
    m.free:SetText("opens at the " .. (I.Menu.BarOn() and "search bar" or "button") .. " - drag to give it its own spot")
    m.free:Show()
    return
  end
  if m.free then m.free:Hide() end
  T.Place(m, at, e.point, e.x, e.y)
end
-- the box's top left corner in UIParent units
local function corner(m)
  local s = m:GetEffectiveScale() / UIParent:GetEffectiveScale()
  return (m:GetLeft() or 0) * s, (m:GetTop() or 0) * s
end
-- keep it where it is (snapped), as { "TOPLEFT", x, y } in its own scale
local function storeSpot(m)
  local e = m.elem
  local left, top = corner(m)
  local sw, sh = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  left, top = snap(left, sw / 2), snap(top, sh / 2)
  local sc = e.scale()
  e.set({ "TOPLEFT", left / sc, (top - sh) / sc })
  placeMover(m)
  applyTo(e)
  -- (the list's box hangs on the button's: follow it)
  if (e.key == "button" or e.key == "bar") and movers.menu and not ELEMS[2].get() then placeMover(movers.menu) end
end
local function makeMover(e)
  local m = CreateFrame("Button", "EyeKneedMover_" .. e.key, UIParent)
  m.elem = e
  m:SetFrameStrata("FULLSCREEN")      -- (over the real things shown under the boxes)
  m:SetMovable(true)
  m:EnableMouse(true)
  m:SetClampedToScreen(true)
  m:RegisterForDrag("LeftButton")
  m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  m.fill = m:CreateTexture(nil, "BACKGROUND")
  m.fill:SetAllPoints()
  m.fill:SetColorTexture(0.31, 0.82, 0.77, e.preview and 0.08 or 0.22)      -- (thin where the real thing shows through)
  -- an edge of four thin lines
  m.edges = {}
  for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 2 }, { "TOPLEFT", "BOTTOMLEFT", 2, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 2, nil } }) do
    local t = m:CreateTexture(nil, "BORDER")
    t:SetColorTexture(0.31, 0.82, 0.77, 0.95)
    t:SetPoint(p[1]); t:SetPoint(p[2])
    if p[3] then t:SetWidth(p[3]) else t:SetHeight(p[4]) end
    m.edges[i] = t
  end
  m.label = m:CreateFontString(nil, "OVERLAY")
  m.label:SetFont(T.FONT, 12, "OUTLINE")
  m.label:SetPoint("BOTTOMLEFT", m, "TOPLEFT", 1, 3)       -- (above the box, not over what is in it)
  m.label:SetTextColor(1, 1, 1)
  m.pct = m:CreateFontString(nil, "OVERLAY")
  m.pct:SetFont(T.FONT, 10, "OUTLINE")
  m.pct:SetPoint("LEFT", m.label, "RIGHT", 6, 0)
  m.pct:SetTextColor(1, 0.85, 0.3)
  m.free = m:CreateFontString(nil, "OVERLAY")
  m.free:SetFont(T.FONT, 10, "OUTLINE")
  m.free:SetPoint("BOTTOM", 0, 8)
  m.free:SetTextColor(0.8, 0.8, 0.8)
  m.free:Hide()
  m:SetScript("OnDragStart", function(s) if not s.sizing then s:StartMoving() end end)
  m:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); storeSpot(s) end)
  m:SetScript("OnClick", function(s, button)
    if button == "RightButton" then
      -- (right-click the list's box: back to opening at the button)
      if s.elem.key == "menu" and s.elem.get() then s.elem.set(nil); placeMover(s) end
      return
    end
    -- a click (not a drag): this thing's own settings, beside its box
    if I.Menu and I.Menu.ElementOptions then I.Menu:ElementOptions(s.elem.key, s) end
    L:Select(s.elem.key)
  end)
  m:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine(s.elem.label, 1, 0.82, 0)
    GameTooltip:AddLine("Click: its settings", 1, 1, 1)
    GameTooltip:AddLine("Drag: move it", 1, 1, 1)
    GameTooltip:AddLine("Drag the corner: resize it", 1, 1, 1)
    if s.elem.note then GameTooltip:AddLine(s.elem.note, 0.7, 0.7, 0.7) end
    GameTooltip:Show()
  end)
  m:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- the grip: drag it to resize (the top left corner stays put)
  local g = CreateFrame("Button", nil, m)
  m.grip = g
  g:SetSize(18, 18)
  g:SetPoint("BOTTOMRIGHT", 1, -1)
  g:SetFrameLevel((m:GetFrameLevel() or 1) + 5)
  g.tex = g:CreateTexture(nil, "OVERLAY")
  g.tex:SetAllPoints()
  g.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g.hl = g:CreateTexture(nil, "HIGHLIGHT")
  g.hl:SetAllPoints()
  g.hl:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetScript("OnMouseDown", function(s)
    m.sizing = true
    local left, top = corner(m)
    local cx, cy = GetCursorPosition()
    local us = UIParent:GetEffectiveScale()
    s.left, s.top = left, top
    s.s0 = e.scale()
    -- how far the cursor is from that corner now = the size it has now
    s.d0 = math.max(20, math.sqrt((cx / us - left) ^ 2 + (cy / us - top) ^ 2))
    if e.resize then
      -- (the search bar: sideways its width, up and down its size)
      local ms = m:GetEffectiveScale() / us
      local dx, dy = (m:GetRight() or 0) * ms - cx / us, (m:GetBottom() or 0) * ms - cy / us
      s:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        e.resize(self.left, self.top, x / us + dx - self.left, self.top - (y / us + dy))
        placeMover(m)
      end)
      return
    end
    s:SetScript("OnUpdate", function(self)
      local x, y = GetCursorPosition()
      local d = math.sqrt((x / us - self.left) ^ 2 + (y / us - self.top) ^ 2)
      local sc = math.max(e.min, math.min(e.max, self.s0 * d / self.d0))
      sc = math.floor(sc * 20 + 0.5) / 20                       -- (steps of 5%)
      if sc ~= e.scale() then
        e.setScale(sc)
        local sh = UIParent:GetHeight() or 900
        -- (the list that opens at the button or bar goes on doing that)
        if e.key ~= "menu" or e.get() then e.set({ "TOPLEFT", self.left / sc, (self.top - sh) / sc }) end
        placeMover(m)
      end
    end)
  end)
  g:SetScript("OnMouseUp", function(s)
    s:SetScript("OnUpdate", nil)
    m.sizing = nil
    if e.key == "menu" and I.Menu then I.Menu:ApplyLook(true) end
    applyTo(e)
    for _, o in pairs(movers) do placeMover(o) end
    if I.Menu then I.Menu:RefreshElementOptions() end
  end)
  -- (a fight closed the layout with the mouse still down)
  g:SetScript("OnHide", function(s) s:SetScript("OnUpdate", nil); m.sizing = nil end)
  -- (the button's and the bar's box over the list's, should they ever overlap)
  if e.key == "button" or e.key == "bar" then m:SetFrameLevel(40); g:SetFrameLevel(45) end
  movers[e.key] = m
  return m
end

-- ------------------------------------------------------------------ the panel
local function check(parent, text, get, set)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(150, 20)
  b.box = b:CreateTexture(nil, "ARTWORK")
  b.box:SetSize(16, 16)
  b.box:SetPoint("LEFT", 0, 0)
  b.box:SetColorTexture(0, 0, 0, 0.6)
  b.mark = b:CreateTexture(nil, "OVERLAY")
  b.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  b.mark:SetSize(20, 20)
  b.mark:SetPoint("CENTER", b.box, "CENTER")
  b.text = T.Text(b, 11, T.c.text)
  b.text:SetPoint("LEFT", b.box, "RIGHT", 6, 0)
  b.text:SetText(text)
  b.update = function() b.mark:SetShown(get() and true or false) end
  b:SetScript("OnClick", function() set(not get()); b.update(); drawGrid() end)
  b.update()
  return b
end
local function buildBox()
  box = CreateFrame("Frame", "EyeKneedEditBox", UIParent)
  box:SetSize(380, 232)
  box:SetPoint("TOP", 0, -90)
  box:SetFrameStrata("DIALOG")
  box:SetMovable(true)
  box:EnableMouse(true)
  box:SetClampedToScreen(true)
  box:RegisterForDrag("LeftButton")
  box:SetScript("OnDragStart", function(s) s:StartMoving() end)
  box:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  T.Panel(box, true)
  T.SetBorderColor(box, T.rgba(T.c.gold))
  box.logo = box:CreateTexture(nil, "ARTWORK")
  box.logo:SetTexture(LOGO)
  box.logo:SetSize(256, 64)
  box.logo:SetPoint("TOP", 0, -8)
  box.hint = T.Text(box, 11, T.c.text)
  box.hint:SetPoint("TOP", box.logo, "BOTTOM", 0, -2)
  box.hint:SetWidth(350)
  box.hint:SetJustifyH("CENTER")
  box.hint:SetWordWrap(true)
  box.hint:SetText("Click a box for its settings. Drag it to move it, drag the grip in its corner to resize it.")
  box.showGrid = check(box, "Show grid", function() return look().grid ~= false end, function(v) look().grid = v end)
  box.showGrid:SetPoint("TOPLEFT", 16, -104)
  box.snap = check(box, "Snap to grid", function() return look().snap end, function(v) look().snap = v end)
  box.snap:SetPoint("TOPLEFT", 190, -104)
  box.gl = T.Text(box, 11, T.c.text)
  box.gl:SetPoint("TOPLEFT", 16, -134)
  box.gl:SetText("Grid size")
  box.gv = T.Text(box, 11, T.c.gold)
  box.gv:SetPoint("TOPRIGHT", -16, -134)
  local s = CreateFrame("Slider", nil, box)
  box.slider = s
  s:SetOrientation("HORIZONTAL")
  s:SetSize(240, 16)
  s:SetPoint("TOPLEFT", 84, -132)
  s:EnableMouse(true)
  s.track = s:CreateTexture(nil, "BACKGROUND")
  s.track:SetColorTexture(1, 1, 1, 0.15)
  s.track:SetHeight(4)
  s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT")
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local th = s.GetThumbTexture and s:GetThumbTexture()
  if th then th:SetSize(22, 22) end
  s:SetMinMaxValues(8, 64)
  s:SetValueStep(4)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:SetScript("OnValueChanged", function(_, v)
    if type(v) ~= "number" then return end
    v = math.floor(v / 4 + 0.5) * 4
    box.gv:SetText(v .. " px")
    if look().gridSize ~= v then look().gridSize = v; drawGrid() end
  end)
  box.reset = T.Button(box, "Reset positions and sizes", 176, 24, true)
  box.reset:SetPoint("BOTTOMLEFT", 14, 14)
  box.reset:SetScript("OnClick", function() L:Reset() end)
  box.done = T.Button(box, "Done", 150, 24, true)
  box.done:SetPoint("BOTTOMRIGHT", -14, 14)
  box.done:SetScript("OnClick", function() L.reopen = true; L:Leave() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedEditBox") end
  box:Hide()
  -- (closed with Escape: that is leaving too - set after the first Hide, which is only tidying up)
  box:SetScript("OnHide", function() if active and not L.leaving then L:Leave() end end)
end

-- ------------------------------------------------------------------ the logo going in and out
-- in: 0-0.45 s it fades in and grows at the middle of the screen, holds to 1.25 s, then to 1.8 s flies
-- and shrinks into the panel's logo while the panel fades in. out: it grows, rises and fades (0.5 s).
local BIG_W, BIG_H = 640, 160
local function playIntro(done)
  if not intro then
    intro = CreateFrame("Frame", "EyeKneedEditIntro", UIParent)
    intro:SetFrameStrata("FULLSCREEN_DIALOG")
    intro:SetSize(BIG_W, BIG_H)
    intro.tex = intro:CreateTexture(nil, "ARTWORK")
    intro.tex:SetTexture(LOGO)
    intro.tex:SetAllPoints()
  end
  local sw, sh = UIParent:GetWidth() or 1600, UIParent:GetHeight() or 900
  local sx, sy = sw / 2, sh / 2 + 40
  local t = 0
  box:SetAlpha(0)
  box.logo:SetAlpha(0)
  box:Show()
  intro:SetAlpha(0)
  intro:Show()
  intro:SetScript("OnUpdate", function(s, el)
    t = t + math.min(el, 0.05)
    local scale, x, y, a = 1, sx, sy, 1
    if t < 0.45 then
      local k = t / 0.45
      k = 1 - (1 - k) * (1 - k)
      a = k
      scale = 0.55 + 0.5 * k
    elseif t < 1.25 then
      scale = 1.05 - 0.05 * math.min(1, (t - 0.45) / 0.2)
    elseif t < 1.8 then
      local k = (t - 1.25) / 0.55
      k = k * k * (3 - 2 * k)
      -- to where the panel's own logo is
      local lx, ly = box.logo:GetCenter()
      local bs = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
      lx, ly = (lx or sx) * bs, (ly or sy) * bs
      x, y = sx + (lx - sx) * k, sy + (ly - sy) * k
      scale = 1 + (256 / BIG_W * bs - 1) * k
      box:SetAlpha(k)
      if k > 0.65 then
        local c = (k - 0.65) / 0.35
        a = 1 - c
        box.logo:SetAlpha(c)
      end
    else
      s:SetScript("OnUpdate", nil)
      s:Hide()
      box:SetAlpha(1)
      box.logo:SetAlpha(1)
      if done then done() end
      return
    end
    s:SetAlpha(a)
    s:SetSize(BIG_W * scale, BIG_H * scale)
    s:ClearAllPoints()
    s:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  end)
end
local function playOutro(done)
  if not intro then if done then done() end return end
  local lx, ly = box.logo:GetCenter()
  local bs = box:GetEffectiveScale() / UIParent:GetEffectiveScale()
  lx, ly = (lx or 800) * bs, (ly or 600) * bs
  local t = 0
  intro:SetAlpha(1)
  intro:Show()
  intro:SetScript("OnUpdate", function(s, el)
    t = t + math.min(el, 0.05)
    local k = math.min(1, t / 0.5)
    local scale = (256 / BIG_W) * (1 + 0.6 * k)
    s:SetSize(BIG_W * scale, BIG_H * scale)
    s:ClearAllPoints()
    s:SetPoint("CENTER", UIParent, "BOTTOMLEFT", lx, ly + 60 * k)
    s:SetAlpha(1 - k)
    if k >= 1 then
      s:SetScript("OnUpdate", nil)
      s:Hide()
      if done then done() end
    end
  end)
end

-- ------------------------------------------------------------------ in and out
function L:Active() return active end
function L:Enter()
  if active then return end
  -- (from the gear while the guide is showing it: the guide steps aside and goes on after)
  if I.Intro and I.Intro.Active and I.Intro:Active() and not I.InCombat() then return I.Intro:ToLayout(true) end
  if InCombatLockdown and InCombatLockdown() then I:Print("Not in combat - try the layout again after the fight.") return end
  active = true
  L.leaving, L.reopen = nil, nil
  if I.Broker then I.Broker.Tick() end               -- (off the data bar while you lay things out)
  if I.Menu then I.Menu:Close() end
  if _G.EyeKneedSettings then _G.EyeKneedSettings:Hide() end
  if _G.EyeKneedTeach then _G.EyeKneedTeach:Hide() end
  if not box then buildBox() end
  box.showGrid.update(); box.snap.update()
  box.slider:SetValue(look().gridSize or 32)
  box.gv:SetText((look().gridSize or 32) .. " px")
  for _, e in ipairs(ELEMS) do
    local m = movers[e.key] or makeMover(e)
    m:SetAlpha(0)
    m:SetShown(not (e.hidden and e.hidden()))
  end
  for _, e in ipairs(ELEMS) do placeMover(movers[e.key]) end
  drawGrid()
  playIntro(function()
    if not active or L.leaving then return end
    for _, m in pairs(movers) do m:SetAlpha(1) end
    -- the real button, list, arrow and step card under their boxes (the arrow and card with an example)
    L.previewing = true
    if I.Menu and I.Menu.Open then pcall(I.Menu.Open, I.Menu) end
    L.PreviewAll(true)
    for _, e in ipairs(ELEMS) do attach(e) end
  end)
end
-- the examples on the arrow and the step card (and the list open) - here and in EllesmereUI's Unlock Mode
function L.PreviewAll(on)
  if on then
    if I.Menu and I.Menu.Open and not I.Menu:IsOpen() then pcall(I.Menu.Open, I.Menu) end
  else
    if I.Menu then I.Menu:Close() end
  end
end
function L.Apply(e) applyTo(e) end
-- the box whose settings are open gets a gold edge
function L:Select(key)
  for k, m in pairs(movers) do
    local on = k == key and I.Menu and I.Menu.ElementOpen and I.Menu:ElementOpen() == key
    for _, t in ipairs(m.edges) do t:SetColorTexture(on and 0.88 or 0.31, on and 0.69 or 0.82, on and 0.29 or 0.77, 0.95) end
  end
end
-- (the settings call this after a change, so the boxes keep their place and the real things ride on them)
function L:Refresh()
  if not active then return end
  local sh = UIParent:GetHeight() or 900
  for _, e in ipairs(ELEMS) do
    local m = movers[e.key]
    if m then
      local sc = e.scale()
      if math.abs((m:GetScale() or 1) - sc) > 0.001 and e.get() then
        -- a new size (a Size slider): the top left corner stays where it is
        local left, top = corner(m)
        e.set({ "TOPLEFT", left / sc, (top - sh) / sc })
      end
      placeMover(m)
      attach(e)
    end
  end
  if movers.menu then placeMover(movers.menu); attach(ELEMS[2]) end        -- (it hangs on the bar's: last)
end
function L:Replace()
  if not active then return end
  for _, e in ipairs(ELEMS) do if movers[e.key] then placeMover(movers[e.key]); attach(e) end end
  if movers.menu then placeMover(movers.menu); attach(ELEMS[2]) end
end
function L:Leave()
  if not active or L.leaving then return end
  L.leaving = true
  L.previewing = nil
  if I.Menu and I.Menu.CloseElementOptions then I.Menu:CloseElementOptions() end
  L:Select(nil)
  if I.Menu then I.Menu:Close() end
  for _, m in pairs(movers) do m:Hide() end
  if grid then grid:Hide() end
  for _, e in ipairs(ELEMS) do applyTo(e) end
  local again = L.reopen
  playOutro(function()
    active, L.leaving, L.reopen = false, nil, nil
    if again and I.Menu then I.Menu:Open() end
  end)
  if box then box:Hide() end
end
function L:Reset()
  for _, e in ipairs(ELEMS) do
    -- (the button while the search bar stands in its place, and the other way round: left as it is)
    if not (e.hidden and e.hidden()) then
      e.set(nil)
      e.setScale(1)
      if e.reset then e.reset() end
    end
  end
  if I.Menu then I.Menu:ApplyLook(true) end
  for _, e in ipairs(ELEMS) do
    applyTo(e)
    if movers[e.key] then placeMover(movers[e.key]) end
  end
  -- (the list's box hangs on the button's: once more now the button's is in place)
  if movers.menu then placeMover(movers.menu) end
  if I.Menu then I.Menu:RefreshElementOptions() end
end
-- a thing kept where it is now (the list: its own spot instead of the button's)
function L:Hold(key)
  if movers[key] then storeSpot(movers[key]) end
end
I:On("PLAYER_REGEN_DISABLED", function() if active then L:Leave() end end)
I:Command("layout", "move and resize everything on a grid", function() if active then L:Leave() else L:Enter() end end)
