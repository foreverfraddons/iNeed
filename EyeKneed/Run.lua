-- EyeKneed: running a farming route (user 2026-12-08): "... it will guide you to the route and once you reach the
-- route it begins, a timer counts how long you've been doing the route, everything you've gotten from the nodes /
-- enemies (excluding junk from enemies - instead of being listed it counts towards a gold total; hovered you see it
-- and its separate value added to the total). When you start the route you are asked for a goal and you can set a
-- tracker that counts up to the goal amount of the item they set, from the options of things that drop from the
-- target / node. Upon reaching the goal the route ends, shows completed and gives an animated breakdown of the run:
-- count all stats upward, bars filling, money sounds etc."
--   U.Ask(route)        the goal window (what you're after, how many) -> U.Start
--   phases: "travel" (guided to the nearest stop) -> "run" (the arrow leads round the loop, stop by stop) -> done
--   loot: every loot window while running (veins / herbs = gathered, creatures = looted); grey items from creatures
--   become their vendor price in the gold total; money looted counts too.
local I = EyeKneed
local D, C, T, R = I.Data, I.Catalog, I.T, I.Routes
local TK = I.Track
local U = {}
I.Run = U

local STOP_R, START_R = 25, 70          -- yards: a stop reached / close enough to the route to begin
local run                               -- the route being run

local function now() return GetTime and GetTime() or 0 end
local function snd(kind)
  if I.db.sound == false or not PlaySound then return end
  local K = SOUNDKIT or {}
  local id = ({
    start = K.UI_QUEST_ROLLING_FORWARD_01 or K.IG_QUEST_LIST_OPEN or 875,
    tick = K.IG_MAINMENU_OPTION_CHECKBOX_ON or 856,
    coin = K.LOOT_WINDOW_COIN_SOUND or 120,
    done = K.IG_QUEST_LIST_COMPLETE or 878,
    goal = K.LEVELUP or 888,
    stop = K.IG_QUEST_LIST_CLOSE or 876,
  })[kind]
  if id then pcall(PlaySound, id, "Master") end
end
local function itemName(id) return C.ItemName and C.ItemName(id) or tostring(id) end
local function quality(id)
  local it = D.db.item and D.db.item[id]
  local q = it and it[2]
  if q == nil then local ok, _, _, qq = pcall(I.ItemInfo, id); if ok and type(qq) == "number" then q = qq end end
  return q
end
local function sellPrice(id)
  do
    local ok, _, _, _, _, _, _, _, _, _, _, price = pcall(I.ItemInfo, id)
    if ok and type(price) == "number" and not I.Secret(price) and price > 0 then return price end
  end
  local p = D.db.iprice and D.db.iprice[id]
  if type(p) ~= "table" then local full = rawget(_G, "ForeverDBFull"); p = full and full.iprice and full.iprice[id] end
  return type(p) == "table" and tonumber(p[2]) or 0
end
local function bagCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not f then return 0 end
  local ok, n = pcall(f, id)
  return (ok and type(n) == "number" and not I.Secret(n)) and n or 0
end
local function clock(sec)
  sec = math.max(0, math.floor(sec or 0))
  local h, m, s = math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60
  return h > 0 and ("%d:%02d:%02d"):format(h, m, s) or ("%d:%02d"):format(m, s)
end
U.Clock = clock

-- ------------------------------------------------------------------ what the route's nodes / creatures give
local byObj, byNpc
I:On("IN_FULL_LOADED", function() byObj, byNpc = nil, nil end)      -- (made from the shorter lists before)
local function dropIndex(keys)
  if not byObj then
    byObj = {}
    for item, l in pairs(D:Table("odrop") or {}) do
      for k = 1, #l - 1, 2 do
        local o = l[k]
        if type(o) == "number" then
          local t = byObj[o]
          if not t then t = {}; byObj[o] = t end
          t[item] = l[k + 1] or 0
        end
      end
    end
  end
  byNpc = byNpc or {}
  local missing = {}
  for _, k in ipairs(keys) do
    local id = tonumber(k:sub(2))
    if k:sub(1, 1) == "c" and id and not byNpc[id] then missing[id] = true; byNpc[id] = {} end
  end
  if next(missing) then
    for _, tbl in ipairs({ D:Table("drop") or {}, D:Table("skin") or {} }) do
      for item, l in pairs(tbl) do
        for k = 1, #l - 1, 2 do
          local n = l[k]
          if missing[n] then byNpc[n][item] = math.max(byNpc[n][item] or 0, l[k + 1] or 0) end
        end
      end
    end
  end
end
-- { { item, chance (0-1) }, ... } best first, the route's own item first; no grey items
function U.Options(route)
  dropIndex(route.keys)
  -- (the chance per node / creature on this route: each source's chance weighed by how many of its spots
  -- the route has - one rare mob's 100% drop doesn't beat what every creature there drops)
  local best, total = {}, 0
  for _, k in ipairs(route.keys) do total = total + ((route.counts and route.counts[k]) or 1) end
  for _, k in ipairs(route.keys) do
    local id = tonumber(k:sub(2))
    local share = ((route.counts and route.counts[k]) or 1) / math.max(1, total)
    local t = (k:sub(1, 1) == "o" and byObj[id]) or (k:sub(1, 1) == "c" and byNpc[id]) or {}
    for item, ch in pairs(t) do
      if (quality(item) or 1) >= 1 then best[item] = (best[item] or 0) + (ch > 0 and ch or 1) * share end
    end
    -- (a node matched by its name - WoW Forever's own veins, no loot table yet - gives the route's item)
    if k:sub(1, 1) == "o" and not t[route.item] then best[route.item] = (best[route.item] or 0) + 10000 * share end
  end
  local out = {}
  for item, ch in pairs(best) do if item ~= route.item then out[#out + 1] = { item, ch / 10000 } end end
  table.sort(out, function(a, b) return a[2] > b[2] end)
  table.insert(out, 1, { route.item, (best[route.item] or 10000) / 10000 })
  for k = #out, 9, -1 do out[k] = nil end
  return out
end

-- ------------------------------------------------------------------ the goal window
local ask
local function buildAsk()
  ask = CreateFrame("Frame", "EyeKneedGoal", UIParent)
  ask:SetSize(340, 380)
  T.Panel(ask, true)
  ask:SetFrameStrata("DIALOG")
  T.Front(ask)
  -- (it can be moved - drag it anywhere - and opens where you left it: user 2026-12-22)
  T.Place(ask, I.db.goalAt, "CENTER", 0, 60)
  ask:EnableMouse(true)
  ask:SetMovable(true)
  ask:SetClampedToScreen(true)
  ask:RegisterForDrag("LeftButton")
  ask:SetScript("OnDragStart", ask.StartMoving)
  ask:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); I.db.goalAt = T.SaveSpot(s) end)
  tinsert(UISpecialFrames, "EyeKneedGoal")
  ask.title = T.Text(ask, 14, T.c.gold)
  ask.title:SetPoint("TOPLEFT", 14, -12)
  ask.title:SetPoint("RIGHT", ask, "RIGHT", -14, 0)
  ask.title:SetJustifyH("LEFT")
  ask.sub = T.Text(ask, 10, T.c.dim)
  ask.sub:SetPoint("TOPLEFT", ask.title, "BOTTOMLEFT", 0, -3)
  ask.sub:SetPoint("RIGHT", ask, "RIGHT", -14, 0)
  ask.sub:SetJustifyH("LEFT")
  ask.q = T.Text(ask, 12, T.c.text)
  ask.q:SetPoint("TOPLEFT", 14, -56)
  ask.q:SetText("What are you after? Set how many of each (0 = not a goal).")
  ask.opts = {}
  for i = 1, 8 do
    local b = CreateFrame("Button", nil, ask)
    b:SetSize(312, 24)
    b:SetPoint("TOPLEFT", 14, -76 - (i - 1) * 26)
    b.bg = T.RFill(b, "bg2")
    T.Border(b, T.c.line)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", 4, 0)
    b.name = T.Text(b, 11, T.c.text)
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.ch = T.Text(b, 10, T.c.dim)
    -- (its own amount: - 20 +; Shift: by 20, else 5; clicking the row turns it on / off)
    b.plus = T.Button(b, "+", 20, 18)
    b.plus:SetPoint("RIGHT", -3, 0)
    -- (the amount is a box you can type in, like the shopping list's; 0 = not a goal)
    local num = CreateFrame("EditBox", nil, b)
    b.num = num
    num:SetSize(36, 18)
    num:SetPoint("RIGHT", b.plus, "LEFT", -2, 0)
    num.bg = T.RFill(num, "bg")
    T.Border(num, T.c.line)
    num:SetFontObject(ChatFontNormal)
    num:SetJustifyH("CENTER")
    num:SetTextInsets(2, 2, 0, 0)
    num:SetNumeric(true)
    num:SetMaxLetters(4)
    num:SetAutoFocus(false)
    num:EnableMouse(true)
    local function commit(e)
      local it = e.item or b.item; e.item = nil
      if not it or e.cancel then return end
      local v = tonumber(e:GetText())
      if v then ask.amount[it] = math.min(9999, math.max(0, v)) end
      ask:Paint()
    end
    num:SetScript("OnEditFocusGained", function(e) e.item = b.item; e:HighlightText() end)
    num:SetScript("OnEnterPressed", function(e) commit(e); e:ClearFocus() end)
    num:SetScript("OnEditFocusLost", function(e) commit(e) end)
    num:SetScript("OnEscapePressed", function(e) e.item = nil; e.cancel = true; e:ClearFocus(); e.cancel = nil; ask:Paint() end)
    num:SetScript("OnEnter", function(e) GameTooltip:SetOwner(e, "ANCHOR_TOP"); GameTooltip:SetText("How many you want - type it (0 = not a goal)", 1, 1, 1); GameTooltip:Show() end)
    num:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.minus = T.Button(b, "-", 20, 18)
    b.minus:SetPoint("RIGHT", b.num, "LEFT", -2, 0)
    b.ch:SetPoint("RIGHT", b.minus, "LEFT", -6, 0)
    b.minus.tip, b.plus.tip = "5 fewer (Shift: 20)", "5 more (Shift: 20)"
    local function step(sign)
      local it = b.item
      if not it then return end
      -- (- / + while typing: the typed amount first, then the step)
      if b.num:HasFocus() then b.num:ClearFocus() end
      local by = IsShiftKeyDown and IsShiftKeyDown() and 20 or 5
      local cur = ask.amount[it] or 0
      local v = cur + sign * by
      if sign > 0 and cur == 1 then v = by end
      ask.amount[it] = math.max(0, v)
      ask:Paint()
    end
    b.minus:SetScript("OnClick", function() step(-1) end)
    b.plus:SetScript("OnClick", function() step(1) end)
    b:SetScript("OnClick", function(s)
      local it = s.item
      if not it then return end
      if s.num:HasFocus() then s.num.cancel = true; s.num:ClearFocus(); s.num.cancel = nil end
      ask.amount[it] = ((ask.amount[it] or 0) > 0) and 0 or ask.default(it)
      ask:Paint()
    end)
    ask.opts[i] = b
  end
  -- "Also gather:" other veins / herbs in the zone, joined into the route (user: "farm herbs and ores in the
  -- route at the same time")
  ask.alsoText = T.Text(ask, 12, T.c.text)
  ask.alsoText:SetText("Also gather:")
  ask.chips = {}
  for i = 1, 6 do
    local b = CreateFrame("Button", nil, ask)
    b:SetSize(102, 22)
    b.bg = T.RFill(b, "bg2")
    T.Border(b, T.c.line)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", 3, 0)
    b.name = T.Text(b, 10, T.c.text)
    b.name:SetPoint("LEFT", b.icon, "RIGHT", 3, 0)
    b.name:SetPoint("RIGHT", b, "RIGHT", -3, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b:SetScript("OnClick", function(s)
      if not s.item then return end
      ask.extra[s.item] = not ask.extra[s.item] or nil
      local list = {}
      for it in pairs(ask.extra) do list[#list + 1] = it end
      local rebuilt = R.Build(ask.base.item, list)
      ask.route = (#list > 0 and R.Nearest(rebuilt, ask.base)) or ask.base
      -- (what you add gets an amount of its own)
      if ask.extra[s.item] then ask.amount[s.item] = ask.amount[s.item] or ask.default(s.item)
      else ask.amount[s.item] = nil end
      ask:Fill()
    end)
    b:SetScript("OnEnter", function(s)
      if not s.e then return end
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      GameTooltip:AddLine(itemName(s.e[1]), 1, 0.82, 0)
      GameTooltip:AddLine(s.e[2] .. " spots in this zone. Click to gather it on this route too.", 1, 1, 1, true)
      if not s.e[3] then GameTooltip:AddLine(s.e[4], 0.88, 0.35, 0.29) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ask.chips[i] = b
  end
  ask.go = T.Button(ask, "Start", 100, 24, true)
  ask.go:SetPoint("BOTTOMRIGHT", -14, 12)
  ask.go:SetScript("OnClick", function() ask:Hide(); U.Start(ask.route, ask:Goals()) end)
  function ask:Goals()
    local out = {}
    for _, o in ipairs(self.options or {}) do
      local k = self.amount[o[1]] or 0
      if k > 0 then out[#out + 1] = { o[1], k } end
    end
    return out
  end
  ask.free = T.Button(ask, "No goal, just farm", 130, 24)
  ask.free:SetPoint("RIGHT", ask.go, "LEFT", -6, 0)
  ask.free.tip = "Run the route until you end it yourself."
  ask.free:SetScript("OnClick", function() ask:Hide(); U.Start(ask.route, nil, nil) end)
  ask.cancel = T.Button(ask, "x", 20, 20)
  ask.cancel:SetPoint("TOPRIGHT", -8, -8)
  ask.cancel:SetScript("OnClick", function() ask:Hide() end)
  ask:HookScript("OnHide", function(s) for _, b in ipairs(s.opts) do if b.num:HasFocus() then b.num:ClearFocus() end end end)
  function ask:Paint()
    local shown = 0
    for i, b in ipairs(self.opts) do
      local o = self.options[i]
      b.item = o and o[1]
      if o then
        shown = i
        b.icon:SetTexture(R.ItemIcon(o[1]))
        b.name:SetText(itemName(o[1]))
        b.ch:SetText(o[2] >= 0.995 and "every time" or o[2] >= 0.001 and (o[2] >= 0.1 and ("%d%%"):format(math.floor(o[2] * 100 + 0.5)) or ("%.1f%%"):format(o[2] * 100)) or "sometimes")
        local k = self.amount[o[1]] or 0
        -- (the list moved under the box while typing: the typing is dropped)
        if b.num:HasFocus() and b.num.item ~= o[1] then b.num.cancel = true; b.num:ClearFocus(); b.num.cancel = nil end
        if not b.num:HasFocus() then b.num:SetText(tostring(k)) end
        b.num:SetTextColor(T.rgba(k > 0 and T.c.gold or T.c.dim))
        local on = k > 0
        T.SetBorderColor(b, T.rgba(on and T.c.gold or T.c.line))
        b.name:SetTextColor(T.rgba(on and T.c.gold or T.c.text))
        b:Show()
      else
        b:Hide()
      end
    end
    local y = -76 - shown * 26 - 10
    -- (the "Also gather" chips)
    local nc = 0
    for i, b in ipairs(self.chips) do
      local e = self.extras[i]
      b.item, b.e = e and e[1], e
      if e then
        nc = i
        b.icon:SetTexture(R.ItemIcon(e[1]))
        b.name:SetText(itemName(e[1]))
        local on = self.extra[e[1]]
        T.SetBorderColor(b, T.rgba(on and T.c.gold or T.c.line))
        b.name:SetTextColor(T.rgba(on and T.c.gold or (e[3] and T.c.text or T.c.dim)))
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 14 + ((i - 1) % 3) * 105, y - 20 - math.floor((i - 1) / 3) * 25)
        b:Show()
      else
        b:Hide()
      end
    end
    self.alsoText:SetShown(nc > 0)
    if nc > 0 then
      self.alsoText:ClearAllPoints(); self.alsoText:SetPoint("TOPLEFT", 14, y)
      y = y - 20 - math.ceil(nc / 3) * 25 - 8
    end
    local ng = #self:Goals()
    self.go:SetText(ng > 1 and ("Start (" .. ng .. " goals)") or "Start")
    self:SetHeight(-y + 50)
  end
  ask:Hide()
end
-- a dungeon's "route": no loop to walk - EyeKneed takes you to its entrance and says who to kill inside
function U.ToDungeon(route)
  I:Print(("%s: kill %s inside %s - taking you to the entrance."):format(I.Catalog.ItemName(route.item), R.KillNames(route), route.zoneName))
  I:Go({ key = "dng:" .. route.dungeon .. (route.door and (":" .. route.door) or ""), name = route.zoneName .. " (entrance)", pt = R.Pt(route, 1), sure = true }, "guide", true)
end
function U.Ask(route)
  route = R.Real(route)
  if not route then return end
  if route.dungeon then return U.ToDungeon(route) end
  if not ask then buildAsk() end
  ask.base, ask.route, ask.extra = route, route, {}
  ask.extras = R.Extras and R.Extras(route) or {}
  -- (a sensible amount to start from: 20 of what comes often, 5 of what's rare)
  function ask.default(it)
    for _, o in ipairs(ask.options or {}) do if o[1] == it then return o[2] >= 0.3 and 20 or 5 end end
    return 20
  end
  function ask:Fill()
    local r = self.route
    self.options = U.Options(r)
    -- (the route's items - the main one and what you added - first, each with its own amount)
    local have = {}
    for _, o in ipairs(self.options) do have[o[1]] = true end
    for _, it in ipairs(r.items or { r.item }) do
      if not have[it] then table.insert(self.options, 2, { it, 1 }); have[it] = true end
    end
    for k = #self.options, 9, -1 do self.options[k] = nil end
    for it in pairs(self.amount) do if not have[it] then self.amount[it] = nil end end
    self.title:SetText((R.ItemsText and R.ItemsText(r) or itemName(r.item)) .. " - " .. r.zone)
    local d = R.Describe(r)
    local ok, why = R.Need(r)
    self.sub:SetText(d[1] .. (ok and "" or ("\n|cffe05a4a" .. why .. "|r")))
    self:Paint()
  end
  ask.options = U.Options(route)
  ask.amount = { [route.item] = ask.default(route.item) }
  ask:Fill()
  ask:Show()
  ask:Raise()      -- (already open under another window: to the front again)
end

-- ------------------------------------------------------------------ the tracker (while running)
local panel
local function buildPanel()
  local P = CreateFrame("Frame", "EyeKneedRun", UIParent)
  P:SetSize(250, 200)
  T.Panel(P, true)
  panel = P
  P:SetFrameStrata("MEDIUM")
  P:EnableMouse(true)
  P:SetMovable(true)
  P:SetClampedToScreen(true)
  P:RegisterForDrag("LeftButton")
  P:SetScript("OnDragStart", P.StartMoving)
  P:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    I.db.runAt = { p, rp, x, y }
  end)
  local at = I.db.runAt
  if type(at) == "table" then P:SetPoint(at[1], UIParent, at[2], at[3], at[4]) else P:SetPoint("RIGHT", UIParent, "RIGHT", -60, 60) end
  P.icon = P:CreateTexture(nil, "ARTWORK")
  P.icon:SetSize(24, 24)
  P.icon:SetPoint("TOPLEFT", 10, -9)
  P.title = T.Text(P, 12, T.c.gold)
  P.title:SetPoint("TOPLEFT", P.icon, "TOPRIGHT", 6, 0)
  P.title:SetPoint("RIGHT", P, "RIGHT", -10, 0)
  P.title:SetJustifyH("LEFT")
  P.title:SetWordWrap(false)
  P.status = T.Text(P, 10, T.c.dim)
  P.status:SetPoint("TOPLEFT", P.title, "BOTTOMLEFT", 0, -2)
  -- (user 2026-12-26: "Add button to go next and previous node in the route") - at the end of the "Stop 10 / 58" line
  local function step(text, tip, dir)
    local b = T.Button(P, text, 22, 16)
    b.tip = tip
    b:SetScript("OnClick", function() U.Step(dir) end)
    b:Hide()
    return b
  end
  P.next = step(">", "Next stop", 1)
  P.next:SetPoint("TOPRIGHT", -10, -24)
  P.prev = step("<", "Previous stop", -1)
  P.prev:SetPoint("RIGHT", P.next, "LEFT", -3, 0)
  P.status:SetPoint("TOPRIGHT", P.title, "BOTTOMRIGHT", 0, -2)
  P.status:SetJustifyH("LEFT")
  P.timer = T.Text(P, 20, T.c.text)
  P.timer:SetPoint("TOPLEFT", 10, -40)
  P.rate = T.Text(P, 11, T.c.gold)
  P.rate:SetPoint("BOTTOMLEFT", P.timer, "BOTTOMRIGHT", 10, 2)
  P.rate:SetPoint("RIGHT", P, "RIGHT", -10, 0)
  P.rate:SetJustifyH("RIGHT")
  -- the goal bar
  P.bar = CreateFrame("Frame", nil, P)
  P.bar:SetSize(230, 14)
  P.bar:SetPoint("TOPLEFT", 10, -68)
  P.bar.bg = T.RFill(P.bar, "bg2")
  T.Border(P.bar, T.c.line)
  P.bar.fill = P.bar:CreateTexture(nil, "ARTWORK")
  P.bar.fill:SetPoint("TOPLEFT", 1, -1)
  P.bar.fill:SetPoint("BOTTOMLEFT", 1, 1)
  P.bar.fill:SetColorTexture(0.88, 0.69, 0.29, 0.9)
  P.bar.text = T.Text(P.bar, 10, T.c.text)
  P.bar.text:SetPoint("CENTER")
  -- gold (hover: the money and each grey item's price)
  P.gold = CreateFrame("Frame", nil, P)
  P.gold:SetSize(230, 16)
  P.gold:SetPoint("TOPLEFT", 10, -88)
  P.gold:EnableMouse(true)
  P.gold.text = T.Text(P.gold, 11, T.c.text)
  P.gold.text:SetPoint("LEFT")
  P.gold:SetScript("OnEnter", function(s) if run then GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); U.GoldTip(GameTooltip, run); GameTooltip:Show() end end)
  P.gold:SetScript("OnLeave", function() GameTooltip:Hide() end)
  P.lines = {}
  for i = 1, 6 do
    local l = CreateFrame("Frame", nil, P)
    l:SetSize(230, 16)
    l:SetPoint("TOPLEFT", 10, -108 - (i - 1) * 17)
    l.icon = l:CreateTexture(nil, "ARTWORK")
    l.icon:SetSize(14, 14)
    l.icon:SetPoint("LEFT")
    l.text = T.Text(l, 10, T.c.text)
    l.text:SetPoint("LEFT", l.icon, "RIGHT", 5, 0)
    l.text:SetPoint("RIGHT", l, "RIGHT", -40, 0)
    l.text:SetJustifyH("LEFT")
    l.text:SetWordWrap(false)
    l.n = T.Text(l, 10, T.c.gold)
    l.n:SetPoint("RIGHT")
    P.lines[i] = l
  end
  P.more = T.Text(P, 10, T.c.dim)
  P.endBtn = T.Button(P, "End route", 80, 20)
  P.endBtn:SetPoint("BOTTOMRIGHT", -10, 8)
  P.endBtn:SetScript("OnClick", function() U.Finish("ended") end)
  P.map = T.Button(P, "Map", 50, 20)
  P.map:SetPoint("RIGHT", P.endBtn, "LEFT", -4, 0)
  P.map:SetScript("OnClick", function() if run then R.ShowOnMap(run.route) end end)
  P.acc = 0
  P:SetScript("OnUpdate", function(s, el)
    s.acc = s.acc + el
    if s.acc < 0.25 then return end
    s.acc = 0
    U.Tick()
    U.Paint()
  end)
  P:Hide()
end
local function totals(r)
  local junk = 0
  for _, j in pairs(r.junk) do junk = junk + j.n * j.each end
  return r.money + junk, junk
end
U.Totals = totals
function U.GoldTip(tt, r)
  local total, junk = totals(r)
  tt:AddLine("Gold this run: " .. I.Money(total), 1, 0.82, 0)
  tt:AddDoubleLine("Money looted", I.Money(r.money), 1, 1, 1, 1, 1, 1)
  local list = {}
  for id, j in pairs(r.junk) do list[#list + 1] = { id, j } end
  table.sort(list, function(a, b) return a[2].n * a[2].each > b[2].n * b[2].each end)
  for _, e in ipairs(list) do
    tt:AddDoubleLine(itemName(e[1]) .. (e[2].n > 1 and (" x" .. e[2].n) or ""), I.Money(e[2].n * e[2].each), 0.62, 0.62, 0.62, 1, 1, 1)
  end
  if #list > 0 then tt:AddLine("Grey items from creatures count at what a vendor pays.", 0.6, 0.6, 0.6, true) end
end
local function elapsed(r) return r.t0 and ((r.t1 or now()) - r.t0) or 0 end
U.Elapsed = elapsed
-- goals: one amount per item (user 2026-12-13: "set the amount of each thing you add to the list independently")
-- r.goals = { { item, n, bag0 }, ... }; r.goal = their total, r.goalItem = the first (its icon)
local function oneGot(r, g) return math.max(r.items[g.item] or 0, bagCount(g.item) - (g.bag0 or 0)) end
U.OneGot = oneGot
local function goalGot(r)
  if not r.goals then return 0 end
  local s = 0
  for _, g in ipairs(r.goals) do s = s + math.min(oneGot(r, g), g.n) end
  return s
end
U.GoalGot = goalGot
local function goalOf(r, item)
  for _, g in ipairs(r.goals or {}) do if g.item == item then return g end end
end
-- "Copper Ore 12 / 20, Silverleaf 3 / 10" (reached ones in teal)
local function goalsText(r, sep)
  local t = {}
  for _, g in ipairs(r.goals or {}) do
    local got = math.min(oneGot(r, g), g.n)
    t[#t + 1] = (got >= g.n and "|cff4fd1c5" or "") .. ("%s %d / %d"):format(itemName(g.item), got, g.n) .. (got >= g.n and "|r" or "")
  end
  return table.concat(t, sep or ", ")
end
U.GoalsText = goalsText
-- the rate that fits the route: ore / herbs / leather / pearls an hour; gold an hour for creatures (cloth,
-- elementals ... - what they're worth is the money, the greys and what drops)
function U.RateText(r)
  local hrs = math.max(elapsed(r), 60) / 3600
  if r.route.kind == "kill" then return I.Money(math.floor(totals(r) / hrs)) .. " an hour" end
  if r.route.items and #r.route.items > 1 then
    local n = 0
    for _, it in ipairs(r.route.items) do n = n + (r.items[it] or 0) end
    return ("%.0f gathered an hour"):format(n / hrs)
  end
  local item = r.route.item
  local g = goalOf(r, item)
  local n = math.max(r.items[item] or 0, g and oneGot(r, g) or 0)
  return ("%.0f %s an hour"):format(n / hrs, itemName(item))
end
function U.Paint()
  local P, r = panel, run
  if not (P and r) then return end
  P.icon:SetTexture(R.ItemIcon(r.goalItem or r.route.item))
  P.title:SetText((R.ItemsText and R.ItemsText(r.route) or itemName(r.route.item)) .. " - " .. r.route.zone)
  local n = #r.route.stops
  if r.phase == "travel" then
    local here = D:PlayerPos()
    local _, d = R.Entry(r.route, here)
    P.status:SetText("On the way to the route" .. (d and (" - " .. I.Yards(d)) or ""))
    P.timer:SetText("--:--")
  else
    local at, of = U.StopNo(r.route, r.idx)
    -- (creatures have no order and no laps)
    P.status:SetText(r.spots and ("%d creatures around here"):format(#(r.route.mobs or {})) or ("Stop %d / %d  -  lap %d"):format(at, of, r.lap + 1))
    P.timer:SetText(clock(elapsed(r)))
  end
  -- (creature camps have no order: EverArrow goes to the closest one that isn't waiting for its respawn)
  local steps = r.phase == "run" and not r.spots and n > 1
  P.next:SetShown(steps); P.prev:SetShown(steps)
  P.status:SetPoint("TOPRIGHT", P.title, "BOTTOMRIGHT", steps and -53 or 0, -2)
  local total = totals(r)
  P.rate:SetText(r.t0 and U.RateText(r) or "")
  if r.goal then
    local got = goalGot(r)
    P.bar.fill:SetWidth(math.max(1, 228 * math.min(1, got / r.goal)))
    P.bar.text:SetText(#r.goals == 1 and ("%s  %d / %d"):format(itemName(r.goalItem), got, r.goal) or goalsText(r, "  "))
  else
    local g = r.items[r.route.item] or 0
    P.bar.fill:SetWidth(1)
    P.bar.text:SetText(("%s  %d  (no goal)"):format(itemName(r.route.item), g))
  end
  P.gold.text:SetText("|TInterface\\MoneyFrame\\UI-GoldIcon:12|t " .. I.Money(total) .. "   |cff9a9a9a(" .. r.nodes .. " gathered, " .. r.kills .. " looted)|r")
  local list = {}
  for id, c in pairs(r.items) do list[#list + 1] = { id, c } end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  local shown = 0
  for i, l in ipairs(P.lines) do
    local e = list[i]
    if e then
      shown = i
      l.icon:SetTexture(R.ItemIcon(e[1]))
      l.text:SetText(itemName(e[1]))
      local g = goalOf(r, e[1])
      l.n:SetText("x" .. e[2] .. (g and (" / " .. g.n) or ""))
      l:Show()
    else
      l:Hide()
    end
  end
  P.more:ClearAllPoints()
  P.more:SetPoint("TOPLEFT", 10, -108 - shown * 17)
  P.more:SetText(#list > 6 and ("+ " .. (#list - 6) .. " more") or (#list == 0 and "Nothing yet - loot comes in here." or ""))
  P:SetHeight(108 + math.max(shown, 1) * 17 + (#list > 6 and 16 or 0) + 36)
end

-- ------------------------------------------------------------------ leading round the loop
local busy = false                          -- (our own Stop / Aim calls: not a "you stopped it")
-- which stop of how many, without the points that only lead round things (as the see-through map counts: RouteMap.lua)
local function stopNo(route, idx)
  local at, of = 0, 0
  for k, s in ipairs(route.stops) do if not s.via then of = of + 1; if k <= idx then at = at + 1 end end end
  -- (on the way between two: the one ahead)
  local here = route.stops[idx]
  if here and here.via then at = at % math.max(1, of) + 1 end
  return at, of
end
U.StopNo = stopNo
local function aimStop()
  local r = run
  if not r then return end
  local pt = R.Pt(r.route, r.idx)
  busy = true
  local st = r.route.stops[r.idx]
  r.at, r.near, r.nearT, r.trying = st, nil, nil, 0
  TK:Aim({ pt = pt, label = st.via and (r.route.zone .. " - the way round") or ("%s %d/%d"):format(r.route.zone, stopNo(r.route, r.idx)),
    sub = itemName(r.route.item) .. " route", key = "route:" .. r.route.id, icon = R.ItemIcon(r.route.item), radius = STOP_R, final = false,
    stay = true, mode = "waypoint" })
  busy = false
  TK.onReach = function() U.Next() end
  if R.DrawMap then R.DrawMap() end
end
-- past the route's first stop: a new lap - unless you had gone back over it before
local function forward(r)
  if (r.back or 0) > 0 then r.back = r.back - 1 return end
  r.lap = r.lap + 1
  r.cantReach = {}
end
function U.Next(missed)
  local r = run
  if not (r and r.phase == "run") then return end
  local n = #r.route.stops
  local st = r.route.stops[r.idx]
  if st and not st.via and not missed then r.visited = r.visited + 1 end
  -- (stops you couldn't get to this run are passed over - unless that's all of them)
  for _ = 1, n do
    r.idx = r.idx % n + 1
    -- (a new lap: every stop gets another try)
    if r.idx == r.first then forward(r) end
    if not r.cantReach[r.route.stops[r.idx]] then break end
  end
  aimStop()
end
-- the < and > buttons: the stop before / after this one, whatever was wrong with it. Points that only lead round things are passed over, and so
-- is a stop you're standing at (it would count as reached at once and lead you straight back)
function U.Step(dir)
  local r = run
  if not (r and r.phase == "run") or r.spots then return end
  local stops = r.route.stops
  local n = #stops
  if n < 2 then return end
  local here = D:PlayerPos()
  local lap, back, start = r.lap, r.back, r.idx
  -- (led round something: the number shown is already that of the stop behind it, so "next" counts from there)
  if dir > 0 then
    for _ = 1, n do
      if not stops[r.idx].via then break end
      r.idx = r.idx % n + 1
      if r.idx == r.first then forward(r) end
    end
  end
  local idx, was = r.idx, r.idx
  for _ = 1, n do
    if dir > 0 then
      r.idx = r.idx % n + 1
      if r.idx == r.first then forward(r) end
    else
      -- (back over the first stop: that lap isn't done yet)
      if r.idx == r.first then if r.lap > 0 then r.lap = r.lap - 1 else r.back = (r.back or 0) + 1 end end
      r.idx = (r.idx - 2) % n + 1
    end
    local st = stops[r.idx]
    local d = here and here.i == r.route.inst and D.Dist(here, R.Pt(r.route, r.idx))
    if r.idx ~= was and not st.via and not (d and d <= STOP_R) then idx = r.idx break end
  end
  if idx == was then r.idx, r.lap, r.back = start, lap, back return end      -- (no other stop to go to)
  r.cantReach[stops[idx]] = nil
  aimStop()
  r.chosen = stops[idx]                -- (you want this one: a nearer one after it doesn't take over, see Tick)
  U.Paint()
end
-- half a minute of moving about near a stop without getting any closer: it can't be got to (in the
-- water, up a cliff, inside a rock) -> on to the next one instead of standing there for good
local STUCK_NEAR, STUCK_SECS = 80, 30
local function stuckAt(r, here, pt, dt)
  local moved = r.lastPos and D.Dist(here, r.lastPos) or 0
  r.lastPos = { i = here.i, x = here.x, y = here.y }
  local d = D.Dist(here, pt)
  if not r.near or d < r.near - 3 then r.near, r.trying = d, 0; return false end
  if d > STUCK_NEAR then r.near, r.trying = d, 0; return false end
  if moved < 0.3 or (InCombatLockdown and InCombatLockdown()) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) or I.OnTaxi() then return false end
  r.trying = (r.trying or 0) + dt
  return r.trying >= STUCK_SECS
end
-- creature camps: EverArrow follows every creature's own spot like a quest's kill objective - closest first,
-- the killed / empty ones wait for their respawn, all of them on the minimap (EverArrow Spots.lua)
local function followSpots(r)
  local EA = TK.EA and TK.EA()
  if not (r.route.camp and r.route.mobs and EA and EA.FollowSpots) then return end
  local entries = {}
  for _, m in ipairs(r.route.mobs) do
    entries[#entries + 1] = { key = m[3], name = m[4], pt = { i = r.route.inst, x = m[1], y = m[2] } }
  end
  local ok, res = pcall(EA.FollowSpots, EA, { source = "EyeKneed", id = r.route.id, entries = entries, quiet = true,
    title = r.route.zone .. " (" .. itemName(r.route.item) .. ")" })
  r.spots = ok and res and true or nil
end
local function begin()
  local r = run
  if not r or r.phase ~= "travel" then return end
  r.phase = "run"
  r.t0 = now()
  for _, g in ipairs(r.goals or {}) do g.bag0 = bagCount(g.item) end
  local idx = R.Entry(r.route, D:PlayerPos())
  r.idx, r.first = idx, idx
  r.at, r.near, r.trying = r.route.stops[idx], nil, 0
  busy = true
  TK:Stop("route")
  busy = false
  snd("start")
  followSpots(r)
  I:Print(("Route started: |cffe0b04a%s|r, %s.%s"):format(r.route.zone,
    r.spots and (#r.route.mobs .. " creatures - EverArrow leads you from one to the next") or (R.RealStops(r.route) .. " stops"),
    r.goal and (" Goal: " .. goalsText(r) .. ".") or ""))
  if not r.spots then aimStop() end
  U.Paint()
end
-- every quarter second: close to the route (travel) -> begin; running: a later stop nearer than this one -> skip on
function U.Tick()
  local r = run
  if not r then return end
  local here = D:PlayerPos()
  local t = now()
  local dt = math.min(1, t - (r.tickAt or t))
  r.tickAt = t
  if not here or here.i ~= r.route.inst then return end
  if r.phase == "travel" then
    local _, d = R.Entry(r.route, here)
    if d and d <= START_R then begin()
    elseif d and d <= STUCK_NEAR * 1.5 and r.to and stuckAt(r, here, r.to, dt) then begin() end
  elseif r.phase == "run" and r.spots then
    if r.goal and goalGot(r) >= r.goal then U.Finish("goal") end
  elseif r.phase == "run" then
    local n = #r.route.stops
    local d0 = D.Dist(here, R.Pt(r.route, r.idx))
    local nxt = r.idx % n + 1
    local d1 = D.Dist(here, R.Pt(r.route, nxt))
    if r.chosen ~= r.route.stops[r.idx] then r.chosen = nil end
    -- (never on to the first stop again right after the start: the loop's order can turn round under you while it is worked out, and that isn't a lap)
    if d1 < d0 and d1 < STOP_R * 1.6 and not r.chosen and not (nxt == r.first and (r.visited or 0) < 2) then U.Next()
    elseif d0 and n > 2 and stuckAt(r, here, R.Pt(r.route, r.idx), dt) then
      local st = r.route.stops[r.idx]
      r.cantReach[st] = true
      local left = 0
      for _, s in ipairs(r.route.stops) do if not r.cantReach[s] then left = left + 1 end end
      if left < 2 then r.cantReach = {} end
      if not st.via then I:Print("Can't get any closer to that stop - on to the next one.") end
      U.Next(true)
    end
    if r.goal and goalGot(r) >= r.goal then U.Finish("goal") end
  end
end
I:On("IN_STOPPED", function(why)
  local r = run
  if busy or not r then return end
  if r.phase == "travel" then
    -- (led somewhere else on the way there: its end is not the route's - then on to the route again)
    if why == "new" then r.away = true
    elseif r.away then U.LeadToStart()
    elseif why == "arrived" then begin()
    else U.Finish("ended", true) end
  elseif r.phase == "run" and r.spots then
    -- (a camp isn't EyeKneed's own target: what ended was a side trip, to a vendor for example)
    if why ~= "new" and why ~= "route" then followSpots(r) end
  elseif r.phase == "run" and why ~= "route" then
    U.Finish(why == "new" and "replaced" or "ended")
  end
end)

-- U.Start(route, { { item, n }, ... }) - or the old U.Start(route, item, n); no goals = farm until you end it
function U.Start(route, goalItem, n)
  if route and route.dungeon then return U.ToDungeon(route) end
  if R.Finish then R.Finish(route) end
  if run then U.Finish("replaced", true) end
  local goals
  if type(goalItem) == "table" then
    goals = {}
    for _, g in ipairs(goalItem) do
      local it, k = g.item or g[1], g.n or g[2]
      if it and k and k > 0 then goals[#goals + 1] = { item = it, n = k } end
    end
  elseif goalItem and n and n > 0 then
    goals = { { item = goalItem, n = n } }
  end
  if goals and #goals == 0 then goals = nil end
  local total = 0
  for _, g in ipairs(goals or {}) do total = total + g.n end
  run = { route = route, phase = "travel", goals = goals, goalItem = goals and goals[1].item or route.item, goal = goals and total or nil,
    items = {}, junk = {}, money = 0, nodes = 0, kills = 0, seen = {}, lap = 0, visited = 0, idx = 1, first = 1, cantReach = {} }
  if not panel then buildPanel() end
  panel:Show()
  U.Paint()
  local here = D:PlayerPos()
  local _, d = R.Entry(route, here)
  if d and d <= START_R then begin() return end
  U.LeadToStart()
end
-- to the route's nearest stop: the guide picks flights, boats, your hearthstone
function U.LeadToStart()
  local r = run
  if not (r and r.phase == "travel") then return end
  local k = R.Entry(r.route, D:PlayerPos())
  r.to = R.Pt(r.route, k)
  r.near, r.trying, r.away = nil, 0, nil
  local c = { name = r.route.zone .. " route (" .. itemName(r.route.item) .. ")", pt = R.Pt(r.route, k), key = "route:" .. r.route.id }
  busy = true
  I:Go(c, "guide")
  busy = false
end
function U.Route() return run and run.route end
-- you stopped the creature route in EverArrow: the run ends
I:On("PLAYER_LOGIN", function()
  I.After(1.5, function()
    local EA = TK.EA and TK.EA()
    if not (EA and EA.RegisterCallback) then return end
    pcall(EA.RegisterCallback, EA, "STOPPED", function(t, why)
      local r = run
      if r and r.spots and why == "you" and type(t) == "table" and t.source == "EyeKneed" and t.data == "spots:" .. tostring(r.route.id) then
        U.Finish("ended")
      end
    end)
  end)
end)
function U.Index() return run and run.idx end
-- the route got its turns put in (worked out in the background): the stop you're on keeps its place
function U.Remapped(route, old, at)
  local r = run
  if not r or r.route ~= route then return end
  local function find(st)
    for k, s in ipairs(route.stops) do if s == st then return k end end
    return 1
  end
  if r.phase == "travel" then
    -- (still on your way to it: the stop you were being led to may be gone - one you can't walk to is left out once
    -- the loop is worked out, and the arrow stayed on it for good: user 2026-12-23 "Route is stuck here")
    for _, s in ipairs(route.stops) do
      if r.to and math.abs(s.x - r.to.x) < 0.5 and math.abs(s.y - r.to.y) < 0.5 then return end
    end
    U.LeadToStart()
    return
  end
  -- (the stop you're on by itself, not by its number: the list may have changed more than once since)
  local cur, first = r.at or old[r.idx], old[r.first]
  local chosen = r.chosen and r.chosen == cur
  local k = find(cur)
  if route.stops[k] ~= cur and cur then
    local bd
    for j, s in ipairs(route.stops) do
      local d = (s.x - cur.x) ^ 2 + (s.y - cur.y) ^ 2
      if not bd or d < bd then k, bd = j, d end
    end
  end
  if at and route.stops[at] then k = at end
  r.idx, r.first = k, find(first)
  if r.phase == "run" and not r.spots and aimStop then aimStop() end
  -- (`at` = the point an edit goes on with: still the one you picked when it stands where that one did)
  local st = route.stops[r.idx]
  r.chosen = chosen and st and (not at or (math.abs(st.x - cur.x) < 0.5 and math.abs(st.y - cur.y) < 0.5)) and st or nil
end
function U.Current() return run end
-- what the running route has to say on the button / search bar: its name, its number ("12 / 20"), how much is done (0-1), where it leads
function U.Brief()
  local r = run
  if not r then return end
  local name = itemName(r.goalItem or r.route.item)
  if r.goals and #r.goals > 1 then name = name .. " + " .. (#r.goals - 1) .. " more" end
  if r.phase == "travel" then return name .. " route", nil, nil, r.to or R.Pt(r.route, (R.Entry(r.route, D:PlayerPos()))) end
  local at, of
  if not r.spots and #r.route.stops > 0 then at, of = U.StopNo(r.route, r.idx) end
  if r.goal then
    local got = goalGot(r)
    return name .. (at and (", stop %d of %d"):format(at, of) or ""), ("%d / %d"):format(got, r.goal), math.min(1, got / r.goal)
  end
  if at then return name .. ", lap " .. (r.lap + 1), ("%d / %d"):format(at, of), (at - 1) / math.max(1, of) end
  return name, tostring(math.max(r.items[r.route.item] or 0, 0)), 1
end

-- ------------------------------------------------------------------ loot
local snap, windowSeen, lootOpen, lastLoot, lastMoney = {}, false, false, -10, nil
local function sourceOf(slot)
  if not GetLootSourceInfo then return nil end
  local ok, guid = pcall(GetLootSourceInfo, slot)
  if not ok or type(guid) ~= "string" or I.Secret(guid) then return nil end
  return guid
end
local function takeSnapshot()
  if windowSeen or not (run and run.phase == "run") then return end
  windowSeen = true
  wipe(snap)
  local okN, n = pcall(GetNumLootItems)
  for slot = 1, (okN and type(n) == "number" and n or 0) do
    local link = GetLootSlotLink and GetLootSlotLink(slot)
    local id = type(link) == "string" and not I.Secret(link) and tonumber(link:match("item:(%d+)"))
    local ok, _, _, qty, _, q = pcall(GetLootSlotInfo, slot)
    local guid = sourceOf(slot)
    local mob = guid == nil or not guid:find("^GameObject")
    if guid and not run.seen[guid] then
      run.seen[guid] = true
      if guid:find("^GameObject") then run.nodes = run.nodes + 1 else run.kills = run.kills + 1 end
    end
    if id then
      snap[slot] = { id = id, n = (ok and type(qty) == "number" and qty > 0) and qty or 1, q = (ok and type(q) == "number") and q or quality(id), mob = mob }
    end
  end
end
U.Snapshot = takeSnapshot
local function got(s)
  local r = run
  if not (r and r.phase == "run" and s) then return end
  if s.q == 0 and s.mob then
    local j = r.junk[s.id]
    if not j then j = { n = 0, each = sellPrice(s.id) }; r.junk[s.id] = j end
    j.n = j.n + s.n
  else
    r.items[s.id] = (r.items[s.id] or 0) + s.n
  end
  if r.goal and goalGot(r) >= r.goal then I.After(0.3, function() if run == r and r.phase == "run" then U.Finish("goal") end end) end
end
U.Got = got
I:On("LOOT_READY", function() lootOpen = true; takeSnapshot() end)
I:On("LOOT_OPENED", function() lootOpen = true; takeSnapshot() end)
I:On("LOOT_SLOT_CLEARED", function(slot) local s = snap[slot]; snap[slot] = nil; got(s) end)
I:On("LOOT_CLOSED", function() lootOpen, windowSeen, lastLoot = false, false, now(); wipe(snap) end)
I:On("PLAYER_MONEY", function()
  local m = GetMoney and GetMoney()
  if type(m) ~= "number" or I.Secret(m) then return end
  local d = lastMoney and (m - lastMoney) or 0
  lastMoney = m
  if run and run.phase == "run" and d > 0 and (lootOpen or now() - lastLoot < 1.5) then run.money = run.money + d end
end)
I:On("PLAYER_LOGIN", function() lastMoney = GetMoney and GetMoney() end)

-- ------------------------------------------------------------------ the end: the animated breakdown
function U.Finish(why, quiet)
  local r = run
  if not r then return end
  run = nil
  r.t1 = now()
  r.why = why
  if panel then panel:Hide() end
  if r.spots then
    local EA = TK.EA and TK.EA()
    if EA and EA.StopSpots then pcall(EA.StopSpots, EA, "EyeKneed") end
  end
  if why ~= "replaced" or not quiet then
    busy = true
    TK:Stop("route")
    busy = false
  end
  if R.DrawMap then R.DrawMap() end
  if not r.t0 then I:Print("Route cancelled."); I:Fire("IN_RUN_DONE", why == "replaced" and "replaced" or "cancelled", r) return end
  -- (kept: the last 20 runs)
  local total = totals(r)
  I.db.runs = I.db.runs or {}
  table.insert(I.db.runs, 1, { item = r.route.item, zone = r.route.zone, secs = math.floor(r.t1 - r.t0), gold = total,
    nodes = r.nodes, kills = r.kills, goal = r.goal, goalItem = r.goalItem, got = goalGot(r), goals = r.goals and goalsText(r),
    at = time and time() or 0 })
  for k = #I.db.runs, 21, -1 do I.db.runs[k] = nil end
  I:Print(("Route %s: %s, %s, %d gathered, %d looted."):format(why == "goal" and "complete" or "ended", clock(r.t1 - r.t0),
    I.Money(total), r.nodes, r.kills))
  if not quiet then U.Breakdown(r) end
  I:Fire("IN_RUN_DONE", why, r)
end

local done
local LINES = 14
local function buildDone()
  done = CreateFrame("Frame", "EyeKneedRunDone", UIParent)
  done:SetSize(380, 460)
  T.Panel(done, true)
  done:SetFrameStrata("DIALOG")
  T.Front(done)
  done:SetPoint("CENTER", 0, 40)
  done:EnableMouse(true)
  done:SetMovable(true)
  done:RegisterForDrag("LeftButton")
  done:SetScript("OnDragStart", done.StartMoving)
  done:SetScript("OnDragStop", done.StopMovingOrSizing)
  tinsert(UISpecialFrames, "EyeKneedRunDone")
  done.banner = T.Text(done, 20, T.c.gold)
  done.banner:SetPoint("TOP", 0, -16)
  done.sub = T.Text(done, 11, T.c.dim)
  done.sub:SetPoint("TOP", done.banner, "BOTTOM", 0, -4)
  done.rows = {}
  for i = 1, LINES do
    local l = CreateFrame("Frame", nil, done)
    l:SetSize(350, 26)
    l:SetPoint("TOPLEFT", 15, -64 - (i - 1) * 28)
    l.icon = l:CreateTexture(nil, "ARTWORK")
    l.icon:SetSize(20, 20)
    l.icon:SetPoint("LEFT")
    l.label = T.Text(l, 11, T.c.text)
    l.label:SetPoint("TOPLEFT", l.icon, "TOPRIGHT", 6, 1)
    l.value = T.Text(l, 13, T.c.gold)
    l.value:SetPoint("TOPRIGHT", 0, 1)
    l.value:SetJustifyH("RIGHT")
    -- (a long name ends where the number begins - T-0041)
    l.label:SetPoint("TOPRIGHT", l.value, "TOPLEFT", -8, -3)
    l.label:SetJustifyH("LEFT")
    l.label:SetWordWrap(false)
    l.bar = CreateFrame("Frame", nil, l)
    l.bar:SetSize(324, 5)
    l.bar:SetPoint("BOTTOMLEFT", l.icon, "BOTTOMRIGHT", 6, -1)
    l.bar.bg = l.bar:CreateTexture(nil, "BACKGROUND")
    l.bar.bg:SetAllPoints()
    l.bar.bg:SetColorTexture(1, 1, 1, 0.08)
    l.bar.fill = l.bar:CreateTexture(nil, "ARTWORK")
    l.bar.fill:SetPoint("TOPLEFT")
    l.bar.fill:SetPoint("BOTTOMLEFT")
    l.bar.fill:SetColorTexture(0.88, 0.69, 0.29, 0.95)
    l.bar.fill:SetWidth(1)
    l:SetAlpha(0)
    done.rows[i] = l
  end
  done.goal = T.Text(done, 14, T.c.text)
  done.again = T.Button(done, "Run it again", 110, 24)
  done.again:SetPoint("BOTTOMLEFT", 15, 12)
  done.again:SetScript("OnClick", function() done:Hide(); if done.route then U.Ask(done.route) end end)
  done.close = T.Button(done, "Close", 90, 24, true)
  done.close:SetPoint("BOTTOMRIGHT", -15, 12)
  done.close:SetScript("OnClick", function() done:Hide() end)
  done:Hide()
end
-- the lines, in the order they count up: { icon, label, value, fmt, bar (0-1), sound }
local function linesOf(r)
  local secs = math.floor(r.t1 - r.t0)
  local hrs = math.max(secs, 60) / 3600
  local total, junk = totals(r)
  local L = {}
  L[#L + 1] = { icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", label = "Time", value = secs, fmt = clock }
  if r.route.kind ~= "kill" then
    local item = r.route.item
    local g = goalOf(r, item)
    local n = math.max(r.items[item] or 0, g and oneGot(r, g) or 0)
    -- (herbs and ore on one route: all of it, as the route's window counts)
    local many = r.route.items and #r.route.items > 1
    if many then n = 0; for _, it in ipairs(r.route.items) do n = n + (r.items[it] or 0) end end
    L[#L + 1] = { icon = R.ItemIcon(item), label = (many and "Gathered" or itemName(item)) .. " an hour", value = math.floor(n / hrs + 0.5), fmt = tostring, sound = "tick" }
  else
    L[#L + 1] = { icon = "Interface\\Icons\\INV_Misc_Coin_02", label = "Gold an hour", value = math.floor(total / hrs), fmt = I.Money, sound = "coin", gold = true }
  end
  if not (r.spots or r.route.camp) then
    L[#L + 1] = { icon = "Interface\\Icons\\INV_Misc_Map_01", label = "Stops walked (" .. (r.lap) .. (r.lap == 1 and " lap" or " laps") .. ")",
      value = r.visited, fmt = tostring, bar = math.min(1, r.visited / math.max(1, R.RealStops(r.route))) }
  end
  if r.nodes > 0 then
    local k = r.route.kind
    L[#L + 1] = { icon = k == "herb" and "Interface\\Icons\\INV_Misc_Flower_02" or k == "mining" and "Interface\\Icons\\Trade_Mining" or R.ItemIcon(r.route.item),
      label = (k == "herb" and "Herbs picked" or k == "mining" and "Veins mined" or "Gathered") .. ("  (%.0f an hour)"):format(r.nodes / hrs), value = r.nodes, fmt = tostring }
  end
  if r.kills > 0 then
    L[#L + 1] = { icon = "Interface\\Icons\\Ability_Rogue_Eviscerate", label = ("Creatures looted  (%.0f an hour)"):format(r.kills / hrs),
      value = r.kills, fmt = tostring }
  end
  local list = {}
  for id, c in pairs(r.items) do list[#list + 1] = { id, c } end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  local top = list[1] and list[1][2] or 1
  local worth = 0
  for k, e in ipairs(list) do
    local pr = I.Prices and I.Prices.Get(e[1])
    if pr then worth = worth + pr.min * e[2] end
    if k <= 5 then
      L[#L + 1] = { icon = R.ItemIcon(e[1]), label = itemName(e[1]) .. ("  (%.0f an hour)"):format(e[2] / hrs), value = e[2],
        fmt = function(v) return "x" .. v end, bar = e[2] / top, sound = "tick" }
    end
  end
  if #list > 5 then L[#L + 1] = { label = "+ " .. (#list - 5) .. " more kinds of items", value = #list - 5, fmt = function() return " " end } end
  L[#L + 1] = { icon = "Interface\\Icons\\INV_Misc_Coin_01", label = "Gold" .. (junk > 0 and " (money + grey items)" or ""), value = total, fmt = I.Money, sound = "coin", gold = true }
  -- (on a line of its own: behind the label it ran into the amount - T-0041. Creature routes have it at the top)
  if r.route.kind ~= "kill" then
    L[#L + 1] = { icon = "Interface\\Icons\\INV_Misc_Coin_02", label = "Gold an hour", value = math.floor(total / hrs), fmt = I.Money, sound = "coin", gold = true }
  end
  if worth > 0 then
    L[#L + 1] = { icon = "Interface\\Icons\\INV_Misc_Coin_02", label = "Worth at the auction house (lowest prices)", value = worth,
      fmt = I.Money, sound = "coin", gold = true }
  end
  return L
end
U.LinesOf = linesOf
function U.Breakdown(r)
  if not done then buildDone() end
  done.route = r.route
  done.r = r
  local reached = r.goal and goalGot(r) >= r.goal
  done.banner:SetText(reached and "Route complete!" or "Route ended")
  done.sub:SetText((R.ItemsText and R.ItemsText(r.route) or itemName(r.route.item)) .. " - " .. r.route.zone)
  local L = linesOf(r)
  done.L = L
  for i, l in ipairs(done.rows) do
    local e = L[i]
    l:SetAlpha(0)
    l.e = e
    if e then
      l.icon:SetTexture(e.icon)
      l.icon:SetShown(e.icon ~= nil)
      l.label:SetText(e.label)
      l.value:SetText(e.fmt(0))
      l.bar:SetShown(e.bar ~= nil)
      l.bar.fill:SetWidth(1)
      l:Show()
    else
      l:Hide()
    end
  end
  local n = math.min(#L, LINES)
  done.goal:ClearAllPoints()
  done.goal:SetPoint("TOP", 0, -64 - n * 28 - 8)
  done.goal:SetText("")
  if r.goal then
    done.goal:SetText(#r.goals == 1 and ("Goal: %d / %d %s"):format(0, r.goal, itemName(r.goalItem)) or ("Goals: %d / %d"):format(0, r.goal))
  end
  done:SetHeight(64 + n * 28 + (r.goal and 40 or 10) + 46)
  done.banner:SetAlpha(0)
  done.t = 0
  done.gotGoal, done.played = goalGot(r), {}
  done:SetScript("OnUpdate", U.Animate)
  done:Show()
  snd(reached and "done" or "stop")
end
-- the animation: the banner pops in, then each line fades in and counts up (0.7 s, easing out) with its bar
-- filling; gold counts with coin sounds; the goal fills last and rings when it's reached
local START, GAP, COUNT = 0.45, 0.42, 0.7
local function ease(x) x = math.max(0, math.min(1, x)); return 1 - (1 - x) ^ 3 end
function U.Animate(self, el)
  self.t = self.t + el
  local t = self.t
  local b = ease(t / 0.35)
  self.banner:SetAlpha(b)
  if self.banner.SetScale then self.banner:SetScale(0.6 + 0.4 * b + 0.15 * math.sin(math.min(1, t / 0.35) * math.pi)) end
  local n = math.min(#self.L, LINES)
  for i = 1, n do
    local l = self.rows[i]
    local e = l.e
    local t0 = START + (i - 1) * GAP
    if t >= t0 then
      local p = ease((t - t0) / COUNT)
      l:SetAlpha(math.min(1, (t - t0) / 0.2))
      l.value:SetText(e.fmt(math.floor(e.value * p + 0.5)))
      if e.bar then l.bar.fill:SetWidth(math.max(1, 324 * e.bar * p)) end
      if not self.played[i] then
        self.played[i] = true
        snd(e.sound or "tick")
      end
      -- (coins keep clinking while gold counts)
      if e.gold and p < 1 then
        local k = "c" .. i .. ":" .. math.floor((t - t0) / 0.14)
        if not self.played[k] then self.played[k] = true; snd("coin") end
      end
    end
  end
  local r = self.r
  local tg = START + n * GAP + 0.2
  if r.goal and t >= tg then
    local p = ease((t - tg) / 0.9)
    local shown = math.floor(math.min(self.gotGoal, r.goal) * p + 0.5)
    local one = #r.goals == 1
    if not self.played.goal then
      self.goal:SetText(one and ("Goal: |cffe0b04a%d|r / %d %s"):format(shown, r.goal, itemName(r.goalItem)) or ("Goals: |cffe0b04a%d|r / %d"):format(shown, r.goal))
    end
    if p >= 1 and not self.played.goal then
      self.played.goal = true
      if self.gotGoal >= r.goal then
        self.goal:SetText(one and ("|cff4fd1c5Goal reached!|r  %d / %d %s"):format(self.gotGoal, r.goal, itemName(r.goalItem)) or
          ("|cff4fd1c5Goals reached!|r  " .. goalsText(r)))
        snd("goal")
      else
        if not one then self.goal:SetText("Goals: " .. goalsText(r)) end
      end
    end
  end
  if t > tg + 1.5 then self:SetScript("OnUpdate", nil) end
end

-- ------------------------------------------------------------------ over a /reload (user 2026-12-24: "reload is clearing routes in progress")
-- What is under way - the farming route with all it counted, the farm list's plan, the place you are being led to - is kept with the
-- character when the interface goes away (/reload, logging out) and taken up again where it was. The route is kept as it is, with its stops:
-- worked out anew it could be another loop.
local SKIP = { pts = true, allPts = true }        -- (the single spots each stop stands for: only for working a loop out)
local function plain(v, deep)
  local t = type(v)
  if t == "number" then return v == v and v ~= math.huge and v ~= -math.huge and v or nil end
  if t == "string" or t == "boolean" then return v end
  if t ~= "table" or deep > 6 then return nil end
  local out = {}
  for k, x in pairs(v) do
    if (type(k) == "number" or type(k) == "string") and not SKIP[k] then out[k] = plain(x, deep + 1) end
  end
  return out
end
function U.PackRoute(route)
  local out = plain(route, 0)
  -- (its loop was still being worked out: done again from the start)
  if R.Finishing(route) or R.Refining(route) then out.round = nil end
  return out
end
function U.GoodRoute(r)
  if not (type(r) == "table" and type(r.stops) == "table" and #r.stops > 0 and type(r.inst) == "number" and r.item and r.id and type(r.zone) == "string"
    and type(r.keys) == "table") then return false end
  for _, st in ipairs(r.stops) do if type(st) ~= "table" or type(st.x) ~= "number" or type(st.y) ~= "number" then return false end end
  return true
end
local function save()
  if not I.char or not I.db or U.waiting then return end          -- (what was kept isn't taken up yet: it stays as it is)
  local out = { at = time and time() or 0 }
  local r = run
  if r then
    local k = { route = U.PackRoute(r.route), phase = r.phase, items = plain(r.items, 0), junk = plain(r.junk, 0), money = r.money, nodes = r.nodes, kills = r.kills,
      lap = r.lap, back = r.back, chosen = r.chosen and r.chosen == r.route.stops[r.idx] or nil, visited = r.visited, idx = r.idx, first = r.first, secs = r.t0 and now() - r.t0 or nil, goals = plain(r.goals, 0), goal = r.goal, goalItem = r.goalItem, cant = {} }
    for i, st in ipairs(r.route.stops) do if r.cantReach[st] then k.cant[#k.cant + 1] = i end end
    out.run = k
  end
  -- (led to a place, also beside a route; the route's own way there comes back with the route)
  local a = TK:Current()
  if a and a.pt and not a.stay and not (r and a.key == "route:" .. r.route.id) then out.go = { pt = plain(a.pt, 0), name = a.label, key = a.key, icon = plain(a.icon, 0), npcName = a.npcName, mode = a.mode }
  end
  out.farm = I.Farm and I.Farm.Pack and I.Farm.Pack(r) or nil
  I.char.trip = (out.run or out.go or out.farm) and out or nil
end
U.Save = save
I:On("PLAYER_LOGOUT", function() if I.Editor then pcall(I.Editor.Suspend) end; local ok = pcall(save); if not ok and I.char then I.char.trip = nil end end)

local function restoreRun(k)
  if not U.GoodRoute(k.route) then return false end
  local route = k.route
  local n = #route.stops
  local function at(i) i = tonumber(i) or 1; return i >= 1 and i <= n and i or 1 end
  local r = { route = route, phase = k.phase == "run" and "run" or "travel", items = k.items or {}, junk = k.junk or {}, money = k.money or 0, nodes = k.nodes or 0,
    kills = k.kills or 0, seen = {}, lap = k.lap or 0, back = k.back, visited = k.visited or 0, idx = at(k.idx), first = at(k.first), cantReach = {},
    goals = type(k.goals) == "table" and #k.goals > 0 and k.goals or nil, goalItem = k.goalItem or route.item }
  r.goal = r.goals and k.goal or nil
  for _, i in ipairs(k.cant or {}) do if route.stops[i] then r.cantReach[route.stops[i]] = true end end
  -- (the time away doesn't count)
  if r.phase == "run" then r.t0 = now() - (tonumber(k.secs) or 0) end
  run = r
  if not panel then buildPanel() end
  panel:Show()
  if r.phase == "travel" then
    local _, d = R.Entry(route, D:PlayerPos())
    if d and d <= START_R then begin() else U.LeadToStart() end
  else
    r.at = route.stops[r.idx]
    r.chosen = k.chosen and r.at or nil
    followSpots(r)
    if not r.spots then aimStop() end
    I:Print(("Your route goes on: |cffe0b04a%s|r, %s so far.%s"):format(route.zone, clock(elapsed(r)), r.goal and (" Goal: " .. goalsText(r) .. ".") or ""))
  end
  if R.Finish then R.Finish(route) end
  U.Paint()
  return true
end
local GO_FOR = 2 * 3600                            -- (a place you were on your way to longer ago than that: no longer)
function U.Restore()
  U.waiting = nil
  local t = I.char and I.char.trip
  if type(t) ~= "table" then return end
  I.char.trip = nil
  if run or TK:Current() then return end           -- (you were quicker: something new is under way)
  D:Load()
  if type(t.run) == "table" then
    local ok, res = pcall(restoreRun, t.run)
    if not ok then I:Debug("route not taken up again: " .. tostring(res)); U.err = res; run = nil; if panel then panel:Hide() end end
  end
  if type(t.go) == "table" and type(t.go.pt) == "table" and type(t.go.pt.x) == "number" and t.go.name and (time and time() or 0) - (t.at or 0) < GO_FOR then
    pcall(I.Go, I, t.go, t.go.mode, true)
  end
  if type(t.farm) == "table" and I.Farm and I.Farm.Unpack then pcall(I.Farm.Unpack, t.farm, run) end
end
-- (EverArrow is ready and you are in the world: a moment after the loading screen)
I:On("IN_READY", function()
  if U.waiting or not (I.char and I.char.trip) then return end
  U.waiting = true
  I.After(2.5, function() if U.waiting then U.Restore() end end)
end)

I:Command("route", "the route you're running: /eyekneed route end", function(rest)
  if (rest or ""):lower():find("end") then if run then U.Finish("ended") else I:Print("No route running.") end
  elseif run then I:Print(("Running %s - %s, %s so far."):format(itemName(run.route.item), run.route.zone, clock(elapsed(run))))
  else I:Print("No route running. Look an item up and press Start on its Farm row.") end
end)
