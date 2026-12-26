-- EyeKneed data: the shared ForeverDB addon (loaded on demand) and positions.
-- A point: { i = instance (continent) id, x, y = world coords (yards), m = uiMap, mx, my = 0-1 }.
-- World coords follow the server databases (x grows to the north, y to the west), which is also what
-- UnitPosition returns.
local I = EyeKneed
local D = {}
I.Data = D

local DB
local function loadAddon(name)
  if C_AddOns and C_AddOns.LoadAddOn then return pcall(C_AddOns.LoadAddOn, name) end
  if LoadAddOn then return pcall(LoadAddOn, name) end
end
function D:Load()
  if DB then return true end
  if not _G.ForeverDB then loadAddon("ForeverDB") end
  local db = _G.ForeverDB
  if type(db) ~= "table" or type(db.npc) ~= "table" then return false end
  DB = db
  D.db = db
  return true
end
function D:Ready() return DB ~= nil end
-- ForeverDB_Full (uncapped drop lists, recipes' reagents and cooldowns): loaded the first time farming routes or
-- recipe materials need it - never in combat (a big file: a short pause, once a session)
local fullTried
function D:Full(quiet)
  local f = rawget(_G, "ForeverDBFull")
  if type(f) == "table" then return f end
  if D.light then return nil end          -- (only typing or looking: not worth the pause - it's loaded once a route or recipe is wanted)
  if fullTried or (InCombatLockdown and InCombatLockdown()) then return nil end
  fullTried = true
  if not quiet then I:Print("Loading ForeverDB's full data (once a session)...") end
  loadAddon("ForeverDB_Full")
  f = rawget(_G, "ForeverDBFull")
  if type(f) == "table" then I:Fire("IN_FULL_LOADED") end
  return type(f) == "table" and f or nil
end
-- a table from the full data when it's there, else the everyday one
function D:Table(name)
  local f = rawget(_G, "ForeverDBFull")
  local t = type(f) == "table" and f[name]
  if type(t) == "table" then return t end
  return DB and DB[name]
end
function D:NPC(id) return DB.npc[id] end          -- { name, sub, minLv, maxLv, rank }
function D:Faction(id) return DB.nfac and DB.nfac[id] end   -- "A", "H", "AH" or nil

local vec = CreateVector2D or function(x, y) return { x = x, y = y, GetXY = function(s) return s.x, s.y end } end
local function getXY(v)
  if not v then return nil end
  if v.GetXY then return v:GetXY() end
  return v.x, v.y
end

-- uiMap + 0-1 position for a world point (the zone's own map when the game knows one)
function D:MapPos(pt)
  if pt.m ~= nil then return pt.m ~= false and pt.m or nil, pt.mx, pt.my end
  pt.m = false
  if not (C_Map and C_Map.GetMapPosFromWorldPos) then return end
  local ok, map, pos = pcall(C_Map.GetMapPosFromWorldPos, pt.i, vec(pt.x, pt.y))
  if not ok or not map then return end
  local mx, my = getXY(pos)
  if C_Map.GetMapInfoAtPosition and mx then
    local ok2, info = pcall(C_Map.GetMapInfoAtPosition, map, mx, my)
    if ok2 and info and info.mapID and info.mapID ~= map then
      local ok3, zm, zpos = pcall(C_Map.GetMapPosFromWorldPos, pt.i, vec(pt.x, pt.y), info.mapID)
      if ok3 and zm then map, mx, my = zm, getXY(zpos) end
    end
  end
  if mx then pt.m, pt.mx, pt.my = map, mx, my end
  return pt.m or nil, pt.mx, pt.my
end
-- 0-1 position of a world point on one particular map (nil when it isn't on it)
function D:OnMap(pt, mapID, loose)
  local m, x, y = D:MapPos(pt)
  if m == mapID then return x, y end
  if not (C_Map and C_Map.GetMapPosFromWorldPos) then return end
  local ok, m2, pos = pcall(C_Map.GetMapPosFromWorldPos, pt.i, vec(pt.x, pt.y), mapID)
  if ok and m2 == mapID and pos then
    local px, py = getXY(pos)
    local lo, hi = loose and -0.6 or 0, loose and 1.6 or 1
    if px and px >= lo and px <= hi and py >= lo and py <= hi then return px, py end
  end
end
function D:WorldPos(map, mx, my)
  if not (C_Map and C_Map.GetWorldPosFromMapPos) then return end
  local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, map, vec(mx, my))
  if not ok or not inst then return end
  local x, y = getXY(pos)
  return inst, x, y
end
-- the zone a point is in, by name ("Orgrimmar")
function D:ZoneName(pt)
  if pt.zone ~= nil then return pt.zone or nil end
  pt.zone = false
  local m = D:MapPos(pt)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  if info and info.name and info.name ~= "" then pt.zone = info.name end
  return pt.zone or nil
end

function D:PlayerPos()
  local ok, x, y, _, inst = pcall(UnitPosition, "player")
  if ok and x and not I.Secret(x) then return { i = inst, x = x, y = y } end
  -- where UnitPosition isn't allowed (instances): the map position
  if C_Map and C_Map.GetBestMapForUnit then
    local map = C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
    if pos then
      local mx, my = getXY(pos)
      local i, wx, wy = D:WorldPos(map, mx, my)
      if i then return { i = i, x = wx, y = wy, m = map, mx = mx, my = my } end
    end
  end
end

D.FAR = 1e9
function D.Dist(a, b)
  if not a or not b or a.i ~= b.i then return D.FAR end
  local dx, dy = a.x - b.x, a.y - b.y
  return math.sqrt(dx * dx + dy * dy)
end

-- the open world's instances (continents and WoW Forever's islands): spots inside dungeons aren't
-- places EyeKneed sends you to
local world
function D:World()
  if world then return world end
  world = { [0] = true, [1] = true }
  local spf = DB and DB.spf or {}
  for _, l in pairs(spf.Landmasses or {}) do if l.map then world[l.map] = true end end
  for _, n in pairs(spf.TaxiNodes or {}) do if n.map then world[n.map] = true end end
  return world
end

-- every known spot of an npc ("c123") / object ("o123"): world coords first, else Forever map spots
local MAX_POINTS = 40
local pointCache = {}
local missed = {}                    -- [key] = how often a map gave no world position (the game not ready yet?): asked again, three times at most
D.mapMiss = 0
-- (another loading screen: the maps get another chance)
I:On("PLAYER_ENTERING_WORLD", function()
  if not next(missed) then return end
  for key in pairs(missed) do pointCache[key] = nil end
  missed = {}
  if I.Catalog and I.Catalog.ForgetPlaces then I.Catalog.ForgetPlaces() end
end)
function D:Points(key)
  local c = pointCache[key]
  if c then return c end
  c = {}
  local miss
  local w = D:World()
  local spw = DB.spw and DB.spw[key]
  if spw then
    -- (ForeverDB lists up to 5,000 spots of a common thing since .110: take every n-th one, so the
    -- spots kept still cover every place it stands instead of the first 40 of one zone)
    local total = 0
    for _, g in ipairs(spw) do if w[g[1]] then total = total + math.floor((#g - 1) / 2) end end
    local step = math.max(1, math.ceil(total / MAX_POINTS))
    local k = 0
    for _, g in ipairs(spw) do
      local inst = g[1]
      if w[inst] then
        for j = 2, #g - 1, 2 do
          k = k + 1
          if (k - 1) % step == 0 and #c < MAX_POINTS then c[#c + 1] = { i = inst, x = g[j], y = g[j + 1] } end
        end
      end
    end
  end
  local spm = DB.spm and DB.spm[key]
  if spm and #c == 0 then
    -- (too many: thinned evenly over all its maps, like the spawns above)
    local total, k = 0, 0
    for _, pts in pairs(spm) do total = total + math.floor(#pts / 2) end
    local step = math.max(1, math.ceil(total / MAX_POINTS))
    for map, pts in pairs(spm) do
      for j = 1, #pts - 1, 2 do
        k = k + 1
        if (k - 1) % step == 0 then
        local mx, my = pts[j] / 1000, pts[j + 1] / 1000
        local inst, x, y = D:WorldPos(map, mx, my)
        if inst then c[#c + 1] = { i = inst, x = x, y = y, m = map, mx = mx, my = my } else miss = true end
        end
      end
    end
  end
  if miss and (missed[key] or 0) < 3 then missed[key] = (missed[key] or 0) + 1; D.mapMiss = D.mapMiss + 1; return c end
  pointCache[key] = c
  return c
end
-- where a mailbox is: { { i, x, y, z = height when known }, ... }. Players' spots are where they stood when they saw it, a few yards round it, on
-- the zone's map and sometimes on the whole continent's (40 yards a step there): one spot for all that lie together. Best is where somebody
-- stood to open it (ihz), with the height.
local CONTINENT = { [1414] = true, [1415] = true }
function D:MailSpots(key)
  local w, raw, out = D:World(), {}, {}
  for _, h in ipairs(DB.ihz and DB.ihz[key] or {}) do
    if w[h[1]] and h[2] and h[3] then raw[#raw + 1] = { i = h[1], x = h[2], y = h[3], z = h[4], n = h[5] or 1 } end
  end
  table.sort(raw, function(a, b) return a.n > b.n end)
  if #raw == 0 then
    local zone = false
    for map in pairs(DB.spm and DB.spm[key] or {}) do if not CONTINENT[map] then zone = true end end
    for _, p in ipairs(D:Points(key)) do if not (zone and p.m and CONTINENT[p.m]) then raw[#raw + 1] = p end end
  end
  for _, p in ipairs(raw) do
    local new = true
    for _, q in ipairs(out) do if q.i == p.i and D.Dist(p, q) < 40 then new = false break end end
    if new then out[#out + 1] = { i = p.i, x = p.x, y = p.y, z = p.z } end
  end
  return out
end
-- where players stood when they saw an object, on the zones' maps: { { i, x, y }, ... }, one spot for all that lie within 40 yards - the
-- middle-most one, so always a spot somebody really stood on
function D:SeenSpots(key)
  local groups = {}
  for _, p in ipairs(D:Points(key)) do
    if not CONTINENT[p.m or 0] then
      local g
      for _, x in ipairs(groups) do if x[1].i == p.i and D.Dist(x[1], p) < 40 then g = x break end end
      if g then g[#g + 1] = p else groups[#groups + 1] = { p } end
    end
  end
  local out = {}
  for _, g in ipairs(groups) do
    local best, bs
    for _, p in ipairs(g) do
      local s = 0
      for _, o in ipairs(g) do s = s + D.Dist(p, o) end
      if not bs or s < bs then best, bs = p, s end
    end
    out[#out + 1] = { i = best.i, x = best.x, y = best.y, m = best.m, mx = best.mx, my = best.my }
  end
  return out
end
-- who sells what: { [item] = { npc, ... } } (R-3, 2026-12-25). ForeverDB's `vend` stopped at 30 sellers an item, the lowest numbers first
-- (Coarse Thread: nobody in Orgrimmar, so the "nearest" one stood on another continent). The prices seen at each vendor (vp), what he has few
-- of (vlim), his recorded list (vendx) and the prices you saw yourself name the others.
-- summoned by a player, there for minutes: nobody to send you to
D.SUMMONED = { [14337] = true, [254695] = true, [279949] = true }
local sellers, sellersOf
function D:VendorTable()
  if not DB then return {} end
  if sellers and sellersOf == DB then return sellers end
  local out, has = {}, {}
  local function add(item, npc)
    if type(item) ~= "number" or type(npc) ~= "number" or D.SUMMONED[npc] or not (DB.npc and DB.npc[npc]) then return end
    local l, h = out[item], has[item]
    if not l then l, h = {}, {}; out[item], has[item] = l, h end
    if not h[npc] then h[npc] = true; l[#l + 1] = npc end
  end
  for item, l in pairs(DB.vend or {}) do for _, npc in ipairs(l) do add(item, npc) end end
  for _, t in ipairs({ DB.vp or {}, DB.vlim or {}, DB.vendx or {}, I.db and I.db.price or {} }) do
    for npc, l in pairs(t) do if type(l) == "table" then for item in pairs(l) do add(item, npc) end end end
  end
  sellers, sellersOf = out, DB
  return out
end
function D:ForgetSellers() sellers = nil end
function D:Sellers(item) return D:VendorTable()[item] or {} end

function D.Nearest(from, pts)
  local best, bd
  for _, p in ipairs(pts) do
    local d = D.Dist(from, p)
    if not bd or d < bd then best, bd = p, d end
  end
  return best, bd or D.FAR
end

-- WoW Forever's islands and Teldrassil: you can't walk on or off them (ForeverDB spf.Landmasses).
-- 0 = the mainland of that continent.
function D.Landmass(pt)
  if pt.land ~= nil then return pt.land end
  pt.land = 0
  for k, l in pairs((DB and DB.spf and DB.spf.Landmasses) or {}) do
    if l.map == pt.i and pt.x >= l.minX and pt.x <= l.maxX and pt.y >= l.minY and pt.y <= l.maxY then
      pt.land = k
      break
    end
  end
  return pt.land
end
function D.CanWalk(a, b)
  return a.i == b.i and D.Landmass(a) == D.Landmass(b)
end
