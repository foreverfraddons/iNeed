-- EyeKneed first-time introduction: a spotlight tour with a welcome book's pages in it.
-- The screen dims except for the real part being shown (button, list, a row, the hidden-rows icon),
-- a card beside it explains it, and the look-and-feel pages set things up right there - each choice
-- applies at once to the real list behind the card.
-- Starts by itself once (EyeKneedDB.introDone), again with /eyekneed tour or Settings > Replay the tour.
local I = EyeKneed
local T = I.T
local IN = {}
I.Intro = IN

local shade, card, glow
local steps, idx
local hiddenForCombat

local SWATCH = { classic = { 0.17, 0.13, 0.08 }, midnight = { 0.05, 0.07, 0.11 }, forest = { 0.06, 0.09, 0.06 },
  slate = { 0.08, 0.09, 0.10 }, ember = { 0.10, 0.05, 0.05 } }

local function M() return I.Menu end
local function TK() return I.Track end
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
  local W, H = UIParent:GetWidth(), UIParent:GetHeight()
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

-- the arrow page: five looks, left or right of the step card
local function buildArrowPage(p)
  local A = I.db.arrow
  p.preview = p:CreateTexture(nil, "ARTWORK")
  p.preview:SetSize(64, 64)
  p.preview:SetPoint("TOPLEFT", 108, 0)
  p.preview:SetVertexColor(0.45, 1, 0.4)
  label(p, "Look", 0, -74)
  p.styles = {}
  for i = 1, #TK().ARROWS do
    local b = choice(p, 46, 46)
    b:SetPoint("TOPLEFT", (i - 1) * 56, -90)
    b.tex = b:CreateTexture(nil, "ARTWORK")
    b.tex:SetTexture(TK().ArrowArt(i))
    b.tex:SetSize(32, 32)
    b.tex:SetPoint("CENTER")
    b.tex:SetVertexColor(0.45, 1, 0.4)
    b:SetScript("OnClick", function() A.style = i; apply(); p:Sync() end)
    b:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText(TK().ARROWS[i], 1, 1, 1); GameTooltip:Show() end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.styles[i] = b
  end
  label(p, "Beside the step card", 0, -150)
  p.left = choice(p, 110, 26, "On its left"); p.left:SetPoint("TOPLEFT", 0, -166)
  p.right = choice(p, 110, 26, "On its right"); p.right:SetPoint("TOPLEFT", 118, -166)
  p.left:SetScript("OnClick", function() A.side = "left"; A.dock = nil; apply(); p:Sync() end)
  p.right:SetScript("OnClick", function() A.side = "right"; A.dock = nil; apply(); p:Sync() end)
  p:SetHeight(200)
  function p:Sync()
    local st = A.style or 1
    p.preview:SetTexture(TK().ArrowArt(st))
    for i, b in ipairs(p.styles) do mark(b, st == i) end
    mark(p.left, A.side ~= "right"); mark(p.right, A.side == "right")
  end
end

-- ------------------------------------------------------------------ the card
local function buildCard()
  card = CreateFrame("Frame", "EyeKneedIntro", UIParent)
  card:SetWidth(340)
  card:SetFrameStrata("FULLSCREEN_DIALOG")
  card:EnableMouse(true)
  card:SetClampedToScreen(true)
  T.Panel(card, true)
  T.SetBorderColor(card, T.rgba(T.c.gold))
  card.logo = card:CreateTexture(nil, "ARTWORK")
  card.logo:SetTexture(I.MEDIA .. "logo")
  card.logo:SetSize(300, 75)
  card.logo:SetPoint("TOP", 0, -14)
  card.step = T.Text(card, 10, T.c.accent)
  card.title = T.Text(card, 16, T.c.gold)
  card.title:SetWidth(308)
  card.title:SetWordWrap(true)
  card.body = T.Text(card, 12, T.c.text)
  card.body:SetWidth(308)
  card.body:SetWordWrap(true)
  card.body:SetSpacing(3)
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
  card.skip:SetSize(70, 26)
  card.skip:SetPoint("BOTTOMLEFT", 12, 14)
  card.skip.label = T.Text(card.skip, 11, T.c.dim)
  card.skip.label:SetPoint("LEFT", 4, 0)
  card.skip.label:SetText("Skip tour")
  card.skip:SetScript("OnClick", function() IN:Stop(true) end)
end
local function page(kind)
  if not card.pages[kind] then
    local p = CreateFrame("Frame", nil, card)
    p:SetWidth(308)
    if kind == "look" then buildLookPage(p) else buildArrowPage(p) end
    card.pages[kind] = p
  end
  return card.pages[kind]
end

-- ------------------------------------------------------------------ the stops
local function menuParts() return M().Parts and M():Parts() or {} end
local function openList() if not M():IsOpen() then M():Open() end end
local function theButton()
  local p = menuParts()
  if p.button and p.button:IsShown() then return p.button end
  local mb = _G.EyeKneedMinimapButton
  if mb and mb:IsShown() then return mb end
