-- EyeKneed dungeons (user 2026-12-19): "Add Dungeons to list default at the top, when you press it it pops up a menu
-- that says Which dungeon are you looking for with a list of all dungeons, searchable in that menu, all dungeons have
-- a Pin and a guide me button, when you pin it open the map on the pin".
-- - A "Dungeons" row heads the quick list (it can be dragged / hidden like the others); it shows the nearest
--   entrance, and clicking it opens "Which dungeon are you looking for?".
-- - Every dungeon and raid of WoW Forever - the classic ones and Forever's own (levels: Blizzard's group finder,
--   as Questicus lists them) - with its entrance from ForeverDB: spf.Entrances (world spots) first, else `dng`
--   (zone map, x, y). One without a known entrance is left out.
-- - (r68, user 2026-12-22) a dungeon with more doors - Scarlet Monastery's wings, Maraudon's Orange and Purple, Dire
--   Maul's wings, Uldaman's and Gnomeregan's back doors, Stratholme's service entrance - has a row for each door.
-- - Pin: the waypoint on the entrance (EverArrow) and the world map opened on it. Guide me: EverArrow leads you
--   there, flights / boats / hearthstone included.
local I = EyeKneed
local T = I.T
local D = I.Data
local G = {}
I.Dungeons = G

-- name, lowest, highest level, kind ("raid" / "forever"), other names in ForeverDB
G.LIST = {
  { "Ragefire Chasm", 13, 18 }, { "The Hall of Thanes", 13, 18, "forever" }, { "Ruins of Lordaeron", 15, 20, "forever" },
  { "Wailing Caverns", 17, 24 }, { "The Deadmines", 17, 26 }, { "Shadowfang Keep", 22, 30 },
  { "Blackfathom Deeps", 24, 32 }, { "The Stockade", 24, 32 }, { "Excavation Site: Wetlands", 24, 29, "forever" },
  { "City of Dalaran", 28, 33, "forever" }, { "Gnomeregan", 29, 38 }, { "Razorfen Kraul", 29, 38 },
  { "Scarlet Monastery", 34, 45 }, { "The Drowned City", 35, 42, "forever" }, { "Razorfen Downs", 37, 46 },
  { "Krol'dok Stronghold", 40, 47, "forever" }, { "Uldaman", 41, 51 }, { "Zul'Farrak", 44, 54 },
  { "Maraudon", 46, 55 }, { "Alcaz Prison", 48, 55, "forever" }, { "The Temple of Atal'Hakkar", 50, 60 },
  { "Blackrock Depths", 52, 60 },
  -- (user 2026-12-29: "there is only one entrance": lower and upper are one portal, inside the mountain - the spot EverArrow found, R-6)
  { "Blackrock Spire (Lower and Upper)", 55, 60, words = "lbrs ubrs", at = { i = 0, x = -7522.5, y = -1233.0, z = 286 } },
  { "Dire Maul", 55, 60 }, { "Blackmaw Hold", 55, 60, "forever" }, { "Scholomance", 58, 60 }, { "Stratholme", 58, 60 },
  { "The Shaper's Terrace", 58, 60, "forever" },
  -- raids: the three that are open (Blizzard's raid overview: from 2026-12-09)
  { "The Barrow Deeps", 60, 60, "raid", dng = 16871 }, { "Hyjal Summit", 60, 60, "raid", dng = 16597 }, { "Onyxia's Lair", 60, 60, "raid" },
  -- (not in the game yet, as far as Blizzard has said: at the end of the list, marked, and never the nearest one)
  { "Zul'Gurub", 60, 60, "raid", shut = true }, { "Molten Core", 60, 60, "raid", shut = true }, { "Blackwing Lair", 60, 60, "raid", shut = true },
  { "Ruins of Ahn'Qiraj", 60, 60, "raid", shut = true }, { "Temple of Ahn'Qiraj", 60, 60, "raid", shut = true }, { "Naxxramas", 60, 60, "raid", shut = true },
  { "Scarlet Enclave", 60, 60, "raid", shut = true }, { "Demon Fall Canyon", 60, 60, "forever", shut = true }, { "Karazhan Crypts", 60, 60, "forever", shut = true },
}
-- the same ones by instance map (Routes.lua: nothing to farm in there yet)
G.SHUT = { [309] = true, [409] = true, [469] = true, [509] = true, [531] = true, [533] = true }
local ALIAS = { ["Temple of Ahn'Qiraj"] = { "Ahn'Qiraj Temple" }, ["The Stockade"] = { "Stormwind Stockade" },
  ["The Deadmines"] = { "Deadmines" }, ["The Temple of Atal'Hakkar"] = { "Sunken Temple" } }

-- dungeons with more than one door (user 2026-12-22): a row per door, from EverArrow's I.DOORS
local DOORS = { ["Scarlet Monastery"] = 189, ["Uldaman"] = 70, ["Gnomeregan"] = 90, ["Stratholme"] = 329,
  ["Maraudon"] = 349, ["Dire Maul"] = 429 }
function G.Doors(name)
  local inst = DOORS[name]
  local EA = EverArrow
  local d = inst and EA and EA.Doors and EA.Doors(inst)
  if d and #d > 1 then return d, inst end
end

local function norm(s) return ((s or ""):lower():gsub("^the ", ""):gsub("[^%w]", "")) end

-- { { name, lo, hi, kind, pt, zone }, ... } in level order
function G.All()
  if G.all then return G.all end
  local DB = D.db
  if not DB then return {} end
  local ent = {}
  for _, e in pairs((DB.spf and DB.spf.Entrances) or {}) do
    if e.name and e.x and e.map then ent[norm(e.name)] = { i = e.map, x = e.x, y = e.y, zones = e.zones } end
  end
  local dng = {}
  for _, d in pairs(DB.dng or {}) do
    local s = d[3]
    if type(s) == "table" and s[1] and s[2] and not dng[norm(d[1])] then dng[norm(d[1])] = s end
  end
  local out = {}
  for _, e in ipairs(G.LIST) do
    local keys = { norm(e[1]) }
    for _, a in ipairs(ALIAS[e[1]] or {}) do keys[#keys + 1] = norm(a) end
    local pt = e.at
    -- (by ForeverDB's own number: there is another Hyjal Summit in its list. One with two doors has two rows)
    local own = e.dng and DB.dng and DB.dng[e.dng] and DB.dng[e.dng][3]
    if own then
      keys = {}
      for j = 1, #own - 2, 3 do
        local inst, x, y = D:WorldPos(own[j], own[j + 1] / 1000, own[j + 2] / 1000)
        if inst and x then
          local zone = D:ZoneName({ i = inst, x = x, y = y }) or ""
          out[#out + 1] = { name = e[1] .. (#own > 3 and (" - " .. zone) or ""), base = e[1], doors = #own > 3 and #own / 3 or nil, lo = e[2], hi = e[3], kind = e[4],
            pt = { i = inst, x = x, y = y }, zone = zone }
        end
      end
    end
    for _, k in ipairs(keys) do
      local en = not pt and ent[k]
      if en then
        -- (a world spot whose zones don't include the zone ForeverDB's dng puts it in is a wrong one: The Shaper's
        -- Terrace at Bloodhoof Village instead of Un'Goro - dng wins then)
        local s = dng[k]
        local agree = not (s and en.zones)
        if not agree then for _, z in ipairs(en.zones) do if z == s[1] then agree = true end end end
        if agree then pt = { i = en.i, x = en.x, y = en.y } end
        break
      end
    end
    if not pt then
      for _, k in ipairs(keys) do
        local s = dng[k]
        if s then
          local inst, x, y = D:WorldPos(s[1], s[2] / 1000, s[3] / 1000)
          if inst and x then pt = { i = inst, x = x, y = y }; break end
        end
      end
    end
    local doors = G.Doors(e[1])
    if doors then
      for _, d in ipairs(doors) do
        local p = { i = d.i, x = d.x, y = d.y, z = d.z }        -- (with its height: some portals lie under the ground)
        out[#out + 1] = { name = e[1] .. " - " .. d.name, base = e[1], door = d.name, doors = #doors, lo = e[2], hi = e[3],
          kind = e[4], pt = p, zone = D:ZoneName(p) or "", key = d.key }
      end
    elseif pt then
      out[#out + 1] = { name = e[1], lo = e[2], hi = e[3], kind = e[4], shut = e.shut, words = e.words, pt = pt, zone = D:ZoneName({ i = pt.i, x = pt.x, y = pt.y }) or "" }
    end
  end
  G.all = out
  return out
end

local function levels(e) return e.lo == e.hi and tostring(e.lo) or (e.lo .. "-" .. e.hi) end
-- a locked door: what it takes, and whether you have it
function G.KeyText(e)
  if not e.key then return end
  local name = I.Catalog.ItemName(e.key)
  if EverArrow and EverArrow.DoorLocked and not EverArrow.DoorLocked(e) then return "you have its key (" .. name .. ")", true end
  return "|cffff6152locked: " .. name .. "|r", false
end
local function cand(e)
  local c = { key = "dng:" .. norm(e.name), name = e.name .. " (entrance)", pt = e.pt, sure = true, tags = { "level " .. levels(e),
    e.kind == "raid" and "raid" or nil }, lines = {}, icon = "Interface\\Icons\\INV_Misc_Key_13", dungeon = e }
  if e.shut then c.tags[#c.tags + 1] = "not open yet"; c.rankAdd = 3e6 end
  local k, open = G.KeyText(e)
  if k then
    c.tags[#c.tags + 1] = k
    if not open then
      c.rankAdd = 3000
      c.lines[#c.lines + 1] = "You need the key, somebody in your group who has it, or a rogue who can pick the lock."
    end
  end
  return c
end

function G.Pin(e)
  local c = cand(e)
  I:Go(c, "waypoint", true)
  -- (the world map opened on the pin's zone)
  local m = D:MapPos(e.pt)
  if m then
    if OpenWorldMap then pcall(OpenWorldMap, m)
    elseif WorldMapFrame and WorldMapFrame.SetMapID then
      if ShowUIPanel then pcall(ShowUIPanel, WorldMapFrame) end
      pcall(WorldMapFrame.SetMapID, WorldMapFrame, m)
    end
  end
end
function G.Guide(e) I:Go(cand(e), "guide", true) end

-- the quick-list row: its candidates are the entrances, nearest first; a click opens the dungeon list
function G.Query(q)
  return q("dungeons", "Dungeons", "Interface\\Icons\\INV_Misc_Key_13", function(here)
    local list = {}
    for _, e in ipairs(G.All()) do
      local c = cand(e)
      if here and here.i == c.pt.i then c.dist = D.Dist(here, c.pt) end
      c.far = c.dist == nil
      list[#list + 1] = c
    end
    return I.Catalog.SortCands(list, here)
  end, { quick = true, open = function() G.Open() end,
    buttons = { way = { label = "Pin", tip = "Pin the nearest dungeon's entrance and open the map on it.", fn = function(c) if c and c.dungeon then G.Pin(c.dungeon) end end },
      guide = { label = "Guide me", tip = "The fastest way to the nearest dungeon's entrance.", fn = function(c) if c and c.dungeon then G.Guide(c.dungeon) end end } },
    kw = "dungeon dungeons instance raid raids entrance group" })
end

-- ------------------------------------------------------------------ "Which dungeon are you looking for?"
local W, ROWS, RH = 440, 14, 26
local function build()
  local win = CreateFrame("Frame", "EyeKneedDungeons", UIParent)
  G.win = win
  win:SetSize(W, 96 + ROWS * RH)
  T.Panel(win, true)
  win:SetFrameStrata("DIALOG")
  T.Front(win)
  win:SetPoint("CENTER", 0, 40)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "EyeKneedDungeons")
  win.title = T.Text(win, 14, T.c.gold)
  win.title:SetPoint("TOPLEFT", 12, -10)
  win.title:SetText("Which dungeon are you looking for?")
  win.close = T.Button(win, "x", 20, 20)
  win.close:SetPoint("TOPRIGHT", -8, -8)
  win.close:SetScript("OnClick", function() win:Hide() end)
  local box = CreateFrame("EditBox", "EyeKneedDungeonSearch", win)
  win.search = box
  box:SetSize(W - 24, 22)
  box:SetPoint("TOPLEFT", 12, -34)
  box.bg = T.RFill(box, "bg2")
  T.Border(box, T.c.line)
  box:SetFontObject(ChatFontNormal)
  box:SetTextInsets(6, 6, 0, 0)
  box:SetAutoFocus(false)
  box:EnableMouse(true)
  box.hint = T.Text(box, 11, T.c.dim)
  box.hint:SetPoint("LEFT", 7, 0)
  box.hint:SetText("Search: name, zone, level (e.g. 30), raid ...")
  box:SetScript("OnTextChanged", function(s) s.hint:SetShown(s:GetText() == ""); win.offset = 0; win:Paint() end)
  box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
  win.rows = {}
  local function scroll(d)
    local n = #(win.shown or {})
    win.offset = math.max(0, math.min((win.offset or 0) - d * 3, math.max(0, n - ROWS)))
    win:Paint()
  end
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, win)
    r:SetSize(W - 24, RH - 2)
    r:SetPoint("TOPLEFT", 12, -62 - (i - 1) * RH)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, 0.04)
    r:EnableMouse(true)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, d) scroll(d) end)
    r.name = T.Text(r, 12, T.c.text)
    r.name:SetPoint("TOPLEFT", 6, -2)
    r.name:SetPoint("RIGHT", r, "RIGHT", -150, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.sub = T.Text(r, 10, T.c.dim)
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, 0)
    r.sub:SetPoint("RIGHT", r, "RIGHT", -150, 0)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(false)
    r.guide = T.Button(r, "Guide me", 70, 20)
    r.guide:SetPoint("RIGHT", -3, 0)
    r.guide.tip = "The fastest way to its entrance, one step at a time (EverArrow)."
    r.guide:SetScript("OnClick", function() if r.e then win:Hide(); G.Guide(r.e) end end)
    r.pin = T.Button(r, "Pin", 56, 20)
    r.pin:SetPoint("RIGHT", r.guide, "LEFT", -4, 0)
    r.pin.tip = "A waypoint on its entrance, and the map opened on it."
    r.pin:SetScript("OnClick", function() if r.e then win:Hide(); G.Pin(r.e) end end)
    win.rows[i] = r
  end
  win:EnableMouseWheel(true)
  win:SetScript("OnMouseWheel", function(_, d) scroll(d) end)
  win.foot = T.Text(win, 10, T.c.dim)
  win.foot:SetPoint("BOTTOMLEFT", 12, 12)

  function win:Paint()
    local words = {}
    for w in (self.search:GetText() or ""):lower():gmatch("%S+") do words[#words + 1] = w end
    local lv = I.player and I.player.level or 1
    local list = {}
    for _, e in ipairs(G.All()) do
      local hay = (e.name .. " " .. e.zone .. " " .. (e.kind or "dungeon") .. " " .. (e.words or "")):lower()
      local ok = true
      for _, w in ipairs(words) do
        local n = tonumber(w)
        if n then ok = ok and n >= e.lo - 2 and n <= e.hi + 2
        elseif not hay:find(w, 1, true) then ok = false end
      end
      if ok then list[#list + 1] = e end
    end
    self.shown = list
    local off = self.offset or 0
    for i, r in ipairs(self.rows) do
      local e = list[off + i]
      r.e = e
      if e then
        local col = (lv < e.lo - 2) and "e05a4a" or (lv > e.hi + 5) and "9a9a9a" or "7fdc5a"
        r.name:SetText(e.name .. ((e.kind == "raid") and "  |cffe0b04a(raid)|r" or (e.kind == "forever") and "  |cff4fd1c5(Forever)|r" or ""))
        r.sub:SetText(("|cff%slevel %s|r  -  %s%s"):format(e.shut and "9a9a9a" or col, levels(e), e.zone, e.shut and "  -  not open yet" or e.key and ("  -  " .. G.KeyText(e)) or e.doors and ("  -  one of " .. e.doors .. " entrances") or ""))
        r:Show()
      else
        r:Hide()
      end
    end
    -- (one with several doors is one dungeon)
    local once, count = {}, 0
    for _, e in ipairs(list) do local b = e.base or e.name; if not once[b] then once[b] = true; count = count + 1 end end
    self.foot:SetText(("%d dungeons and raids%s - green: right for your level"):format(count,
      #list > ROWS and ("  (" .. (off + 1) .. "-" .. math.min(#list, off + ROWS) .. " of " .. #list .. ")") or ""))
  end
  win:Hide()
  return win
end
function G.Open()
  D:Load()
  if not G.win then build() end
  G.win.offset = 0
  G.win.search:SetText("")
  G.win:Paint()
  G.win:Show()
end
function G.Toggle() if G.win and G.win:IsShown() then G.win:Hide() else G.Open() end end

I:Command("dungeons", "every dungeon and raid: pin its entrance or be guided there", function(rest)
  G.Open()
  if rest and rest ~= "" then G.win.search:SetText(rest) end
end)
