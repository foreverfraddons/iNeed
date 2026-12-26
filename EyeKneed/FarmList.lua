-- EyeKneed farm list (user 2026-12-13): "Allow building of lists to farm and setup a route to do so in the most
-- efficent order and most level appropriate way, but also offer them a where option with all available options and
-- their levels."
-- A list of things to farm, each with how many you want (from the materials window's farm icon, a "Farm: X" row's
-- right-click, or /eyekneed farm <item>). "Plan the route" works out the legs:
--   * each thing's routes that you can do (profession / skill), how much they give per yard walked, and how well the
--     place fits your level (creatures well above you count against it far more than below);
--   * the zone that covers the most of the list well is taken first; herbs and ores there are gathered on ONE route
--     ("Also gather"), creature camps there follow it;
--   * the legs are ordered nearest-next from where you are (another continent counts as far).
-- Start runs the first leg with a goal per thing; reaching them starts the next leg. "Where" on a row shows every
-- route for it with its zone, levels and skill (the routes window).
-- Saved in EyeKneedChar.set.farm = { { item, want }, ... } (each character its own, r73).
local I = EyeKneed
local T = I.T
local D = I.Data
local F = {}
I.Farm = F

local function R() return I.Routes end
local function db() I.db.farm = I.db.farm or {}; return I.db.farm end
local function itemName(id) return I.Catalog and I.Catalog.ItemName and I.Catalog.ItemName(id) or tostring(id) end
local function bagCount(id)
  local f = C_Item and C_Item.GetItemCount or GetItemCount
  local ok, n = pcall(f, id, true)
  return ok and type(n) == "number" and n or 0