end
local STEPS = {
  { title = "Welcome to EyeKneed", logo = true,
    body = "One button for \"I need...\": repairs, food and drink, a trainer, a flight master, the auction house - or anything you type. EyeKneed finds the nearest and takes you there.\n\nA short tour shows you around and lets you set it up the way you like. About a minute.",
    next = "Show me around" },
  { title = "The button", target = theButton,
    body = "Click it to open the list. Drag it to move it.\n\n/eyekneed opens the list too, and inside Command Center EyeKneed is one of its tools.",
    noTarget = "Your EyeKneed button is hidden right now: /eyekneed button brings it back. /eyekneed opens the list either way." },
  { title = "Everything you might need, nearest first", before = openList, target = function() return menuParts().menu end,
    body = "Type what you're after: \"anvil\", \"banker\", \"expert leatherworking\", an item or a name.\n\nRows you'll never use (a moonwell when you're not a tailor) start hidden for you." },
  { title = "A row", before = openList, target = function() local r = menuParts().rows; return r and r[1] end,
    body = "Left-click: what they teach, sell or where they fly - an auction house asks neutral or your side's.\n\nWaypoint puts a pin and an arrow on it. Guide me takes you step by step: walking, flights with a countdown, boats, your hearthstone.\n\nRight-click the marker in the world to clear it." },
  { title = "Your list, your order", before = openList, target = function() return menuParts().menu end,
    body = "Drag a row up or down to reorder it.\n\nSlide a row to the left to hide it. The icon beside the gear at the bottom keeps everything you hid, so you can bring it back any time." },
  { title = "Make it yours", before = openList, target = function() return menuParts().menu end, page = "look",
    body = "Pick a look - it changes on the list right away." },
  { title = "The arrow", before = openList, target = function() return menuParts().menu end, page = "arrow",
    body = "The arrow points the way while you're guided. It sits beside the step card." },
  { title = "Put things where you want them", before = openList, target = function() return menuParts().menu end,
    body = "Layout mode shows a box for the button, the list, the arrow, the step card and the detail window. Drag them on a grid, resize them from their corners.\n\nIt's in Settings (the gear at the bottom of the list) whenever you want it.",
    extra = { "Edit layout now", function() IN:Stop(true); if I.Layout then I.Layout:Enter() end end } },
  { title = "You're set", logo = true,
    body = "/eyekneed  opens the list\n/eyekneed tour  shows this tour again\n/eyekneed layout  moves things around\n\nEverything you picked can be changed in Settings, the gear at the bottom of the list.",
    next = "Done" },
}

function IN:Place()
  if not (idx and card) then return end
  local s = STEPS[idx]
  local f = s.target and s.target()
  local l, b, r, t = rect(f)
  hole(l, b, r, t)
  card:ClearAllPoints()
  if not l then card:SetPoint("CENTER", UIParent, "CENTER", 0, 40) return end
  local cw, W = card:GetWidth(), UIParent:GetWidth()
  local mid = (b + t) / 2
  if W - r > cw + 30 then card:SetPoint("LEFT", UIParent, "BOTTOMLEFT", r + 24, mid)
  elseif l > cw + 30 then card:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", l - 24, mid)
  else card:SetPoint("TOP", UIParent, "BOTTOMLEFT", (l + r) / 2, b - 20) end
end

function IN:Go(n)
  if n < 1 then return end
  if n > #STEPS then IN:Stop(true) return end
  if not shade then buildShade() end
  if not card then buildCard() end
  idx = n
  local s = STEPS[n]
  if s.before then pcall(s.before) end
  local y = -16
  card.logo:SetShown(s.logo and true or false)
  if s.logo then y = y - 84 end
  card.step:ClearAllPoints(); card.step:SetPoint("TOPLEFT", 16, y)
  card.step:SetText(("Step %d of %d"):format(n, #STEPS))
  y = y - 16
  card.title:ClearAllPoints(); card.title:SetPoint("TOPLEFT", 16, y)
  card.title:SetText(s.title)
  y = y - (card.title:GetStringHeight() or 18) - 8
  local body = s.body
  if s.target and not s.target() and s.noTarget then body = s.noTarget end
  card.body:ClearAllPoints(); card.body:SetPoint("TOPLEFT", 16, y)
  card.body:SetText(body)
  y = y - (card.body:GetStringHeight() or 40) - 12
  for k, p in pairs(card.pages) do if k ~= s.page then p:Hide() end end
  if s.page then
    local p = page(s.page)
    p:ClearAllPoints(); p:SetPoint("TOPLEFT", 16, y)
    p:Show(); p:Sync()
    y = y - p:GetHeight() - 8
  end
  card.next:SetText(s.next or "Next")
  card.back:SetShown(n > 1)
  card.skip:SetShown(n < #STEPS and not s.extra)
  if s.extra then
    card.extra:SetText(s.extra[1])
    card.extra:SetScript("OnClick", s.extra[2])
    card.extra:Show()
  else
    card.extra:Hide()
  end
  card:SetHeight(-y + 50)
  shade:Show(); card:Show()
  IN:Place()
  -- (the list opens a frame later: place the light again then)
  I.After(0.05, function() if idx == n then IN:Place() end end)
end

function IN:Start()
  if I.InCombat() then I:Print("The tour starts when you're out of combat.") IN.pending = true return end
  if I.Layout and I.Layout.Active and I.Layout:Active() then return end
  IN:Go(1)
end
function IN:Stop(done)
  idx = nil
  if shade then shade:Hide() end
  if card then card:Hide() end
  GameTooltip:Hide()
  if done then I.db.introDone = true end
end
function IN:Active() return idx ~= nil end

-- a fight: out of the way, back after it
I:On("PLAYER_REGEN_DISABLED", function()
  if idx then hiddenForCombat = idx; shade:Hide(); card:Hide() end
end)
I:On("PLAYER_REGEN_ENABLED", function()
  if hiddenForCombat then local n = hiddenForCombat; hiddenForCombat = nil; IN:Go(n)
  elseif IN.pending then IN.pending = nil; IN:Start() end
end)
-- the first time EyeKneed loads: the tour, a few seconds after the loading screen
I:On("IN_READY", function()
  if I.db.introDone then return end
  I.After(4, function() if not I.db.introDone and not idx then IN:Start() end end)
end)
I:Command("tour", "the introduction tour: what EyeKneed does and how to set it up", function() IN:Start() end)
