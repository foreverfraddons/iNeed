-- EyeKneed's first-time guide (user 2026-12-26: "a comprehensive first time login guide ... that waits for questicus to finish theirs
-- first"): a spotlight tour in chapters. The screen dims except for the real part being shown, a card beside it explains it; some steps
-- are for trying (type something, drag the bar), some set things up right there - each choice applies at once.
-- Starts by itself once an account (EyeKneedDB.introDone), after Questicus' own setup and whatever else has the screen (IN:Wait); left in
-- the middle it goes on there at the next login (EyeKneedChar.guideAt). Again: /eyekneed guide, or the gear > Show the guide again.
local I = EyeKneed
local T = I.T
local IN = {}
I.Intro = IN

local shade, card, glow
local steps, idx                         -- this run's steps, and which one is up
local hiddenForCombat

local SWATCH = { classic = { 0.17, 0.13, 0.08 }, midnight = { 0.05, 0.07, 0.11 }, forest = { 0.06, 0.09, 0.06 },
  slate = { 0.08, 0.09, 0.10 }, ember = { 0.10, 0.05, 0.05 } }

local function M() return I.Menu end
local function look() return I.db.look end
local function apply()
  M():ApplyLook()
  -- (the list's size can change: compact, borders; place the light again a frame later)
  I.After(0, function() if idx then IN:Place() end end)
end

-- ------------------------------------------------------------------ the dim screen with a hole
local function buildShade()
  shade = CreateFrame("Frame", "EyeKneedIntroShade", UIParent)
  shade:SetAllPoints(UIParent)
  shade:SetFrameStrata("HIGH")
  shade:EnableMouse(false)
  shade.q = {}
  for i = 1, 4 do
    local t = shade:CreateTexture(nil, "BACKGROUND")
    t:SetColorTexture(0.02, 0.015, 0.01, 0.62)
    shade.q[i] = t
  end
  glow = CreateFrame("Frame", nil, shade)
  glow.l = {}
  for i = 1, 4 do
    local t = glow:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(0.88, 0.69, 0.29, 0.9)
    glow.l[i] = t
  end
  glow:SetScript("OnUpdate", function(s, el)
    s.t = (s.t or 0) + el
    local a = 0.55 + 0.4 * math.abs(math.sin(s.t * 2.2))
    for _, t in ipairs(s.l) do t:SetAlpha(a) end
  end)
end
-- light up the rectangle l, b, r, t (UIParent coordinates); nil = dim everything
local function hole(l, b, r, t)
  local q = shade.q
  for _, x in ipairs(q) do x:ClearAllPoints() end
  if not l then
    q[1]:SetAllPoints(shade); for i = 2, 4 do q[i]:Hide() end
    q[1]:Show(); glow:Hide()
    return
  end
  local pad = 6
  l, b, r, t = l - pad, b - pad, r + pad, t + pad
  local H = UIParent:GetHeight()
  q[1]:SetPoint("TOPLEFT", shade, "TOPLEFT"); q[1]:SetPoint("BOTTOMRIGHT", shade, "TOPRIGHT", 0, t - H)            -- above
  q[2]:SetPoint("BOTTOMLEFT", shade, "BOTTOMLEFT"); q[2]:SetPoint("TOPRIGHT", shade, "BOTTOMRIGHT", 0, b)         -- below
  q[3]:SetPoint("TOPLEFT", shade, "BOTTOMLEFT", 0, t); q[3]:SetPoint("BOTTOMRIGHT", shade, "BOTTOMLEFT", l, b)    -- left
  q[4]:SetPoint("TOPLEFT", shade, "BOTTOMLEFT", r, t); q[4]:SetPoint("BOTTOMRIGHT", shade, "BOTTOMRIGHT", 0, b)   -- right
  for i = 1, 4 do q[i]:Show() end
  local g = glow.l
  for _, x in ipairs(g) do x:ClearAllPoints() end
  g[1]:SetPoint("BOTTOMLEFT", shade, "BOTTOMLEFT", l, t - 2); g[1]:SetSize(r - l, 2)
  g[2]:SetPoint("BOTTOMLEFT", shade, "BOTTOMLEFT", l, b); g[2]:SetSize(r - l, 2)
  g[3]:SetPoint("BOTTOMLEFT", shade, "BOTTOMLEFT", l, b); g[3]:SetSize(2, t - b)
  g[4]:SetPoint("BOTTOMLEFT", shade, "BOTTOMLEFT", r - 2, b); g[4]:SetSize(2, t - b)
  glow:Show()
end
-- a frame's rectangle in UIParent coordinates
local function rect(f)
  if not (f and f.IsShown and f:IsShown() and f:GetLeft()) then return end
  local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
  return f:GetLeft() * s, f:GetBottom() * s, f:GetRight() * s, f:GetTop() * s
end

-- ------------------------------------------------------------------ small controls for the pages
local function choice(parent, w, h, text)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.bg = T.RFill(b, "bg2S")
  T.Border(b, T.c.line)
  if text then
    b.label = T.Text(b, 11, T.c.text)
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
  end
  return b
end
local function mark(b, on)
  T.SetBorderColor(b, T.rgba(on and T.c.accent or T.c.line))
  if b.label then b.label:SetTextColor(T.rgba(on and T.c.gold or T.c.text)) end
end
local function label(parent, text, x, y)
  local fs = T.Text(parent, 11, T.c.dim)
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetText(text)
  return fs
end

-- the look page: theme, list, borders, corners, transparency
local function buildLookPage(p)
  local y = 0
  label(p, "Theme", 0, y)
  p.themes = {}
  for i, th in ipairs(T.THEMES) do
    local b = choice(p, 40, 40)
    b:SetPoint("TOPLEFT", (i - 1) * 48, y - 16)
    local c = SWATCH[th.id] or { 0.1, 0.1, 0.1 }
    b.sw = b:CreateTexture(nil, "ARTWORK")
    b.sw:SetColorTexture(c[1], c[2], c[3], 1)
    b.sw:SetPoint("TOPLEFT", 5, -5); b.sw:SetPoint("BOTTOMRIGHT", -5, 5)
    b:SetScript("OnClick", function() look().theme = th.id; apply(); p:Sync() end)
    b:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText(th.label, 1, 1, 1); GameTooltip:Show() end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.id = th.id
    p.themes[i] = b
  end
  y = y - 66
  label(p, "List", 0, y)
  p.roomy = choice(p, 110, 26, "Roomy"); p.roomy:SetPoint("TOPLEFT", 0, y - 16)
  p.compact = choice(p, 110, 26, "Compact"); p.compact:SetPoint("TOPLEFT", 118, y - 16)
  p.roomy:SetScript("OnClick", function() look().compact = false; apply(); p:Sync() end)
  p.compact:SetScript("OnClick", function() look().compact = true; apply(); p:Sync() end)
  y = y - 50
  label(p, "Borders", 0, y)
  p.borders = {}
  for i, bd in ipairs(T.BORDERS) do
    local b = choice(p, 66, 26, bd.label)
    b:SetPoint("TOPLEFT", (i - 1) * 72, y - 16)
    b:SetScript("OnClick", function() look().border = bd.id; apply(); p:Sync() end)
    b.id = bd.id
    p.borders[i] = b
  end
  y = y - 50
  label(p, "Corners", 0, y)
  p.round = choice(p, 110, 26, "Rounded"); p.round:SetPoint("TOPLEFT", 0, y - 16)
  p.square = choice(p, 110, 26, "Square"); p.square:SetPoint("TOPLEFT", 118, y - 16)
  p.round:SetScript("OnClick", function() look().square = false; apply(); p:Sync() end)
  p.square:SetScript("OnClick", function() look().square = true; apply(); p:Sync() end)
  y = y - 50
  label(p, "Transparency", 0, y)
  p.pct = T.Text(p, 11, T.c.gold)
  p.pct:SetPoint("TOPRIGHT", 0, y)
  local s = CreateFrame("Slider", nil, p)
  s:SetOrientation("HORIZONTAL")
  s:SetSize(280, 16)
  s:SetPoint("TOPLEFT", 0, y - 20)
  s:EnableMouse(true)
  s.track = s:CreateTexture(nil, "BACKGROUND")
  s.track:SetColorTexture(1, 1, 1, 0.15)
  s.track:SetHeight(4)
  s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT")
  s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
  local th = s.GetThumbTexture and s:GetThumbTexture()
  if th then th:SetSize(22, 22) end
  s:SetMinMaxValues(0, 0.8)
  s:SetValueStep(0.05)
  if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
  s:SetScript("OnValueChanged", function(_, v)
    if p.busy or type(v) ~= "number" then return end
    v = math.floor(v / 0.05 + 0.5) * 0.05
    p.pct:SetText(math.floor(v * 100 + 0.5) .. "%")
    if math.abs((1 - (look().alpha or 1)) - v) > 0.001 then look().alpha = 1 - v; M():ApplyLook() end
  end)
  p.slider = s
  y = y - 44
  p:SetHeight(-y)
  function p:Sync()
    local lk = look()
    for _, b in ipairs(p.themes) do mark(b, (lk.theme or "classic") == b.id) end
    mark(p.roomy, not lk.compact); mark(p.compact, lk.compact)
    for _, b in ipairs(p.borders) do mark(b, (lk.border or "theme") == b.id) end
    mark(p.round, not lk.square); mark(p.square, lk.square)
    p.busy = true; s:SetValue(1 - (lk.alpha or 1)); p.busy = nil
    p.pct:SetText(math.floor((1 - (lk.alpha or 1)) * 100 + 0.5) .. "%")
  end
end

-- the first page of all: everything, or only the basics
local function bigChoice(p, y, title, text)
  local b = choice(p, 348, 52)
  b:SetPoint("TOPLEFT", 0, y)
  b.t = T.Text(b, 13, T.c.gold)
  b.t:SetPoint("TOPLEFT", 12, -9)
  b.t:SetText(title)
  b.d = T.Text(b, 11, T.c.dim)
  b.d:SetPoint("TOPLEFT", b.t, "BOTTOMLEFT", 0, -4)
  b.d:SetText(text)
  b:SetScript("OnEnter", function(s) T.SetBorderColor(s, T.rgba(T.c.accent)) end)
  b:SetScript("OnLeave", function(s) T.SetBorderColor(s, T.rgba(T.c.line)) end)
  return b
end
local function buildStartPage(p)
  p.full = bigChoice(p, 0, "Show me everything", "")
  p.full:SetScript("OnClick", function() IN:Begin("full") end)
  p.short = bigChoice(p, -60, "Just the basics", "")
  p.short:SetScript("OnClick", function() IN:Begin("short") end)
  p:SetHeight(112)
  function p:Sync()
    p.full.d:SetText(("%d short steps, about 4 minutes"):format(IN.Count("full")))
    p.short.d:SetText(("%d steps, about a minute"):format(IN.Count("short")))
  end
end
-- search bar or button
local function buildModePage(p)
  p.bar = bigChoice(p, 0, "Search bar", "The box is always there: click it and type")
  p.btn = bigChoice(p, -60, "Button", "Small: one click opens the list with its search box")
  local function pick(on) M():Close(); M():SetBar(on); if not I.db.button.shown then M():ShowButton(true) end; p:Sync(); IN:Before(); IN:Place() end
  p.bar:SetScript("OnClick", function() pick(true) end)
  p.btn:SetScript("OnClick", function() pick(false) end)
  for _, b in ipairs({ p.bar, p.btn }) do b:SetScript("OnLeave", function() p:Sync() end) end
  p:SetHeight(112)
  function p:Sync() mark(p.bar, M().BarOn()); mark(p.btn, not M().BarOn()) end
end
-- examples to click: they're typed into the search
local EXAMPLES = { "banker", "mailbox", "anvil", "sword training", "guild bank", "expert cooking", "linen cloth", "copper ore", "healing potion" }
local function buildExamplesPage(p)
  p.words = {}
  for i, w in ipairs(EXAMPLES) do
    local b = choice(p, 112, 24, w)
    p.words[w] = b
    b:SetPoint("TOPLEFT", ((i - 1) % 3) * 118, -math.floor((i - 1) / 3) * 30)
    b:SetScript("OnClick", function() IN.Find(w) end)
    b:SetScript("OnEnter", function(s) T.SetBorderColor(s, T.rgba(T.c.accent)) end)
    b:SetScript("OnLeave", function(s) T.SetBorderColor(s, T.rgba(T.c.line)) end)
  end
  p:SetHeight(math.ceil(#EXAMPLES / 3) * 30 - 6)
  function p:Sync() end
end
-- a few things with a picture each
local function buildPointsPage(p)
  p.rows = {}
  function p:Sync(s)
    local y = 0
    for i, e in ipairs(s.points) do
      local r = p.rows[i]
      if not r then
        r = CreateFrame("Frame", nil, p)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("TOPLEFT", 0, -1)
        r.t = T.Text(r, 12, T.c.gold)
        r.t:SetPoint("TOPLEFT", 32, 0)
        r.d = T.Text(r, 11, T.c.text)
        r.d:SetPoint("TOPLEFT", 32, -16)
        r.d:SetWidth(316)
        r.d:SetWordWrap(true)
        r.d:SetSpacing(2)
        p.rows[i] = r
      end
      local ours = e[1]:sub(1, #I.MEDIA) == I.MEDIA
      r.icon:SetTexture(e[1])
      if ours then r.icon:SetTexCoord(0, 1, 0, 1); r.icon:SetVertexColor(T.rgba(T.c.gold))
      else r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93); r.icon:SetVertexColor(1, 1, 1) end
      r.t:SetText(e[2])
      r.d:SetText(e[3])
      local h = 16 + math.max(12, r.d:GetStringHeight() or 12)
      r:SetSize(348, h)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, y)
      r:Show()
      y = y - h - 9
    end
    for i = #s.points + 1, #p.rows do p.rows[i]:Hide() end
    p:SetHeight(-y - 9)
  end
end
-- switches: { text, get, set }
local function buildSwitchPage(p)
  p.rows = {}
  function p:Sync(s)
    for i, e in ipairs(s.switches) do
      local r = p.rows[i]
      if not r then
        r = CreateFrame("Frame", nil, p)
        r:SetSize(348, 26)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
        r.t = T.Text(r, 12, T.c.text)
        r.t:SetPoint("LEFT", 0, 0)
        r.on = choice(r, 46, 24, "On"); r.on:SetPoint("RIGHT", -50, 0)
        r.off = choice(r, 46, 24, "Off"); r.off:SetPoint("RIGHT", 0, 0)
        r.on:SetScript("OnClick", function() r.e[3](true); p:Sync(p.s) end)
        r.off:SetScript("OnClick", function() r.e[3](false); p:Sync(p.s) end)
        p.rows[i] = r
      end
      r.e = e
      r.t:SetText(e[1])
      mark(r.on, e[2]()); mark(r.off, not e[2]())
      r:Show()
    end
    for i = #s.switches + 1, #p.rows do p.rows[i]:Hide() end
    p.s = s
    p:SetHeight(#s.switches * 32 - 6)
  end
end
local PAGES = { look = buildLookPage, start = buildStartPage, mode = buildModePage, examples = buildExamplesPage, points = buildPointsPage, switches = buildSwitchPage }

-- ------------------------------------------------------------------ the card
local CW, IW = 380, 348
local CHAPTERS = { "Basics", "Your list", "Farming", "Gold", "Make it yours" }
local function buildCard()
  card = CreateFrame("Frame", "EyeKneedIntro", UIParent)
  card:SetWidth(CW)
  card:SetFrameStrata("FULLSCREEN_DIALOG")
  card:EnableMouse(true)
  card:SetClampedToScreen(true)
  T.Panel(card, true)
  T.SetBorderColor(card, T.rgba(T.c.gold))
  card.logo = card:CreateTexture(nil, "ARTWORK")
  card.logo:SetTexture(I.MEDIA .. "logo")
  card.logo:SetSize(300, 75)
  card.logo:SetPoint("TOP", 0, -14)
  -- the chapters: where you are, a click goes there
  card.tabs = {}
  local x = 16
  for i, name in ipairs(CHAPTERS) do
    local b = CreateFrame("Button", nil, card)
    b.t = T.Text(b, 10, T.c.dim)
    b.t:SetPoint("TOP", 0, 0)
    b.t:SetText(name)
    b:SetSize(i == #CHAPTERS and 80 or 64, 20)
    b:SetPoint("TOPLEFT", x, -12)
    x = x + b:GetWidth() + 3
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT"); b.line:SetPoint("BOTTOMRIGHT")
    b:SetScript("OnClick", function() for k, s in ipairs(steps or {}) do if s.ch == i then IN:Go(k) return end end end)
    card.tabs[i] = b
  end
  card.step = T.Text(card, 10, T.c.accent)
  card.title = T.Text(card, 16, T.c.gold)
  card.title:SetWidth(IW)
  card.title:SetWordWrap(true)
  card.body = T.Text(card, 12, T.c.text)
  card.body:SetWidth(IW)
  card.body:SetWordWrap(true)
  card.body:SetSpacing(3)
  -- (something to try: the tick comes when it's done - Next works either way)
  card.try = T.Text(card, 12, T.c.accent)
  card.try:SetWidth(IW)
  card.try:SetWordWrap(true)
  card.pages = {}
  card.next = T.Button(card, "Next", 96, 26, true)
  card.next:SetPoint("BOTTOMRIGHT", -16, 14)
  card.next:SetScript("OnClick", function() IN:Go(idx + 1) end)
  card.back = T.Button(card, "Back", 70, 26, true)
  card.back:SetPoint("RIGHT", card.next, "LEFT", -8, 0)
  card.back:SetScript("OnClick", function() IN:Go(idx - 1) end)
  card.extra = T.Button(card, "", 130, 26, true)
  card.extra:SetPoint("BOTTOMLEFT", 16, 14)
  card.skip = CreateFrame("Button", nil, card)
  card.skip:SetSize(110, 26)
  card.skip:SetPoint("BOTTOMLEFT", 12, 14)
  card.skip.label = T.Text(card.skip, 11, T.c.dim)
  card.skip.label:SetPoint("LEFT", 4, 0)
  card.skip.label:SetText("Skip the guide")
  card.skip:SetScript("OnClick", function() IN:Stop(true) end)
end
local function page(kind)
  if not card.pages[kind] then
    local p = CreateFrame("Frame", nil, card)
    p:SetWidth(IW)
    PAGES[kind](p)
    card.pages[kind] = p
  end
  return card.pages[kind]
end

-- ------------------------------------------------------------------ the stops
local function parts() return M().Parts and M():Parts() or {} end
local function theButton()
  local p = parts()
  if p.bar and p.bar:IsShown() then return p.bar end
  if p.button and p.button:IsShown() then return p.button end
  local mb = _G.EyeKneedMinimapButton
  if mb and mb:IsShown() then return mb end
end
local function itself() local p = parts(); return p.bar and p.bar:IsShown() and p.bar or p.button and p.button:IsShown() and p.button or nil end
local function box() local p = parts(); return p.menu and p.menu.search end
local function theMenu() local m = parts().menu; return m and m:IsShown() and m or nil end
-- the bar and what it dropped down, together
local function both() local m, b = theMenu(), theButton(); if m and M().BarOn() then return m, b end return m or b end
local function row(n) return function() local r = theMenu() and parts().rows; r = r and r[n]; return r and r:IsShown() and r or nil end end
local function ofMenu(k) return function() local m = theMenu(); return m and m[k] or nil end end
-- a search put in for you; the keyboard stays with your character
function IN.Find(text)
  M():Close()
  M():Open(text, true)
end
local function quickList()
  M():Close()
  M():Open()
  local b = box()
  if b and (b:GetText() or "") ~= "" then b:SetText("") end
end
local function shut() M():Close(); local b = parts().bar; if b and b.box and (b.box:GetText() or "") ~= "" then b.box:SetText("") end end
local function keyName()
  local k = M().FindKey and M().FindKey()
  return k and ((GetBindingText and GetBindingText(k)) or k) or nil
end
local ICONS = "Interface\\Icons\\"
local MED = I.MEDIA
local STEPS = {
  { id = "hello", title = "Welcome to EyeKneed", logo = true, page = "start", short = true, before = shut,
    body = "Say what you need - a repair, a trainer, a mailbox, copper ore, an item by name - and EyeKneed finds the nearest one and takes you there.\n\nThis guide shows you around, lets you try things, and sets EyeKneed up the way you like." },
  -- basics
  { id = "mode", ch = 1, short = true, title = "Search bar or button?", target = theButton, page = "mode", before = shut,
    body = "Pick what stays on your screen. It changes right away, and you can switch any time: right-click it, or the gear at the bottom of the list." },
  { id = "place", ch = 1, short = true, title = "Put it where you like it", target = itself, before = shut,
    body = function()
      if I.db.button.locked then return "It's locked in place. To move it, right-click it and take the tick off Lock it in place." end
      return M().BarOn() and "Drag it by its icon or its edge. Drag its corner to make it wider or taller." or "Drag it to a place you like. Right-click it for Bigger and Smaller."
    end,
    try = { "Try it: drag it somewhere else.", function(s) local a = theButton(); return a and s.x and a:GetLeft() and (math.abs(a:GetLeft() - s.x) > 4 or math.abs(a:GetTop() - s.y) > 4) end,
      function(s) local a = theButton(); s.x, s.y = a and a:GetLeft(), a and a:GetTop() end },
    noTarget = "It's hidden right now: /eyekneed button brings it back. /eyekneed opens the list either way." },
  { id = "type", ch = 1, short = true, title = "Just say what you need", target = both, page = "examples", before = shut,
    body = function()
      local k = keyName()
      return "Type it in your own words: a service, a trainer, a person, an item." .. (k and ("\n\n" .. k .. " puts the cursor in the search from anywhere.") or "")
    end,
    try = { "Try it: type something, or click one of these.", function() local b = box(); return theMenu() ~= nil and b ~= nil and (b:GetText() or ""):find("%S") ~= nil end } },
  { id = "rows", ch = 1, short = true, title = "The nearest one is first", target = row(1), before = function() IN.Find("trainer") end,
    body = "Every row shows the nearest one, where it is, and how far away - or how long the trip takes.\n\nClick a row to see more: what a trainer teaches, what a vendor sells, where you can fly. Point at an item to see its tooltip.\n\nKeyboard: up and down pick a row, Enter goes there." },
  { id = "go", ch = 1, short = true, title = "Take me there", target = function() local r = row(1)(); return r and r.way:IsShown() and r.way or r, r and r.guide:IsShown() and r.guide or nil end,
    before = function() if not theMenu() then IN.Find("trainer") end end, page = "points",
    body = "The two buttons on a row:",
    points = { { MED .. "pin", "Waypoint", "Straight there: an arrow, a line on the map and a marker in the world." },
      { MED .. "arrow", "Guide me", "The fastest way, one step at a time: flights, boats and zeppelins, your hearthstone." } } },
  { id = "way", ch = 1, short = true, title = "While you're on your way", before = shut, target = theButton, page = "points",
    body = "EverArrow (it came with EyeKneed) leads you, round walls and up stairs.",
    points = { { MED .. "wp_diamond", "A small tab and a ring", "They show where you're going and how far along you are. The x on the tab stops the route." },
      { ICONS .. "Ability_Tracking", "New flight paths", "Open the flight map at a flight master once, and that flight can be part of your ways." },
      { MED .. "arrow", "The arrow's own settings", "/everarrow" } } },
  -- your list
  { id = "list", ch = 2, short = true, title = "The quick list", before = quickList, target = theMenu,
    body = function()
      return (M().BarOn() and "Click the icon beside the search" or "Click the button") .. " for the things you need most, without typing.\n\nDrag a row up or down to move it. Slide it to the left to hide it - the icon beside the gear brings it back."
        .. "\n\nRows your character has no use for are hidden from the start."
    end },
  { id = "right", ch = 2, title = "Right-click for more", before = quickList, target = row(1), page = "points",
    body = "Right-click any row:",
    points = { { MED .. "star", "Add to favourites", "Your favourites are one click away: the star beside the search." },
      { MED .. "cart", "Put on the shopping list", "For things you can buy at the auction house." },
      { MED .. "pin", "Other choices nearby", "When the nearest one isn't the one you want." } } },
  { id = "dungeons", ch = 2, title = "Dungeons and raids", before = function() IN.Find("dungeons") end, target = row(1),
    body = "The Dungeons row lists every dungeon and raid with its levels. Search it, put a pin on an entrance, or be guided to the door - also to the side entrances." },
  -- farming
  { id = "farm", ch = 3, title = "Farm anything", before = function() IN.Find("copper ore") end, target = row(1),
    body = "Ore, herbs, leather, cloth, drops: a \"Farm:\" row knows the routes for it.\n\nRoutes shows every place, the nearest at your level first. Start asks how many you want and what else to gather on the way, then leads you to the route and round it." },
  { id = "run", ch = 3, title = "On a route", before = shut, page = "points",
    body = "A small window counts along with you.",
    points = { { MED .. "route", "Goals, loot and gold an hour", "Reach your goal and the route ends by itself, with a summary." },
      { MED .. "arrow", "< and >", "Go to the stop before or after, when somebody was faster." },
      { MED .. "pin", "Overlay", "The route on a see-through map over your screen." } } },
  { id = "crafts", ch = 3, title = "Farm list and crafting", before = quickList, target = ofMenu("farm"), page = "points",
    body = "For more than one thing at once:",
    points = { { ICONS .. "Trade_Mining", "Farm list", "Put things on it with how many you want. It plans one round for all of them." },
      { ICONS .. "Trade_BlackSmithing", "Beside your profession window", "What a recipe takes, what you have, and buttons to buy or farm what's missing." },
      { ICONS .. "INV_Misc_PocketWatch_02", "Cooldowns", "Type \"cooldown\" to see when your transmutes and cloth are ready." } } },
  -- gold
  { id = "shop", ch = 4, title = "Shopping list", before = quickList, target = ofMenu("cart"), page = "points",
    body = function() return "The cart keeps what you want to buy." .. (type(_G.Questicus) == "table" and " Questicus puts things on it too." or "") end,
    points = { { MED .. "cart", "At the auction house", "The list opens beside it. It looks up one thing after the other and ticks off what you buy." },
      { ICONS .. "INV_Misc_Coin_02", "What it will cost", "The list adds it up, from the last look at the prices." },
      { ICONS .. "Trade_Engraving", "Enchants", "Two icons to its left: every enchant by slot, its materials on your list with one click." } } },
  { id = "prices", ch = 4, title = "Auction house prices", before = shut, page = "switches",
    body = function()
      return "EyeKneed can read all the prices when you open the auction house, and show them on your items."
        .. (type(_G.Questicus) == "table" and "\n\nThe Upgrades tab there shows gear that is better than yours, with its price." or "")
    end,
    switches = { { "Read the prices when I open it", function() return I.db.ahscan ~= false end, function(v) I.db.ahscan = v end },
      { "Prices in item tooltips", function() return I.db.ahtip ~= false end, function(v) I.db.ahtip = v end } } },
  -- make it yours
  { id = "look", ch = 5, title = "Pick a look", before = quickList, target = theMenu, page = "look",
    body = "It changes on the list right away." },
  { id = "layout", ch = 5, title = "Move it, resize it", before = quickList, target = theMenu,
    body = "Layout mode puts a box round the search bar or button, the list and the detail window. Drag a box to move it, pull its corner to resize it, click it for that thing's own settings.\n\nThe gear at the bottom of the list gets you there any time.",
    extra = { "Try it now", function() IN:ToLayout() end } },
  { id = "end", ch = 5, short = true, title = "You're set", logo = true, before = shut,
    body = "/eyekneed  opens the list\n/eyekneed <words>  searches, like /eyekneed banker\n/eyekneed layout  where things sit and how they look\n/eyekneed help  everything it can do\n\nThis guide again: /eyekneed guide, or \"Show the guide again\" in the gear at the bottom of the list.",
    next = "Done" },
}
local function sequence(mode)
  local out = {}
  for _, s in ipairs(STEPS) do if mode ~= "short" or s.short then out[#out + 1] = s end end
  return out
end
-- (without the welcome)
function IN.Count(mode) return #sequence(mode) - 1 end
local function say(v) if type(v) == "function" then return v() end return v end

-- the light on what the step is about, the card beside it
local lastRect
local function lit()
  local s = idx and steps[idx]
  if not (s and s.target) then return end
  local a, b = s.target()
  local l, bo, r, t = rect(a)
  local l2, bo2, r2, t2 = rect(b)
  if l and l2 then return math.min(l, l2), math.min(bo, bo2), math.max(r, r2), math.max(t, t2) end
  if l then return l, bo, r, t end
  return l2, bo2, r2, t2
end
function IN:Place()
  if not (idx and card) then return end
  local l, b, r, t = lit()
  lastRect = l and { l, b, r, t } or false
  hole(l, b, r, t)
  card:ClearAllPoints()
  if not l then card:SetPoint("CENTER", UIParent, "CENTER", 0, 40) return end
  local cw, ch, W, H = card:GetWidth(), card:GetHeight() or 300, UIParent:GetWidth(), UIParent:GetHeight()
  local mid = math.max(ch / 2 + 10, math.min(H - ch / 2 - 10, (b + t) / 2))
  if W - r > cw + 30 then card:SetPoint("LEFT", UIParent, "BOTTOMLEFT", r + 24, mid)
  elseif l > cw + 30 then card:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", l - 24, mid)
  elseif b > ch + 30 then card:SetPoint("TOP", UIParent, "BOTTOMLEFT", (l + r) / 2, b - 20)
  else card:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", (l + r) / 2, math.min(H - ch - 10, t + 20)) end
end
function IN:Before() local s = idx and steps[idx]; if s and s.before then pcall(s.before) end end

local READY = "|TInterface\\RaidFrame\\ReadyCheck-Ready:15:15:0:-1|t "
local function paintTry(s)
  if not s.try then card.try:Hide() return end
  card.try:SetText(s.done and (READY .. "That's it!") or s.try[1])
  card.try:Show()
end
local function away()
  idx = nil
  if shade then shade:Hide() end
  if card then card:Hide() end
  GameTooltip:Hide()
end
local watch
local function onWatch(_, el)
  watch.t = (watch.t or 0) + el
  if watch.t < 0.15 then return end
  watch.t = 0
  -- (the layout was opened from here: on with the guide when it's closed again)
  if IN.away then
    if not (I.Layout and I.Layout.Active and I.Layout:Active()) then
      local n = IN.away
      IN.away = nil
      if I.InCombat() then hiddenForCombat = n else IN:Go(n) end
    end
    return
  end
  if not idx then watch:Hide() return end
  -- (Questicus' setup or news came up after all: its turn, and on from here when it's closed)
  if IN.QuesticusOpen() then away(); shut(); IN:Wait(true) return end
  -- (the game menu isn't behind the card)
  local gm = _G.GameMenuFrame
  local menuUp = gm and gm.IsShown and gm:IsShown() and true or false
  card:SetShown(not menuUp); shade:SetShown(not menuUp)
  if menuUp then return end
  local s = steps[idx]
  if s.try and not s.done and s.try[2](s) then s.done = true; paintTry(s) end
  -- (dragged, or the list came: the light goes along, the card once the mouse is up)
  local l, b, r, t = lit()
  local o = lastRect
  local moved = (l == nil) ~= (not o) or (l and o and (math.abs(l - o[1]) + math.abs(b - o[2]) + math.abs(r - o[3]) + math.abs(t - o[4])) > 1)
  if moved then
    if IsMouseButtonDown and IsMouseButtonDown("LeftButton") then hole(l, b, r, t) else IN:Place() end
  end
end

function IN:Go(n)
  steps = steps or sequence("full")
  if n < 1 then return end
  if n > #steps then IN:Stop(true) return end
  if not shade then buildShade() end
  if not card then buildCard() end
  if not watch then watch = CreateFrame("Frame"); watch:SetScript("OnUpdate", onWatch) end
  idx = n
  IN.pending = nil
  if I.Broker then I.Broker.Tick() end               -- (off the data bar while the guide is on)
  local s = steps[n]
  s.done = nil
  I.char.guideAt = { mode = IN.mode, id = s.id }          -- (a /reload or logging out in the middle: on from here)
  IN:Before()
  if s.try and s.try[3] then s.try[3](s) end
  local y = -16
  for i, b in ipairs(card.tabs) do
    b:SetShown(IN.mode ~= "short" and s.ch ~= nil)
    b.t:SetTextColor(T.rgba(s.ch == i and T.c.gold or T.c.dim))
    b.line:SetColorTexture(T.rgba(s.ch and i <= s.ch and T.c.accent or T.c.line))
  end
  if IN.mode ~= "short" and s.ch then y = y - 28 end
  card.logo:ClearAllPoints(); card.logo:SetPoint("TOP", 0, y + 2)
  card.logo:SetShown(s.logo and true or false)
  if s.logo then y = y - 84 end
  card.step:ClearAllPoints(); card.step:SetPoint("TOPLEFT", 16, y)
  card.step:SetText(n > 1 and ("Step %d of %d"):format(n - 1, #steps - 1) or "")
  if n > 1 then y = y - 16 end
  card.title:ClearAllPoints(); card.title:SetPoint("TOPLEFT", 16, y)
  card.title:SetText(s.title)
  y = y - (card.title:GetStringHeight() or 18) - 8
  local body = say(s.body)
  if s.target and s.noTarget and not s.target() then body = s.noTarget end
  card.body:ClearAllPoints(); card.body:SetPoint("TOPLEFT", 16, y)
  card.body:SetText(body)
  y = y - (card.body:GetStringHeight() or 40) - 12
  paintTry(s)
  if s.try then
    card.try:ClearAllPoints(); card.try:SetPoint("TOPLEFT", 16, y)
    y = y - math.max(15, card.try:GetStringHeight() or 15) - 12
  end
  for k, p in pairs(card.pages) do if k ~= s.page then p:Hide() end end
  if s.page then
    local p = page(s.page)
    p:ClearAllPoints(); p:SetPoint("TOPLEFT", 16, y)
    p:Show(); p:Sync(s)
    y = y - p:GetHeight() - 10
  end
  card.next:SetText(s.next or "Next")
  card.next:SetShown(n > 1)
  card.back:SetShown(n > 1)
  card.skip:SetShown(n < #steps and not s.extra)
  if s.extra then
    card.extra:SetText(s.extra[1])
    card.extra:SetScript("OnClick", s.extra[2])
    card.extra:Show()
  else
    card.extra:Hide()
  end
  card:SetHeight(-y + 48)
  shade:Show(); card:Show(); watch:Show()
  IN:Place()
  -- (the list opens a frame later: place the light again then)
  I.After(0.05, function() if idx == n then IN:Place() end end)
end
-- from the welcome page: all of it, or only the basics
function IN:Begin(mode)
  IN.mode = mode
  steps = sequence(mode)
  IN:Go(2)
end
-- (without ForeverDB there is nothing to show: said once)
local function noData()
  if I.Catalog:Build() then return false end
  I:Print("The guide needs ForeverDB: install it and turn it on, then /eyekneed guide.")
  return true
end
function IN:Start()
  IN.waiting = nil
  if noData() then return end
  if I.InCombat() then I:Print("The guide starts when you're out of combat.") IN.pending = true return end
  if I.Layout and I.Layout.Active and I.Layout:Active() then I:Print("Press Done in the layout first.") return end
  IN.away = nil
  IN.mode = "full"
  steps = sequence("full")
  IN:Go(1)
end
-- on from where it was left
function IN:Resume()
  local k = I.char and I.char.guideAt
  if type(k) ~= "table" then return IN:Start() end
  IN.waiting = nil
  IN.mode = k.mode == "short" and "short" or "full"
  steps = sequence(IN.mode)
  for n, s in ipairs(steps) do if s.id == k.id then return IN:Go(n) end end
  IN:Start()
end
-- again: the same step after it, not the next one (opened from the gear)
function IN:ToLayout(again)
  if not (I.Layout and idx) or I.InCombat() then return end
  local n = idx + (again and 0 or 1)
  shut()
  away()
  I.Layout:Enter()
  if I.Layout:Active() then IN.away = n; watch:Show() else IN:Go(again and n or n - 1) end
end
function IN:Stop(done)
  local was = idx
  away()
  hiddenForCombat, IN.away, IN.pending = nil, nil, nil
  if done then
    if was then shut() end
    I.char.guideAt = nil
    I.db.introDone = true
    if type(EyeKneedDB) == "table" then EyeKneedDB.introDone = true end       -- (once an account: your next characters know EyeKneed already)
  end
end
function IN:Active() return idx ~= nil end

-- ------------------------------------------------------------------ whose turn is it
-- (user 2026-12-26: "a comprehensive first time login guide for this addon that waits for questicus to finish theirs first")
local function shown(name) local f = _G[name]; return type(f) == "table" and f.IsShown and f:IsShown() and true or false end
local q = { }
local function questicusOpen()
  local Q = _G.Questicus
  if type(Q) ~= "table" then return false end
  if shown("QuesticusSurvey") or shown("QuesticusWelcome") then q.seen = true return true end
  if shown("QuesticusNews") then return true end
  local ok, on = pcall(function() return Q.Layout and Q.Layout.Active and Q.Layout:Active() end)
  return ok and on and true or false
end
IN.QuesticusOpen = questicusOpen
local function questicusBusy()
  local Q = _G.Questicus
  if type(Q) ~= "table" then return false end
  -- its own word, when it has one: true while its first-time guide is open or still to come on this character
  if type(Q.SetupBusy) == "function" then
    local ok, busy = pcall(Q.SetupBusy, Q)
    if ok and type(busy) == "boolean" then return busy end
  end
  if questicusOpen() then return true end
  if type(Q.char) == "table" and Q.char.surveyDone then return false end
  if type(Q.db) == "table" and Q.db.surveyNever then return false end
  -- (closed without an answer: it asks again another day. Or it never came: not for ever)
  return not q.seen and (q.t or 0) < 45
end
-- something else has the screen
local function covered()
  if not UIParent:IsVisible() or shown("WelcomeMatScreen") or shown("MovieFrame") or shown("CinematicFrame") then return true end
  if InCinematic and InCinematic() then return true end
  if I.Layout and I.Layout.Active and I.Layout:Active() then return true end
  return I.InCombat()
end
-- (this character, or another one of the account meanwhile)
local function done() return I.db.introDone or (type(EyeKneedDB) == "table" and EyeKneedDB.introDone) or false end
-- (EyeKneed goes onto a data bar once the guide has been through: the guide shows the button and the bar themselves)
function IN:Through() return done() and not idx and not IN.away and not hiddenForCombat end
local QUIET = 5                 -- seconds nothing is in the way (Questicus' "What's new" and layout come a moment after its setup)
local waiter
-- (again: it was up already, also one asked for by hand)
function IN:Wait(again)
  if IN.waiting then return end
  IN.again = again
  IN.waiting = true
  q.t, q.quiet = 0, 0
  waiter = waiter or CreateFrame("Frame")
  waiter:SetScript("OnUpdate", function(w, el)
    if not IN.waiting then w:Hide() return end
    w.t = (w.t or 0) + el
    if w.t < 0.5 then return end
    local d = w.t
    w.t = 0
    if covered() then q.quiet = 0 return end
    q.t = q.t + d
    if questicusBusy() then q.quiet = 0 return end
    q.quiet = q.quiet + d
    if q.quiet < QUIET then return end
    w:Hide()
    if idx or (done() and not IN.again) then IN.waiting = nil return end
    if noData() then IN.waiting = nil return end
    IN:Resume()
  end)
  waiter:Show()
end

-- a fight: out of the way, back after it
I:On("PLAYER_REGEN_DISABLED", function()
  if idx then local n = idx; away(); M():Close(); hiddenForCombat = n end
end)
I:On("PLAYER_REGEN_ENABLED", function()
  if hiddenForCombat then local n = hiddenForCombat; hiddenForCombat = nil; IN:Go(n)
  elseif IN.pending then IN.pending = nil; IN:Start() end
end)
-- the first time EyeKneed loads (or left in the middle): when Questicus is through with its own
I:On("IN_READY", function()
  if done() then return end
  I.After(4, function() if not done() and not idx then IN:Wait() end end)
end)
I:Command("guide", "the guide: what EyeKneed does, and how to set it up", function() IN:Start() end)
I:Command("tour", "the same guide", function() IN:Start() end)