end
-- (the list changed: a plan you're running goes on with its leg, the rest is planned again when that is done)
local function dropPlan() local p = F.plan; if p and p.running then p.stale = true else F.plan = nil end end
local function changed() if F.win and F.win:IsShown() then F.win:Paint() end; I:Fire("IN_FARM_CHANGED") end

-- the icon for farming it: a pick for ore, a flower for herbs, a pelt for skins, a rod for fish, a sword for creatures
function F.KindIcon(item)
  local ok, s = pcall(R().Sources, item, true)
  local k = ok and s and s.kind
  return k == "mining" and "Interface\\Icons\\Trade_Mining" or k == "herb" and "Interface\\Icons\\INV_Misc_Flower_02"
    or k == "skin" and "Interface\\Icons\\Ability_Hunter_Beastcall" or k == "fish" and "Interface\\Icons\\Trade_Fishing"
    or k == "clam" and "Interface\\Icons\\INV_Misc_Shell_03" or k == "pickup" and "Interface\\Icons\\INV_Misc_Bag_10"
    or "Interface\\Icons\\Ability_DualWield"
end
function F.CanFarm(item) local ok, v = pcall(R().Has, item); return ok and v end

-- ------------------------------------------------------------------ the list
function F.List() return db() end
function F.Find(item) for i, e in ipairs(db()) do if e.item == item then return e, i end end end
function F.Add(item, want)
  if not item then return end
  want = math.max(0, want or 20)
  local e = F.Find(item)
  if e then e.want = (e.want == 0 or want == 0) and 0 or math.max(e.want, want) else db()[#db() + 1] = { item = item, want = want } end
  dropPlan()
  changed()
  local w = (F.Find(item)).want
  I:Print(("Farm list: |cffe0b04a%s|r %s."):format(itemName(item), w == 0 and "(no goal - as many as you like)" or ("x" .. w)))
end
function F.Remove(item) local _, i = F.Find(item); if i then table.remove(db(), i); dropPlan(); changed() end end
function F.SetWant(item, n) local e = F.Find(item); if e then e.want = math.max(0, n); dropPlan(); changed() end end
function F.Clear() wipe(db()); dropPlan(); changed() end
-- still to get (what's in your bags counts)
-- (want 0 = no goal: farm it until you end the route yourself - T-0018)
function F.NoGoal(e) return e.want == 0 end
function F.Missing(e) if e.want == 0 then return math.huge end return math.max(0, e.want - bagCount(e.item)) end

-- ------------------------------------------------------------------ planning
-- { legs = { { route, goals = { {item, n} }, area, zone, levels }, ... }, cant = { { item, why } } }
function F.Plan()
  local Rt = R()
  local here = D:PlayerPos()
  local lvl = (I.player and I.player.level) or (UnitLevel and UnitLevel("player")) or 1
  local want, cant = {}, {}
  local byItem = {}                 -- item -> { area -> best route there }
  for _, e in ipairs(db()) do
    local n = F.Missing(e)
    if n > 0 then
      local ok, list = pcall(Rt.Build, e.item)
      list = ok and list or {}
      local areas, top, why = {}, 0, nil
      local dungeons = {}
      for _, r in ipairs(list) do
        local can, w = Rt.Need(r)
        if r.dungeon then
          -- (no loop to plan: listed, Where leads to the entrance; a dungeon once, whichever door - r68)
          dungeons.seen = dungeons.seen or {}
          local dn = r.dungeon or r.zoneName
          if not dungeons.seen[dn] then dungeons.seen[dn] = true; dungeons[#dungeons + 1] = r.door and r.zoneName:gsub(" %- " .. r.door:gsub("%p", "%%%0") .. "$", "") or r.zoneName end
        elseif can then
          local fit = 1 / (1 + Rt.LevelMiss(r, lvl))
          local v = (r.score or 0) * fit
          if not areas[r.area] or v > areas[r.area].v then areas[r.area] = { route = r, v = v } end
          if v > top then top = v end
        else
          why = why or w
        end
      end
      if top > 0 then
        for _, a in pairs(areas) do a.rel = a.v / top end
        byItem[e.item] = areas
        want[#want + 1] = { item = e.item, n = n }
      else
        cant[#cant + 1] = { item = e.item, why = (#dungeons > 0 and ("only inside " .. table.concat(dungeons, ", ", 1, math.min(3, #dungeons)) .. " - Where takes you there"))
          or (#list == 0) and "no farming spots known" or why or "nothing you can do yet" }
      end
    end
  end
  -- zones that cover the most of the list (each thing counted by how good that zone is for it), best first
  local left = {}
  for _, w in ipairs(want) do left[w.item] = w end
  local legs = {}
  while next(left) do
    local score = {}
    for item in pairs(left) do
      for area, a in pairs(byItem[item]) do
        if a.rel >= 0.35 then score[area] = (score[area] or 0) + a.rel end
      end
    end
    -- (how far it is counts: the same yield next door beats one a continent away)
    local bestA, bs = nil, 0
    for area, sc in pairs(score) do
      local d
      for item in pairs(left) do
        local a = byItem[item][area]
        if a then local _, dd = Rt.Entry(a.route, here); d = dd or 20000; break end
      end
      local v = sc / (1 + (d or 20000) / 2500)
      if v > bs then bestA, bs = area, v end
    end
    if not bestA then break end
    local gather, kill = {}, {}
    for item, w in pairs(left) do
      local a = byItem[item][bestA]
      if a and a.rel >= 0.35 then
        if Rt.GATHER_KINDS[a.route.kind] or a.route.kind == "mixed" then gather[#gather + 1] = { w = w, a = a }
        else kill[#kill + 1] = { w = w, a = a } end
      end
    end
    table.sort(gather, function(x, y) return x.a.rel > y.a.rel end)
    if #gather > 0 then
      -- (herbs and ores in one zone: one route through all their nodes)
      local main = gather[1]
      local route = main.a.route
      if #gather > 1 then
        local extra = {}
        for k = 2, #gather do extra[#extra + 1] = gather[k].w.item end
        local ok, list = pcall(Rt.Build, main.w.item, extra)
        local r2 = ok and list and Rt.Nearest(list, route)
        if r2 then route = r2 end
      end
      local goals = {}
      for _, g in ipairs(gather) do goals[#goals + 1] = { g.w.item, g.w.n }; left[g.w.item] = nil end
      legs[#legs + 1] = { route = route, goals = goals }
    end
    for _, k in ipairs(kill) do
      legs[#legs + 1] = { route = k.a.route, goals = { { k.w.item, k.w.n } } }
      left[k.w.item] = nil
    end
  end
  for item, w in pairs(left) do cant[#cant + 1] = { item = item, why = "no route fits it" } end
  -- nearest-next from where you are (another continent: far)
  local ordered, pos = {}, here
  while #legs > 0 do
    local bi, bd = 1, nil
    for k, l in ipairs(legs) do
      local _, d = Rt.Entry(l.route, pos)
      d = d or 1e6
      if not bd or d < bd then bi, bd = k, d end
    end
    local l = table.remove(legs, bi)
    ordered[#ordered + 1] = l
    pos = Rt.Pt(l.route, 1)
  end
  F.plan = { legs = ordered, cant = cant, at = 1 }
  return F.plan
end

-- ------------------------------------------------------------------ running the plan
function F.StartLeg(k)
  local p = F.plan
  if not p then return end
  -- (nothing left to go for: what was still missing you have by now)
  if not p.legs[k] then
    p.running, p.next = false, nil
    F.plan = nil
    I:Print("Farm list: you have everything on it that can be farmed.")
    return
  end
  p.at = k
  p.running, p.next = true, nil
  local leg = p.legs[k]
  -- (what you still need now - you may have picked some up on the way)
  local goals = {}
  for _, g in ipairs(leg.goals) do
    local e = F.Find(g[1])
    local n = e and F.Missing(e) or g[2]
    if n > 0 then goals[#goals + 1] = { g[1], n } end
  end
  if #goals == 0 then return F.StartLeg(k + 1) end
  -- (anything on this leg with no goal: the leg runs until you end it)
  local endless = false
  for _, g in ipairs(goals) do if g[2] == math.huge then endless = true end end
  I:Print(("Farm list: leg %d / %d - %s%s."):format(k, #p.legs, leg.route.zone, endless and " (no goal - end it when you like)" or ""))
  I.Run.Start(leg.route, (not endless) and goals or nil)
end
function F.Start()
  local p = F.plan
  if not p or #p.legs == 0 or p.stale then p = F.Plan() end
  if #p.legs == 0 then
    F.plan = nil
    I:Print(#p.cant > 0 and "Nothing on the farm list you can farm yet." or #db() == 0 and "The farm list is empty." or "You have everything on the farm list already.")
    return
  end
  if F.win then F.win:Hide() end
  F.StartLeg(1)
end
-- a leg's goals reached: the next leg; ended by you: the plan stops (Start picks it up again)
I:On("IN_RUN_DONE", function(why, r)
  local p = F.plan
  if not (p and p.running) or why == "replaced" then return end
  -- (another route, started by hand while the plan waits: not the plan's leg)
  if r and p.legs[p.at] and r.route ~= p.legs[p.at].route then return end
  if why == "goal" and p.stale then
    p = F.Plan()
    if #p.legs > 0 then
      p.running, p.next, p.at = true, true, 0
      I:Print("Farm list: planned again - next leg in a few seconds: " .. p.legs[1].route.zone .. ".")
      I.After(5, function() if F.plan == p and p.next and not I.Run.Current() then F.StartLeg(1) end end)
      return
    end
  end
  if why == "goal" and p.legs[p.at + 1] then
    p.next = true
    I:Print("Farm list: next leg in a few seconds - " .. p.legs[p.at + 1].route.zone .. ".")
    I.After(5, function() if F.plan == p and p.running and p.next and not I.Run.Current() then F.StartLeg(p.at + 1) end end)
  else
    p.running = false
    if why == "goal" then
      I:Print(#(p.cant or {}) > 0 and ("Farm list: done, except %s (can't be farmed yet)."):format(itemName(p.cant[1].item) .. (#p.cant > 1 and (" and " .. (#p.cant - 1) .. " more") or ""))
        or "Farm list: done - everything on it is farmed.")
      F.plan = nil
    elseif p.stale then F.plan = nil end
  end
end)

-- the plan you are running, kept over a /reload with the route itself (Run.lua); -1 = no goal (SavedVariables can't hold "endless")
function F.Pack(run)
  local p = F.plan
  if not (p and p.running and p.legs[p.at]) then return nil end
  -- on: its leg is the route being run; next: a leg is done, the next one about to start; neither: you went off to do something else
  local on = run ~= nil and run.route == p.legs[p.at].route
  local out = { at = p.at, legs = {}, on = on, next = not on and p.next or nil, stale = p.stale or nil }
  for k, l in ipairs(p.legs) do
    local goals = {}
    for i, g in ipairs(l.goals) do goals[i] = { g[1], g[2] == math.huge and -1 or g[2] } end
    -- (the leg you are on is kept as the route)
    out.legs[k] = { goals = goals, route = not (on and k == p.at) and I.Run.PackRoute(l.route) or nil }
  end
  return out
end
function F.Unpack(t, run)
  if type(t.legs) ~= "table" or not t.legs[t.at or 0] or F.plan then return end
  -- (its route couldn't be taken up: the plan can't go on by itself)
  if t.on and not run then return end
  local legs = {}
  for k, l in ipairs(t.legs) do
    local route = t.on and k == t.at and run.route or l.route
    if not I.Run.GoodRoute(route) or type(l.goals) ~= "table" then return end
    for _, g in ipairs(l.goals) do if g[2] == -1 then g[2] = math.huge end end
    legs[k] = { route = route, goals = l.goals }
  end
  F.plan = { legs = legs, cant = {}, at = t.at, running = t.on or false, stale = t.stale or nil }
  if t.next and not run and not I.Track:Current() and legs[t.at + 1] then F.StartLeg(t.at + 1) end
end

-- ------------------------------------------------------------------ the window
local ROWS = 8
local W = 420
local function build()
  local win = CreateFrame("Frame", "EyeKneedFarm", UIParent)
  F.win = win
  win:SetSize(W, 120)
  T.Panel(win, true)
  win:SetFrameStrata("DIALOG")
  T.Front(win)
  win:SetPoint("CENTER", 200, 40)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "EyeKneedFarm")
  win.title = T.Text(win, 14, T.c.gold)
  win.title:SetPoint("TOPLEFT", 12, -10)
  win.title:SetText("Farm list")
  win.sub = T.Text(win, 10, T.c.dim)
  win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -2)
  win.sub:SetPoint("RIGHT", win, "RIGHT", -34, 0)
  win.sub:SetJustifyH("LEFT")
  win.sub:SetText("How many of each; Where shows every place for it with its levels.")
  win.close = T.Button(win, "x", 20, 20)
  win.close:SetPoint("TOPRIGHT", -8, -8)
  win.close:SetScript("OnClick", function() win:Hide() end)
  win.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, win)
    r:SetSize(W - 20, 26)
    r:SetPoint("TOPLEFT", 10, -46 - (i - 1) * 28)
    r.bg = T.RFill(r, "bg2")
    T.Border(r, T.c.line)
    r:EnableMouse(true)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 4, 0)
    r.name = T.Text(r, 11, T.c.text)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -218, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.x = T.Button(r, "x", 20, 18)
    r.x:SetPoint("RIGHT", -3, 0)
    r.x.tip = "Take it off the list."
    r.x:SetScript("OnClick", function() if r.item then F.Remove(r.item) end end)
    r.where = T.Button(r, "Where", 50, 18)
    r.where:SetPoint("RIGHT", r.x, "LEFT", -4, 0)
    r.where.tip = "Every place to farm it: zone, levels, skill, how far."
    r.where:SetScript("OnClick", function() if r.item then R().ShowList(r.item) end end)
    r.plus = T.Button(r, "+", 20, 18)
    r.plus:SetPoint("RIGHT", r.where, "LEFT", -6, 0)
    r.num = T.Text(r, 11, T.c.gold)
    r.num:SetWidth(74)
    r.num:SetJustifyH("CENTER")
    r.num:SetPoint("RIGHT", r.plus, "LEFT", -1, 0)
    r.minus = T.Button(r, "-", 20, 18)
    r.minus:SetPoint("RIGHT", r.num, "LEFT", -1, 0)
    r.minus.tip, r.plus.tip = "5 fewer (Shift: 20) - down to 0 = no goal", "5 more (Shift: 20)"
    local function step(sign)
      local e = r.item and F.Find(r.item)
      if not e then return end
      local by = IsShiftKeyDown and IsShiftKeyDown() and 20 or 5
      -- (down to 0 = no goal; from 0 up starts at 5 / 20)
      F.SetWant(r.item, math.max(0, e.want + sign * by))
    end
    r.minus:SetScript("OnClick", function() step(-1) end)
    r.plus:SetScript("OnClick", function() step(1) end)
    r:SetScript("OnEnter", function(s)
      if not s.item then return end
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      if GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, s.item) else GameTooltip:AddLine(itemName(s.item)) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.rows[i] = r
  end
  win.plan = T.Text(win, 10, T.c.text)
  win.plan:SetJustifyH("LEFT")
  win.plan:SetJustifyV("TOP")
  win.plan:SetPoint("RIGHT", win, "RIGHT", -12, 0)
  win.planBtn = T.Button(win, "Plan the route", 110, 22)
  win.planBtn.tip = "Work out where to farm each, in what order: zones that fit your level and give the most, herbs and ores on one route."
  win.planBtn:SetScript("OnClick", function()
    if F.plan and F.plan.running then F.plan.stale = true; I:Print("The rest is planned again when the leg you're on is done.") else F.Plan() end
    win:Paint()
  end)
  -- (more than fit: the wheel)
  win:EnableMouseWheel(true)
  win.offset = 0
  win:SetScript("OnMouseWheel", function(s, d) s.offset = math.max(0, math.min(#db() - ROWS, s.offset - d)); s:Paint() end)
  win.start = T.Button(win, "Start", 90, 22, true)
  win.start.tip = "Run the first leg; reaching its goals starts the next."
  win.start:SetScript("OnClick", function() F.Start() end)
  win.clear = T.Button(win, "Clear", 60, 22)
  win.clear:SetScript("OnClick", function() F.Clear() end)
  function win:Paint()
    local list = db()
    local shown = 0
    self.offset = math.max(0, math.min(#list - ROWS, self.offset or 0))
    for i, r in ipairs(self.rows) do
      local e = list[self.offset + i]
      r.item = e and e.item
      if e then
        shown = i
        local have = bagCount(e.item)
        r.icon:SetTexture(R().ItemIcon(e.item))      -- (the item's own icon - T-0016)
        r.name:SetText(itemName(e.item))
        if e.want == 0 then r.num:SetText(("|cffe0b04a%d|r/no goal"):format(have))
        else r.num:SetText(("|cff%s%d|r/%d"):format(have >= e.want and "4fd1c5" or "e0b04a", have, e.want)) end
        r:Show()
      else
        r:Hide()
      end
    end
    local y = -46 - math.max(1, shown) * 28 - 6
    if shown == 0 then
      self.sub:SetText("Empty. Add things from the materials window (the farm icon) or a Farm row's right-click.")
    else
      self.sub:SetText(#list > ROWS and ("%d-%d of %d - scroll for more"):format(self.offset + 1, self.offset + shown, #list) or "How many of each; Where shows every place for it with its levels.")
    end
    -- the plan, when worked out
    local t = {}
    local p = F.plan
    if p then
      for k, l in ipairs(p.legs) do
        local names = {}
        for _, g in ipairs(l.goals) do names[#names + 1] = (g[2] == math.huge and "all you can of" or g[2]) .. " " .. itemName(g[1]) end
        local lt = R().LevelText(l.route)
        local _, d = R().Entry(l.route, D:PlayerPos())
        t[#t + 1] = ("%s%d. |cffe0b04a%s|r%s - %s  |cff9a9a9a(%d stops, %s%s)|r"):format(p.running and p.at == k and "> " or "", k, l.route.zone,
          lt and ("  " .. lt) or "", table.concat(names, ", "), R().RealStops(l.route),
          l.route.camp and (I.Yards(math.max(l.route.span or 0, 40)) .. " across") or (I.Yards(l.route.len) .. " loop"),
          d and (", " .. I.Yards(d) .. " away") or "")
      end
      for _, c in ipairs(p.cant) do t[#t + 1] = ("|cffe05a4a%s: %s|r"):format(itemName(c.item), c.why) end
      if #t == 0 then t[1] = "Nothing left to farm - you have it all." end
    end
    self.plan:ClearAllPoints()
    self.plan:SetPoint("TOPLEFT", 12, y)
    self.plan:SetPoint("RIGHT", self, "RIGHT", -12, 0)
    self.plan:SetText(table.concat(t, "\n"))
    local ph = #t > 0 and (math.max(#t * 14, self.plan:GetStringHeight() or 0) + 6) or 0
    self.plan:SetShown(#t > 0)
    self.planBtn:ClearAllPoints(); self.planBtn:SetPoint("BOTTOMLEFT", 10, 10)
    self.clear:ClearAllPoints(); self.clear:SetPoint("LEFT", self.planBtn, "RIGHT", 6, 0)
    self.start:ClearAllPoints(); self.start:SetPoint("BOTTOMRIGHT", -10, 10)
    self.start:SetEnabled(shown > 0)
    self:SetHeight(-y + ph + 42)
  end
  win:Hide()
  return win
end
function F.Open() if not F.win then build() end; F.win:Paint(); F.win:Show() end
function F.Toggle() if F.win and F.win:IsShown() then F.win:Hide() else F.Open() end end
I:On("BAG_UPDATE_DELAYED", function() if F.win and F.win:IsShown() then F.win:Paint() end end)

I:Command("farm", "the farm list: /eyekneed farm [item] (adds it)", function(rest)
  rest = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if rest ~= "" then
    local id = tonumber(rest) or tonumber(rest:match("item:(%d+)") or "")
      or (GetItemInfoInstant and select(1, GetItemInfoInstant(rest)))
    if id then F.Add(id, 20) else I:Print("Give an item id or shift-click the item in.") return end
  end
  F.Open()
end)
