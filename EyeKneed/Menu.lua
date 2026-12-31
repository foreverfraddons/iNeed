-- EyeKneed button and its drop-down.
-- The button: left-click opens the list, right-click the options, drag moves it.
-- Search bar mode (user 2026-12-25: "just the search bar with the icon shrunk down beside it"): the box and the
-- star on their own bar, the small icon beside them; typing drops the finds out of the bar, the icon and the star
-- open the list as ever. Up / Down pick a row, Enter goes there. Moved by its icon or any part of it, resized by the grip in its corner.
-- The list: a search box on top, then the quick ones (repairs, food and water, innkeeper, flight
-- master, stable master, your class trainer) - or what the search finds. Every row shows the nearest
-- one and has two buttons: "Waypoint" (straight there) and "Guide me" (flights, boats, hearthstone) - EverArrow leads.
-- Click a row itself: a trainer's lessons, a vendor's goods, a flight master's flights (window in
-- Teach.lua); right-click: the same plus the other choices nearby.
local I = EyeKneed
local T, D = I.T, I.Data
local C, TK = I.Catalog, I.Track
local M = {}
I.Menu = M

local btn, menu, opts
local bar                       -- the search bar (EyeKneedBar)
local onBar = false             -- the open list hangs on the bar and uses the bar's search box
-- the bar's height and the narrowest it gets at size 100% (all of "I need...  (type to search)" can be read), and the
-- smallest size (user 2026-12-25: "If I go to small the bar disappears" - at 60% it was a 114 x 20 speck)
local BAR_H, BAR_MIN, BAR_LOW = 34, 260, 0.8
-- set while EyeKneed's block stands on an EllesmereUI data bar and the search box is laid over it (user 2026-12-30: "Searchbar mode
-- built into the bar"; Broker.lua finds the block): { content, button = the block's frames, box = the search box is there too }.
-- Nothing of EyeKneed's own is on the screen then, neither the button nor the bar.
local docked
local function barSet() return I.db.bar.on and true or false end      -- (what the settings say, for when it's on the screen)
local function barOn() if docked then return docked.box and true or false end return barSet() end
-- what stands on the screen: the button, or the bar in its place
local function anchor() if docked and not docked.box then return docked.content end if barOn() then return bar end return btn end
-- the list's own spot (layout mode): one for the button, one for the bar, one for the data bar
local function spots() return docked and I.db.dock or barSet() and I.db.bar or I.db.look or {} end
local function listSpot() return spots().menuAt end
local function setListSpot(v) spots().menuAt = v end
M.ListSpot, M.SetListSpot, M.BarOn = listSpot, setListSpot, barOn
function M.Docked() return docked end
-- the list's measures: the roomy one, or the compact one (settings) - slim rows, one line each
local MAXROWS = 12
local ROWS, ROW_H, W = 7, 50, 340
local function look() return I.db.look or {} end
local function measures()
  if look().compact then ROWS, ROW_H, W = 11, 26, 300 else ROWS, ROW_H, W = 7, 50, 340 end
end
local rows = {}
local view = { mode = "root", list = {}, offset = 0, query = nil }
local candCache = {}            -- query id -> { list, at }

-- ------------------------------------------------------------------ data for the rows
-- typing and looking at the list never loads the full database (D:Full); errors come out as ever
local function lightly(fn, ...)
  local was = D.light
  D.light = true
  local ok, a = pcall(fn, ...)
  D.light = was
  if not ok then error(a, 0) end
  return a
end
local function cands(qr)
  local now = GetTime and GetTime() or 0
  local e = candCache[qr.id]
  if e and now - e.at < 4 then return e.list end
  local here = D:PlayerPos()
  local ok, list = pcall(lightly, qr.find, here)
  if not ok then I:Debug(list); list = {} end
  candCache[qr.id] = { list = list, at = now }
  return list
end
-- (lazy: how long it takes to a far place isn't worked out here - up to 0.1 s each; c.eta = nil until it is, see fill)
local function where(c, noZone, lazy)
  -- (a recipe / a cooldown: nowhere to go - what it is and its note)
  if not c.pt then return (c.sub or "") .. (c.note and ("  -  " .. c.note) or "") end
  local parts = {}
  local z = not noZone and D:ZoneName(c.pt)
  if z then parts[#parts + 1] = z end
  if c.far then
    if c.eta == nil and not lazy then
      local here = D:PlayerPos()
      c.eta = here and I.Travel:Estimate(here, c.pt) or false
    end
    if c.eta ~= nil then parts[#parts + 1] = c.eta and ("about " .. I.Time(c.eta) .. " away") or "far away" end
  elseif c.dist then
    parts[#parts + 1] = I.Yards(c.dist)
  end
  local s = table.concat(parts, "  -  ")
  if #c.tags > 0 then s = s .. "  |cff" .. T.HEX.dim .. "(" .. table.concat(c.tags, ", ") .. ")|r" end
  return s
end
-- (just the name: what he is, is the row's own title - and in the tooltip)
local function who(c) return c.name end

local function rebuild()
  local list = {}
  local text = menu and menu.search:GetText() or ""
  view.quick = false
  if view.mode == "cands" and view.query then
    for _, c in ipairs(cands(view.query)) do
      list[#list + 1] = { title = who(c), l1 = where(c, nil, true), icon = view.query.icon, cand = c }
    end
  elseif view.mode == "favs" and I.Shop then
    for _, qr in ipairs(I.Shop.FavQueries()) do list[#list + 1] = { title = qr.label, icon = qr.icon, query = qr } end
  else
    local qs
    view.quick = text:gsub("%s", "") == ""      -- (the quick list: its rows can be dragged into your own order)
    if not view.quick then qs = C:Search(text, 30) else qs = C:Quick() end
    for _, qr in ipairs(qs) do list[#list + 1] = { title = qr.label, icon = qr.icon, query = qr } end
  end
  local was = view.sel and view.list[view.sel]
  view.list = list
  view.offset = math.max(0, math.min(view.offset, math.max(0, #list - ROWS)))
  -- the row picked with the arrow keys (what Enter takes): another list starts at its first find, the quick list,
  -- the favourites and the other choices with none
  local same = view.keyMode == view.mode and view.keyQuery == view.query and view.keyText == text
  view.keyMode, view.keyQuery, view.keyText = view.mode, view.query, text
  if not same then view.sel = view.mode == "root" and not view.quick and 1 or nil end
  if same and was and was.query then
    -- (rows came, went or moved: the pick stays with its row)
    for i, e in ipairs(list) do if e.query and e.query.id == was.query.id then view.sel = i break end end
  end
  if view.sel then view.sel = #list > 0 and math.min(view.sel, #list) or nil end
end

-- is this row about buying something (Food & water, an item)? then an innkeeper is a vendor too
local function shopping(e)
  local qr = e and e.query or view.query
  return qr ~= nil and (qr.id == "food" or qr.itemID ~= nil)
end
-- ------------------------------------------------------------------ painting
local function tipNow(r)
  local e = r.entry
  if not e then return end
  GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
  -- (user 2026-12-26: "when hovering over an item in the list show the items tooltip" - the game's own, what we know about it below)
  local item = e.query and e.query.itemID
  if item and I.Teach and I.Teach.GameTip then
    I.Teach.GameTip(GameTooltip, "item", item, e.query.label)
  else
    GameTooltip:AddLine((e.query and e.query.label) or (e.cand and e.cand.name) or "", T.c.gold[1], T.c.gold[2], T.c.gold[3])
  end
  local qr = e.query or view.query
  if qr and qr.info then
    local ok, lines = pcall(qr.info)
    for _, l in ipairs(ok and lines or {}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
  end
  local c = e.cand
  if c then
    if e.query then GameTooltip:AddLine("Nearest: " .. c.name .. (c.sub and c.key:sub(1, 1) == "c" and (" <" .. c.sub .. ">") or ""), 0.31, 0.82, 0.77, true)
    elseif c.sub and c.key:sub(1, 1) == "c" then GameTooltip:AddLine("<" .. c.sub .. ">", 0.72, 0.62, 0.5) end
    if c.note then GameTooltip:AddLine(c.note, 1, 1, 1) end
    for _, l in ipairs(c.lines or {}) do GameTooltip:AddLine(l, 1, 0.82, 0.6, true) end
    if c.sure == false then GameTooltip:AddLine("Not confirmed yet - EyeKneed learns it when you visit.", 0.72, 0.62, 0.5, true) end
  end
  local kind = c and I.Teach and I.Teach.ClickKind(c, shopping(e))
  local HINT = { teach = "Click: what they can teach you", sell = "Click: what they sell", fly = "Click: flights from here, with times and costs",
    stable = "Click: your stable - pets, slots, what a new slot costs",
    auction = "Click: a neutral or your side's auction house - then the way there" }
  if kind then GameTooltip:AddLine(HINT[kind], 0.6, 0.6, 0.6) end
  if e.query and e.query.open then GameTooltip:AddLine("Click: every dungeon and raid - pin one or be guided there", 0.6, 0.6, 0.6) end
  if view.quick and view.mode == "root" and e.query then
    GameTooltip:AddLine("Drag up / down: move this row", 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Slide left: hide this row", 0.6, 0.6, 0.6)
  end
  if c or e.query then GameTooltip:AddLine("Right-click: more" .. (e.query and " (favourite, shopping list, other choices nearby)" or ""), 0.6, 0.6, 0.6) end
  GameTooltip:Show()
end
local function tipFor(r) lightly(tipNow, r) end
-- an item the game hasn't seen yet fills its tooltip in a moment later, without our lines: put together again then (a few times at most)
local tipAgain = { row = nil, left = 0 }
local function hoverTip(r)
  tipAgain.row, tipAgain.left, tipAgain.title = r, 3, r.entry and r.entry.title
  tipFor(r)
end
local function tipFresh()
  local r = tipAgain.row
  if not r or tipAgain.left <= 0 or tipAgain.due then return end
  tipAgain.due = true
  I.After(0.05, function()
    tipAgain.due = nil
    local e = r.entry
    if tipAgain.row ~= r or not (e and e.query and e.query.itemID) or not r:IsVisible() or not GameTooltip:IsShown() or not GameTooltip:IsOwned(r) then return end
    tipAgain.left = tipAgain.left - 1
    tipFor(r)
  end)
end
for _, ev in ipairs({ "TOOLTIP_DATA_UPDATE", "GET_ITEM_INFO_RECEIVED" }) do I:On(ev, tipFresh) end
-- a row with buttons of its own (a farming route: "Routes" / "Start")
local function custom(entry)
  if not entry then return nil end
  local qb = entry.query and entry.query.buttons
  if qb then return qb end
  local c = entry.cand
  if c and (c.make or c.get) and I.Craft then return I.Craft.Buttons(c) end
  if c and c.route and I.Routes then
    local item = c.route.item
    return { way = { label = "Routes", tip = "Every route for this, best first.", fn = function() I.Routes.ShowList(item) end },
      guide = { label = "Start", tip = "Set a goal, then go: EyeKneed takes you to the route and leads you round it.",
        fn = function(cc) if cc and cc.route and I.Run then I.Run.Ask(cc.route) end end } }
  end
end
-- a row's texts, from the nearest one of its query (or the one it is)
local function words(e)
  local c = e.cand
  if not c then return end
  if not e.query then e.l1 = where(c, nil, true) return end
  e.l0 = who(c)
  e.l1 = where(c, nil, true)
  -- (a note - "Safe for: ..." - has the last line with the distance: the zone is already in the line above)
  if c.note and c.noteInRoot then e.l1 = where(c, true, true) .. "  -  " .. c.note end
  -- (an anvil is an anvil: no name under the title - where it is, then its note)
  if e.query.bare then e.l0 = where(c, nil, true); e.l1 = c.note or "" end
end
local function known(e, l) e.cand = l[1] or false; e.n = #l; words(e) end
-- needed now (clicked, Enter): not later
local function ready(e)
  if e and e.query and (e.cand == nil or e.old) then e.old = nil; known(e, cands(e.query)) end
  return e
end
local function paintRow(i)
  local r = rows[i]
  local e = view.list[view.offset + i]
  r.entry = e
  if not e then r:Hide() return end
  local c = e.cand
  r.icon:SetTexture(e.icon)
  r.title:SetText(e.title)
  if e.query then
    r.l0:SetText(c and e.l0 or c == false and ("|cff" .. T.HEX.dim .. "Nothing known" .. ((e.n or 0) == 0 and "" or " nearby") .. "|r") or "")
    -- (nobody to go to, but known why: only the other side sells it, or somebody inside a dungeon)
    if c == false and e.query.none then local why = e.query.none(); if why then r.l0:SetText("|cff" .. T.HEX.dim .. why .. "|r") end end
    r.l1:SetText(c and e.l1 or "")
  else
    r.l0:SetText(e.l1 or "")
    -- the third line: its note ("Safe for: ..."), else its first detail
    r.l1:SetText((c and (c.note or (c.lines and c.lines[1]))) or "")
  end
  -- (compact: just how far it is, beside the title)
  if look().compact then
    local s = ""
    if c then
      if c.far then s = c.eta and I.Time(c.eta) or c.eta == false and "far" or "" elseif c.dist then s = I.Yards(c.dist) end
    end
    r.l1:SetText(s)
  end
  r.way:SetShown(c and true or false)
  r.guide:SetShown(c and true or false)
  -- (a farming route's own buttons: Routes / Start)
  local b = custom(e)
  r.way.label:SetText(b and b.way.label or "Waypoint")
  r.guide.label:SetText(b and b.guide.label or "Guide me")
  r.way.tip = b and b.way.tip or r.way.tipDefault
  r.guide.tip = b and b.guide.tip or r.guide.tipDefault
  r.way.ic:SetTexture(I.MEDIA .. (b and "route" or "pin"))
  r.guide.ic:SetTexture(I.MEDIA .. (b and "play" or "arrow"))
  r.mark:SetShown(view.sel == view.offset + i)
  r:Show()
end
-- the nearest one of every row you can see, one after the other, a few ms a frame - never while a letter is being typed; then how long
-- it takes to the far ones, one a frame, once the typing has stopped
local filler, filling, timing
local REST = 0.3
local function fillRow(i)
  paintRow(i)
  local r = rows[i]
  if tipAgain.row == r and GameTooltip:IsShown() and GameTooltip:IsOwned(r) then tipFor(r) end
end
local function fill()
  if filler then return end
  filler = I.Slice(function()
    while menu and menu:IsShown() do
      local at, far
      for i = 1, ROWS do
        local e = rows[i]:IsShown() and rows[i].entry
        if e and e.query and (e.cand == nil or e.old) and not at then at = i end
        if e and e.cand and e.cand.pt and e.cand.far and (e.cand.eta == nil or e.cand.again) and not far then far = i end
      end
      if at then
        local e = rows[at].entry
        filling = e
        local list = e.query.find(D:PlayerPos())
        filling = nil
        -- (the times known from before stay until they're worked out again)
        local was = candCache[e.query.id]
        if was then
          local eta = {}
          for _, c in ipairs(was.list) do if c.key and c.eta ~= nil then eta[c.key] = c.eta end end
          for _, c in ipairs(list) do if c.far and c.eta == nil and c.key and eta[c.key] ~= nil then c.eta, c.again = eta[c.key], true end end
        end
        candCache[e.query.id] = { list = list, at = GetTime and GetTime() or 0 }
        e.old = nil
        known(e, list)
        if rows[at].entry == e then fillRow(at) end
        I.Tick()
      elseif far then
        I.Pause()
        if (GetTime and GetTime() or 0) - (view.typed or 0) >= REST and menu:IsShown() then
          local e = rows[far].entry
          local c = e and e.cand
          if c and c.pt and c.far and (c.eta == nil or c.again) then
            local here = D:PlayerPos()
            -- (in bites too, so no pcall: one that fails is taken care of below)
            timing = c
            local t = here and I.Travel:Estimate(here, c.pt, { tick = I.Tick })
            timing = nil
            c.eta, c.again = t or false, nil
            words(e)
            fillRow(far)
          end
        end
      else return end
    end
  end, function(ok)
    filler = nil
    -- (one that failed has nothing to show; the others go on)
    if not ok then
      local e = filling
      if timing then timing.eta, timing.again = false, nil end
      filling, timing = nil, nil
      if e then e.old = nil; known(e, {}) end
      M.Paint()
    end
  end, true)
end
local function paintAll()
  if not (menu and menu:IsShown()) then return end
  local list = view.list
  local shown = math.min(ROWS, #list)
  local open = false
  for i = 1, ROWS do
    local e = list[view.offset + i]
    if e and e.query and e.cand == nil then
      -- (known a moment ago: shown right away, and looked up again if it's older)
      local k = candCache[e.query.id]
      if k then known(e, k.list); e.old = (GetTime and GetTime() or 0) - k.at >= 4 or nil end
    end
    if e and ((e.query and (e.cand == nil or e.old)) or (e.cand and e.cand.pt and e.cand.far and e.cand.eta == nil)) then open = true end
    paintRow(i)
  end
  if open then fill() end
  -- (scrolled or typed on under the cursor: the tooltip goes along)
  local r = tipAgain.row
  if r and GameTooltip:IsShown() and GameTooltip:IsOwned(r) then
    if not (r:IsShown() and r.entry) then GameTooltip:Hide() elseif r.entry.title ~= tipAgain.title then hoverTip(r) end
  end
  for i = ROWS + 1, MAXROWS do if rows[i] then rows[i].entry = nil; rows[i]:Hide() end end
  -- the head of the "other choices" view: back, what it is, what it needs
  local top = onBar and 8 or 40        -- (the bar has the search box: the list starts with its rows)
  menu.back:SetPoint("TOPLEFT", 8, -(top - 2))
  if view.mode == "favs" then
    menu.back:Show()
    menu.head:SetText("|T" .. I.Shop.STAR .. ":14:14:0:0:64:64:0:64:0:64:224:176:74|t Favourites")
    menu.head:Show(); menu.info:Hide()
    top = top + 22
  elseif view.mode == "cands" and view.query then
    menu.back:Show()
    menu.head:SetText(view.query.label)
    local info = ""
    if view.query.info then
      local ok, lines = pcall(view.query.info)
      if ok then info = table.concat(lines, "\n") end
    end
    menu.info:SetText(info)
    menu.head:Show(); menu.info:Show()
    top = top + 22 + ((info ~= "") and (menu.info:GetStringHeight() + 6) or 0)
  else
    menu.back:Hide(); menu.head:Hide(); menu.info:Hide()
  end
  for i = 1, ROWS do
    rows[i]:ClearAllPoints()
    rows[i].baseY = -(top + (i - 1) * ROW_H)
    rows[i]:SetAlpha(1)
    rows[i]:SetPoint("TOPLEFT", menu, "TOPLEFT", 8, rows[i].baseY)
  end
  -- the foot: what's being tracked, or a hint
  local a = TK:Current()
  if a then
    menu.foot:SetText("|cff" .. T.HEX.teal .. "Tracking:|r " .. (a.label or ""))
    menu.stop:Show()
  else
    menu.stop:Hide()
    if #list == 0 and view.mode == "favs" then menu.foot:SetText("No favourites yet: right-click a row, Add to favourites.")
    elseif #list == 0 then menu.foot:SetText("Nothing found. Try fewer words.")
    elseif view.sel and #list <= ROWS then menu.foot:SetText("Up / Down: pick one, Enter: go")
    elseif #list > ROWS then menu.foot:SetText(("%d-%d of %d  -  scroll for more"):format(view.offset + 1, view.offset + shown, #list))
    else menu.foot:SetText("Search: expert leatherworking, banker, mailbox, an item, a name") end
  end
  menu:SetHeight(top + math.max(1, shown) * ROW_H + 30)
  -- how many rows are hidden: on the icon beside the settings one
  local n = 0
  for _, q in ipairs(C:Quick(true)) do if C.IsHidden(q) then n = n + 1 end end
  menu.hiddenBtn.count:SetText(n > 0 and n or "")
  M.PaintStars(view.mode == "favs")
  if menu.cart and I.Shop then
    local open = I.Shop.Open()
    menu.cart.count:SetText(open > 0 and open or "")
    menu.cart.icon:SetVertexColor(T.rgba(open > 0 and T.c.gold or T.c.dim))
  end
  menu.hiddenBtn.icon:SetDesaturated(n == 0)
  menu.hiddenBtn.icon:SetAlpha(n == 0 and 0.55 or 1)
end
function M.PaintStars(on)
  for _, s in ipairs({ menu and menu.star or false, bar and bar.star or false }) do
    if s then
      s.icon:SetVertexColor(T.rgba(on and T.c.gold or T.c.dim))
      s.icon:SetAlpha(on and 1 or 0.8)
    end
  end
end
local function paint() lightly(paintAll) end
M.Paint = paint
local function refresh() lightly(rebuild); paint() end
-- (everything looked up again, what was known stays on the screen until then)
local function stale() for _, k in pairs(candCache) do k.at = -1e9 end end
M.Refresh = function() if menu and menu:IsShown() then stale(); refresh() end end
I:On("IN_FULL_LOADED", stale)

-- ------------------------------------------------------------------ building
local function go(entry, mode)
  local c = entry and ready(entry).cand
  if not c then return end
  local b = custom(entry)
  if b then
    local f = b[mode == "waypoint" and "way" or "guide"]
    if f then M:Close(); f.fn(c) return end
  end
  -- (what you asked for, "Repairs": the search box on a data bar says that, not his name)
  local qr = entry.query or view.query
  c.what = qr and qr.label or nil
  M:Close()
  -- (a dungeon entrance from the "other choices": its pin opens the map too)
  if c.dungeon and I.Dungeons then
    if mode == "waypoint" then I.Dungeons.Pin(c.dungeon) else I.Dungeons.Guide(c.dungeon) end
    return
  end
  I:Go(c, mode)
end
-- a row's shape: roomy (icon, three lines, two named buttons) or compact (one line, two small buttons)
local function layoutRow(r)
  local compact = look().compact
  r:SetSize(W - 16, ROW_H - (compact and 2 or 4))
  r.icon:ClearAllPoints(); r.title:ClearAllPoints(); r.l0:ClearAllPoints(); r.l1:ClearAllPoints()
  r.way:ClearAllPoints(); r.guide:ClearAllPoints()
  if compact then
    r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 5, 0)
    r.title:SetPoint("LEFT", r.icon, "RIGHT", 6, 0); r.title:SetPoint("RIGHT", r, "RIGHT", -112, 0)
    r.l0:Hide()
    r.l1:SetPoint("RIGHT", r, "RIGHT", -56, 0); r.l1:SetWidth(54); r.l1:SetJustifyH("RIGHT")
    r.guide:SetSize(22, 20); r.guide:SetPoint("RIGHT", -4, 0)
    r.way:SetSize(22, 20); r.way:SetPoint("RIGHT", r.guide, "LEFT", -3, 0)
    r.way.label:Hide(); r.guide.label:Hide(); r.way.ic:Show(); r.guide.ic:Show()
  else
    r.icon:SetSize(32, 32); r.icon:SetPoint("LEFT", 7, 0)
    r.title:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 3); r.title:SetPoint("RIGHT", r, "RIGHT", -84, 0)
    r.l0:Show()
    r.l0:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -2); r.l0:SetPoint("RIGHT", r, "RIGHT", -84, 0)
    r.l1:SetPoint("TOPLEFT", r.l0, "BOTTOMLEFT", 0, -1); r.l1:SetPoint("RIGHT", r, "RIGHT", -84, 0); r.l1:SetJustifyH("LEFT")
    r.way:SetSize(74, 19); r.way:SetPoint("TOPRIGHT", -5, -4)
    r.guide:SetSize(74, 19); r.guide:SetPoint("TOPRIGHT", r.way, "BOTTOMRIGHT", 0, -2)
    r.way.label:Show(); r.guide.label:Show(); r.way.ic:Hide(); r.guide.ic:Hide()
  end
end
local function makeRow(i)
  local r = CreateFrame("Button", nil, menu)
  r.slot = i
  r:SetSize(W - 16, ROW_H - 4)
  r.bg = T.RFill(r, "bg2")
  T.Border(r, T.c.line)
  -- picked with the arrow keys
  r.mark = CreateFrame("Frame", nil, r)
  r.mark:SetAllPoints()
  r.mark:EnableMouse(false)
  r.mark.fill = r.mark:CreateTexture(nil, "BACKGROUND")
  r.mark.fill:SetPoint("TOPLEFT", 2, -2)
  r.mark.fill:SetPoint("BOTTOMRIGHT", -2, 2)
  r.mark.fill:SetColorTexture(1, 1, 1, 0.07)
  T.Border(r.mark, T.c.accent)
  r.mark:Hide()
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(32, 32)
  r.icon:SetPoint("LEFT", 7, 0)
  r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.title = T.Text(r, 12, T.c.gold)
  r.title:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 3)
  r.title:SetPoint("RIGHT", r, "RIGHT", -84, 0)
  r.title:SetWordWrap(false)
  r.l0 = T.Text(r, 10, T.c.text)
  r.l0:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -2)
  r.l0:SetPoint("RIGHT", r, "RIGHT", -84, 0)
  r.l0:SetWordWrap(false)
  r.l1 = T.Text(r, 10, T.c.dim)
  r.l1:SetPoint("TOPLEFT", r.l0, "BOTTOMLEFT", 0, -1)
  r.l1:SetPoint("RIGHT", r, "RIGHT", -84, 0)
  r.l1:SetWordWrap(false)
  r.way = T.Button(r, "Waypoint", 74, 19)
  r.way:SetPoint("TOPRIGHT", -5, -4)
  r.way:SetScript("OnClick", function() go(r.entry, "waypoint") end)
  r.guide = T.Button(r, "Guide me", 74, 19)
  r.guide:SetPoint("TOPRIGHT", r.way, "BOTTOMRIGHT", 0, -2)
  r.guide:SetScript("OnClick", function() go(r.entry, "guide") end)
  -- (their small faces for the compact list: a pin, an arrow)
  for _, b in ipairs({ { r.way, "pin" }, { r.guide, "arrow" } }) do
    b[1].ic = b[1]:CreateTexture(nil, "OVERLAY")
    b[1].ic:SetTexture(I.MEDIA .. b[2])
    b[1].ic:SetSize(14, 14)
    b[1].ic:SetPoint("CENTER")
    b[1].ic:SetVertexColor(T.rgba(T.c.gold))
    b[1].ic:Hide()
  end
  r.way.tip = "Waypoint: EverArrow leads you straight there (arrow, line on the map, pin)."
  r.guide.tip = "Guide me: the fastest way there, one step at a time - flight paths, zeppelins and boats, your hearthstone."
  r.way.tipDefault, r.guide.tipDefault = r.way.tip, r.guide.tip
  layoutRow(r)
  r:SetScript("OnEnter", function(s) T.SetBorderColor(s, T.rgba(T.c.accent)); hoverTip(s) end)
  r:SetScript("OnLeave", function(s) T.SetBorderColor(s, T.rgba(T.c.line)); tipAgain.row = nil; GameTooltip:Hide() end)
  r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r:SetScript("OnClick", function(s, button)
    local e = s.entry
    if not e then return end
    local c = ready(e).cand or nil
    local others = e.query and function() view.mode, view.query, view.offset = "cands", e.query, 0; refresh() end or nil
    -- right-click: everything you can do with this one
    if button == "RightButton" then
      if c and (c.make or c.get) then c = nil end
      if I.Teach and (c or e.query) then GameTooltip:Hide(); I.Teach:Context(c, others, e.query or view.query) end
      return
    end
    -- left-click: what he's for - a trainer's lessons, a vendor's goods, a flight master's flights, a
    -- hunter's stable. Nothing for anyone / anything else (innkeeper, banker, mailbox, moonwell, anvil,
    -- forge): the other choices nearby are in the right-click menu.
    -- (a row with a window of its own: the dungeons)
    if e.query and e.query.open then GameTooltip:Hide(); M:Close(); e.query.open() return end
    if c and c.route and I.Routes then GameTooltip:Hide(); M:Close(); I.Routes.ShowList(c.route.item) return end
    if c and c.make and I.Craft then GameTooltip:Hide(); I.Craft.Show(c.make) return end
    if c and I.Teach and I.Teach:Open(c, nil, shopping(e)) then GameTooltip:Hide() end
  end)
  -- drag a row of the quick list to move it (saved: EyeKneedDB.order)
  r:RegisterForDrag("LeftButton")
  r:SetScript("OnDragStart", function(s) M:DragStart(s) end)
  r:SetScript("OnDragStop", function() M:DragStop() end)
  r:EnableMouseWheel(true)
  r:SetScript("OnMouseWheel", function(_, d) M:Scroll(d) end)
  rows[i] = r
end
-- ------------------------------------------------------------------ your own order (drag and drop)
local drag = { from = nil }
local function dropIndex()
  -- the place in the list the cursor points at: before the row it is over (upper half) or after it
  if not menu then return nil end
  local _, y = GetCursorPosition()
  y = y / menu:GetEffectiveScale()
  local n = #view.list
  local first, lastShown
  for i = 1, ROWS do
    local r = rows[i]
    if r:IsShown() and r:GetTop() and r:GetBottom() then
      first = first or r
      lastShown = i
      if y <= r:GetTop() + 2 and y >= r:GetBottom() - 2 then
        local mid = (r:GetTop() + r:GetBottom()) / 2
        return view.offset + i + (y < mid and 1 or 0), r, y < mid
      end
    end
  end
  if first and y > first:GetTop() then return view.offset + 1, first, false end
  if lastShown then return math.min(n + 1, view.offset + lastShown + 1), rows[lastShown], true end
end
function M:DragStart(r)
  local e = r.entry
  if not (view.quick and view.mode == "root" and e and e.query) then return end
  drag.from = view.offset + r.slot
  drag.key = C.OrderKey(e.query)
  drag.entry = e
  drag.mode, drag.dx = nil, 0
  drag.x0, drag.y0 = GetCursorPosition()
  GameTooltip:Hide()
  if not menu.ghost then
    local g = CreateFrame("Frame", nil, menu)
    g:SetSize(W - 16, 26)
    g:SetFrameStrata("TOOLTIP")
    g.bg = T.RFill(g, "bg2")
    T.Border(g, T.c.accent)
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetSize(20, 20)
    g.icon:SetPoint("LEFT", 6, 0)
    g.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    g.text = T.Text(g, 12, T.c.gold)
    g.text:SetPoint("LEFT", g.icon, "RIGHT", 8, 0)
    menu.ghost = g
    local l = menu:CreateTexture(nil, "OVERLAY")
    l:SetHeight(2)
    l:SetColorTexture(T.c.teal[1], T.c.teal[2], T.c.teal[3], 1)
    menu.dropLine = l
    local wait = 0
    g:SetScript("OnUpdate", function(s, el)
      local x, y = GetCursorPosition()
      local sc = UIParent:GetEffectiveScale()
      -- which way it's going decides what the drag is: sideways to the left = slide it away (hide),
      -- anything else = move it up or down the list
      local dx, dy = (x - (drag.x0 or x)) / sc, (y - (drag.y0 or y)) / sc
      if not drag.mode and (math.abs(dx) > 14 or math.abs(dy) > 10) then
        drag.mode = (dx < 0 and math.abs(dx) > math.abs(dy) * 1.3) and "slide" or "move"
        if drag.mode == "move" then
          s:SetAlpha(1)
          if drag.row then drag.row:SetAlpha(0.35) end
        end
      end
      if drag.mode ~= "move" then
        menu.dropLine:Hide()
        if drag.mode == "slide" and drag.row then
          drag.dx = math.min(0, dx)
          local ms = menu:GetEffectiveScale() / sc
          drag.row:ClearAllPoints()
          drag.row:SetPoint("TOPLEFT", menu, "TOPLEFT", 8 + drag.dx / ms, drag.row.baseY or 0)
          drag.row:SetAlpha(math.max(0.2, 1 + drag.dx / 170))
        end
        return
      end
      s:ClearAllPoints()
      s:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / sc + 12, y / sc)
      -- (near the top / bottom edge of the list: it scrolls)
      wait = wait - el
      local top, bottom = rows[1]:GetTop(), rows[math.max(1, math.min(ROWS, #view.list))]:GetBottom()
      local my = y / menu:GetEffectiveScale()
      if wait <= 0 and top and bottom then
        if my > top - 6 and view.offset > 0 then M:Scroll(1); wait = 0.18
        elseif my < bottom + 6 and view.offset < #view.list - ROWS then M:Scroll(-1); wait = 0.18 end
      end
      local _, row, after = dropIndex()
      if row then
        menu.dropLine:ClearAllPoints()
        menu.dropLine:SetPoint("LEFT", row, after and "BOTTOMLEFT" or "TOPLEFT", 2, after and -2 or 2)
        menu.dropLine:SetPoint("RIGHT", row, after and "BOTTOMRIGHT" or "TOPRIGHT", -2, after and -2 or 2)
        menu.dropLine:Show()
      else
        menu.dropLine:Hide()
      end
    end)
  end
  menu.ghost.icon:SetTexture(e.icon)
  menu.ghost.text:SetText(e.query.label or e.title or "")
  menu.ghost:SetSize(W - 16, 26)
  menu.ghost:SetAlpha(0)          -- (shown once it's clear the row is being moved, not slid away)
  menu.ghost:Show()
  drag.row = r
end
-- (closed in the middle of it: nothing is moved)
function M.DropDrag()
  if not drag.from then return end
  drag.from, drag.mode, drag.entry = nil, nil, nil
  if menu.ghost then menu.ghost:Hide(); menu.dropLine:Hide() end
  if drag.row then drag.row:SetAlpha(1); drag.row = nil end
end
function M:DragStop()
  if not drag.from then return end
  local from = drag.from
  drag.from = nil
  if menu.ghost then menu.ghost:Hide(); menu.dropLine:Hide() end
  if drag.row then drag.row:SetAlpha(1); drag.row = nil end
  local mode, dx, entry = drag.mode, drag.dx or 0, drag.entry
  drag.mode, drag.entry = nil, nil
  if mode ~= "move" then
    paint()                       -- (the row back in its place)
    if mode == "slide" and dx <= -80 and entry then M:AskHide(entry) end
    return
  end
  local to = dropIndex()
  if not (to and view.quick and view.mode == "root") then return end
  -- the list as you see it, with the dragged row taken out and put in at its new place
  local keys = {}
  for _, e in ipairs(view.list) do keys[#keys + 1] = e.query and C.OrderKey(e.query) or false end
  local key = keys[from]
  if not key or key ~= drag.key then return end
  if to > from then to = to - 1 end
  if to == from then return end
  table.remove(keys, from)
  to = math.max(1, math.min(#keys + 1, to))
  local after, before = keys[to - 1], keys[to]
  -- (in the whole list, the hidden rows too: they keep their places for when they come back)
  local order, put = {}, false
  for _, q in ipairs(C:Quick(true)) do
    local k = C.OrderKey(q)
    if k ~= key then
      if k == before and not put then order[#order + 1] = key; put = true end
      order[#order + 1] = k
      if not before and k == after and not put then order[#order + 1] = key; put = true end
    end
  end
  if not put then order[#order + 1] = key end
  I.db.order = order
  refresh()
end
function M:ResetOrder() I.db.order = nil; if menu and menu:IsShown() then refresh() end end

-- ------------------------------------------------------------------ hiding rows (slide one to the left)
-- Asked every time. The first time ever, the icon that brings rows back is lit and pointed at.
function M:PointAtHidden(on)
  if not menu then return end
  local p = menu.pointer
  if on and not p then
    p = CreateFrame("Frame", nil, menu)
    menu.pointer = p
    p:SetFrameStrata("TOOLTIP")
    p:SetSize(40, 40)
    p.glow = p:CreateTexture(nil, "BACKGROUND")
    p.glow:SetTexture(I.MEDIA .. "glow")
    p.glow:SetBlendMode("ADD")
    p.glow:SetVertexColor(1, 0.85, 0.2, 1)
    p.glow:SetPoint("CENTER", menu.hiddenBtn, "CENTER")
    p.arrow = p:CreateTexture(nil, "OVERLAY")
    p.arrow:SetTexture(I.MEDIA .. "arrow")
    p.arrow:SetSize(34, 34)
    p.arrow:SetRotation(math.pi)            -- pointing down at the icon
    p.arrow:SetVertexColor(1, 0.85, 0.2, 1)
    local t = 0
    p:SetScript("OnUpdate", function(s, el)
      t = t + el
      local w = (math.sin(t * 5) + 1) / 2
      s.arrow:ClearAllPoints()
      s.arrow:SetPoint("BOTTOM", menu.hiddenBtn, "TOP", 0, 4 + w * 16)     -- in and out
      local sz = 44 + w * 22
      s.glow:SetSize(sz, sz)
      s.glow:SetAlpha(0.5 + w * 0.5)
    end)
  end
  if p then p:SetShown(on and true or false) end
end
function M:AskHide(e)
  local key = C.OrderKey(e.query)
  local name = (e.query.label or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+%d+ / %d+.*$", "")
  local first = not I.db.hideTipSeen
  local text = "Hide |cff" .. T.HEX.gold .. name .. "|r from the list?\n\nYou can bring it back whenever you want"
    .. (first and ": the gold arrow is pointing at the hidden list, beside the settings icon." or " from the hidden list.")
  if first then I.db.hideTipSeen = true; M:PointAtHidden(true) end
  I.Teach:Confirm(text, "Yes, hide it", function()
    I.db.hidden[key] = true
    if I.db.shown then I.db.shown[key] = nil end
    refresh()
  end, function() M:PointAtHidden(false) end)
end
-- bring a row back (no key: all of them); one that isn't for this character is shown because you asked
function M:Unhide(key)
  I.db.shown = I.db.shown or {}
  for _, e in ipairs(C:Quick(true)) do
    local k = C.OrderKey(e)
    if (key == nil or k == key) and C.IsHidden(e) then
      I.db.hidden[k] = nil
      if not C.Usable(e) then I.db.shown[k] = true end
    end
  end
  refresh()
end

-- the hidden list: what you slid away, a click brings one back
local hiddenPop
local function showHidden()
  if hiddenPop and hiddenPop:IsShown() then hiddenPop:Hide() return end
  if not hiddenPop then
    hiddenPop = CreateFrame("Frame", "EyeKneedHidden", menu)
    hiddenPop:SetFrameStrata("FULLSCREEN_DIALOG")
    hiddenPop:EnableMouse(true)
    hiddenPop:SetClampedToScreen(true)
    T.Panel(hiddenPop)
    hiddenPop.title = T.Text(hiddenPop, 12, T.c.gold)
    hiddenPop.title:SetPoint("TOPLEFT", 10, -8)
    hiddenPop.note = T.Text(hiddenPop, 10, T.c.dim)
    hiddenPop.note:SetPoint("TOPLEFT", hiddenPop.title, "BOTTOMLEFT", 0, -4)
    hiddenPop.note:SetWidth(280)
    hiddenPop.note:SetWordWrap(true)
    hiddenPop.rows = {}
    if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedHidden") end
  end
  local list = {}
  for _, e in ipairs(C:Quick(true)) do
    if C.IsHidden(e) then list[#list + 1] = e end
  end
  hiddenPop.title:SetText("Hidden rows")
  hiddenPop.note:SetText(#list == 0 and "Nothing is hidden. Slide a row of the list to the left to hide it."
    or "Click one to bring it into the list. The ones marked are hidden because this character has no use for them - you can still have them.")
  local y = -(24 + (hiddenPop.note:GetStringHeight() or 12) + 6)
  for i = 1, math.max(#list + 1, #hiddenPop.rows) do
    local r = hiddenPop.rows[i]
    if not r then
      r = CreateFrame("Button", nil, hiddenPop)
      r:SetSize(284, 20)
      r.icon = r:CreateTexture(nil, "ARTWORK")
      r.icon:SetSize(16, 16)
      r.icon:SetPoint("LEFT", 4, 0)
      r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      r.text = T.Text(r, 11, T.c.text)
      r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
      r.hl = r:CreateTexture(nil, "HIGHLIGHT")
      r.hl:SetAllPoints()
      r.hl:SetColorTexture(1, 1, 1, 0.1)
      r:SetScript("OnClick", function(s) hiddenPop:Hide(); M:Unhide(s.key); if s.all then M:Unhide(nil) end end)
      hiddenPop.rows[i] = r
    end
    local e = list[i]
    if e then
      r.key, r.all = C.OrderKey(e), nil
      r.icon:SetTexture(e.icon); r.icon:Show()
      local why = (not C.Usable(e)) and C.NeedText(e) or nil
      r.text:SetText((e.label or ""):gsub("%s+%d+ / %d+.*$", "") .. (why and ("  |cff" .. T.HEX.dim .. why .. "|r") or ""))
    elseif i == #list + 1 and #list > 1 then
      r.key, r.all = nil, true
      r.icon:Hide()
      r.text:SetText("|cff" .. T.HEX.gold .. "Bring them all back|r")
    else
      r.key, r.all = nil, nil
    end
    if e or r.all then
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 6, y)
      r:Show()
      y = y - 21
    else
      r:Hide()
    end
  end
  hiddenPop:SetSize(296, -y + 8)
  hiddenPop:ClearAllPoints()
  hiddenPop:SetPoint("BOTTOMRIGHT", menu.hiddenBtn, "TOPRIGHT", 0, 6)
  hiddenPop:Show()
end

function M:Scroll(d)
  local max = math.max(0, #view.list - ROWS)
  local o = math.max(0, math.min(max, view.offset - d))
  if o ~= view.offset then view.offset = o; paint() end
end

local function blank(t) return not (t or ""):find("%S") end
-- text put in by us: the box's own "text changed" (which can come a frame later) then has nothing to do
local function setText(box, t)
  box.last = t
  box:SetText(t)
  box.hint:SetShown(t == "")
end
-- a search box and the favourites star beside it: the list's own, and the search bar's
local openList
local function makeSearch(parent, name)
  local box = CreateFrame("EditBox", name, parent)
  box.last = ""
  local star = CreateFrame("Button", nil, parent)
  star:SetSize(24, 24)
  star.bg = T.RFill(star, "bg2")
  T.Border(star, T.c.line)
  star.icon = star:CreateTexture(nil, "ARTWORK")
  star.icon:SetTexture(I.MEDIA .. "star")
  star.icon:SetSize(16, 16)
  star.icon:SetPoint("CENTER")
  star.icon:SetVertexColor(T.rgba(T.c.dim))
  star.icon:SetAlpha(0.8)
  star:SetScript("OnEnter", function(s)
    T.SetBorderColor(s, T.rgba(T.c.accent))
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:SetText("Favourites", 1, 0.82, 0)
    GameTooltip:AddLine("Right-click any row: Add to favourites.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  star:SetScript("OnLeave", function(s) T.SetBorderColor(s, T.rgba(T.c.line)); GameTooltip:Hide() end)
  box:SetAutoFocus(false)
  box:SetFont(T.FONT, 12, "")
  box:SetTextColor(T.rgba(T.c.text))
  box:SetTextInsets(26, 8, 0, 0)
  box:SetMaxLetters(60)
  box.bg = T.RFill(box, "bg2")
  T.Border(box, T.c.line)
  local glass = box:CreateTexture(nil, "OVERLAY")
  glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  glass:SetSize(14, 14)
  glass:SetPoint("LEFT", 7, -1)
  glass:SetVertexColor(T.rgba(T.c.dim))
  box.glass = glass
  box.hint = T.Text(box, 11, T.c.dim)
  box.hint:SetPoint("LEFT", 26, 0)
  box.hint:SetPoint("RIGHT", -6, 0)
  box.hint:SetWordWrap(false)
  box.hint:SetText("I need...  (type to search)")
  box:SetScript("OnEditFocusGained", function(s) T.SetBorderColor(s, T.rgba(T.c.accent)); C:Ready() end)
  box:SetScript("OnEditFocusLost", function(s) T.SetBorderColor(s, T.rgba(T.c.line)); s:HighlightText(0, 0) end)
  return box, star
end
-- typed fast: the list may still be the one from before the last letters
local function catchUp()
  local t = menu.search:GetText() or ""
  if t == view.keyText then return end
  view.mode, view.query, view.offset = "root", nil, 0
  refresh()
end
-- Enter: a waypoint to the one picked with the arrow keys, else to the first one. true = gone
local function goPicked()
  catchUp()
  local e = view.list[view.sel or 1]
  if not e then return false end
  ready(e)
  if e.cand then go(e, "waypoint") return true end
  if e.query and e.query.open then M:Close(); e.query.open() return true end      -- (a row with a window of its own)
  return false
end
-- the arrow keys (user 2026-12-25: "Allow arrowkeys up and down to select options available and enter to lock it in")
local function pick(d)
  catchUp()
  local n = #view.list
  if n == 0 then return end
  if not view.sel then
    if d < 0 then return end
    view.sel = view.offset + 1                -- (the first row on the screen)
  else
    view.sel = math.max(1, math.min(n, view.sel + d))
  end
  if view.sel <= view.offset then view.offset = view.sel - 1
  elseif view.sel > view.offset + ROWS then view.offset = view.sel - ROWS end
  GameTooltip:Hide()
  paint()
end
local function arrows(box, fn)
  if box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(false) end        -- (the arrows without holding Alt)
  box:SetScript("OnArrowPressed", function(_, key)
    if key == "UP" then fn(-1) elseif key == "DOWN" then fn(1) end
  end)
end

local function buildMenu()
  menu = CreateFrame("Frame", "EyeKneedMenu", UIParent)
  menu:SetSize(W, 200)
  menu:SetFrameStrata("DIALOG")
  T.Front(menu)
  menu:SetClampedToScreen(true)
  menu:EnableMouse(true)
  menu:EnableMouseWheel(true)
  menu:SetScript("OnMouseWheel", function(_, d) M:Scroll(d) end)
  T.Panel(menu)
  if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedMenu") end
  -- search
  local box, star = makeSearch(menu, "EyeKneedSearchBox")
  menu.search, menu.ownSearch, menu.star = box, box, star
  box:SetSize(W - 44, 24)
  box:SetPoint("TOPLEFT", 8, -8)
  star:SetPoint("LEFT", box, "RIGHT", 4, 0)
  star:SetScript("OnClick", function()
    if view.mode == "favs" then view.mode = "root" else view.mode, view.query = "favs", nil end
    view.offset = 0
    box:ClearFocus()
    refresh()
  end)
  box:SetScript("OnTextChanged", function(s)
    local t = s:GetText()
    s.hint:SetShown(t == "")
    if t == s.last then return end
    s.last = t
    view.mode, view.query, view.offset = "root", nil, 0
    view.typed = GetTime and GetTime() or 0
    I.Throttle("search", 0.15, refresh)
  end)
  box:SetScript("OnEscapePressed", function(s)
    if s:GetText() ~= "" then s:SetText("") else s:ClearFocus(); M:Close() end
  end)
  -- (nothing typed or picked: only out of the box. Nothing to go to: the cursor stays, for the next try)
  box:SetScript("OnEnterPressed", function(s)
    if (blank(s:GetText()) and not view.sel) or goPicked() then s:ClearFocus() end
  end)
  arrows(box, pick)
  -- closed, however it came: the bar is empty again ("I need...")
  menu:SetScript("OnHide", function(s)
    if s:IsShown() then return end            -- (only the whole interface was hidden: Alt-Z)
    M.DropDrag()
    if hiddenPop then hiddenPop:Hide() end
    M.PaintStars(false)
    if onBar and bar then bar.typed = nil; setText(bar.box, "") end
  end)
  -- the "other choices" head
  menu.back = T.Button(menu, "< Back", 56, 18)
  menu.back:SetScript("OnClick", function() view.mode, view.query, view.offset = "root", nil, 0; refresh() end)
  menu.head = T.Text(menu, 12, T.c.gold)
  menu.head:SetPoint("LEFT", menu.back, "RIGHT", 8, 0)
  menu.head:SetPoint("RIGHT", menu, "RIGHT", -10, 0)
  menu.head:SetWordWrap(false)
  menu.info = T.Text(menu, 10, T.c.text)
  menu.info:SetPoint("TOPLEFT", menu.back, "BOTTOMLEFT", 2, -5)
  menu.info:SetWidth(W - 22)
  menu.info:SetWordWrap(true)
  menu.info:SetSpacing(2)
  for i = 1, MAXROWS do makeRow(i) end
  menu.foot = T.Text(menu, 10, T.c.dim)
  menu.foot:SetPoint("BOTTOMLEFT", 12, 9)
  menu.foot:SetPoint("RIGHT", menu, "RIGHT", -190, 0)
  menu.foot:SetWordWrap(false)
  -- bottom right: settings, and beside it the list of the rows you've hidden
  local function iconButton(tex, tip)
    local b = CreateFrame("Button", nil, menu)
    b:SetSize(20, 20)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetTexture(tex)
    b.icon:SetAllPoints()
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetTexture(tex)
    b.hl:SetAllPoints()
    b.hl:SetBlendMode("ADD")
    b.hl:SetAlpha(0.5)
    b:SetScript("OnEnter", function(s)
      GameTooltip:SetOwner(s, "ANCHOR_TOP")
      GameTooltip:SetText(tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
  end
  menu.gear = iconButton("Interface\\Buttons\\UI-OptionsButton", "Settings, and the layout: where things sit and how they look")
  menu.gear:SetPoint("BOTTOMRIGHT", -8, 6)
  menu.gear:SetScript("OnClick", function() M:ToggleSettings() end)
  menu.hiddenBtn = iconButton("Interface\\Icons\\Ability_Stealth", "Hidden rows: bring back what you slid away")
  menu.hiddenBtn.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  menu.hiddenBtn.hl:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  menu.hiddenBtn:SetPoint("RIGHT", menu.gear, "LEFT", -5, 0)
  menu.hiddenBtn.count = T.Text(menu.hiddenBtn, 10, T.c.text, "OUTLINE")
  menu.hiddenBtn.count:SetPoint("BOTTOMRIGHT", 3, -3)
  menu.hiddenBtn:SetScript("OnClick", function() GameTooltip:Hide(); showHidden() end)
  menu.cart = iconButton(I.MEDIA .. "cart", "Shopping list: what you want from the auction house")
  menu.cart:SetPoint("RIGHT", menu.hiddenBtn, "LEFT", -6, 0)
  menu.cart.count = T.Text(menu.cart, 10, T.c.text, "OUTLINE")
  menu.cart.count:SetPoint("BOTTOMRIGHT", 3, -3)
  menu.cart:SetScript("OnClick", function() GameTooltip:Hide(); if I.Shop then I.Shop.Toggle() end end)
  menu.stop = T.Button(menu, "Stop", 46, 18)
  -- (user 2026-12-13) the farm list: things to farm, one planned route for all of it
  menu.farm = iconButton("Interface\\Icons\\Trade_Mining", "Farm list: plan one route to farm everything on it")
  menu.farm:SetPoint("RIGHT", menu.cart, "LEFT", -6, 0)
  menu.farm:SetScript("OnClick", function() GameTooltip:Hide(); if I.Farm then I.Farm.Toggle() end end)
  -- (user 2026-12-19) every enchant by slot, its materials onto the shopping list in one click
  menu.ench = iconButton("Interface\\Icons\\Trade_Engraving", "Enchants: every enchant by slot - put its materials on your shopping list")
  menu.ench:SetPoint("RIGHT", menu.farm, "LEFT", -6, 0)
  menu.ench:SetScript("OnClick", function() GameTooltip:Hide(); if I.Enchants then I.Enchants.Toggle() end end)
  menu.stop:SetPoint("RIGHT", menu.ench, "LEFT", -6, 0)
  menu.stop:SetScript("OnClick", function() TK:Stop("you"); paint() end)
  menu:Hide()
end

-- where the list hangs on the bar so that it never lies over what you're typing: above or below, wherever the
-- longest list fits; beside it when neither has the room. bar = the bar (or its box in the layout mode)
function M.HangOnBar(f, b)
  local us = UIParent:GetEffectiveScale()
  local s, k = b:GetEffectiveScale() / us, (look().menuScale or 1)
  local left, right, top, bottom = b:GetLeft() * s, b:GetRight() * s, b:GetTop() * s, b:GetBottom() * s
  local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
  local h, w, gap = (8 + 22 + ROWS * ROW_H + 30) * k, W * k, 6 * k
  -- (past the route's tab, on the side it hangs on)
  local tabUp, tabDown = M.TabRoom("above"), M.TabRoom("below")
  local above, below = sh - top - gap - tabUp, bottom - gap - tabDown
  local up = (top + bottom) / 2 < sh * 0.45
  local onRight = (left + right) / 2 > sw * 0.6
  if (up and above or below) < h then
    if (up and below or above) >= h then
      up = not up
    elseif sw - right - gap >= w then
      f:SetPoint("TOPLEFT", b, "TOPRIGHT", 6, 0) return
    elseif left - gap >= w then
      f:SetPoint("TOPRIGHT", b, "TOPLEFT", -6, 0) return
    else
      up = above > below
    end
  end
  local side = onRight and "RIGHT" or "LEFT"
  f:SetPoint((up and "BOTTOM" or "TOP") .. side, b, (up and "TOP" or "BOTTOM") .. side, 0, up and 6 + tabUp / k or -6 - tabDown / k)
end
local listHome                  -- the data bar block an open list hangs on
local function anchorMenu()
  menu:ClearAllPoints()
  -- (its own spot when you gave it one in the layout mode; else it hangs on the button)
  listHome = M.from or listHome
  if listHome and not listHome:IsShown() then listHome = nil end
  local home = listHome or anchor()
  if listSpot() then
    T.Place(menu, listSpot(), "CENTER", 0, 80)
  elseif home and home == bar and bar:IsShown() and bar:GetCenter() then
    M.HangOnBar(menu, bar)
  elseif home and home:IsShown() and home:GetCenter() then
    -- (opened from a data bar block - EllesmereUI DataBars, Titan ...: it hangs on that block - Broker.lua)
    local btn = home
    local _, cy = btn:GetCenter()
    local cx = btn:GetCenter()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    local s = btn:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local up = (cy * s) < sh * 0.45
    local left = (cx * s) > sw * 0.6
    -- (past the route's tab, when that's above or below the button)
    local room = home == anchor() and M.TabRoom(up and "above" or "below") / (menu:GetEffectiveScale() / UIParent:GetEffectiveScale()) or 0
    menu:SetPoint((up and "BOTTOM" or "TOP") .. (left and "RIGHT" or "LEFT"), btn,
      (up and "TOP" or "BOTTOM") .. (left and "RIGHT" or "LEFT"), 0, up and 6 + room or -6 - room)
  else
    menu:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
  end
  M.from = nil
end

-- ------------------------------------------------------------------ the look (settings)
-- everything the settings change, put on what's on screen
-- same: nothing about the look changed (the list opens): nothing is coloured anew
function M:ApplyLook(quiet, same)
  if not same then T.Apply() end
  measures()
  local lk = look()
  if menu then
    menu:SetScale(lk.menuScale or 1)
    menu:SetWidth(W)
    menu.ownSearch:SetSize(W - 44, 24)
    menu.info:SetWidth(W - 22)
    for i = 1, MAXROWS do if rows[i] then layoutRow(rows[i]) end end
    if not quiet and menu:IsShown() then refresh() end
  end
  if btn then btn:SetScale(I.db.button.scale or 1) end
  M:SizeBar()
  M.PaintStars(M:IsOpen() and view.mode == "favs")
  for _, b in ipairs({ menu and menu.ownSearch or false, bar and bar.box or false }) do
    if b then b.glass:SetVertexColor(T.rgba(T.c.dim)) end
  end
  M.DockGrey()
  if _G.EyeKneedTeach then _G.EyeKneedTeach:SetScale(lk.winScale or 1) end
  if I.Layout and I.Layout.Active and I.Layout:Active() then
    I.Layout:Refresh()
  elseif menu and menu:IsShown() then anchorMenu() end
end
M.Measures = function() measures(); return ROWS, ROW_H, W end

-- ------------------------------------------------------------------ settings
-- (the same way as EverArrow) How things LOOK is set in the layout mode (Layout.lua): click a box there
-- - the button, the list, the arrow, the step card, the detail window - and that thing's own settings
-- open beside it (M:ElementOptions) and change the real thing under the box while you watch.
-- The small settings window (the gear) only holds what EyeKneed does, and the ways into the layout and
-- the tour.
local settings
local function labelOf(list, cur)
  for _, e in ipairs(list) do if e.id == cur then return e.label end end
  return list[#list].label
end
-- one list of choices for every drop-down (solid, like the windows)
local dropList
local function openDrop(owner, items, current, pick)
  if dropList and dropList:IsShown() and dropList.owner == owner then dropList:Hide() return end
  if not dropList then
    dropList = CreateFrame("Frame", "EyeKneedDropList", UIParent)
    dropList:SetFrameStrata("TOOLTIP")
    dropList:EnableMouse(true)
    T.Panel(dropList, true)
    dropList.rows = {}
    if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedDropList") end
  end
  dropList.owner = owner
  for i = 1, math.max(#items, #dropList.rows) do
    local r = dropList.rows[i]
    if not r then
      r = CreateFrame("Button", nil, dropList)
      r:SetHeight(20)
      r.text = T.Text(r, 11, T.c.text)
      r.text:SetPoint("LEFT", 22, 0)
      r.check = r:CreateTexture(nil, "OVERLAY")
      r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
      r.check:SetSize(16, 16)
      r.check:SetPoint("LEFT", 3, 0)
      r.hl = r:CreateTexture(nil, "HIGHLIGHT")
      r.hl:SetAllPoints()
      r.hl:SetColorTexture(1, 1, 1, 0.1)
      r:SetScript("OnClick", function(s) dropList:Hide(); if s.fn then s.fn(s.id) end end)
      dropList.rows[i] = r
    end
    local it = items[i]
    if it then
      r.id, r.fn = it.id, pick
      r.text:SetText(it.label)
      r.check:SetShown(it.id == current)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 5, -5 - (i - 1) * 21)
      r:SetPoint("RIGHT", dropList, "RIGHT", -5, 0)
      r:Show()
    else
      r:Hide()
    end
  end
  dropList:SetSize(owner:GetWidth(), #items * 21 + 10)
  dropList:ClearAllPoints()
  dropList:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
  dropList:Show()
end

-- a form on frame f: rows are added from the top; form.y is where the next one goes
local ONOFF = { { id = true, label = "On" }, { id = false, label = "Off" } }
local pct = function(v) return math.floor(v * 100 + 0.5) .. "%" end
local function newForm(f, width)
  local form = { f = f, y = -40, updaters = {}, w = width }
  f.updaters = form.updaters
  local function refreshAll() for _, u in ipairs(form.updaters) do u() end end
  form.refresh = refreshAll
  function form.head(text)
    local h = T.Text(f, 11, T.c.dim)
    h:SetPoint("TOPLEFT", 14, form.y)
    h:SetText(text)
    form.y = form.y - 17
  end
  function form.dropdown(name, items, get, set)
    local n = T.Text(f, 11, T.c.text)
    n:SetPoint("TOPLEFT", 14, form.y - 5)
    n:SetText(name)
    local b = T.Button(f, "", 136, 22, true)
    b:SetPoint("TOPRIGHT", -14, form.y)
    b.label:ClearAllPoints()
    b.label:SetPoint("LEFT", 10, 0)
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetTexture(I.MEDIA .. "arrow4")
    b.arrow:SetSize(12, 12)
    b.arrow:SetPoint("RIGHT", -8, 0)
    b.arrow:SetRotation(math.pi)
    b.arrow:SetVertexColor(T.rgba(T.c.gold))
    b:SetScript("OnClick", function(s)
      openDrop(s, items, get(), function(id) set(id); M:ApplyLook(); refreshAll() end)
    end)
    form.updaters[#form.updaters + 1] = function() b.label:SetText(labelOf(items, get())) end
    form.y = form.y - 26
  end
  function form.slider(name, lo, hi, step, get, set, fmt)
    local n = T.Text(f, 11, T.c.text)
    n:SetPoint("TOPLEFT", 14, form.y - 2)
    n:SetText(name)
    local v = T.Text(f, 11, T.c.gold)
    v:SetPoint("TOPRIGHT", -14, form.y - 2)
    local s = CreateFrame("Slider", nil, f)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(110, 16)
    s:SetPoint("TOPRIGHT", -54, form.y)
    s:EnableMouse(true)
    s.track = s:CreateTexture(nil, "BACKGROUND")
    s.track:SetColorTexture(1, 1, 1, 0.15)
    s.track:SetHeight(4)
    s.track:SetPoint("LEFT"); s.track:SetPoint("RIGHT")
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local th = s.GetThumbTexture and s:GetThumbTexture()
    if th then th:SetSize(22, 22) end
    s:SetMinMaxValues(lo, hi)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local busy
    s:SetScript("OnValueChanged", function(_, val)
      if busy or type(val) ~= "number" then return end
      val = math.floor(val / step + 0.5) * step
      v:SetText(fmt(val))
      if math.abs((get() or 0) - val) > 0.0001 then set(val); M:ApplyLook(); v:SetText(fmt(get() or val)) end
    end)
    form.updaters[#form.updaters + 1] = function() busy = true; s:SetValue(get() or lo); busy = nil; v:SetText(fmt(get() or lo)) end
    form.y = form.y - 24
  end
  function form.note(text, lines)
    local n = T.Text(f, 10, T.c.dim)
    n:SetPoint("TOPLEFT", 14, form.y)
    n:SetWidth(width - 28)
    n:SetWordWrap(true)
    n:SetJustifyH("LEFT")
    n:SetText(text)
    form.y = form.y - (lines or 2) * 13 - 4
  end
  function form.button(text, fn)
    local b = T.Button(f, text, width - 28, 24, true)
    b:SetPoint("TOPLEFT", 14, form.y)
    b:SetScript("OnClick", function() fn(); refreshAll() end)
    form.y = form.y - 30
    return b
  end
  function form.done() f:SetHeight(-form.y + 6) end
  return form
end
local function window(name, title, width, strata)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetSize(width, 100)
  f:SetFrameStrata(strata or "DIALOG")
  T.Front(f)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) s:StartMoving() end)
  f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  T.Panel(f, true)                 -- (solid: the transparency you set never applies to these windows)
  f.title = T.Text(f, 14, T.c.gold)
  f.title:SetPoint("TOPLEFT", 14, -12)
  f.title:SetText(title)
  local close = CreateFrame("Button", nil, f)
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", -8, -8)
  close.x = T.Text(close, 15, T.c.dim)
  close.x:SetPoint("CENTER")
  close.x:SetText("x")
  close:SetScript("OnClick", function() f:Hide() end)
  return f
end
local function relayout() if I.Layout and I.Layout.Replace then I.Layout:Replace() end end

-- ------------------------------------------------------------------ the settings of one thing (layout mode)
local elemWin, elemOpen = {}, nil
local BUILD = {}
BUILD.button = function()
  local f = window("EyeKneedButtonOptions", "Button", 300, "FULLSCREEN_DIALOG")
  local form = newForm(f, 300)
  form.slider("Size", 0.6, 2.5, 0.05, function() return I.db.button.scale or 1 end, function(v) I.db.button.scale = v end, pct)
  form.dropdown("Minimap button", ONOFF, function() return not I.db.minimap.hide end,
    function(id) I.db.minimap.hide = not id; if I.Host and I.Host.RefreshMinimap then I.Host:RefreshMinimap() end end)
  form.dropdown("Locked in place", ONOFF, function() return I.db.button.locked and true or false end, function(id) I.db.button.locked = id end)
  form.y = form.y - 4
  form.button("Reset the button", function() I.db.button.scale, I.db.button.at = 1, nil; M:ApplyLook(); relayout() end)
  form.done()
  return f
end
BUILD.menu = function()
  local f = window("EyeKneedListOptions", "List", 300, "FULLSCREEN_DIALOG")
  local form = newForm(f, 300)
  form.head("Look - for all of EyeKneed's windows")
  form.dropdown("Theme", T.THEMES, function() return look().theme or "classic" end, function(id) look().theme = id end)
  form.dropdown("Borders", T.BORDERS, function() return look().border or "theme" end, function(id) look().border = id end)
  form.dropdown("Corners", { { id = "round", label = "Rounded" }, { id = "square", label = "Square" } },
    function() return look().square and "square" or "round" end, function(id) look().square = id == "square" end)
  form.slider("Transparency", 0, 0.8, 0.05, function() return 1 - (look().alpha or 1) end, function(v) look().alpha = 1 - v end, pct)
  form.y = form.y - 4
  form.head("The list")
  form.dropdown("Rows", { { id = "roomy", label = "Roomy" }, { id = "compact", label = "Compact" } },
    function() return look().compact and "compact" or "roomy" end, function(id) look().compact = id == "compact" end)
  form.slider("Size", 0.6, 1.8, 0.05, function() return look().menuScale or 1 end, function(v) look().menuScale = v end, pct)
  form.dropdown("Where it opens", { { id = "button", label = "At the button / bar" }, { id = "spot", label = "Its own spot" } },
    function() return listSpot() and "spot" or "button" end,
    function(id) if id == "button" then setListSpot(nil); relayout() elseif not listSpot() and I.Layout and I.Layout.Hold then I.Layout:Hold("menu") end end)
  form.y = form.y - 4
  form.button("Reset the list", function()
    local lk = look()
    lk.menuScale, lk.compact = 1, false
    setListSpot(nil)
    M:ApplyLook(); relayout()
  end)
  form.done()
  return f
end
BUILD.bar = function()
  local f = window("EyeKneedBarOptions", "Search bar", 300, "FULLSCREEN_DIALOG")
  local form = newForm(f, 300)
  form.slider("Size", BAR_LOW, 2.5, 0.05, function() return I.db.bar.scale or 1 end, function(v) I.db.bar.scale = v end, pct)
  form.slider("Width", BAR_MIN, 1000, 10, function() local c = I.db.bar; return math.max(BAR_MIN * (c.scale or 1), c.w or 340) end, function(v) local c = I.db.bar; c.w = math.max(BAR_MIN * (c.scale or 1), v) end,
    function(v) return math.floor(v + 0.5) .. "" end)
  form.dropdown("Minimap button", ONOFF, function() return not I.db.minimap.hide end,
    function(id) I.db.minimap.hide = not id; if I.Host and I.Host.RefreshMinimap then I.Host:RefreshMinimap() end end)
  form.dropdown("Locked in place", ONOFF, function() return I.db.button.locked and true or false end, function(id) I.db.button.locked = id end)
  form.y = form.y - 4
  form.button("Reset the search bar", function() local c = I.db.bar; c.scale, c.w, c.at = 1, 340, nil; M:ApplyLook(); relayout() end)
  form.done()
  return f
end
BUILD.win = function()
  local f = window("EyeKneedWindowOptions", "Detail window", 300, "FULLSCREEN_DIALOG")
  local form = newForm(f, 300)
  form.slider("Size", 0.6, 1.6, 0.05, function() return look().winScale or 1 end, function(v) look().winScale = v end, pct)
  form.y = form.y - 4
  form.button("Reset the window", function() look().winScale, look().winAt = 1, nil; M:ApplyLook(); relayout() end)
  form.done()
  return f
end
function M:ElementOpen() return elemOpen end
function M:CloseElementOptions()
  for _, w in pairs(elemWin) do w:Hide() end
  if dropList then dropList:Hide() end
  elemOpen = nil
end
-- open (or close, when it is open already) the settings of one thing, under its box (above it when
-- there is no room below)
function M:ElementOptions(key, box)
  if not BUILD[key] then return end
  if elemOpen == key then M:CloseElementOptions() return end
  M:CloseElementOptions()
  local f = elemWin[key]
  if not f then
    f = BUILD[key]()
    elemWin[key] = f
    f:SetScript("OnHide", function()
      if dropList then dropList:Hide() end
      if elemOpen == key then elemOpen = nil; if I.Layout and I.Layout.Select then I.Layout:Select(nil) end end
    end)
  end
  for _, u in ipairs(f.updaters) do u() end
  f:ClearAllPoints()
  local s = box and box.GetEffectiveScale and (box:GetEffectiveScale() / UIParent:GetEffectiveScale()) or 1
  local bottom = box and box:GetBottom() and box:GetBottom() * s or nil
  local cx = box and box:GetCenter()
  if bottom and cx then
    local x = cx * s
    if bottom - 46 > f:GetHeight() then
      f:SetPoint("TOP", UIParent, "BOTTOMLEFT", x, bottom - 40)
    else
      f:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x, (box:GetTop() or 0) * s + 22)
    end
  else
    f:SetPoint("CENTER")
  end
  elemOpen = key
  f:Show()
end
-- (its numbers again: changed by a grip or a reset)
function M:RefreshElementOptions()
  local f = elemOpen and elemWin[elemOpen]
  if f and f:IsShown() then for _, u in ipairs(f.updaters) do u() end end
end
-- ------------------------------------------------------------------ the small settings window (the gear)
local function buildSettings()
  local f = window("EyeKneedSettings", "EyeKneed settings", 290)
  settings = f
  f:SetScript("OnHide", function() if dropList then dropList:Hide() end end)
  if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedSettings") end
  local form = newForm(f, 290)
  form.head("On your screen")
  form.dropdown("Show EyeKneed as", { { id = false, label = "Button" }, { id = true, label = "Search bar" } }, barSet, function(id) M:SetBar(id) end)
  form.dropdown("Active route", { { id = "both", label = "Tab and ring" }, { id = "tab", label = "Tab" }, { id = "ring", label = "Ring" }, { id = "off", label = "Off" } },
    function() return look().route or "both" end, function(id) look().route = id; M.RouteLook() end)
  if I.Broker and I.Broker.Settings then I.Broker.Settings(form, ONOFF) end
  form.y = form.y - 4
  form.head("Look and layout")
  form.note("Click a box in the layout to change that thing: theme and borders on the list, the button's size and so on.", 3)
  form.button("Edit layout and look", function() f:Hide(); if I.Layout then I.Layout:Enter() end end)
  form.y = form.y - 4
  form.head("While you're led")
  form.note("EverArrow (it comes with EyeKneed) leads you: the way, flights and boats, the arrow, the line on the maps, the marker and the light. Its own settings: /everarrow.", 3)
  form.button("EverArrow's settings", function()
    f:Hide()
    if SlashCmdList and SlashCmdList.EVERARROW then pcall(SlashCmdList.EVERARROW, "") end
  end)
  form.dropdown("Learn flight times", ONOFF, function() return I.db.collect ~= false end, function(id) I.db.collect = id end)
  form.y = form.y - 4
  form.head("Auction house")
  form.dropdown("Scan it when you open it", ONOFF, function() return I.db.ahscan ~= false end, function(id) I.db.ahscan = id end)
  form.dropdown("Prices in item tooltips", ONOFF, function() return I.db.ahtip ~= false end, function(id) I.db.ahtip = id end)
  form.y = form.y - 4
  form.button("Show the guide again", function() f:Hide(); if I.Intro then I.Intro:Start() end end)
  form.button("Reset the look", function()
    local lk2 = I.db.look
    lk2.theme, lk2.alpha, lk2.border, lk2.square, lk2.compact = "classic", 1, "theme", false, false
    M:ApplyLook()
  end)
  form.done()
  f:Hide()
end
function M:ToggleSettings()
  if settings and settings:IsShown() then settings:Hide() return end
  if not settings then buildSettings() end
  for _, u in ipairs(settings.updaters) do u() end
  settings:ClearAllPoints()
  -- beside the list: on its right, or its left when there's no room
  if menu and menu:IsShown() and menu:GetRight() then
    local room = UIParent:GetWidth() - menu:GetRight() * menu:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if room > 300 then settings:SetPoint("TOPLEFT", menu, "TOPRIGHT", 6, 0) else settings:SetPoint("TOPRIGHT", menu, "TOPLEFT", -6, 0) end
  else
    settings:SetPoint("CENTER")
  end
  settings:Show()
end
function M:Parts() return { menu = menu, button = btn, bar = bar, rows = rows, settings = settings } end

-- text: what to search for. how.typing: opened by typing in the bar (its text and focus stay as they are);
-- how.favs: with the favourites
openList = function(text, how)
  if not I.ready then return end
  if not C:Build() then
    I:Print("ForeverDB isn't installed or enabled - EyeKneed needs it for its data (CurseForge: ForeverDB).")
    return
  end
  how = how or {}
  if bar then bar.noData = nil end
  measures()
  if not menu then buildMenu() end
  -- the bar's search box, or the list's own (the button, a data bar's block, the bar hidden)
  local was = onBar
  onBar = barOn() and bar ~= nil and bar:IsVisible() and not M.from
  if was and not onBar and bar then bar.typed = nil; setText(bar.box, "") end
  menu.search = onBar and bar.box or menu.ownSearch
  menu.ownSearch:SetShown(not onBar); menu.star:SetShown(not onBar)
  if bar then bar.typed = how.typing and true or nil end
  M:ApplyLook(true, true)
  if opts then opts:Hide() end
  candCache = {}
  view.mode, view.query, view.offset = how.favs and "favs" or "root", nil, 0
  listHome = nil
  view.keyMode, view.sel = nil, nil
  anchorMenu()
  menu:Show()
  if not how.typing then setText(menu.search, text or "") end
  refresh()
  if text and text ~= "" and not how.quiet then menu.search:SetFocus() end
end
-- (quiet: the cursor isn't taken - somebody may be typing in the chat)
function M:Open(text, quiet) openList(text, quiet and { quiet = true } or nil) end
function M:Close()
  if not menu then return end
  M.DropDrag()
  menu.search:ClearFocus(); menu:Hide()
end
function M:IsOpen() return menu and menu:IsShown() or false end
function M:Toggle() if M:IsOpen() then M:Close() else M:Open() end end
I:On("IN_STOPPED", function() I.After(0, function() if menu and menu:IsShown() then paint() end end) end)
I:On("IN_AIM", function() I.After(0, function() if menu and menu:IsShown() then paint() end end) end)

-- ------------------------------------------------------------------ options (right-click)
local OPTS = {
  { "Stop tracking", function() TK:Stop("you") end, show = function() return TK:Current() ~= nil end },
  { "Sounds", get = function() return I.db.sound end, set = function(v) I.db.sound = v end },
  { "Settings, layout and look", function() M:Open(); M:ToggleSettings() end },
  { "Reset the list's order", function() M:ResetOrder() end, show = function() return I.db.order ~= nil end },
  { "Take it off the data bar", function() I.db.dock.on = false; if I.Broker then I.Broker.Tick() end end, show = function() return docked ~= nil end },
  { "Search bar instead of the button", get = barSet, set = function(v) M:SetBar(v) end, show = function() return not docked end },
  { "Lock it in place", get = function() return I.db.button.locked end, set = function(v) I.db.button.locked = v end, show = function() return not docked end },
  -- (these two leave the options open and where they are: one click after another, and never by accident on "Hide it")
  { "Bigger", function() M:Bigger(0.15) end, stay = true, show = function() return not docked end },
  { "Smaller", function() M:Bigger(-0.15) end, stay = true, show = function() return not docked end },
  { "Hide it  (/eyekneed button)", function() M:ShowButton(false) end, gap = 10,
    show = function() return not docked or (docked.room and docked.pad > 0) or false end },          -- (never both the box and the icon gone)
}
local function showOpts()
  if not opts then
    opts = CreateFrame("Frame", "EyeKneedOptions", UIParent)
    opts:SetFrameStrata("DIALOG")
    T.Front(opts)
    opts:EnableMouse(true)
    opts:SetClampedToScreen(true)
    T.Panel(opts)
    opts.rows = {}
    if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedOptions") end
  end
  if menu then M:Close() end
  local y, n = -8, 0
  for i, o in ipairs(OPTS) do
    local r = opts.rows[i]
    if not r then
      r = CreateFrame("Button", nil, opts)
      r:SetSize(214, 20)
      r.text = T.Text(r, 11, T.c.text)
      r.text:SetPoint("LEFT", 24, 0)
      r.check = r:CreateTexture(nil, "OVERLAY")
      r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
      r.check:SetSize(18, 18)
      r.check:SetPoint("LEFT", 3, 0)
      r.hl = r:CreateTexture(nil, "HIGHLIGHT")
      r.hl:SetAllPoints()
      r.hl:SetColorTexture(1, 1, 1, 0.08)
      r:SetScript("OnClick", function(s)
        local d = s.opt
        if d.stay then d[2]() elseif d.set then d.set(not d.get()); showOpts() else opts:Hide(); d[2]() end
      end)
      opts.rows[i] = r
    end
    r.opt = o
    if o.show == nil or o.show() then
      r.text:SetText(o[1])
      r.check:SetShown(o.get and o.get() and true or false)
      y = y - (o.gap or 0)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 6, y)
      r:Show()
      y, n = y - 21, n + 1
    else
      r:Hide()
    end
  end
  opts:SetSize(226, 8 - y)
  opts:ClearAllPoints()
  local btn = anchor()
  if btn and btn:IsShown() and btn:GetCenter() then
    local _, cy = btn:GetCenter()
    local up = cy * btn:GetEffectiveScale() / UIParent:GetEffectiveScale() < UIParent:GetHeight() * 0.45
    opts:SetPoint(up and "BOTTOMLEFT" or "TOPLEFT", btn, up and "TOPLEFT" or "BOTTOMLEFT", 0, up and 6 or -6)
  else
    opts:SetPoint("CENTER")
  end
  opts:Show()
  -- (held to the screen, not to the button or bar: it stays under the mouse while that gets bigger or smaller)
  local left, top = opts:GetLeft(), opts:GetTop()
  if left and top then
    opts:ClearAllPoints()
    opts:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  end
end
M.ShowOptions = showOpts

-- ------------------------------------------------------------------ the button
-- the icon with its glow, clicks, tooltip and the soft pulse while something is being tracked: the button, and
-- the small one on the search bar
local function dress(b, size)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b.ring = b:CreateTexture(nil, "BACKGROUND")
  b.ring:SetTexture(I.MEDIA .. "glow")
  b.ring:SetPoint("CENTER")
  b.ring:SetSize(size * 1.7, size * 1.7)
  b.ring:SetVertexColor(T.c.teal[1], T.c.teal[2], T.c.teal[3], 0)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetTexture(I.MEDIA .. "icon")
  b.icon:SetAllPoints()
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetTexture(I.MEDIA .. "glow")
  b.hl:SetPoint("CENTER")
  b.hl:SetSize(size * 1.52, size * 1.52)
  b.hl:SetBlendMode("ADD")
  b.hl:SetVertexColor(T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.6)
  b:SetScript("OnClick", function(s, mouse)
    if mouse == "RightButton" then
      if opts and opts:IsShown() then opts:Hide() else showOpts() end
    elseif s.stops then
      M:StopRoute()               -- (only the ring, no tab: the icon is the stop button)
    else
      M:Toggle()
    end
  end)
  b:SetScript("OnEnter", function(s)
    if s.stopFace and s.stops then s.stopFace:Show() end
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine("EyeKneed", T.c.teal[1], T.c.teal[2], T.c.teal[3])
    local a = TK:Current()
    if a then GameTooltip:AddLine("Tracking: " .. (a.label or ""), T.c.gold[1], T.c.gold[2], T.c.gold[3], true) end
    GameTooltip:AddLine(s.stops and "Left-click: stop the route" or "Left-click: what do you need?", 1, 1, 1)
    local key = M.FindKey()
    if key then GameTooltip:AddLine(((GetBindingText and GetBindingText(key)) or key) .. ": type what you need", 1, 1, 1) end
    GameTooltip:AddLine("Right-click: options" .. (a and " / stop" or ""), 1, 1, 1)
    if not I.db.button.locked then
      GameTooltip:AddLine(s == btn and "Drag to move" or "Drag to move, drag the corner to resize", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(s) if s.stopFace then s.stopFace:Hide() end GameTooltip:Hide() end)
  local t = 0
  b:SetScript("OnUpdate", function(s, el)
    if not TK:Current() then
      if s.pulsing then s.pulsing = nil; s.ring:SetVertexColor(T.c.teal[1], T.c.teal[2], T.c.teal[3], 0) end
      return
    end
    t = t + el
    s.pulsing = true
    s.ring:SetVertexColor(T.c.teal[1], T.c.teal[2], T.c.teal[3], 0.35 + 0.3 * math.sin(t * 3))
  end)
end
local function buildButton()
  local cfg = I.db.button
  btn = CreateFrame("Button", "EyeKneedButton", UIParent)
  btn:SetSize(46, 46)
  btn:SetScale(cfg.scale or 1)
  btn:SetFrameStrata("MEDIUM")
  btn:SetMovable(true)
  btn:SetClampedToScreen(true)
  T.Place(btn, cfg.at, "CENTER", 320, -140)
  dress(btn, 46)
  btn:SetScript("OnDragStart", function(s) if not cfg.locked then s:StartMoving() end end)
  btn:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    cfg.at = T.SaveSpot(s)
    if menu and menu:IsShown() then anchorMenu() end
  end)
end

-- ------------------------------------------------------------------ the search bar
-- I.db.bar = { on, w = its width on the screen, scale = its height / 34, at, menuAt }
function M.BarSize()
  local c = I.db.bar
  return math.max(BAR_MIN, (c.w or 340) / (c.scale or 1)), BAR_H
end
function M:SizeBar()
  if not bar or docked then return end
  bar:SetScale(I.db.bar.scale or 1)
  bar:SetSize(M.BarSize())
end
-- its top left corner and size on the screen (UIParent units): kept, and put on the bar
function M:BarResize(left, top, w, h)
  if docked then return end
  local c = I.db.bar
  c.scale = math.floor(math.max(BAR_LOW, math.min(2.5, h / BAR_H)) * 100 + 0.5) / 100
  c.w = math.floor(math.max(BAR_MIN * c.scale, math.min(1000, w)) + 0.5)
  c.at = { "TOPLEFT", left / c.scale, (top - (UIParent:GetHeight() or 900)) / c.scale }
  M:SizeBar()
end
local function screenRect(f)
  local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
  return (f:GetLeft() or 0) * s, (f:GetTop() or 0) * s, (f:GetRight() or 0) * s, (f:GetBottom() or 0) * s
end
local function placeBar() if not bar or docked then return end T.Place(bar, I.db.bar.at, "CENTER", 0, -180) end
-- (made smaller than it may be now: back to a size you can see and grab, its corner where it was)
local function healBar()
  local c = I.db.bar
  local s = c.scale or 1
  if s < BAR_LOW then
    if c.at then c.at = { c.at[1], (c.at[2] or 0) * s / BAR_LOW, (c.at[3] or 0) * s / BAR_LOW } end
    c.scale = BAR_LOW
  end
  c.w = math.max(c.w or 340, BAR_MIN * (c.scale or 1))
end
local function buildBar()
  healBar()
  bar = CreateFrame("Frame", "EyeKneedBar", UIParent)
  bar:SetFrameStrata("HIGH")          -- (over action bars and unit frames: a small one could lie behind them; the list is DIALOG)
  bar:SetMovable(true)
  bar:SetClampedToScreen(true)
  M:SizeBar()
  placeBar()
  local function start() if not I.db.button.locked and not docked then bar.moving = true; bar:StartMoving() end end
  local function stop()
    if not bar.moving then return end
    bar.moving = nil
    bar:StopMovingOrSizing()
    I.db.bar.at = T.SaveSpot(bar)
    if menu and menu:IsShown() then anchorMenu() end
  end
  local function handle(f)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", start)
    f:SetScript("OnDragStop", stop)
  end
  -- the button, shrunk down beside the box
  local icon = CreateFrame("Button", nil, bar)
  bar.icon = icon
  icon:SetSize(32, 32)
  icon:SetPoint("LEFT", 0, 0)
  dress(icon, 32)
  handle(icon)
  -- the box and the star, as on top of the list
  local p = CreateFrame("Frame", nil, bar)
  bar.panel = p
  p:SetPoint("TOPLEFT", 36, 0)
  p:SetPoint("BOTTOMRIGHT", 0, 0)
  p:EnableMouse(true)
  T.Panel(p)
  handle(p)
  local box, star = makeSearch(p, "EyeKneedBarSearch")
  bar.box, bar.star = box, star
  star:SetPoint("RIGHT", -5, 0)
  box:SetHeight(24)
  box:SetPoint("LEFT", 5, 0)
  box:SetPoint("RIGHT", star, "LEFT", -4, 0)
  -- over the box while you're not typing: a click starts typing, a drag moves the bar, right-click the options
  local cover = CreateFrame("Button", nil, p)
  bar.cover = cover
  cover:SetAllPoints(box)
  cover:SetFrameLevel((box:GetFrameLevel() or 1) + 3)
  cover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  handle(cover)
  -- (locked: a click that slipped a little is still a click)
  cover:SetScript("OnDragStart", function() if I.db.button.locked or docked then box:SetFocus() else start() end end)
  cover:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then
      if opts and opts:IsShown() then opts:Hide() else showOpts() end
    else
      if opts then opts:Hide() end
      box:SetFocus()
    end
  end)
  box:HookScript("OnEditFocusGained", function()
    cover:Hide()
    I.After(0, function() if C:Build() then C:Ready() end end)          -- (ForeverDB is loaded now, not at the first letter)
  end)
  box:HookScript("OnEditFocusLost", function() cover:Show() end)
  box:SetScript("OnTextChanged", function(s)
    local t = s:GetText()
    s.hint:SetShown(t == "")
    if t == s.last then return end
    s.last = t
    local open = onBar and M:IsOpen()
    if blank(t) then
      -- nothing typed any more: the finds go; a list the icon opened shows its own rows again
      if not open then return end
      if bar.typed then menu:Hide() return end
    elseif not open then
      if bar.noData then return end
      openList(nil, { typing = true })
      bar.noData = not M:IsOpen() or nil          -- (no ForeverDB: said once, not at every letter)
      return
    end
    view.mode, view.query, view.offset = "root", nil, 0
    view.typed = GetTime and GetTime() or 0
    I.Throttle("search", 0.15, refresh)
  end)
  -- the list on the bar, for what stands in the box (a key can come before the box says that its text changed)
  local function bring()
    if onBar and M:IsOpen() then return true end
    if bar.noData then return false end
    if blank(box:GetText()) then openList("") else openList(nil, { typing = true }) end
    bar.noData = not M:IsOpen() or nil
    return M:IsOpen()
  end
  -- Escape: out of the bar in one go
  box:SetScript("OnEscapePressed", function(s) setText(s, ""); s:ClearFocus(); if onBar then M:Close() end end)
  box:SetScript("OnEnterPressed", function(s)
    local open = onBar and M:IsOpen()
    if blank(s:GetText()) and not (open and view.sel) then s:ClearFocus() return end
    if not bring() or goPicked() then s:ClearFocus() end
  end)
  arrows(box, function(d)
    -- (no list yet: Down brings it, its first row picked)
    if d < 0 and not (onBar and M:IsOpen()) then return end
    if bring() then pick(d) end
  end)
  star:SetScript("OnClick", function()
    box:ClearFocus()
    if onBar and M:IsOpen() and view.mode == "favs" then M:Close() else openList("", { favs = true }) end
  end)
  -- the grip in the corner: sideways the width, up and down the size
  local g = CreateFrame("Button", nil, bar)
  bar.grip = g
  g:SetSize(16, 16)
  g:SetPoint("BOTTOMRIGHT", 7, -7)
  g:SetFrameLevel((bar:GetFrameLevel() or 1) + 12)
  g.tex = g:CreateTexture(nil, "OVERLAY")
  g.tex:SetAllPoints()
  g.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g.hl = g:CreateTexture(nil, "HIGHLIGHT")
  g.hl:SetAllPoints()
  g.hl:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:Hide()
  local function done(s)
    if not s.left then return end
    s.left = nil
    s:SetScript("OnUpdate", nil)
    if menu and menu:IsShown() then anchorMenu() end
  end
  g:SetScript("OnMouseDown", function(s)
    local x, y = GetCursorPosition()
    local us = UIParent:GetEffectiveScale()
    local left, top, right, bottom = screenRect(bar)
    s.left, s.top = left, top
    s.dx, s.dy = right - x / us, bottom - y / us         -- (from the cursor to the corner itself)
    s:SetScript("OnUpdate", function(self)
      local cx, cy = GetCursorPosition()
      M:BarResize(self.left, self.top, cx / us + self.dx - self.left, self.top - (cy / us + self.dy))
      placeBar()
    end)
  end)
  g:SetScript("OnMouseUp", done)
  g:SetScript("OnHide", done)
  -- (only there while the mouse is at the bar)
  local t = 0
  bar:SetScript("OnUpdate", function(s, el)
    t = t + el
    if t < 0.1 then return end
    t = 0
    if docked then g:Hide() return end
    g:SetShown(g.left ~= nil or (not I.db.button.locked and not s.moving and not (I.Layout and I.Layout:Active())
      and not (I.Ellesmere and I.Ellesmere.unlock) and s:IsMouseOver(6, -10, -6, 10)) or false)
  end)
end
-- a click anywhere else: you're walking again, not typing
I:On("GLOBAL_MOUSE_DOWN", function()
  for _, box in ipairs({ bar and bar.box or false, menu and menu.ownSearch or false }) do
    if box and box:HasFocus() and not box:IsMouseOver() then box:ClearFocus() end
  end
end)

-- (for EllesmereUI's Unlock Mode, which wants the frame at login: made hidden when it isn't in use)
function M.BarFrame()
  if not bar then buildBar(); bar:Hide() end
  return bar
end
-- ---- the search box on a data bar: the bar's own box, laid over EyeKneed's block in the data bar's dark look. The block itself
-- draws the icon beside it (Broker.lua: its colour, its tooltip, its clicks)
local EDGE, EDGE_ON, GREY = { 0.23, 0.27, 0.30 }, { 0.05, 0.82, 0.62 }, { 0.66, 0.69, 0.71 }
local function accentOf()
  local e = rawget(_G, "EllesmereUI")
  if type(e) == "table" and type(e.GetAccentColor) == "function" then
    local ok, r, g, b = pcall(e.GetAccentColor)
    if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
  end
  return EDGE_ON[1], EDGE_ON[2], EDGE_ON[3]
end
local function edge(on)
  local s = bar and bar.skin
  if not s then return end
  local r, g, b = EDGE[1], EDGE[2], EDGE[3]
  if on then r, g, b = accentOf() end
  for _, t in ipairs(s.edges) do t:SetColorTexture(r, g, b, 1) end
end
-- where you're being led and how far, or the count of the farming route, in the empty box; the x beside it stops it
local function paintLed()
  local s = bar and bar.skin
  if not s then return end
  local box = bar.box
  local name, info, r
  if docked and docked.box and not box:HasFocus() and blank(box:GetText()) then
    name, info, _, r = M.RouteNow()
    local a = TK:Current()
    if name and r then name = name:gsub(", stop %d+ of %d+$", "") elseif name and a then name = a.what or a.label or name end
  end
  s.led:SetShown(name ~= nil)
  box.glass:SetShown(name == nil)
  box.hint:SetShown(name == nil and box:GetText() == "")
  if not name then return end
  if s.info:GetText() ~= info then s.info:SetText(info) end
  local room = (box:GetWidth() or 0) - 8 - 24 - (info ~= "" and (s.info:GetStringWidth() or 0) + 6 or 0)
  if s.name:GetText() ~= name or s.room ~= room then
    s.room = room
    s.name:SetText(name)
    local w = s.name.GetUnboundedStringWidth and s.name:GetUnboundedStringWidth() or s.name:GetStringWidth() or 0
    s.name:SetWidth(math.max(10, math.min(room, w + 1)))
  end
end
local function buildSkin()
  local box = bar.box
  local s = { edges = {}, all = {} }
  bar.skin = s
  local bg = box:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  bg:SetColorTexture(0.11, 0.133, 0.149, 1)
  s.all[1] = bg
  for i, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local t = box:CreateTexture(nil, "BORDER")
    t:SetPoint(e[1]); t:SetPoint(e[2])
    if i < 3 then t:SetHeight(1) else t:SetWidth(1) end
    s.edges[i], s.all[i + 1] = t, t
  end
  local led = CreateFrame("Frame", nil, box)
  s.led = led
  led:SetAllPoints()
  led:SetFrameLevel((bar.cover:GetFrameLevel() or 1) + 2)
  led:Hide()
  s.name, s.info = led:CreateFontString(nil, "OVERLAY"), led:CreateFontString(nil, "OVERLAY")
  for _, fs in ipairs({ s.name, s.info }) do
    fs:SetFont(T.FONT, 12, "")
    fs:SetTextColor(1, 1, 1, 1)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
  end
  s.name:SetPoint("LEFT", 8, 0)
  s.info:SetPoint("LEFT", s.name, "RIGHT", 6, 0)
  local x = CreateFrame("Button", nil, led)
  s.x = x
  x:SetSize(22, 22)
  x:SetPoint("RIGHT", 0, 0)
  x.t = x:CreateTexture(nil, "ARTWORK")
  x.t:SetTexture("Interface\\Buttons\\UI-StopButton")
  x.t:SetSize(13, 13)
  x.t:SetPoint("CENTER")
  x.t:SetVertexColor(GREY[1], GREY[2], GREY[3], 1)
  x:SetScript("OnEnter", function(b)
    b.t:SetVertexColor(1, 1, 1, 1)
    GameTooltip:SetOwner(b, "ANCHOR_TOP")
    GameTooltip:SetText("Stop", 1, 1, 1)
    GameTooltip:Show()
  end)
  x:SetScript("OnLeave", function(b) b.t:SetVertexColor(GREY[1], GREY[2], GREY[3], 1); GameTooltip:Hide() end)
  x:SetScript("OnClick", function() GameTooltip:Hide(); M:StopRoute(); paintLed() end)
  box:HookScript("OnEditFocusGained", function() if docked then edge(true); paintLed() end end)
  box:HookScript("OnEditFocusLost", function() s.lostAt = GetTime(); if docked then edge(false); paintLed() end end)
  -- (a data bar that hides once the mouse is off it, or in a fight, while you type: the list goes on with a box of its own)
  box:HookScript("OnHide", function()
    if not (docked and docked.box and onBar and M:IsOpen()) or blank(box:GetText()) or not UIParent:IsShown() then return end
    -- (the cursor only when you were typing: the game may take it from the box just before this. Never while you walk or fight)
    local typing = box:HasFocus() or s.lostAt == GetTime()
    I.After(0, function()
      local t = box:GetText()
      if docked and docked.box and not bar:IsVisible() and M:IsOpen() and not blank(t) then openList(t, not typing and { quiet = true } or nil) end
    end)
  end)
end
-- (its grey, not the theme's: after the look changed too)
function M.DockGrey()
  if not (docked and bar) then return end
  bar.box.hint:SetTextColor(GREY[1], GREY[2], GREY[3], 1)
  bar.box.glass:SetVertexColor(GREY[1], GREY[2], GREY[3], 1)
end
-- the box dressed for the data bar (font: the block's own), or as EyeKneed's own bar again
local function dressBar(font)
  local on, box, p, star = font ~= nil, bar.box, bar.panel, bar.star
  if on and not bar.skin then buildSkin() end
  local s = bar.skin
  if not s then return end
  for _, t in ipairs({ p.__fill, p.__border, box.bg, box.__border }) do t:SetShown(not on) end
  for _, t in ipairs(s.all) do t:SetShown(on) end
  bar.icon:SetShown(not on); star:SetShown(not on)
  if not on then s.led:Hide(); box.glass:Show() end
  p:ClearAllPoints(); box:ClearAllPoints(); box.glass:ClearAllPoints(); box.hint:ClearAllPoints()
  bar:SetClampedToScreen(not on)
  if on then
    p:SetAllPoints(bar)
    box:SetAllPoints(p)
    box:SetFont(font[1], font[2], font[3])
    box.hint:SetFont(font[1], font[2], font[3]); s.name:SetFont(font[1], font[2], font[3]); s.info:SetFont(font[1], font[2], font[3])
    s.room = nil
    box:SetTextColor(1, 1, 1, 1)
    box:SetTextInsets(8, 24, 0, 0)
    M.DockGrey()
    box.glass:SetPoint("RIGHT", -7, -1)
    box.hint:SetPoint("LEFT", 8, 0); box.hint:SetPoint("RIGHT", -24, 0)
    box.hint:SetText("Search...")
    edge(box:HasFocus())
  else
    p:SetPoint("TOPLEFT", 36, 0); p:SetPoint("BOTTOMRIGHT", 0, 0)
    box:SetHeight(24)
    box:SetPoint("LEFT", 5, 0); box:SetPoint("RIGHT", star, "LEFT", -4, 0)
    box:SetFont(T.FONT, 12, "")
    box.hint:SetFont(T.FONT, 11, "")
    box:SetTextColor(T.rgba(T.c.text))
    box:SetTextInsets(26, 8, 0, 0)
    box.hint:SetTextColor(T.rgba(T.c.dim)); box.glass:SetVertexColor(T.rgba(T.c.dim))
    box.glass:SetPoint("LEFT", 7, -1)
    box.hint:SetPoint("LEFT", 26, 0); box.hint:SetPoint("RIGHT", -6, 0)
    box.hint:SetText("I need...  (type to search)")
    box.hint:SetShown(box:GetText() == "")
  end
end
-- the button or the bar, as set
local function present()
  if docked then
    if docked.box and not bar then buildBar() end
    if btn then btn:Hide() end
    if bar and not docked.box then bar.box:ClearFocus() end
    if bar then bar:SetShown(docked.box and true or false) end
    return
  end
  local on, asBar = I.db.button.shown and true or false, barOn()
  if on and asBar and not bar then buildBar() end
  if on and not asBar and not btn then buildButton() end
  if bar then
    if not (on and asBar) then bar.box:ClearFocus() end
    bar:SetShown(on and asBar)
  end
  if btn then btn:SetShown(on and not asBar) end
end
-- onto EyeKneed's block in a data bar (d = { content, button, box, pad = from the button's left to the box, font }), nil = back on
-- the screen. Asked again and again (Broker.lua): only what changed is done
function M:Dock(d)
  if not d then
    if not docked then return end
    M:Close()
    docked = nil
    if bar then
      setText(bar.box, ""); bar.box:ClearFocus()
      bar:SetParent(UIParent)
      bar:SetFrameStrata("HIGH")
      bar:SetHeight(BAR_H)
      dressBar(nil)
      M:SizeBar(); placeBar()
    end
    present()
    M.RouteLook()
    return
  end
  local was = docked
  if was and was.content == d.content and was.button == d.button and (was.box and true) == (d.box and true) and was.pad == d.pad
    and was.h == d.h and was.room == d.room and was.space == d.space and was.font[1] == d.font[1] and was.font[2] == d.font[2] and was.font[3] == d.font[3]
    and (not d.box or bar:GetParent() == d.content) then return end
  if not was or was.content ~= d.content or (was.box and true) ~= (d.box and true) then M:Close() end
  docked = d
  present()
  if d.box then
    bar:SetParent(d.content)                        -- (it shows, hides, fades and grows with the block)
    bar:SetFrameStrata(d.content:GetFrameStrata())
    bar:SetFrameLevel((d.button:GetFrameLevel() or 1) + 3)
    bar:SetScale(1)
    bar:ClearAllPoints()
    bar:SetHeight(d.h)
    bar:SetPoint("LEFT", d.button, "LEFT", d.pad, 0)
    bar:SetPoint("RIGHT", d.button, "RIGHT", 0, 0)
    dressBar(d.font)
    bar:Show()
  end
  M.RouteLook()
end
-- the button turned into a search bar, or back
function M:SetBar(on)
  on = on and true or false
  if on == barSet() then return end
  if docked then I.db.bar.on = on; I.db.button.shown = true return end         -- (seen once it's off the data bar)
  if I.Layout and I.Layout.Active and I.Layout:Active() then I:Print("Press Done in the layout first.") return end
  local open = M:IsOpen()
  M:Close()
  local c = I.db.bar
  if on and not c.at and btn and btn:IsShown() and btn:GetLeft() then
    -- the first time: its icon where the button was
    local s = c.scale or 1
    local left, top, right, bottom = screenRect(btn)
    if left + (c.w or 340) > UIParent:GetWidth() then left = math.max(0, right - (c.w or 340)) end
    c.at = { "TOPLEFT", left / s, ((top + bottom + BAR_H * s) / 2 - (UIParent:GetHeight() or 900)) / s }
  end
  c.on = on
  I.db.button.shown = true
  present()
  placeBar()
  if open then M:Open() end
end
function M:ShowButton(on)
  -- (on a data bar: the search box folded away, or back)
  if docked then
    if docked.room then I.db.dock.fold = not on end
    if I.Broker then I.Broker.Tick(true) end
    return
  end
  if not on and barOn() then M:Close() end
  I.db.button.shown = on and true or false
  present()
  if not on then
    I:Print((barOn() and "Search bar" or "Button") .. " hidden. /eyekneed opens the list, /eyekneed button brings it back.")
  end
end
function M:ToggleButton()
  if docked then M:ShowButton(I.db.dock.fold and true or false) else M:ShowButton(not I.db.button.shown) end
end
function M:ButtonScale(s)
  I.db.button.scale = s
  if btn then btn:SetScale(s) end
end
-- a step bigger or smaller (the options)
function M:Bigger(d)
  if not barOn() then
    local c = I.db.button
    local s = math.max(0.6, math.min(2.5, (c.scale or 1) + d))
    if btn and btn:GetLeft() then
      -- (round its middle: it doesn't wander off)
      local left, top, right, bottom = screenRect(btn)
      c.at = { "TOPLEFT", (left + right) / 2 / s - 23, ((top + bottom) / 2 - (UIParent:GetHeight() or 900)) / s + 23 }
      M:ButtonScale(s)
      T.Place(btn, c.at, "CENTER", 320, -140)
      return
    end
    return M:ButtonScale(s)
  end
  if not bar then return end
  local left, top, right, bottom = screenRect(bar)
  local s = I.db.bar.scale or 1
  local k = math.max(BAR_LOW, math.min(2.5, s + d)) / s
  M:BarResize(left, top, (right - left) * k, (top - bottom) * k)
  placeBar()
end

-- ------------------------------------------------------------------ the running route, on the button and the bar
-- (user 2026-12-25: "Need a indicator on the addon in searchbar mode and button mode that shows when a route is active with a way to
-- cancel it"; of the drafts "3 and 1, with 1 make sure it swaps from top and bottom depending on if it is either touching the edge of a
-- screen or touching another ui element") - 3 = a ring round the icon that fills up, 1 = a tab with the name, the number and an X.
-- look().route: both (default) / tab / ring / off. With only the ring the icon itself is the stop button.
local TAB_H, TAB_BTN_H, TAB_GAP = 27, 40, 4
local tab, tabSide, tabHost
local far = {}                   -- { aim = what it was measured for, d = the farthest away you were from it }
-- what runs: its name, its number, how much is done; nothing = nil
local function routeNow()
  local U, a = I.Run, TK:Current()
  local r = U and U.Current and U.Current()
  local name, info, part, to, id
  if r then
    name, info, part, to = U.Brief()
    id = r
  elseif a then
    local z = a.pt and D:ZoneName(a.pt)
    name, to, id = a.label or "", a.pt, a
    if z and not name:find(z, 1, true) then name = name .. " in " .. z end
  else
    far.id = nil
    return
  end
  if to then
    local here = D:PlayerPos()
    local d = here and here.i == to.i and D.Dist(here, to) or nil
    if far.id ~= id then far.id, far.d = id, nil end
    if d then
      if not far.d or d > far.d then far.d = d end
      info, part = I.Yards(d), far.d > 0 and 1 - d / far.d or 1
    else
      info, part = here and "far away" or "", 0
    end
  end
  return name, info or "", math.max(0, math.min(1, part or 0)), r
end
M.RouteNow = routeNow
-- the X (and the icon, when there's only the ring): a farming route asks first
function M:StopRoute()
  local U = I.Run
  local r = U and U.Current and U.Current()
  if not r then TK:Stop("you") return end
  local function finish() if U.Current() == r then U.Finish("ended") end end
  if not (I.Teach and I.Teach.Confirm) then finish() return end
  local name, info = U.Brief()
  I.Teach:Confirm("Stop the farming route?\n|cff" .. T.HEX.gold .. (name or "") .. "|r" .. (info and info ~= "" and ("  " .. info) or ""),
    "Stop it", finish, nil, "Keep going")
end

-- ---- the ring: forty short lines round the icon, lit as far as you've come
local SEG = 40
local function ringOf(b)
  if b.route then return b.route end
  local small = b ~= btn
  local radius, thick, inner = small and 15.5 or 29, small and 2.5 or 4, small and 21 or 40
  local f = CreateFrame("Frame", nil, b)
  b.route = f
  f:SetAllPoints()
  f:EnableMouse(false)
  f.seg, f.inner = {}, inner
  for i = 1, SEG do
    local l = f:CreateLine(nil, "OVERLAY")
    l:SetThickness(thick)
    local a0, a1 = (i - 1) / SEG * 2 * math.pi, (i + 0.15) / SEG * 2 * math.pi
    l:SetStartPoint("CENTER", f, math.sin(a0) * radius, math.cos(a0) * radius)
    l:SetEndPoint("CENTER", f, math.sin(a1) * radius, math.cos(a1) * radius)
    f.seg[i] = l
  end
  -- the stop face: the mouse on the icon, when there's no tab with an X
  local s = CreateFrame("Frame", nil, f)
  b.stopFace = s
  s:SetSize(radius * 1.72, radius * 1.72)
  s:SetPoint("CENTER")
  s:EnableMouse(false)
  T.RFill(s, { 0.66, 0.23, 0.19, 1 }, radius * 0.86)
  local e = radius * 0.32
  for _, p in ipairs({ { -e, -e, e, e }, { -e, e, e, -e } }) do
    local l = s:CreateLine(nil, "OVERLAY")
    l:SetThickness(small and 2.5 or 4)
    l:SetColorTexture(1, 1, 1, 1)
    l:SetStartPoint("CENTER", s, p[1], p[2])
    l:SetEndPoint("CENTER", s, p[3], p[4])
  end
  s:Hide()
  return f
end
local function setRing(b, part, stops)
  local f = part and ringOf(b) or b.route
  if not f then return end
  if part then
    local lit = math.floor(part * SEG + 0.5)
    if f.lit ~= lit then
      f.lit = lit
      for i, l in ipairs(f.seg) do
        if i <= lit then l:SetColorTexture(T.c.teal[1], T.c.teal[2], T.c.teal[3], 1) else l:SetColorTexture(0.05, 0.05, 0.06, 0.85) end
      end
    end
  end
  b.stops = part and stops or nil
  -- (the mouse was on it already)
  if b.stops and b.stopFace and not b.stopFace:IsShown() and b:IsMouseOver() then b.stopFace:Show() end
  if not b.stops and b.stopFace then b.stopFace:Hide() end
  if f:IsShown() ~= (part ~= nil) or not f.dressed then
    f.dressed = true
    f:SetShown(part ~= nil)
    b.icon:ClearAllPoints()
    if part then b.icon:SetPoint("CENTER"); b.icon:SetSize(f.inner, f.inner) else b.icon:SetAllPoints() end
  end
end

-- ---- the tab
-- its places, the first free one is taken; on the search bar under or over it, at the button beside it before that
local PLACES = { bar = { "below", "above" }, button = { "right", "left", "below", "above" } }
local function tabSize(b)
  if b == bar then return (M.BarSize()) - 36, TAB_H end
  return tab.w or 120, TAB_BTN_H
end
-- where it would lie, on the screen (UIParent units): left, bottom, right, top
local function placeRect(b, side)
  local s = b:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local l, bo, r, t = b:GetLeft(), b:GetBottom(), b:GetRight(), b:GetTop()
  if not (l and bo and r and t) then return end
  local w, h = tabSize(b)
  local out = b ~= bar and 8 or 0                    -- (the ring stands out round the button)
  if b == bar then l = l + 36
  elseif side == "right" then l, bo = r + out + TAB_GAP, (bo + t - h) / 2
  elseif side == "left" then l, bo = l - out - TAB_GAP - w, (bo + t - h) / 2
  else l = (l + r - w) / 2 end
  if side == "below" then bo = bo - out - TAB_GAP - h elseif side == "above" then bo = t + out + TAB_GAP end
  return l * s, bo * s, (l + w) * s, (bo + h) * s
end
-- what else is on the screen there. All frames of the game are looked through a little at a time (at most a third of a millisecond a
-- frame), again every two seconds, never in a fight: only what is really drawn counts, and nothing hidden, anchored to a creature, bigger than
-- a third of the screen, or a tooltip
local scan = { hit = {}, free = {} }
local clock = debugprofilestop or function() return 0 end
local function startScan() if scan.dead then return end scan.on, scan.f, scan.now, scan.rects, scan.hurry = true, nil, {}, nil, true end
local SKIP_STRATA = { TOOLTIP = true, FULLSCREEN = true, FULLSCREEN_DIALOG = true, WORLD = true }
local PAINTS = { Minimap = true, PlayerModel = true, DressUpModel = true, ModelScene = true, Model = true }      -- (draw without a texture)
local function yes(f, fn) if not f[fn] then return false end local v = f[fn](f); return I.Secret(v) or v and true or false end
local function drawnRegion(x, r)
    if yes(x, "IsAnchoringRestricted") or yes(x, "IsAnchoringSecret") then return false end
    if x.IsShown and x:IsShown() and x:GetAlpha() > 0.05 and x:GetDrawLayer() ~= "HIGHLIGHT" then
      local words = x:GetObjectType() == "FontString"
      local text = words and x:GetText()
      if not words and x.GetVertexColor then
        local _, _, _, a = x:GetVertexColor()
        if not I.Secret(a) and type(a) == "number" and a < 0.05 then return false end
      end
      if not words or I.Secret(text) or (text and text ~= "") then
        local l, b, w, h = x:GetRect()
        if l and w > 0.5 and h > 0.5 then
          local s = x:GetEffectiveScale() / UIParent:GetEffectiveScale()
          l, b, w, h = l * s, b * s, w * s, h * s
          if l < r[3] and l + w > r[1] and b < r[4] and b + h > r[2] then return true end
        end
      end
    end
end
-- (each on its own: one the game doesn't let us read hides nothing of the others)
local function drawn(f, r)
  if PAINTS[f:GetObjectType()] then return true end
  for _, x in ipairs({ f:GetRegions() }) do
    local ok, hit = pcall(drawnRegion, x, r)
    if ok and hit then return true end
  end
end
local function lookAt(f)
  if yes(f, "IsForbidden") or not f:IsVisible() or SKIP_STRATA[f:GetFrameStrata()] then return end
  if yes(f, "IsAnchoringRestricted") or yes(f, "IsAnchoringSecret") then return end
  local p, n, clip = f, 0, nil
  while p and n < 40 do
    if p == tab or p == bar or p == btn or p == menu or p == opts or p == WorldFrame or yes(p, "IsForbidden") then return end
    -- (scrolled out of a window's view: not there. What's cut off is cut off here too)
    if p ~= f and (p:GetObjectType() == "ScrollFrame" or yes(p, "DoesClipChildren")) then clip = clip or {}; clip[#clip + 1] = p end
    p, n = p:GetParent(), n + 1
  end
  if f.IsRectValid and not f:IsRectValid() then return end        -- (not laid out yet: left alone)
  local l, b, w, h = f:GetRect()
  if not l or I.Secret(l) or I.Secret(w) then return end
  local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
  l, b, w, h = l * s, b * s, w * s, h * s
  if w * h > UIParent:GetWidth() * UIParent:GetHeight() / 3 or f:GetEffectiveAlpha() < 0.05 then return end
  local cl, cb, cr, ct = l, b, l + w, b + h
  for _, c in ipairs(clip or {}) do
    if yes(c, "IsAnchoringRestricted") or yes(c, "IsAnchoringSecret") then return end
    local x, y, cw, ch = c:GetRect()
    if not x or I.Secret(x) then return end
    local k = c:GetEffectiveScale() / UIParent:GetEffectiveScale()
    cl, cb, cr, ct = math.max(cl, x * k), math.max(cb, y * k), math.min(cr, (x + cw) * k), math.min(ct, (y + ch) * k)
  end
  if cr <= cl or ct <= cb then return end
  l, b, w, h = cl, cb, cr - cl, ct - cb
  for side, r in pairs(scan.rects) do
    if clip then r = { math.max(r[1], cl), math.max(r[2], cb), math.min(r[3], cr), math.min(r[4], ct) } end
    if not scan.now[side] and l < r[3] and l + w > r[1] and b < r[4] and b + h > r[2] and drawn(f, r) then scan.now[side] = true end
  end
end
local chooseSide
local function scanTick(b)
  if not (scan.on and EnumerateFrames) then return end
  if I.InCombat() then return end
  if not scan.rects then
    scan.rects = {}
    for _, side in ipairs(PLACES[b == bar and "bar" or "button"]) do
      local l, bo, r, t = placeRect(b, side)
      if l then scan.rects[side] = { l - 1, bo - 1, r + 1, t + 1 } end
    end
  end
  local t0, most = clock(), scan.hurry and 2 or 0.33
  for i = 1, 4000 do
    local okF, nextF = pcall(EnumerateFrames, scan.f)
    if not okF then scan.on, scan.dead, scan.hit = nil, true, {} return end        -- (no more looking this session; the edges still count)
    scan.f = nextF
    if not scan.f then
      -- once round. A place that was taken must be free twice in a row before the tab goes back there
      for side in pairs(scan.rects) do
        if scan.now[side] then scan.hit[side], scan.free[side] = true, 0
        else
          scan.free[side] = (scan.free[side] or 0) + 1
          if scan.free[side] >= 2 or scan.hurry then scan.hit[side] = nil end
        end
      end
      scan.on, scan.hurry, scan.wait = nil, nil, 2
      chooseSide(b)
      return
    end
    pcall(lookAt, scan.f)
    if i % 10 == 0 and clock() - t0 > most then return end
  end
end
local function offScreen(l, bo, r, t)
  return l < 1 or bo < 1 or r > UIParent:GetWidth() - 1 or t > UIParent:GetHeight() - 1
end
local function putTab(b, side)
  local w, h = tabSize(b)
  tab:SetSize(w, h)
  tab:ClearAllPoints()
  local out = b ~= bar and 8 or 0
  if side == "below" then tab:SetPoint(b == bar and "TOPRIGHT" or "TOP", b, b == bar and "BOTTOMRIGHT" or "BOTTOM", 0, -TAB_GAP - out)
  elseif side == "above" then tab:SetPoint(b == bar and "BOTTOMRIGHT" or "BOTTOM", b, b == bar and "TOPRIGHT" or "TOP", 0, TAB_GAP + out)
  elseif side == "right" then tab:SetPoint("LEFT", b, "RIGHT", TAB_GAP + out, 0)
  else tab:SetPoint("RIGHT", b, "LEFT", -TAB_GAP - out, 0) end
end
chooseSide = function(b)
  if not (tab and tab:IsShown()) then return end
  local places = PLACES[b == bar and "bar" or "button"]
  local pick, onScreen
  for _, side in ipairs(places) do
    local l, bo, r, t = placeRect(b, side)
    if l and not offScreen(l, bo, r, t) then
      onScreen = onScreen or side
      if not scan.hit[side] then pick = side break end
    end
  end
  -- (something everywhere: it stays where it is, as long as that's on the screen)
  if not pick then
    local l, bo, r, t = nil, nil, nil, nil
    if tabSide then l, bo, r, t = placeRect(b, tabSide) end
    pick = l and not offScreen(l, bo, r, t) and tabSide or onScreen or places[1]
  end
  if pick ~= tabSide or tab.of ~= b then
    tabSide, tab.of = pick, b
    putTab(b, pick)
    if menu and menu:IsShown() and not listSpot() then anchorMenu() end
  end
end
-- how much room the tab takes on that side (UIParent units): the list hangs past it
function M.TabRoom(side)
  if not (tab and tab:IsShown() and tabSide == side and tab.of) then return 0 end
  local b = tab.of
  return (select(2, tabSize(b)) + TAB_GAP + (b ~= bar and 8 or 0)) * b:GetEffectiveScale() / UIParent:GetEffectiveScale()
end
function M.TabSide() return tab and tab:IsShown() and tabSide or nil end
local function buildTab()
  tab = CreateFrame("Frame", "EyeKneedRouteTab", UIParent)
  tab:Hide()
  tab:EnableMouse(true)
  T.RFill(tab, "bg", 8)
  T.Border(tab, T.c.teal, 8)
  tab.arrow = tab:CreateTexture(nil, "ARTWORK")
  tab.arrow:SetTexture(I.MEDIA .. "arrow")
  tab.arrow:SetSize(14, 14)
  tab.arrow:SetVertexColor(T.rgba(T.c.teal))
  tab.name = T.Text(tab, 11, T.c.text)
  tab.name:SetWordWrap(false)
  tab.info = T.Text(tab, 11, T.c.gold)
  local x = CreateFrame("Button", nil, tab)
  tab.x = x
  x.bg = T.RFill(x, { 0.36, 0.15, 0.13, 1 }, 5)
  for _, p in ipairs({ { -4, -4, 4, 4 }, { -4, 4, 4, -4 } }) do
    local l = x:CreateLine(nil, "OVERLAY")
    l:SetThickness(1.6)
    l:SetColorTexture(1, 0.85, 0.82, 1)
    l:SetStartPoint("CENTER", x, p[1], p[2])
    l:SetEndPoint("CENTER", x, p[3], p[4])
  end
  x:SetScript("OnClick", function() GameTooltip:Hide(); M:StopRoute() end)
  x:SetScript("OnEnter", function(s)
    s.bg:SetVertexColor(0.66, 0.23, 0.19, 1)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:SetText("Stop the route", 1, 1, 1)
    GameTooltip:Show()
  end)
  x:SetScript("OnLeave", function(s) s.bg:SetVertexColor(0.36, 0.15, 0.13, 1); GameTooltip:Hide() end)
  -- (a long name is cut short: all of it with the mouse on the tab)
  tab:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine(s.name:GetText() or "", T.c.gold[1], T.c.gold[2], T.c.gold[3], true)
    GameTooltip:AddLine(s.info:GetText() or "", 1, 1, 1)
    GameTooltip:Show()
  end)
  tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
-- its insides: one line on the bar, two beside the button
local function dressTab(b)
  tab:SetParent(b)
  tab:SetFrameStrata("HIGH")
  for _, x in ipairs({ tab.arrow, tab.name, tab.info, tab.x }) do x:ClearAllPoints() end
  if b == bar then
    tab.arrow:Show()
    tab.arrow:SetPoint("LEFT", 8, 0)
    tab.x:SetSize(21, 21); tab.x:SetPoint("RIGHT", -3, 0)
    tab.info:SetPoint("RIGHT", tab.x, "LEFT", -7, 0)
    tab.name:SetPoint("LEFT", tab.arrow, "RIGHT", 6, 0)
    tab.name:SetPoint("RIGHT", tab.info, "LEFT", -8, 0)
  else
    tab.arrow:Hide()
    tab.x:SetSize(22, 32); tab.x:SetPoint("RIGHT", -4, 0)
    tab.name:SetPoint("TOPLEFT", 9, -6)
    tab.name:SetPoint("RIGHT", tab.x, "LEFT", -7, 0)
    tab.info:SetPoint("TOPLEFT", tab.name, "BOTTOMLEFT", 0, -3)
  end
end
local function showRoute()
  if docked then paintLed() end
  local b = not docked and anchor() or nil                -- (on a data bar the box itself says it)
  local mode = look().route or "both"
  local busy = (I.Layout and I.Layout.Active and I.Layout:Active()) or (I.Ellesmere and I.Ellesmere.unlock)
  local name, info, part
  if b and b:IsShown() and mode ~= "off" and not busy then name, info, part = routeNow() end
  -- the ring
  local icon = b and (b == bar and bar.icon or b)
  for _, x in ipairs({ btn or false, bar and bar.icon or false }) do
    if x and (x ~= icon or not name or mode == "tab") then setRing(x, nil) end
  end
  if name and mode ~= "tab" then setRing(icon, part, mode == "ring") end
  -- the tab
  local want = name and mode ~= "ring"
  if want then
    if not tab then buildTab() end
    if tabHost ~= b then tabHost, tabSide = b, nil; scan.hit = {}; dressTab(b) end
    if tab.name:GetText() ~= name then tab.name:SetText(name) end
    if tab.info:GetText() ~= info then tab.info:SetText(info) end
    -- (beside the button: as wide as its words, in steps, so that it doesn't twitch while the yards run down)
    local w = b ~= bar and math.max(96, math.min(220, math.ceil((math.max(tab.name.GetUnboundedStringWidth and tab.name:GetUnboundedStringWidth()
      or tab.name:GetStringWidth(), tab.info:GetStringWidth()) + 46) / 12) * 12)) or nil
    local bw = tabSize(b)
    if tab.w ~= w or tab.bw ~= bw then tab.w, tab.bw = w, bw; tab.of = nil end
    if not tab:IsShown() then tab:Show(); tab.of = nil; startScan() end
    -- (moved or resized: looked at again at once)
    local l, bo = placeRect(b, "below")
    local at = l and math.floor(l) .. ":" .. math.floor(bo) or ""
    if at ~= tab.at then tab.at = at; startScan() end
    chooseSide(b)
  elseif tab and tab:IsShown() then
    tab:Hide()
    if menu and menu:IsShown() and not listSpot() then anchorMenu() end
  end
end
M.RouteLook = function() showRoute() end
local pulse = CreateFrame("Frame")
local acc = 0
pulse:SetScript("OnUpdate", function(_, el)
  if not I.ready then return end
  if tab and tab:IsShown() and tab.of then
    if scan.on then scanTick(tab.of)
    elseif scan.wait then
      scan.wait = scan.wait - el
      if scan.wait <= 0 then scan.on, scan.f, scan.now, scan.rects, scan.wait = true, nil, {}, nil, nil end
    end
  end
  acc = acc + el
  if acc < 0.2 then return end
  acc = 0
  showRoute()
end)
for _, ev in ipairs({ "IN_AIM", "IN_STOPPED", "IN_RUN_DONE" }) do I:On(ev, function() I.After(0, function() showRoute() end) end) end

-- ------------------------------------------------------------------ the key: Ctrl+F, and type
-- (user 2026-12-25: "sets cursor into search bar so I can press Ctrl + F and start typing")
local FIND = "EYEKNEED_FIND"
_G["BINDING_NAME_" .. FIND] = "Find: type what you need"
function M.FindKey() return GetBindingKey and GetBindingKey(FIND) or nil end
-- the cursor into the search bar; with the button (or nothing) on the screen: the list opened, the cursor in its box
function M:Find()
  if not I.ready or not UIParent:IsShown() or (I.Layout and I.Layout.Active and I.Layout:Active()) then return end
  local box
  if barOn() and bar and bar:IsVisible() then
    if opts then opts:Hide() end
    box = bar.box
  else
    if not M:IsOpen() then openList("") end
    if not M:IsOpen() then return end           -- (no ForeverDB)
    box = menu.search
  end
  box:SetFocus()
  box:HighlightText()                           -- (what stood there goes with the first letter)
end
-- (a frame later: the key itself must not land in the box)
function EyeKneed_Find() I.After(0, function() M:Find() end) end
-- Ctrl+F is given once, and only when nothing else has it; after that it is yours to change (the game's Keybindings)
local function giveKey()
  if not (SetBinding and GetBindingKey and GetBindingAction) then return end
  if I.InCombat() then M.keyLater = true return end
  local set = GetCurrentBindingSet and GetCurrentBindingSet() or 1
  local kept = set == 2 and I.char or EyeKneedDB          -- (this character's own keys, or the account's)
  if kept.findKey then return end
  if GetBindingKey(FIND) then kept.findKey = true return end
  -- (true: also what an action bar addon has put on it for now)
  local has = GetBindingAction("CTRL-F", true)
  if has and has ~= "" then
    kept.findKey = true
    I:Print("Ctrl+F is already used for " .. ((GetBindingName and GetBindingName(has)) or has)
      .. ". Pick a key for \"Find: type what you need\" in the game's Keybindings, under AddOns.")
    return
  end
  if not SetBinding("CTRL-F", FIND) then return end          -- (refused: the next login tries again)
  kept.findKey = true
  if SaveBindings then pcall(SaveBindings, (set == 1 or set == 2) and set or 1) end
end
I:On("PLAYER_REGEN_ENABLED", function() if M.keyLater then M.keyLater = nil; giveKey() end end)

I:On("IN_READY", function()
  I.After(8, giveKey)                           -- (the player's own keys are long loaded by then)
  T.ApplyCommandCenter()
  present()
end)
I:Command("button", "show / hide the EyeKneed button (or search bar)", function() M:ToggleButton() end)
I:Command("searchbar", "a search bar instead of the button, and back", function() M:SetBar(not barSet()) end)
I:Command("stop", "stop tracking", function() TK:Stop("you") end)
I:Command("reset", "put the button (or search bar) back where it started", function()
  if barSet() then
    local c = I.db.bar
    c.at, c.w, c.scale = nil, 340, 1
    if bar then M:SizeBar(); placeBar() end
    M:ShowButton(true)
    return
  end
  I.db.button.at = nil
  I.db.button.scale = 1
  if btn then btn:SetScale(1); T.Place(btn, nil, "CENTER", 320, -140) end
  M:ShowButton(true)
end)

-- favourites / the shopping list changed: the list (and the cart's count) again
I:On("IN_FAVS_CHANGED", function() if menu and menu:IsShown() then refresh() end end)
I:On("IN_SHOP_CHANGED", function() if menu and menu:IsShown() then paint() end end)
