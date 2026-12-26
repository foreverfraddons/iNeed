-- EyeKneed farming routes (user 2026-12-08): "research the routes addon node locations and high demand profession
-- material farming locations and make routes that can be followed via the arrow / EverArrow - for example you look
-- up copper ore, it gives you the closest route to you but has a routes button that opens a list of the full routes,
-- it guides you to the route and once you reach the route it begins ..."
-- Routes are worked out from ForeverDB, like the Routes addon does from gathered node spots:
--   1. what gives the item: gathering nodes (`odrop`: veins, deposits, herbs) - else creatures (`drop`, `skin`)
--   2. every spawn spot of those (`spw`, all of them), sorted into zones by the zones' outlines (`zbord`)
--   3. per zone: spots close together merged into one stop, the stops put in a loop (nearest next, then 2-opt)
--   4. best first: how much you'd find per yard you walk. The zones farming guides name for that material
--      (Method / Icy Veins / Wowhead WoW Forever + Classic guides, Dec 2026) get a star and a small lift.
-- Running a route (goal, tracker, loot, timer, the breakdown at the end) is Run.lua.
local I = EyeKneed
local D, C, T = I.Data, I.Catalog, I.T
local R = {}
I.Routes = R

-- ------------------------------------------------------------------ what can be gathered, with what skill
R.MINING = {
  ["Copper Vein"] = 1, ["Tin Vein"] = 65, ["Incendicite Mineral Vein"] = 65, ["Silver Vein"] = 75,
  ["Lesser Bloodstone Deposit"] = 75, ["Iron Deposit"] = 125, ["Indurium Mineral Vein"] = 150, ["Gold Vein"] = 155,
  ["Mithril Deposit"] = 175, ["Truesilver Deposit"] = 230, ["Dark Iron Deposit"] = 230, ["Small Thorium Vein"] = 245,
  ["Rich Thorium Vein"] = 275, ["Hakkari Thorium Vein"] = 275, ["Heavy Thorium Vein"] = 300,
}
R.HERBS = {
  Peacebloom = 1, Silverleaf = 1, Bloodthistle = 1, Earthroot = 15, Mageroyal = 50, Briarthorn = 70, Stranglekelp = 85,
  Bruiseweed = 100, ["Wild Steelbloom"] = 115, ["Grave Moss"] = 120, Kingsblood = 125, Liferoot = 150, Fadeleaf = 160,
  Goldthorn = 170, ["Khadgar's Whisker"] = 185, Wintersbite = 195, Firebloom = 205, ["Purple Lotus"] = 210,
  ["Arthas' Tears"] = 220, Sungrass = 230, Blindweed = 235, ["Ghost Mushroom"] = 245, Gromsblood = 250,
  ["Golden Sansam"] = 260, Dreamfoil = 270, ["Mountain Silversage"] = 280, Plaguebloom = 285, Icecap = 290,
  ["Black Lotus"] = 300,
  -- WoW Forever's new herbs: the skill they need isn't documented yet (0 = unknown, not checked)
  Marefoil = 0, Demonsage = 0, ["Death Lotus"] = 0, ["Star Lotus"] = 0,
}
-- the zones the farming guides send you to, per material (a star in the list, and a small lift in the order)
R.GUIDES = {
  ["Copper Ore"] = { "Zephras Isle", "Durotar", "Elwynn Forest", "Dun Morogh" },
  ["Tin Ore"] = { "Redridge Mountains", "Wetlands", "Ashenvale", "The Barrens", "Hillsbrad Foothills" },
  ["Silver Ore"] = { "Redridge Mountains", "Hillsbrad Foothills", "Ashenvale" },
  ["Iron Ore"] = { "Badlands", "Thousand Needles", "Riverglades", "Hillsbrad Foothills", "Arathi Highlands" },
  ["Gold Ore"] = { "Badlands", "Thousand Needles", "Arathi Highlands" },
  ["Mithril Ore"] = { "The Hinterlands", "Badlands", "Burning Steppes" },
  ["Truesilver Ore"] = { "The Hinterlands", "Badlands", "Burning Steppes", "Tanaris" },
  ["Thorium Ore"] = { "Mount Hyjal", "Burning Steppes", "Un'Goro Crater", "Winterspring", "Eastern Plaguelands" },
  ["Heavy Thorium Ore"] = { "Mount Hyjal" },
  ["Dark Iron Ore"] = { "Burning Steppes", "Searing Gorge" },
  ["Peacebloom"] = { "Mulgore", "Tirisfal Glades", "Zephras Isle", "Durotar", "Elwynn Forest" },
  ["Silverleaf"] = { "Mulgore", "Tirisfal Glades", "Elwynn Forest", "Zephras Isle" },
  ["Earthroot"] = { "Mulgore", "The Barrens", "Tirisfal Glades" },
  ["Mageroyal"] = { "The Barrens", "Silverpine Forest", "Loch Modan", "Westfall" },
  ["Briarthorn"] = { "The Barrens", "Duskwood", "Silverpine Forest" },
  ["Stranglekelp"] = { "Wetlands", "Stranglethorn Vale" },
  ["Bruiseweed"] = { "Stonetalon Mountains", "The Barrens", "Ashenvale" },
  ["Wild Steelbloom"] = { "Stranglethorn Vale", "Stonetalon Mountains", "Arathi Highlands" },
  ["Grave Moss"] = { "Desolace", "Duskwood" },
  ["Kingsblood"] = { "Stranglethorn Vale", "Wetlands", "Hillsbrad Foothills" },
  ["Liferoot"] = { "Dustwallow Marsh", "Stranglethorn Vale", "Swamp of Sorrows" },
  ["Fadeleaf"] = { "Dustwallow Marsh", "Stranglethorn Vale", "Arathi Highlands" },
  ["Goldthorn"] = { "Stranglethorn Vale", "Feralas", "Arathi Highlands" },
  ["Khadgar's Whisker"] = { "Stranglethorn Vale", "Feralas", "Arathi Highlands" },
  ["Wintersbite"] = { "Alterac Mountains" },
  ["Firebloom"] = { "Tanaris", "Searing Gorge", "Blasted Lands" },
  ["Purple Lotus"] = { "Azshara", "The Hinterlands", "Feralas", "Tanaris" },
  ["Arthas' Tears"] = { "Eastern Plaguelands", "Western Plaguelands", "Felwood" },
  ["Sungrass"] = { "Feralas", "Azshara", "The Hinterlands", "Un'Goro Crater" },
  ["Blindweed"] = { "Swamp of Sorrows", "Un'Goro Crater" },
  ["Ghost Mushroom"] = { "The Hinterlands" },
  ["Gromsblood"] = { "Felwood", "Blasted Lands", "Desolace" },
  ["Golden Sansam"] = { "Azshara", "Un'Goro Crater", "Eastern Plaguelands", "Felwood" },
  ["Dreamfoil"] = { "Azshara", "Eastern Plaguelands", "Un'Goro Crater", "Felwood" },
  ["Mountain Silversage"] = { "Winterspring", "Eastern Plaguelands", "Azshara", "Un'Goro Crater" },
  ["Plaguebloom"] = { "Eastern Plaguelands", "Western Plaguelands", "Felwood" },
  ["Icecap"] = { "Winterspring" },
  ["Marefoil"] = { "Mount Hyjal" }, ["Demonsage"] = { "Mount Hyjal" },
  ["Black Lotus"] = { "Burning Steppes", "Silithus", "Winterspring", "Eastern Plaguelands" },
  ["Runecloth"] = { "Felwood", "Winterspring", "Eastern Plaguelands", "Western Plaguelands", "Silithus" },
  ["Felcloth"] = { "Felwood" },
  ["Mageweave Cloth"] = { "Stranglethorn Vale", "Tanaris", "The Hinterlands", "Feralas" },
  ["Silk Cloth"] = { "Stranglethorn Vale", "Desolace", "Arathi Highlands" },
  ["Wool Cloth"] = { "Hillsbrad Foothills", "Duskwood", "Ashenvale" },
  ["Linen Cloth"] = { "Westfall", "Durotar", "The Barrens" },
  ["Rugged Leather"] = { "Un'Goro Crater", "Winterspring", "Feralas" },
  -- elementals, essences, pearls (Almar's / Warcraft Tavern / Dot Esports / Conquest Capped / RankedBoost farming guides)
  ["Elemental Earth"] = { "Badlands", "Silithus" }, ["Core of Earth"] = { "Badlands" },
  ["Elemental Fire"] = { "Un'Goro Crater", "Felwood", "Searing Gorge", "Burning Steppes" },
  ["Heart of Fire"] = { "Un'Goro Crater", "Searing Gorge", "Burning Steppes" },
  ["Elemental Water"] = { "Felwood", "Eastern Plaguelands", "Dustwallow Marsh" }, ["Globe of Water"] = { "Dustwallow Marsh", "Swamp of Sorrows" },
  ["Elemental Air"] = { "Silithus", "Azshara", "Winterspring" }, ["Breath of Wind"] = { "Desolace", "Thousand Needles", "Arathi Highlands" },
  ["Essence of Earth"] = { "Silithus", "Felwood", "Un'Goro Crater" }, ["Essence of Fire"] = { "Un'Goro Crater", "Felwood" },
  ["Essence of Water"] = { "Eastern Plaguelands", "Felwood" }, ["Essence of Air"] = { "Silithus", "Winterspring", "Azshara" },
  ["Living Essence"] = { "Felwood" }, ["Essence of Undeath"] = { "Western Plaguelands", "Eastern Plaguelands" },
  ["Ichor of Undeath"] = { "Western Plaguelands", "Duskwood" }, ["Demonic Rune"] = { "Felwood", "Blasted Lands" },
  ["Iridescent Pearl"] = { "Wetlands" }, ["Small Lustrous Pearl"] = { "Westfall", "Darkshore", "Wetlands" },
  ["Black Pearl"] = { "Azshara", "Feralas", "Dustwallow Marsh", "The Hinterlands", "Desolace" },
  ["Golden Pearl"] = { "Azshara", "Feralas", "Dustwallow Marsh", "The Hinterlands" },
  ["Big-mouth Clam"] = { "Azshara", "Feralas", "Dustwallow Marsh", "The Hinterlands" },
  ["Thick Leather"] = { "Feralas", "Stranglethorn Vale", "Tanaris" },
  ["Devilsaur Leather"] = { "Un'Goro Crater" },
}
local NODE_SKIP = { "Chest", "Crate", "Box", "Strongbox", "Cache", "TEST", "Barrel", "Sack", "Footlocker", "Trunk", "Coffer", "Locker" }
local POOLS = { "^School of ", " School$", " Swarm$", "^Floating Wreckage", "^Floating Debris", "^Oil Spill", "^Patch of Elemental Water", "^Bloodsail Wreckage" }

local MIN_SPOTS, MIN_STOPS = 6, 3
local LOOP_SPEED = 7              -- yards a second on foot (a lap's time)

-- ------------------------------------------------------------------ helpers
local function DB() return D.db end
local function itemName(id) return C.ItemName and C.ItemName(id) or tostring(id) end
function R.ItemIcon(id)
  local it = DB() and DB().item and DB().item[id]
  local ic = it and it[8]
  if (not ic or ic == 0) and GetItemIcon then local ok, v = pcall(GetItemIcon, id); if ok then ic = v end end
  return ic or 134400
end
-- a gathering node: { prof = "mining" | "herb", skill } (chests, crates and such aren't)
local nodeCache = {}
function R.NodeInfo(obj)
  local v = nodeCache[obj]
  if v ~= nil then return v or nil end
  local o = DB().obj and DB().obj[obj]
  local name = o and o[1]
  v = false
  if type(name) == "string" then
    local bad = false
    for _, w in ipairs(NODE_SKIP) do if name:find(w, 1, true) then bad = true end end
    local base = name:gsub("^Ooze Covered ", ""):gsub("^Poor ", "")
    if not bad then
      local pool = false
      for _, pat in ipairs(POOLS) do if name:find(pat) then pool = true end end
      if pool then v = { prof = "fish", skill = 1, name = name }
      elseif base == "Giant Clam" then v = { prof = "clam", name = name }
      elseif R.MINING[base] then v = { prof = "mining", skill = R.MINING[base], name = name }
      elseif R.HERBS[base] then v = { prof = "herb", skill = R.HERBS[base], name = name }
      elseif base:find(" Vein$") or base:find(" Deposit$") then v = { prof = "mining", skill = 1, name = name } end
    end
  end
  nodeCache[obj] = v
  return v or nil
end
-- skinning skill for a creature's level (classic rule)
function R.SkinSkill(lv)
  lv = lv or 1
  if lv <= 10 then return 1 elseif lv <= 20 then return (lv - 10) * 10 end
  return lv * 5
end

-- what gives the item: gathering nodes first; only when there are none, creatures (kill / skin)
local KILL_FLOOR, SKIN_MIN, ABOVE = 20, 1000, 2     -- 0.2% at least, and 20% of the best source's chance
function R.Sources(item, light)
  local db = DB()
  -- (the full data's uncapped lists: the everyday ForeverDB keeps the best 40 sources per item, and for
  -- essences those are raid bosses - the open-world elementals farmers kill are further down the list)
  if not light then D:Full() end
  local odrop, drop, idrop, skin = D:Table("odrop"), D:Table("drop"), D:Table("idrop"), D:Table("skin")
  local out = { kind = nil }
  local od = odrop and odrop[item]
  if od then
    for k = 1, #od - 1, 2 do
      local obj, ch = od[k], od[k + 1] or 0
      local n = type(obj) == "number" and R.NodeInfo(obj)
      if n and n.prof ~= "clam" and db.spw["o" .. obj] then
        out[#out + 1] = { key = "o" .. obj, w = ch > 0 and ch / 10000 or false, prof = n.prof, skill = n.skill, name = n.name }
      end
    end
  end
  -- (WoW Forever's own veins and herbs - Poor Copper Vein on Zephras Isle, Heavy Thorium Vein on Mount Hyjal,
  -- Marefoil, Demonsage ... - have spots players recorded but no loot table yet: matched by name)
  -- (a chance ForeverDB doesn't have: the lowest one it does have for it, not half - Death Lotus is 1 in 170)
  local least
  for _, s in ipairs(out) do if s.w and (not least or s.w < least) then least = s.w end end
  for _, s in ipairs(out) do s.w = s.w or least or 0.5 end
  local seen = {}
  for _, s in ipairs(out) do seen[s.key] = true end
  for _, obj in ipairs(R.NamedNodes()[item] or {}) do
    local key = "o" .. obj
    if not seen[key] then
      local n = R.NodeInfo(obj)
      out[#out + 1] = { key = key, w = 1, prof = n.prof, skill = n.skill, name = n.name }
      seen[key] = true
    end
  end
  -- (fishing pools are the way for fish; for anything else creatures come first - Essence of Water: the Toxic
  -- Horrors in Felwood, not fishing Patches of Elemental Water - the pools only when nothing drops it)
  local pools
  if #out > 0 then
    local fish = true
    for _, s in ipairs(out) do if s.prof ~= "fish" then fish = false end end
    local nm = db.item and db.item[item] and db.item[item][1] or ""
    if not fish then
      -- (an herb that floats in wreckage now and then: its herbs - no fishing needed)
      for k = #out, 1, -1 do if out[k].prof == "fish" then table.remove(out, k) end end
      out.kind = out[1].prof
      return out
    end
    if nm:find("^Raw ") or nm:find("Fish") then out.kind = "fish"; return out end
    pools = out
    out = { kind = nil }
  end
  -- creatures: every item that drops from (or is skinned from) creatures with known spots gets its farming routes
  -- (user 2026-12-13: "all items that DO drop from creatures should have routes to farm them just like everything
  -- else") - the chance floors below keep out the ones that only drop by fluke
  local lv = I.player.level or 1
  local cap = lv + ABOVE
  local byKey = {}
  -- (chance per 10000; for rare materials - pearls, gems, essences - what counts is relative to the best source)
  -- (your own side's people can't be fought: neither those of your side alone nor both sides' who have something to do - vendors, guards. A
  -- beast is "both sides'" too, without a job)
  local side = I.player and I.player.faction
  local function friend(key)
    local id = tonumber(key:sub(2))
    local f = id and D:Faction(id)
    return f ~= nil and (f == side or f == "AH" and db.nsvc ~= nil and db.nsvc[id] ~= nil)
  end
  local function add(key, ch, prof, n)
    if friend(key) then return end
    local lo, hi = n and tonumber(n[3]) or 1, n and tonumber(n[4]) or 1
    if lo > cap or not db.spw[key] then return end
    local s = byKey[key]
    if s then
      -- (dropped now and then, but mostly skinned: a skinner's route, with the skill it takes)
      if prof == "skin" and s.prof ~= "skin" and ch / 10000 > s.w then s.prof, s.skill = "skin", R.SkinSkill(s.lo) end
      s.w = s.w + ch / 10000
      return
    end
    s = { key = key, w = ch > 0 and ch / 10000 or 0.005, prof = prof, lo = lo, hi = hi,
      elite = (tonumber(n and n[5]) or 0) > 0, name = n and n[1], skill = prof == "skin" and R.SkinSkill(lo) or nil }
    byKey[key] = s
    out[#out + 1] = s
  end
  local cands = {}
  local function collect(list, mult, prof)
    for k = 1, #(list or {}) - 1, 2 do
      local id, ch = list[k], (list[k + 1] or 0) * mult
      if type(id) == "number" then cands[#cands + 1] = { id, ch, prof } end
    end
  end
  collect(drop and drop[item], 1, "kill")
  -- (inside something a creature drops: a pearl in a Big-mouth Clam - the clam's chance x the pearl's)
  local inside = idrop and idrop[item]
  for k = 1, #(inside or {}) - 1, 2 do
    local box, ch = inside[k], inside[k + 1] or 0
    if type(box) == "number" and ch >= 50 and drop and drop[box] then collect(drop[box], ch / 10000, "kill") end
  end
  local best = 0
  local w = D:World()
  -- (the bar is set by creatures you can farm: out in the world, at least 3 of them - a rare spawn or a lone
  -- boss with a 75% drop, Baron Charr's Essence of Fire, would otherwise rule out every elemental at 2%)
  local function outside(id)
    local n = 0
    for _, g in ipairs(db.spw["c" .. id] or {}) do if w[g[1]] then n = n + math.floor((#g - 1) / 2) end end
    return n >= 3
  end
  for _, c in ipairs(cands) do if c[2] > best and outside(c[1]) then best = c[2] end end
  -- (user 2026-12-13 "Medium leather not showing routes": nothing at your level -> the lowest ones there are, with
  -- their level shown, instead of no route at all)
  local lowest
  local function low(id)
    local n = type(id) == "number" and db.spw["c" .. id] and D:NPC(id)
    local lo = n and (tonumber(n[3]) or 1)
    if lo and (not lowest or lo < lowest) then lowest = lo end
  end
  for _, c in ipairs(cands) do low(c[1]) end
  local skl = skin and skin[item]
  for k = 1, #(skl or {}) - 1, 2 do low(skl[k]) end
  if lowest and lowest > cap then cap = lowest + 5 end
  local min = math.max(KILL_FLOOR, best * 0.1)
  for _, c in ipairs(cands) do
    if c[2] >= min or (c[2] == 0 and best == 0) then add("c" .. c[1], c[2], c[3], D:NPC(c[1])) end
  end
  local sk = skin and skin[item]
  local sbest = 0
  for k = 2, #(sk or {}), 2 do if (sk[k] or 0) > sbest then sbest = sk[k] end end
  local smin = math.min(SKIN_MIN, math.max(KILL_FLOOR, sbest * 0.2))   -- (rare scales: relative to the best)
  for k = 1, #(sk or {}) - 1, 2 do
    if (sk[k + 1] or 0) >= smin and type(sk[k]) == "number" then add("c" .. sk[k], sk[k + 1], "skin", D:NPC(sk[k])) end
  end
  -- (and clams lying about: Giant Clams under water)
  if od then
    for k = 1, #od - 1, 2 do
      local obj, ch = od[k], od[k + 1] or 0
      local n = type(obj) == "number" and R.NodeInfo(obj)
      if n and n.prof == "clam" and db.spw["o" .. obj] then
        out[#out + 1] = { key = "o" .. obj, w = ch > 0 and ch / 10000 or 0.02, prof = "clam", name = n.name }
      elseif not n and type(obj) == "number" and ch >= 1500 and db.spw["o" .. obj] then
        -- (something lying about to pick up - Blood of Heroes, Morrowgrain ...: not a chest)
        local o = db.obj and db.obj[obj]
        local nm = o and o[1]
        local chest = type(nm) ~= "string"
        for _, w in ipairs(NODE_SKIP) do if nm and nm:find(w, 1, true) then chest = true end end
        if not chest then out[#out + 1] = { key = "o" .. obj, w = ch / 10000, prof = "pickup", name = nm } end
      end
    end
  end
  if #out > 0 then
    -- (killing is the way when anything drops it; skinning when only skinning gives it; clams alone = clams)
    local kinds = {}
    for _, s in ipairs(out) do kinds[s.prof] = true end
    -- (leather, hides, scales: skinning gives them far more than a kill drops them - a skinning route then, which
    -- needs Skinning; user 2026-12-13 "Skinning routes not work properly")
    local wk, ws = 0, 0
    for _, s in ipairs(out) do
      if s.prof == "kill" then wk = wk + s.w elseif s.prof == "skin" then ws = ws + s.w end
    end
    out.kind = (kinds.skin and ws > wk * 2) and "skin" or kinds.kill and "kill" or kinds.skin and "skin" or kinds.clam and "clam" or "pickup"
  end
  if #out == 0 and pools then pools.kind = "fish"; return pools end
  return out
end

-- gathering nodes by the item their name says they give: { [item] = { obj, ... } }
-- ("Poor Copper Vein" / "Rich Thorium Vein" -> Copper Ore / Thorium Ore; an herb's node is named like the herb)
local named
local PREFIX = { "Ooze Covered ", "Poor ", "Small ", "Rich ", "Hakkari " }
function R.NamedNodes()
  if named then return named end
  local named_ = {}
  local db = DB()
  local byName = {}
  for id, it in pairs(db.item or {}) do
    if it[1] then
      local l = byName[it[1]]
      if not l then l = {}; byName[it[1]] = l end
      l[#l + 1] = id
    end
  end
  for obj, o in pairs(db.obj or {}) do
    local key = "o" .. obj
    if (db.spw[key] or (db.spm and db.spm[key])) and R.NodeInfo(obj) then
      local n = R.NodeInfo(obj)
      local item
      if n.prof == "herb" or R.HERBS[o[1]] then
        item = o[1]
      else
        local base = o[1]
        for _ = 1, 2 do for _, p in ipairs(PREFIX) do if base:sub(1, #p) == p then base = base:sub(#p + 1) end end end
        base = base:gsub(" Mineral Vein$", ""):gsub(" Vein$", ""):gsub(" Deposit$", "")
        item = base .. " Ore"
      end
      for _, id in ipairs(byName[item] or {}) do
        local l = named_[id]
        if not l then l = {}; named_[id] = l end
        l[#l + 1] = obj
      end
    end
  end
  named = named_
  return named
end
-- items with a route of nodes (for the search's item list)
function R.Gatherable()
  local out = {}
  for id in pairs(R.NamedNodes()) do out[id] = true end
  for id, od in pairs(DB().odrop or {}) do
    for k = 1, #od - 1, 2 do if type(od[k]) == "number" and R.NodeInfo(od[k]) then out[id] = true; break end end
  end
  return out
end

-- a map spot (uiMap, 0-1) in world coordinates: the game's own answer, else ForeverDB's map placement (umaa)
local placements
function R.MapToWorld(map, mx, my)
  local inst, x, y = D:WorldPos(map, mx, my)
  if inst then return inst, x, y end
  if not placements then
    placements = {}
    for _, a in pairs(DB().umaa or {}) do
      local l = placements[a[1]]
      if not l then l = {}; placements[a[1]] = l end
      l[#l + 1] = a
    end
  end
  for _, a in ipairs(placements[map] or {}) do
    local fx0, fy0, fx1, fy1 = a[4], a[5], a[6], a[7]
    if mx >= fx0 and mx <= fx1 and my >= fy0 and my <= fy1 and fx1 > fx0 and fy1 > fy0 then
      local u, v = (mx - fx0) / (fx1 - fx0), (my - fy0) / (fy1 - fy0)
      return a[2], a[11] - v * (a[11] - a[8]), a[12] - u * (a[12] - a[9])
    end
  end
end

-- ------------------------------------------------------------------ zones from their outlines (ForeverDB zbord)
local zones
local function zoneIndex()
  if zones then return zones end
  zones = {}
  for area, z in pairs(DB().zbord or {}) do
    local name = DB().area and DB().area[area] and DB().area[area][1]
    if type(z) == "table" and type(z.w) == "table" and z.c and name then
      local e = { area = area, inst = z.c, name = name, ui = z.ui, polys = {}, x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9 }
      for _, p in ipairs(z.w) do
        if type(p) == "table" and #p >= 6 then
          e.polys[#e.polys + 1] = p
          for j = 1, #p - 1, 2 do
            local x, y = p[j], p[j + 1]
            if x < e.x0 then e.x0 = x end
            if x > e.x1 then e.x1 = x end
            if y < e.y0 then e.y0 = y end
            if y > e.y1 then e.y1 = y end
          end
        end
      end
      if #e.polys > 0 then zones[#zones + 1] = e end
    end
  end
  return zones
end
local function inPoly(p, x, y)
  local inside, n = false, #p
  local jx, jy = p[n - 1], p[n]
  for k = 1, n - 1, 2 do
    local ix, iy = p[k], p[k + 1]
    if ((iy > y) ~= (jy > y)) and (x < (jx - ix) * (y - iy) / (jy - iy) + ix) then inside = not inside end
    jx, jy = ix, iy
  end
  return inside
end
function R.ZoneAt(inst, x, y)
  for _, z in ipairs(zoneIndex()) do
    if z.inst == inst and x >= z.x0 and x <= z.x1 and y >= z.y0 and y <= z.y1 then
      for _, p in ipairs(z.polys) do if inPoly(p, x, y) then return z end end
    end
  end
end
-- every spot of a spawn key with its zone (worked out once per key)
local spotCache = {}
local function spotsOf(key)
  local c = spotCache[key]
  if c then return c end
  c = {}
  local w = D:World()
  for _, g in ipairs(DB().spw[key] or {}) do
    local inst = g[1]
    if w[inst] then
      I.Tick()
      for j = 2, #g - 1, 2 do
        local z = R.ZoneAt(inst, g[j], g[j + 1])
        if z then c[#c + 1] = { g[j], g[j + 1], z } end
      end
    end
  end
  -- (spots players recorded on a zone's map - WoW Forever's own zones; zones the world list already has are skipped)
  local spm = DB().spm and DB().spm[key]
  if spm then
    local have = {}
    for _, p in ipairs(c) do have[p[3].area] = true end
    local byUi = {}
    for _, z in ipairs(zoneIndex()) do if z.ui then byUi[z.ui] = z end end
    for map, pts in pairs(spm) do
      for j = 1, #pts - 1, 2 do
        local inst, x, y = R.MapToWorld(map, pts[j] / 1000, pts[j + 1] / 1000)
        if inst and w[inst] then
          local z = R.ZoneAt(inst, x, y) or (byUi[map] and byUi[map].inst == inst and byUi[map])
          if z and not have[z.area] then c[#c + 1] = { x, y, z } end
        end
      end
    end
  end
  spotCache[key] = c
  return c
end

-- ------------------------------------------------------------------ a loop through a zone's spots
local function merge(pts, r)
  local cells, list = {}, {}
  for _, p in ipairs(pts) do
    local k = math.floor(p[1] / r) * 100000 + math.floor(p[2] / r)
    local c = cells[k]
    if not c then c = { sx = 0, sy = 0, n = 0, w = 0 }; cells[k] = c; list[#list + 1] = c end
    c.sx, c.sy, c.n, c.w = c.sx + p[1], c.sy + p[2], c.n + 1, c.w + p[4]
  end
  for _, c in ipairs(list) do c.x, c.y = c.sx / c.n, c.sy / c.n end
  return list
end
local function dist(a, b) local dx, dy = a.x - b.x, a.y - b.y; return math.sqrt(dx * dx + dy * dy) end
local function loopLen(s)
  local L = 0
  for k = 1, #s do L = L + dist(s[k], s[k % #s + 1]) end
  return L
end
function R.Tour(stops, cost)
  local dist = cost or dist
  local n = #stops
  if n < 3 then return stops end
  -- nearest next, from the stop furthest from the middle (a loop round the edge starts on the edge)
  local mx, my = 0, 0
  for _, s in ipairs(stops) do mx, my = mx + s.x, my + s.y end
  mx, my = mx / n, my / n
  local first, fd = 1, -1
  for k, s in ipairs(stops) do
    local d = (s.x - mx) ^ 2 + (s.y - my) ^ 2
    if d > fd then first, fd = k, d end
  end
  local left, tour = {}, { stops[first] }
  for k, s in ipairs(stops) do if k ~= first then left[#left + 1] = s end end
  while #left > 0 do
    I.Tick()
    local cur, bi, bd = tour[#tour], 1, nil
    for k, s in ipairs(left) do
      local d = dist(cur, s)
      if not bd or d < bd then bi, bd = k, d end
    end
    tour[#tour + 1] = table.remove(left, bi)
  end
  -- 2-opt: undo crossings
  for _ = 1, 40 do
    local better = false
    for a = 1, n - 2 do
      I.Tick()
      for b = a + 2, (a == 1) and n - 1 or n do
        local A, B, Cc, Dd = tour[a], tour[a + 1], tour[b], tour[b % n + 1]
        if dist(A, Cc) + dist(B, Dd) < dist(A, B) + dist(Cc, Dd) - 0.01 then
          local i, j = a + 1, b
          while i < j do tour[i], tour[j] = tour[j], tour[i]; i, j = i + 1, j - 1 end
          better = true
        end
      end
    end
    if not better then break end
  end
  return tour
end

-- ------------------------------------------------------------------ creature camps
-- (user: "routes for farming items off mobs should be smaller - a high density of mobs with a good drop rate in a
-- smaller area, nobody wants to roam the whole map". So for creatures: the zone's densest camps - the spot whose
-- surroundings hold the most drop chance, everything within CAMP_R of it - each its own short loop)
local CAMP_R, CAMP_MIN, CAMPS_PER_ZONE, CAMP_STOPS = 170, 3, 3, 16
local function camps(pts)
  local out, used = {}, {}
  for _ = 1, CAMPS_PER_ZONE do
    local grid = {}
    local function key(x, y) return math.floor(x / CAMP_R) * 100000 + math.floor(y / CAMP_R) end
    for i, p in ipairs(pts) do
      if not used[i] then
        local k = key(p[1], p[2])
        local c = grid[k]
        if not c then c = {}; grid[k] = c end
        c[#c + 1] = i
      end
    end
    local function around(x, y)
      local list, w = {}, 0
      local gx, gy = math.floor(x / CAMP_R), math.floor(y / CAMP_R)
      for dx = -1, 1 do for dy = -1, 1 do
        for _, i in ipairs(grid[(gx + dx) * 100000 + gy + dy] or {}) do
          local p = pts[i]
          if (p[1] - x) ^ 2 + (p[2] - y) ^ 2 <= CAMP_R * CAMP_R then list[#list + 1] = i; w = w + p[4] end
        end
      end end
      return list, w
    end
    local best, bw
    for i, p in ipairs(pts) do
      if not used[i] then
        if i % 10 == 0 then I.Tick() end
        local _, w = around(p[1], p[2])
        if not bw or w > bw then best, bw = i, w end
      end
    end
    if not best then break end
    -- (centred on the camp's weight, then gathered again around that centre)
    local list = around(pts[best][1], pts[best][2])
    local sx, sy, sw = 0, 0, 0
    for _, i in ipairs(list) do local p = pts[i]; sx, sy, sw = sx + p[1] * p[4], sy + p[2] * p[4], sw + p[4] end
    if sw > 0 then list = around(sx / sw, sy / sw) end
    -- (a zone with no proper camp still gets its best little one: a named creature, a rare - 2026-12-13)
    if #list == 0 or (#list < CAMP_MIN and #out > 0) then break end
    local members = {}
    for _, i in ipairs(list) do used[i] = true; members[#members + 1] = pts[i] end
    out[#out + 1] = members
  end
  return out
end
-- which part of the zone a spot is in: "north-west", "centre" ...
local function partOf(z, x, y)
  local fx = (x - z.x0) / math.max(1, z.x1 - z.x0)        -- (world x grows north)
  local fy = (y - z.y0) / math.max(1, z.y1 - z.y0)        -- (world y grows west)
  local ns = fx > 0.62 and "north" or fx < 0.38 and "south" or nil
  local ew = fy > 0.62 and "west" or fy < 0.38 and "east" or nil
  if ns and ew then return ns .. "-" .. ew end
  return ns or ew or "centre"
end

-- ------------------------------------------------------------------ gathering: areas, legs, detours
-- (user: "make the ore and herb routes more efficient - don't route through mountains and obstructions, don't go
-- around long obstructions for a couple of nodes and back out, don't cross big bodies of water")
-- Stops link into areas by distance, a leg costs its length (double past LINK), and a stop that costs a long detour for a node or two is
-- dropped. What lies between them - water, cliffs, rocks - is the walking map's to say: R.Refine / WayRound put the real ways in.
local LINK, DETOUR = 320, 200   -- yd: furthest link / detour per node
local GATHER_STOPS = 50
-- (a long leg with no node on it is dead walking: it costs double past LINK)
local function leg(a, b)
  local d = dist(a, b)
  return d + (d > LINK and (d - LINK) * 2 or 0)
end
-- spots merged into stops, each stop keeping its spots
local function mergeKeep(pts, r)
  local cells, list = {}, {}
  for _, p in ipairs(pts) do
    local k = math.floor(p[1] / r) * 100000 + math.floor(p[2] / r)
    local c = cells[k]
    if not c then c = { sx = 0, sy = 0, n = 0, w = 0, pts = {} }; cells[k] = c; list[#list + 1] = c end
    c.sx, c.sy, c.n, c.w = c.sx + p[1], c.sy + p[2], c.n + 1, c.w + p[4]
    c.pts[#c.pts + 1] = p
  end
  for _, c in ipairs(list) do c.x, c.y = c.sx / c.n, c.sy / c.n end
  return list
end
-- the zone's spots -> areas (stops linked over passable legs): { { pts... }, ... }
local function areas(inst, pts)
  local r = 40
  local stops = mergeKeep(pts, r)
  while #stops > 160 do r = r * 1.35; stops = mergeKeep(pts, r) end
  local parent = {}
  for i = 1, #stops do parent[i] = i end
  local function find(i) while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end return i end
  for i = 1, #stops do
    for j = i + 1, #stops do
      local a, b = stops[i], stops[j]
      if math.abs(a.x - b.x) <= LINK and math.abs(a.y - b.y) <= LINK and find(i) ~= find(j) then
        if dist(a, b) <= LINK then parent[find(i)] = find(j) end
      end
    end
  end
  local groups, order = {}, {}
  for i, st in ipairs(stops) do
    local g = find(i)
    if not groups[g] then groups[g] = {}; order[#order + 1] = groups[g] end
    for _, p in ipairs(st.pts) do table.insert(groups[g], p) end
  end
  table.sort(order, function(a, b) return #a > #b end)
  return order
end
-- a loop through an area's spots: legs weighed by the walk map, then stops not worth their detour dropped
local function gatherLoop(inst, pts)
  local r = 40
  local stops = mergeKeep(pts, r)
  while #stops > GATHER_STOPS do r = r * 1.35; stops = mergeKeep(pts, r) end
  if #stops < MIN_STOPS then return nil end
  local memo = {}
  local function cost(a, b)
    local ka, kb = tostring(a), tostring(b)
    local k = ka < kb and (ka .. kb) or (kb .. ka)
    local c = memo[k]
    if not c then c = leg(a, b); memo[k] = c end
    return c
  end
  local tour = R.Tour(stops, cost)
  -- (detours: what a stop adds to the loop, per spot it holds - the worst one over DETOUR goes, again and again)
  while #tour > MIN_STOPS do
    local worst, wv
    for i = 1, #tour do
      local a, b, c = tour[(i - 2) % #tour + 1], tour[i], tour[i % #tour + 1]
      local per = (cost(a, b) + cost(b, c) - cost(a, c)) / math.max(1, b.n)
      if per > DETOUR and (not wv or per > wv) then worst, wv = i, per end
    end
    if not worst then break end
    table.remove(tour, worst)
  end
  local kept = {}
  for _, st in ipairs(tour) do for _, p in ipairs(st.pts) do kept[#kept + 1] = p end end
  local len, walk = 0, 0
  for i = 1, #tour do
    len = len + dist(tour[i], tour[i % #tour + 1])
    walk = walk + cost(tour[i], tour[i % #tour + 1])
  end
  return tour, kept, len, walk
end
-- the ways round, put in once a route is wanted (started, shown on the map) - not for every route in the list
-- (with the navmesh the turns take a moment - ~1.5 s for a long loop - so they're worked out in the background, a
-- few ms a frame; the route runs on its stops meanwhile and gets the turns put in when they're ready. `now` =
-- at once, here)
-- ------------------------------------------------------------------ the navmesh: real walking distances
-- (user: "Fix the routes to use the navmesh". With ForeverDB_Nav, a gathering route is worked out again on real
-- walking distances: each stop's REF_NEAR nearest (within REF_REACH yd) walked on the mesh, every pair's walk from
-- those (Dijkstra over that graph), stops you can't walk to from the main part dropped, the loop ordered and its
-- detours pruned by walked yards, then length / score from the walk. In the background, best routes first; the
-- list re-sorts as they come in. route.meshed = done (route.meshFail = no mesh there: left as it was)
local REF_NEAR, REF_REACH = 6, 650
function R.Refine(route)
  if not route or route.meshed or route.camp or route.meshFail then return route end
  local Mh = I.Mesh
  local inst = route.inst
  if not (Mh and Mh.Has and Mh.Has(inst)) then route.meshFail = true; return route end
  local stops = {}
  for _, s in ipairs(route.stops) do if not s.via then stops[#stops + 1] = s end end
  local n = #stops
  if n < 2 then route.meshed = true; return route end
  local tick = I.Nav and I.Nav.tick
  -- the graph: walked yards to each stop's nearest ones
  local edge = {}
  for i = 1, n do edge[i] = {} end
  local tried = {}
  for i = 1, n do
    local near = {}
    for j = 1, n do
      if j ~= i then
        local d = dist(stops[i], stops[j])
        if d <= REF_REACH then near[#near + 1] = { j, d } end
      end
    end
    table.sort(near, function(a, b) return a[2] < b[2] end)
    for k = 1, math.min(REF_NEAR, #near) do
      local j = near[k][1]
      local key = i < j and (i * 1000 + j) or (j * 1000 + i)
      if not tried[key] then
        tried[key] = true
        local a, b = stops[i], stops[j]
        local p, len = Mh.Path(inst, a.x, a.y, b.x, b.y, { maxNodes = 6000, tick = tick, snap = 35 })
        if p then
          len = math.max(len, near[k][2])
          edge[i][j], edge[j][i] = len, len
        end
      end
    end
  end
  -- (tight clusters only link inside themselves: join clusters through their closest stops, while a walk exists)
  for _ = 1, n do
    local comp, nc = {}, 0
    for i = 1, n do
      if not comp[i] then
        nc = nc + 1
        local q, h = { i }, 1
        comp[i] = nc
        while q[h] do
          local u = q[h]; h = h + 1
          for v in pairs(edge[u]) do if not comp[v] then comp[v] = nc; q[#q + 1] = v end end
        end
      end
    end
    if nc <= 1 then break end
    -- the closest pairs between different clusters, nearest first; a few tries per pair of clusters
    local pairsList = {}
    for i = 1, n do for j = i + 1, n do
      if comp[i] ~= comp[j] then
        local d = dist(stops[i], stops[j])
        if d <= REF_REACH * 2 then pairsList[#pairsList + 1] = { i, j, d } end
      end
    end end
    table.sort(pairsList, function(a, b) return a[3] < b[3] end)
    local joined, triedC = false, {}
    for _, pr in ipairs(pairsList) do
      local ci, cj = comp[pr[1]], comp[pr[2]]
      local ck = ci < cj and (ci * 1000 + cj) or (cj * 1000 + ci)
      if (triedC[ck] or 0) < 3 then
        triedC[ck] = (triedC[ck] or 0) + 1
        local a, b = stops[pr[1]], stops[pr[2]]
        local p, len = Mh.Path(inst, a.x, a.y, b.x, b.y, { maxNodes = 15000, tick = tick, snap = 35 })
        if p then
          len = math.max(len, pr[3])
          edge[pr[1]][pr[2]], edge[pr[2]][pr[1]] = len, len
          triedC[ck] = 99
          joined = true
        end
      end
    end
    if not joined then break end
  end
  -- every pair's walk (Dijkstra from each stop; n <= 50)
  local sp = {}
  for s = 1, n do
    local dd, done = { [s] = 0 }, {}
    for _ = 1, n do
      local u, ud
      for v, dv in pairs(dd) do if not done[v] and (not ud or dv < ud) then u, ud = v, dv end end
      if not u then break end
      done[u] = true
      for v, w in pairs(edge[u]) do
        if not dd[v] or ud + w < dd[v] then dd[v] = ud + w end
      end
    end
    sp[s] = dd
  end
  -- the main part: the stops that reach the most spots
  local best, bw
  for s = 1, n do
    local w = 0
    for v in pairs(sp[s]) do w = w + (stops[v].n or 1) end
    if not bw or w > bw then best, bw = s, w end
  end
  local keep, idx = {}, {}
  for v in pairs(sp[best]) do keep[#keep + 1] = stops[v]; idx[stops[v]] = v end
  if #keep < MIN_STOPS then route.meshed = true; route.meshThin = true; return route end
  local function cost(a, b)
    local d = sp[idx[a]][idx[b]]
    return d or (dist(a, b) * 4 + 2000)
  end
  local tour = R.Tour(keep, cost)
  while #tour > MIN_STOPS do
    local worst, wv
    for i = 1, #tour do
      local a, b, c = tour[(i - 2) % #tour + 1], tour[i], tour[i % #tour + 1]
      local per = (cost(a, b) + cost(b, c) - cost(a, c)) / math.max(1, b.n or 1)
      if per > DETOUR and (not wv or per > wv) then worst, wv = i, per end
    end
    if not worst then break end
    table.remove(tour, worst)
  end
  local len, spots, w = 0, 0, 0
  for i = 1, #tour do
    len = len + cost(tour[i], tour[i % #tour + 1])
    local st = tour[i]
    spots = spots + #(st.pts or {})
    for _, p in ipairs(st.pts or {}) do w = w + (p[4] or 0) end
  end
  if spots == 0 then spots, w = route.spots, route.weight end
  route.dropped = (route.dropped or 0) + math.max(0, route.spots - spots)
  route.stops, route.len, route.walk, route.spots, route.weight = tour, len, len, spots, w
  route.score = w * 1000 / (len + 1500) * (route.rec and 1.3 or 1)
  route.meshed = true
  return route
end
local refJobs, refFrame, refLists = {}, nil, {}
-- queue a list's routes (best first) for the background; the list re-sorts and the window repaints as they finish
function R.RefineList(list)
  local Mh = I.Mesh
  if not (list and #list > 0 and Mh and Mh.Has and CreateFrame) then return end
  if refLists[list] then return end
  refLists[list] = true
  for _, route in ipairs(list) do
    if not route.camp and not route.meshed and Mh.Has(route.inst) then refJobs[#refJobs + 1] = { route = route, list = list } end
  end
  if #refJobs == 0 then return end
  if not refFrame then
    refFrame = CreateFrame("Frame")
    refFrame:SetScript("OnUpdate", function(self)
      local j = refJobs[1]
      if not j then self:Hide(); return end
      if not j.co then
        if j.route.meshed then table.remove(refJobs, 1); return end
        -- (its list isn't looked at any more: later, when it is again. A route that is started is worked out by R.Finish)
        local w = R.Window and R.Window()
        if not (w and w:IsShown() and w.item == j.route.item) then
          for k = #refJobs, 1, -1 do if refJobs[k].list == j.list then table.remove(refJobs, k) end end
          refLists[j.list] = nil
          return
        end
        j.co = coroutine.create(function() return R.Refine(j.route) end)
      end
      if I.Nav and I.Nav.SliceStart then I.Nav.SliceStart() end
      local ok = coroutine.resume(j.co)
      if not ok then j.route.meshFail = true end
      if not ok or coroutine.status(j.co) == "dead" then
        table.remove(refJobs, 1)
        -- (re-sorted after each one, so the best stays on top as they come in)
        table.sort(j.list, function(a, b) return a.score > b.score end)
        local w = R.Window and R.Window()
        if w and w:IsShown() and w.item and j.route and j.route.item == w.item and w.Paint then
          w.list = R.Ordered(w.list, D:PlayerPos()); pcall(w.Paint, w)
        end
      end
    end)
  end
  refFrame:Show()
end
function R.Refining(route) for _, j in ipairs(refJobs) do if j.route == route then return true end end return false end

local finJobs, finFrame = {}, nil
local function applyFinish(route, stops, len, old)
  old = old or route.stops
  route.stops, route.len = stops, len
  if I.Run and I.Run.Remapped then pcall(I.Run.Remapped, route, old) end
  if R.Redraw then pcall(R.Redraw) end
end
function R.Finish(route, now)
  if not route or route.round then return route end
  route.round = true
  if #route.stops <= 2 then return route end
  local Mh = I.Mesh
  if now or not (Mh and Mh.Has and Mh.Has(route.inst)) or not CreateFrame then
    if not route.meshed then R.Refine(route) end
    local stops, len = R.WayRound(route.inst, route.stops)
    applyFinish(route, stops, len)
    return route
  end
  -- (refined on the mesh first when it isn't yet: the stops and their order come from walking distances)
  -- (queued in the list's refining and not begun: taken from there; begun: this waits for it)
  for k = #refJobs, 1, -1 do
    if refJobs[k].route == route and not refJobs[k].co then table.remove(refJobs, k) end
  end
  local j = { route = route, before = route.stops }
  finJobs[#finJobs + 1] = j
  j.co = coroutine.create(function()
    while not route.meshed and R.Refining(route) do coroutine.yield() end
    local before = route.stops
    if not route.meshed then R.Refine(route) end
    local old = route.stops
    -- (other stops in another order: a run on it is told right away, not when the ways round are worked out too)
    if old ~= j.before and I.Run and I.Run.Remapped then pcall(I.Run.Remapped, route, before ~= old and before or j.before) end
    local stops, len = R.WayRound(route.inst, old)
    return stops, len, old
  end)
  if not finFrame then
    finFrame = CreateFrame("Frame")
    finFrame:SetScript("OnUpdate", function(self)
      local j = finJobs[1]
      if not j then self:Hide(); return end
      if I.Nav and I.Nav.SliceStart then I.Nav.SliceStart() end
      local ok, stops, len, old = coroutine.resume(j.co)
      if not ok or coroutine.status(j.co) == "dead" then
        table.remove(finJobs, 1)
        if ok and stops then applyFinish(j.route, stops, len, old) end
      end
    end)
  end
  finFrame:Show()
  return route
end
function R.Finishing(route) for _, j in ipairs(finJobs) do if j.route == route then return true end end return false end
-- the loop with the ways round cliffs and lakes put in: a leg whose straight line is blocked gets the turns of a
-- walkable way (Nav.TerrainPath) as extra stops marked `via` - the arrow leads round, nothing to gather there
local function wayRound(inst, a, b)
  local d = dist(a, b)
  -- (the navmesh, where there is one: the real way, round rocks and buildings too - turns only where it bends)
  local Mh = I.Mesh
  if Mh and Mh.Has and Mh.Has(inst) and d > 25 then
    local p, len = Mh.Path(inst, a.x, a.y, b.x, b.y, { maxNodes = 25000, tick = I.Nav and I.Nav.tick, snap = 35 })
    if p then
      if #p <= 1 or len <= d * 1.04 then return nil, nil, true end
      local pts = { { a.x, a.y } }
      for k = 1, #p - 1 do pts[#pts + 1] = { p[k].x, p[k].y } end
      pts[#pts + 1] = { b.x, b.y }
      return pts, len, true
    end
    -- (no way on the mesh at all: this leg can't be walked - the stop at its end is cut off)
    return nil, nil, false
  end
  return nil, nil, true
end
function R.WayRound(inst, tour0, cost)
  -- (on a copy: the list itself may be in use - a run going round it while this works in the background)
  local tour = {}
  for k, s in ipairs(tour0) do tour[k] = s end
  -- (a stop with no walkable way in from either side - a vein up on a ledge - is left out)
  local ways = {}
  local function way(a, b)
    local k = tostring(a) .. tostring(b)
    if ways[k] == nil then local p, l, ok = wayRound(inst, a, b); ways[k] = { p, l, ok } end
    return ways[k][1], ways[k][2], ways[k][3]
  end
  if #tour > 3 then
    local i = 1
    while i <= #tour and #tour > 3 do
      local p, s, n = tour[(i - 2) % #tour + 1], tour[i], tour[i % #tour + 1]
      local _, _, okIn = way(p, s)
      local _, _, okOut = way(s, n)
      if not okIn and not okOut then table.remove(tour, i) else i = i + 1 end
    end
    -- then, a leg still with no way: the end standing on the cliff goes (a pair tucked in a ledge), a few times
    for _ = 1, 8 do
      local cut
      for k = 1, #tour do
        local a, b = tour[k], tour[k % #tour + 1]
        local _, _, ok = way(a, b)
        if not ok then
          cut = k % #tour + 1
          break
        end
      end
      if not cut or #tour <= 3 then break end
      table.remove(tour, cut)
    end
  end
  local out, len, walk = {}, 0, 0
  for i = 1, #tour do
    local a, b = tour[i], tour[i % #tour + 1]
    out[#out + 1] = a
    local d = dist(a, b)
    local pts, plen = way(a, b)
    if pts and #pts > 2 then
      for m = 2, #pts - 1 do out[#out + 1] = { x = pts[m][1], y = pts[m][2], n = 0, w = 0, via = true } end
      len, walk = len + plen, walk + plen
    else
      len, walk = len + d, walk + (cost and cost(a, b) or d)
    end
  end
  return out, len, walk
end

-- ------------------------------------------------------------------ routes set by hand
-- (user 2026-12-23) Some loops are better drawn by someone who walked them: those come with ForeverDB
-- (froute) and replace the worked-out loop for everyone. ["<items>:<area>:<n>"] = { i = continent, t = when,
-- n = { x, y, kind, ... } }, kind 0 = a stop, 1 = a bend on the way. EyeKneedCollect.froute (this account's) counts
-- too; the newest of the two wins, { del = true, t } = back to the worked-out one.
local HAND_R = 45                       -- a hand-set stop gathers the spots this close to it
function R.HandKey(route)
  local items = {}
  for k, it in ipairs(route.items or { route.item }) do items[k] = it end
  table.sort(items)
  return table.concat(items, "+") .. ":" .. route.area .. ":" .. (route.part or 1), table.concat(items, "+") .. ":" .. route.area .. ":"
end
function R.Everyone() return (DB() or {}).froute or {} end
local function handEntries(prefix)
  local out = {}
  local own = type(EyeKneedCollect) == "table" and EyeKneedCollect or {}
  -- (redits: a tester's own changes, only on his account until they're approved - Editor.lua. They count before anything else)
  local mine = type(own.redits) == "table" and I.Editor and I.Editor.May() and own.redits or {}
  for _, src in ipairs({ DB().froute or {}, type(own.froute) == "table" and own.froute or {}, mine }) do
    for k, e in pairs(src) do
      if type(k) == "string" and k:sub(1, #prefix) == prefix and type(e) == "table" and not e.gone then
        if src == mine or not out[k] or (tonumber(e.t) or 0) >= (tonumber(out[k].t) or 0) then out[k] = e end
      end
    end
  end
  return out
end
local function centre(n, step, x, y)
  local sx, sy, m = 0, 0, 0
  for j = 1, #n, step do sx, sy, m = sx + (x(n, j) or 0), sy + (y(n, j) or 0), m + 1 end
  return sx / math.max(m, 1), sy / math.max(m, 1)
end
-- a number for a new hand-set loop: the route's own, unless another part's loop is saved under it already
function R.NewHandKey(route)
  if route.handKey then return route.handKey end
  local key, prefix = R.HandKey(route)
  local have = handEntries(prefix)
  local n = 1
  while have[key] and not have[key].del and n < 100 do key = prefix .. n; n = n + 1 end
  return key
end

-- put these stops on a route ({ x, y, via }): what each one gathers, the loop's length and its score come from them
-- (at: which of them a run on this route goes on with)
function R.SetStops(route, list, at)
  local old = route.stops
  route.allPts = route.allPts or {}
  local stops, spots, w = {}, 0, 0
  for k, s in ipairs(list) do
    stops[k] = { x = s.x, y = s.y, via = s.via and true or nil, n = 0, w = 0, pts = {} }
  end
  for _, p in ipairs(route.allPts) do
    local best, bd
    for _, st in ipairs(stops) do
      local d = math.sqrt((p[1] - st.x) ^ 2 + (p[2] - st.y) ^ 2)
      if not st.via and d <= HAND_R and (not bd or d < bd) then best, bd = st, d end
    end
    if best then
      best.pts[#best.pts + 1] = p
      best.n, best.w = best.n + 1, best.w + (p[4] or 0)
      spots, w = spots + 1, w + (p[4] or 0)
    end
  end
  route.stops, route.len = stops, #stops > 1 and loopLen(stops) or 0
  route.walk = route.len
  if spots > 0 then route.spots, route.weight = spots, w end
  route.score = (route.weight or 0) * 1000 / (route.len + 1500) * (route.rec and 1.3 or 1)
  route.meshed, route.round, route.hand = true, true, true
  if I.Run and I.Run.Remapped then pcall(I.Run.Remapped, route, old, at) end
  if R.Redraw then pcall(R.Redraw) end
  return route
end
local function applyHand(route, e, k)
  local list = {}
  for j = 1, #e.n - 2, 3 do
    local x, y = tonumber(e.n[j]), tonumber(e.n[j + 1])
    if x and y then list[#list + 1] = { x = x, y = y, via = tonumber(e.n[j + 2]) == 1 } end
  end
  local real = 0
  for _, s in ipairs(list) do if not s.via then real = real + 1 end end
  if real < 2 then return end
  route.handKey = k
  R.SetStops(route, list)
end
-- a zone can have several parts, and which one is number 1 can change with the data: each saved loop goes to the one
-- part it lies nearest to, each part gets one loop at most
local function handSet(routes)
  local byPrefix = {}
  for _, r in ipairs(routes) do
    if r.part then
      local _, prefix = R.HandKey(r)
      byPrefix[prefix] = byPrefix[prefix] or {}
      table.insert(byPrefix[prefix], r)
    end
  end
  for prefix, list in pairs(byPrefix) do
    local pairsOf = {}
    for k, e in pairs(handEntries(prefix)) do
      if not e.del and type(e.n) == "table" and #e.n >= 6 then
        local ex, ey = centre(e.n, 3, function(n, j) return tonumber(n[j]) end, function(n, j) return tonumber(n[j + 1]) end)
        for _, r in ipairs(list) do
          if e.i == r.inst then
            local rx, ry = centre(r.stops, 1, function(n, j) return n[j].x end, function(n, j) return n[j].y end)
            local d = math.sqrt((ex - rx) ^ 2 + (ey - ry) ^ 2)
            if #list == 1 or d < 900 then pairsOf[#pairsOf + 1] = { d = d, e = e, k = k, r = r } end
          end
        end
      end
    end
    table.sort(pairsOf, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.k < b.k end)
    local usedE, usedR = {}, {}
    for _, p in ipairs(pairsOf) do
      if not usedE[p.k] and not usedR[p.r] then
        usedE[p.k], usedR[p.r] = true, true
        applyHand(p.r, p.e, p.k)
      end
    end
  end
end

-- ------------------------------------------------------------------ every route for an item
local routeCache = {}
local GATHER_KINDS = { mining = true, herb = true, fish = true, clam = true, pickup = true }
R.GATHER_KINDS = GATHER_KINDS
-- extra = more items to gather on the same route (user: "maybe they want to farm herbs and ores in the route at
-- the same time") - their nodes join the first item's
function R.Build(item, extra)
  local lv = I.player.level or 1
  local items = { item }
  local more = {}
  for _, x in ipairs(extra or {}) do if x ~= item then more[#more + 1] = x end end
  table.sort(more)
  for _, x in ipairs(more) do items[#items + 1] = x end
  -- (with the dungeon keys you have: a door opens up the moment you get its key)
  local keys = ""
  if EverArrow and EverArrow.DoorLocked then
    for _, k in ipairs({ 7146, 6893, 12382, 18249 }) do keys = keys .. (EverArrow.DoorLocked({ key = k }) and "0" or "1") end
  end
  local ck = table.concat(items, "+") .. ":" .. lv .. ":" .. keys
  -- (for a row of the search: with what's loaded, and no walking distances - those are for a route you want, see RefineList)
  -- (in a fight it can't be loaded either: not kept as the real list)
  if not D.light then D:Full() end
  local light = not rawget(_G, "ForeverDBFull")
  if light then ck = ck .. "~" end
  if routeCache[ck] then
    if not D.light then R.RefineList(routeCache[ck]) end
    return routeCache[ck]
  end
  local srcs = R.Sources(item)
  if #items > 1 and GATHER_KINDS[srcs.kind] then
    local seen = {}
    for _, s in ipairs(srcs) do seen[s.key] = true end
    for k = 2, #items do
      local s2 = R.Sources(items[k])
      if GATHER_KINDS[s2.kind] then
        for _, s in ipairs(s2) do if not seen[s.key] then seen[s.key] = true; srcs[#srcs + 1] = s end end
      end
    end
  end
  local byZone, order = {}, {}
  for _, s in ipairs(srcs) do
    for _, p in ipairs(spotsOf(s.key)) do
      local z = p[3]
      local e = byZone[z.area]
      if not e then
        e = { z = z, pts = {}, w = 0, srcs = {}, skill = nil, lo = nil, hi = nil, elite = false }
        byZone[z.area] = e
        order[#order + 1] = e
      end
      e.pts[#e.pts + 1] = { p[1], p[2], s, s.w }
      e.w = e.w + s.w
      if not e.srcs[s.key] then
        e.srcs[s.key] = 0
        if s.skill and (not e.skill or s.skill < e.skill) then e.skill = s.skill end
        if s.lo and (not e.lo or s.lo < e.lo) then e.lo = s.lo end
        if s.hi and (not e.hi or s.hi > e.hi) then e.hi = s.hi end
        if s.elite then e.elite = true end
      end
      e.srcs[s.key] = e.srcs[s.key] + 1
    end
  end
  local guides = {}
  for _, it in ipairs(items) do for _, z in ipairs(R.GUIDES[itemName(it)] or {}) do guides[z] = true end end
  local out = {}
  local creatures = srcs.kind == "kill" or srcs.kind == "skin"
  if creatures then
    for _, e in ipairs(order) do
      for k, members in ipairs(camps(e.pts)) do
        local r = 22
        local stops = merge(members, r)
        while #stops > CAMP_STOPS do r = r * 1.3; stops = merge(members, r) end
        -- (one stop is fine: a rare or named creature standing in one place - user 2026-12-13 "all items that DO
        -- drop from creatures should have routes")
        if #stops >= 1 then
          stops = R.Tour(stops)
          local len = #stops > 2 and loopLen(stops) or (#stops == 2 and 2 * dist(stops[1], stops[2]) or 0)

          local w, cs, lo, hi, elite, sx, sy = 0, {}, nil, nil, false, 0, 0
          for _, p in ipairs(members) do
            local src = p[3]
            w = w + p[4]
            sx, sy = sx + p[1], sy + p[2]
            cs[src.key] = (cs[src.key] or 0) + 1
            if src.lo and (not lo or src.lo < lo) then lo = src.lo end
            if src.hi and (not hi or src.hi > hi) then hi = src.hi end
            if src.elite then elite = true end
          end
          local cx, cy = sx / #members, sy / #members
          local span = 0
          for _, p in ipairs(members) do span = math.max(span, math.sqrt((p[1] - cx) ^ 2 + (p[2] - cy) ^ 2)) end
          local keys = {}
          for key in pairs(cs) do keys[#keys + 1] = key end
          table.sort(keys, function(a, b) return cs[a] > cs[b] end)
          local skill
          for _, key in ipairs(keys) do
            for _, sr in ipairs(srcs) do if sr.key == key and sr.skill and (not skill or sr.skill < skill) then skill = sr.skill end end
          end
          local route = {
            id = item .. ":" .. e.z.area .. ":" .. k, item = item, area = e.z.area, inst = e.z.inst, ui = e.z.ui,
            zone = e.z.name .. " (" .. partOf(e.z, cx, cy) .. ")", zoneName = e.z.name, camp = true,
            span = math.floor(span * 2), stops = stops, len = len, spots = #members, weight = w, kind = srcs.kind,
            skill = skill, lo = lo, hi = hi, elite = elite, keys = keys, counts = cs, rec = guides[e.z.name] or false,
          }
          -- every creature's own spot: EverArrow follows them like a quest's kill objective (closest first, the
          -- killed / empty ones wait for their respawn) and puts them on the minimap - Run.lua
          local mobs = {}
          for _, p in ipairs(members) do mobs[#mobs + 1] = { p[1], p[2], p[3].key, p[3].name } end
          route.mobs = mobs
          -- (drop chance packed in a small walk; a camp of a handful of creatures runs dry while they respawn)
          route.score = w * 1000 / (len + 300) * math.min(1, #members / 10) * (route.rec and 1.3 or 1) * (elite and 0.6 or 1)
          out[#out + 1] = route
        end
      end
    end
    -- creatures inside dungeons / raids: one "route" per instance - its entrance is where EyeKneed takes you, the
    -- creatures to kill inside are listed (ForeverDB spf.Entrances = { [instance map] = { map, x, y, name } })
    local ent = DB().spf and DB().spf.Entrances or {}
    local wld = D:World()
    local byInst, iorder = {}, {}
    for _, src in ipairs(srcs) do
      for _, g in ipairs(DB().spw[src.key] or {}) do
        local inst = g[1]
        local e = not wld[inst] and not (I.Dungeons and I.Dungeons.SHUT[inst]) and ent[inst]          -- (a raid that isn't open: nothing to farm yet)
        if e and e.map and e.x then
          local d = byInst[inst]
          if not d then d = { e = e, w = 0, cs = {}, n = 0 }; byInst[inst] = d; iorder[#iorder + 1] = inst end
          local n = math.floor((#g - 1) / 2)
          d.n = d.n + n
          d.w = d.w + src.w * n
          d.cs[src.key] = (d.cs[src.key] or 0) + n
          if src.lo and (not d.lo or src.lo < d.lo) then d.lo = src.lo end
          if src.hi and (not d.hi or src.hi > d.hi) then d.hi = src.hi end
          if src.elite then d.elite = true end
          -- (where they stand inside: for picking the door nearest them - r68)
          d.pts = d.pts or {}
          for j = 2, #g - 1, 2 do if #d.pts < 200 then d.pts[#d.pts + 1] = { g[j], g[j + 1], src.w } end end
        end
      end
    end
    for _, inst in ipairs(iorder) do
      local d = byInst[inst]
      local keys = {}
      for key in pairs(d.cs) do keys[#keys + 1] = key end
      table.sort(keys, function(a, b) return d.cs[a] > d.cs[b] end)
      local z = R.ZoneAt(d.e.map, d.e.x, d.e.y)
      local route = {
        id = item .. ":dng" .. inst, item = item, area = "dng" .. inst, inst = d.e.map, ui = z and z.ui, dungeon = inst,
        zone = d.e.name .. " (dungeon)", zoneName = d.e.name, camp = true, span = 0, len = 0, spots = d.n,
        stops = { { x = d.e.x, y = d.e.y, n = 1, w = d.w } }, weight = d.w, kind = srcs.kind, lo = d.lo, hi = d.hi,
        elite = true, keys = keys, counts = d.cs, rec = false,
      }
      -- (after the open world's camps: a dungeon run is a longer trip)
      route.score = d.w * 1000 / 900 * math.min(1, d.n / 10) * 0.5
      -- (r68, user 2026-12-22: "Dungeons with multiple entrances should have multiple options for routes") one route
      -- per door, the door that puts you nearest them first; a farther door scores a little less
      local EA = EverArrow
      local doors = EA and EA.Doors and EA.Doors(inst)
      if doors and #doors > 1 then
        local reach = {}
        for k, dr in ipairs(doors) do
          local sum, ws = 0, 0
          for _, p in ipairs(d.pts or {}) do
            local dd = math.sqrt((p[1] - (dr.inx or 0)) ^ 2 + (p[2] - (dr.iny or 0)) ^ 2)
            sum, ws = sum + dd * p[3], ws + p[3]
          end
          reach[k] = ws > 0 and sum / ws or math.huge
        end
        local order = {}
        for k in ipairs(doors) do order[#order + 1] = k end
        table.sort(order, function(a, b) return reach[a] < reach[b] end)
        local best = reach[order[1]]
        for rank, k in ipairs(order) do
          local dr = doors[k]
          -- (a door into another wing - Scarlet Monastery's, Dire Maul's - doesn't lead to them: left out)
          -- (but an open door of the same wing stays in when the nearest one is locked for you)
          local near = rank == 1 or (reach[k] < math.huge and best < math.huge and reach[k] <= best + 150)
          local first = doors[order[1]]
          if not near and EA.DoorLocked and EA.DoorWing and EA.DoorLocked(first) and not EA.DoorLocked(dr) then
            near = EA.DoorWing(inst, dr) == EA.DoorWing(inst, first)
          end
          if near then
          local rr = {}
          for kk, vv in pairs(route) do rr[kk] = vv end
          local zz = R.ZoneAt(dr.i, dr.x, dr.y)
          rr.id = route.id .. ":" .. k
          rr.inst, rr.ui, rr.door = dr.i, zz and zz.ui or route.ui, dr.name
          rr.zoneName = d.e.name .. " - " .. dr.name
          rr.zone = rr.zoneName .. " (dungeon)"
          rr.stops = { { x = dr.x, y = dr.y, z = dr.z, n = 1, w = d.w } }
          rr.reach = reach[k] < math.huge and math.floor(reach[k]) or nil
          local f = (best and best > 0 and reach[k] < math.huge) and math.max(0.5, math.min(1, (best + 40) / (reach[k] + 40))) or 1
          -- (a locked door you have no key for: after the ones you can walk through)
          if EA.DoorLocked and EA.DoorLocked(dr) then f = f * 0.4 end
          rr.score = route.score * f * (rank == 1 and 1 or 0.98)
          out[#out + 1] = rr
          end
        end
      else
        out[#out + 1] = route
      end
    end
    table.sort(out, function(a, b) return a.score > b.score end)
    if light then for _, r in ipairs(out) do r.light = true end end
    routeCache[ck] = out
    if not D.light then R.RefineList(out) end
    return out
  end
  for _, e in ipairs(order) do
    if #e.pts >= MIN_SPOTS then
      local list = areas(e.z.inst, e.pts)
      local nAreas = 0
      for _, pts in ipairs(list) do if #pts >= MIN_SPOTS then nAreas = nAreas + 1 end end
      for k, pts in ipairs(list) do
        if #pts >= MIN_SPOTS then
          local stops, kept, len, walk = gatherLoop(e.z.inst, pts)
          if stops and #kept >= MIN_SPOTS then
            local w, cs, skill, sx, sy = 0, {}, nil, 0, 0
            local kinds = {}
            for _, p in ipairs(kept) do
              local src = p[3]
              w = w + p[4]
              sx, sy = sx + p[1], sy + p[2]
              cs[src.key] = (cs[src.key] or 0) + 1
              if src.skill and (not skill or src.skill < skill) then skill = src.skill end
              if src.prof and src.prof ~= "kill" then
                local cur = kinds[src.prof]
                if cur == nil or (src.skill and src.skill < cur) then kinds[src.prof] = src.skill or 0 end
              end
            end
            local keys = {}
            for key in pairs(cs) do keys[#keys + 1] = key end
            table.sort(keys, function(x, y) return cs[x] > cs[y] end)
            local nk = 0
            for _ in pairs(kinds) do nk = nk + 1 end
            local route = {
              id = ck .. ":" .. e.z.area .. ":" .. k, item = item, items = items, area = e.z.area, inst = e.z.inst, ui = e.z.ui,
              zone = nAreas > 1 and (e.z.name .. " (" .. partOf(e.z, sx / #kept, sy / #kept) .. ")") or e.z.name,
              zoneName = e.z.name, stops = stops, len = len, walk = walk, spots = #kept, weight = w,
              kind = nk > 1 and "mixed" or srcs.kind, kinds = kinds, skill = skill, keys = keys, counts = cs,
              rec = guides[e.z.name] or false, dropped = #pts - #kept, part = k, allPts = pts,
            }
            -- (a few spots in a tiny loop aren't a farm: nodes take minutes to come back - the + 1500 weighs that in;
            -- the walk-weighed length counts, so a loop over rough ground ranks lower than its straight length)
            route.score = w * 1000 / (walk + 1500) * (route.rec and 1.3 or 1)
            out[#out + 1] = route
          end
        end
      end
    end
  end
  handSet(out)
  table.sort(out, function(a, b) return a.score > b.score end)
  if light then for _, r in ipairs(out) do r.light = true end end
  routeCache[ck] = out
  if not D.light then R.RefineList(out) end
  return out
end
-- a route from a search row, wanted now: the same one from the full data
function R.Real(route)
  if not (route and route.light) then return route end
  local list = R.Build(route.item)
  -- (their numbers can differ: the one in that zone that lies nearest to it)
  local function mid(r)
    local x, y, n = 0, 0, 0
    for _, s in ipairs(r.stops or {}) do x, y, n = x + s.x, y + s.y, n + 1 end
    return x / math.max(1, n), y / math.max(1, n)
  end
  local mx, my = mid(route)
  local near, nd
  for _, r in ipairs(list) do
    if r.area == route.area and (r.dungeon ~= nil) == (route.dungeon ~= nil) then
      local x, y = mid(r)
      local d = (x - mx) ^ 2 + (y - my) ^ 2
      if not nd or d < nd then near, nd = r, d end
    end
  end
  if near then return near end
  -- (none there any more: the nearest one in that zone, else the nearest that isn't a dungeon - and said when it's another zone)
  list = R.Ordered(list, D:PlayerPos())
  local best
  for _, r in ipairs(list) do if r.area == route.area then return r end end
  for _, r in ipairs(list) do if not best and (route.dungeon or not r.dungeon) then best = r end end
  best = best or list[1] or route
  if best.zone ~= route.zone then I:Print(("With the full data the best place for %s is %s, not %s."):format(itemName(route.item), tostring(best.zone), tostring(route.zone))) end
  return best
end
-- (a quick yes / no from the everyday data, for the search list - the full data loads when a route is wanted)
local hasCache = {}
function R.Has(item)
  local v = hasCache[item]
  if v == nil then v = #R.Sources(item, true) > 0; hasCache[item] = v end
  return v
end
function R.Forget() wipe(routeCache); wipe(hasCache) end
I:On("IN_FULL_LOADED", function() R.Forget() end)
I:On("PLAYER_LEVEL_UP", function() R.Forget() end)

-- what else you could gather along a route: other veins / herbs with spots in its zone, most first
-- { { item, spots, ok, why }, ... }
function R.Extras(route)
  if not GATHER_KINDS[route.kind] and route.kind ~= "mixed" then return {} end
  local have = {}
  for _, it in ipairs(route.items or { route.item }) do have[it] = true end
  local out = {}
  for it in pairs(R.Gatherable()) do
    if not have[it] then
      local s = R.Sources(it, true)
      local nm = itemName(it)
      -- (ores and herbs themselves - not what a vein drops on the side: stone, gems, seeds)
      local main = (s.kind == "mining" and nm:find(" Ore$")) or (s.kind == "herb" and R.HERBS[nm] ~= nil)
      if main then
        local n, skill = 0, nil
        for _, src in ipairs(s) do
          for _, p in ipairs(spotsOf(src.key)) do if p[3].area == route.area then n = n + 1 end end
          if src.skill and (not skill or src.skill < skill) then skill = src.skill end
        end
        if n >= 5 then
          local ok, why = R.Need({ kind = s.kind, skill = skill })
          out[#out + 1] = { it, n, ok, why }
        end
      end
    end
  end
  table.sort(out, function(a, b) if a[3] ~= b[3] then return a[3] end return a[2] > b[2] end)
  for k = #out, 9, -1 do out[k] = nil end
  return out
end
-- the route of a rebuilt set nearest the one you had (same zone, its middle closest)
function R.Nearest(list, old)
  local function mid(r) local x, y = 0, 0 for _, st in ipairs(r.stops) do x, y = x + st.x, y + st.y end return x / #r.stops, y / #r.stops end
  local ox, oy = mid(old)
  local best, bd
  for _, r in ipairs(list) do
    if r.area == old.area then
      local x, y = mid(r)
      local d = (x - ox) ^ 2 + (y - oy) ^ 2
      if not bd or d < bd then best, bd = r, d end
    end
  end
  return best
end
function R.ItemsText(route)
  local t = {}
  for _, it in ipairs(route.items or { route.item }) do t[#t + 1] = itemName(it) end
  return table.concat(t, " + ")
end

-- the profession a route needs, and whether you have it high enough: ok, "needs Mining 175" / nil
local PROF = { mining = { 186, "Mining" }, herb = { 182, "Herbalism" }, skin = { 393, "Skinning" }, fish = { 356, "Fishing" } }
function R.Need(route)
  if route.kind == "mixed" and route.kinds then
    for kind, skill in pairs(route.kinds) do
      local ok, why = R.Need({ kind = kind, skill = skill })
      if not ok then return ok, why end
    end
    return true
  end
  local p = PROF[route.kind]
  if not p then return true end
  local mine = I.Prof and I.Prof.Of and I.Prof.Of(p[1])
  local need = math.max(1, route.skill or 1)
  if not mine then return false, "needs " .. p[2] .. (need > 1 and (" " .. need) or "") end
  if (mine.rank or 0) < need then return false, ("needs %s %d (you %d)"):format(p[2], need, mine.rank or 0) end
  return true
end
function R.KindWord(route, n)
  local k = route.kind
  if k == "mixed" then return n == 1 and "node" or "nodes" end
  if k == "mining" then return n == 1 and "vein" or "veins" end
  if k == "herb" then return n == 1 and "herb" or "herbs" end
  if k == "clam" then return n == 1 and "clam" or "clams" end
  if k == "fish" then return n == 1 and "fishing pool" or "fishing pools" end
  if k == "pickup" then return n == 1 and "spot" or "spots" end
  return n == 1 and "creature" or "creatures"
end
-- the stop nearest to you (index, distance) on the route's continent
function R.Entry(route, here)
  if not (here and here.i == route.inst) then return 1, nil end
  local bi, bd = 1, nil
  for k, s in ipairs(route.stops) do
    local d = D.Dist(here, { i = route.inst, x = s.x, y = s.y })
    if not bd or d < bd then bi, bd = k, d end
  end
  return bi, bd
end
function R.Pt(route, k)
  local s = route.stops[k]
  return s and { i = route.inst, x = s.x, y = s.y, z = s.z }
end
function R.LapTime(route) return route.len / LOOP_SPEED end
function R.RealStops(route)
  local n = 0
  for _, st in ipairs(route.stops) do if not st.via then n = n + 1 end end
  return n
end
function R.Describe(route)
  local real = 0
  for _, st in ipairs(route.stops) do if not st.via then real = real + 1 end end
  local bits = route.camp and { "a camp about " .. I.Yards(math.max(route.span, 40)) .. " across", real .. " stops",
    I.Yards(route.len) .. " loop" } or
    { real .. " stops", I.Yards(route.len) .. " loop", "about " .. I.Time(R.LapTime(route)) .. " a lap on foot" }
  local t = { table.concat(bits, " - ") }
  local w = route.spots .. " " .. R.KindWord(route, route.spots)
  if route.lo then
    t[#t + 1] = w .. ", level " .. (route.lo == route.hi and route.lo or (route.lo .. "-" .. route.hi)) .. (route.elite and " (elites)" or "")
  elseif route.skill and route.skill > 0 then
    local lt = R.LevelText(route)
    t[#t + 1] = w .. ", skill " .. route.skill .. (lt and (", zone " .. lt) or "")
  else
    t[#t + 1] = w
  end
  return t
end

-- ------------------------------------------------------------------ zone levels (where it's safe for you)
-- [uiMapID] = { lo, hi }: the Warcraft Wiki's "Zones by level (original)" (the same list Questicus Maps shows),
-- WoW Forever's own zones from their wiki pages. Cities and unlisted zones: none.
R.MAP_LEVELS = {
  [1416] = { 30, 40 }, [1417] = { 30, 40 }, [1418] = { 35, 45 }, [1419] = { 45, 55 }, [1420] = { 1, 10 },
  [1421] = { 10, 20 }, [1422] = { 51, 58 }, [1423] = { 53, 60 }, [1424] = { 20, 30 }, [1425] = { 40, 50 },
  [1426] = { 1, 10 }, [1427] = { 45, 50 }, [1428] = { 50, 58 }, [1429] = { 1, 10 }, [1430] = { 55, 60 },
  [1431] = { 18, 30 }, [1432] = { 10, 20 }, [1433] = { 15, 25 }, [1434] = { 30, 45 }, [1435] = { 35, 45 },
  [1436] = { 10, 20 }, [1437] = { 20, 30 },
  [1411] = { 1, 10 }, [1412] = { 1, 10 }, [1413] = { 10, 25 }, [1438] = { 1, 10 }, [1439] = { 10, 20 },
  [1440] = { 18, 30 }, [1441] = { 25, 35 }, [1442] = { 15, 27 }, [1443] = { 30, 40 }, [1444] = { 40, 50 },
  [1445] = { 35, 45 }, [1446] = { 40, 50 }, [1447] = { 45, 55 }, [1448] = { 48, 55 }, [1449] = { 48, 55 },
  [1450] = { 55, 60 }, [1451] = { 55, 60 }, [1452] = { 55, 60 },
  [2548] = { 35, 45 }, [2521] = { 1, 12 }, [2482] = { 60, 60 }, [2652] = { 40, 53 },
}
-- the levels of what you'd meet there: the camp's creatures, else the zone's range (or the game's own); lo, hi
function R.Levels(route)
  if route.lo then return route.lo, route.hi end
  local lv = route.ui and R.MAP_LEVELS[route.ui]
  if not lv and route.ui and C_Map and C_Map.GetMapLevels then
    local ok, lo, hi = pcall(C_Map.GetMapLevels, route.ui)
    if ok and type(lo) == "number" and type(hi) == "number" and lo > 0 and hi >= lo then lv = { lo, hi } end
  end
  if lv then return lv[1], lv[2] end
end
-- how well it fits your level: 0 = right for you; more = less fitting (too dangerous counts far more than too easy)
function R.LevelMiss(route, lvl)
  lvl = lvl or (I.player and I.player.level) or (UnitLevel and UnitLevel("player")) or 1
  local lo, hi = R.Levels(route)
  if not lo then return 0 end
  if lvl < lo - 2 then return (lo - 2 - lvl) * 3 end       -- (creatures well above you)
  -- (creature camps: the ones at your level first - user 2026-12-13 "not displaying them closest/best for current
  -- level"; a zone's gathering loop only counts once it's long past)
  if route.camp then
    if lvl > hi + 2 then return (lvl - hi - 2) * 1.0 end
    return 0
  end
  if lvl > hi + 8 then return (lvl - hi - 8) * 0.5 end     -- (long past it: grey, but safe)
  return 0
end
-- "level 10-20" coloured for you (red above you, yellow at, green / grey below)
function R.LevelText(route, lvl)
  local lo, hi = R.Levels(route)
  if not lo then return nil end
  lvl = lvl or (I.player and I.player.level) or 1
  local col = lvl < lo - 2 and "ff6152" or (lvl <= hi and "e0b04a") or (lvl <= hi + 8 and "4fd1c5") or "9a9a9a"
  return ("|cff%slevel %s|r"):format(col, lo == hi and lo or (lo .. "-" .. hi))
end

-- ------------------------------------------------------------------ the "Farm: X" row in the list
local function candOf(route, here)
  local k, d = R.Entry(route, here)
  local pt = R.Pt(route, k)
  local ok, why = R.Need(route)
  local c = { key = "route:" .. route.id, name = route.zone .. " route", sub = route.zone, pt = pt, dist = d, far = d == nil,
    sure = true, tags = {}, lines = R.Describe(route), route = route, entry = k }
  c.tags[#c.tags + 1] = R.RealStops(route) .. " stops"
  c.tags[#c.tags + 1] = route.camp and (I.Yards(math.max(route.span, 40)) .. " across") or (I.Yards(route.len) .. " loop")
  if route.rec then c.tags[#c.tags + 1] = "guides' pick" end
  if not ok then c.tags[#c.tags + 1] = why; c.cant = true end
  if route.dungeon then
    c.name = route.zoneName .. " (dungeon)"
    c.tags = { "dungeon", "kill: " .. R.KillNames(route) }
    if not ok then c.tags[#c.tags + 1] = why; c.cant = true end
    c.note = "Kill " .. R.KillNames(route) .. " inside - EyeKneed takes you to the entrance."
    return c
  end
  c.note = (route.rec and "|TInterface\\COMMON\\FavoritesIcon:12|t " or "") .. (route.camp and
    (route.spots .. (route.spots == 1 and " creature in " or " creatures in ") .. I.Yards(math.max(route.span, 40))) or (R.RealStops(route) .. " stops, " .. I.Yards(route.len) .. " loop"))
  return c
end
R.CandOf = candOf
-- the creatures a route is for, by name, most first ("Venoxis, Razzashi Serpent")
function R.KillNames(route, max)
  local t = {}
  for _, key in ipairs(route.keys or {}) do
    local n = D:NPC(tonumber(key:sub(2)))
    if n and n[1] then t[#t + 1] = n[1] end
    if #t >= (max or 3) then break end
  end
  return #t > 0 and table.concat(t, ", ") or "the creatures"
end
-- the order routes are offered in, everywhere (the Farm row, the routes window): the one for you first - one you can
-- do, nearest, at your level - then the best of the rest (user 2026-12-13, T-0017: "should be prioritizing nearest
-- farm area", not most per yard walked). Yield only breaks near-ties: a route twice as good counts as 1/3 nearer.
local function rank(route, here)
  local _, d = R.Entry(route, here)
  local ok = R.Need(route)
  local miss = R.LevelMiss(route)
  return (ok and 0 or 1e7) + (d and d / (1 + math.min(route.score or 0, 40) / 40) * (1 + miss * 0.5) or (5e6 - (route.score or 0)))
    + miss * 600 + (route.dungeon and 2e6 or 0)
end
function R.Ordered(list, here)
  local out, key = {}, {}
  -- (a camp of a few creatures is empty after a minute: behind the proper ones when there are any)
  local proper = false
  for _, r in ipairs(list or {}) do if r.camp and not r.dungeon and (r.spots or 0) >= 12 and R.Need(r) and R.LevelMiss(r) == 0 then proper = true end end
  for _, r in ipairs(list or {}) do
    out[#out + 1] = r
    key[r] = rank(r, here) + (proper and r.camp and not r.dungeon and not r.rec and (r.spots or 0) < 6 and 3000 or 0)
  end
  table.sort(out, function(a, b) return key[a] < key[b] end)
  return out
end
function R.Cands(item, here)
  local out = {}
  for _, route in ipairs(R.Ordered(R.Build(item), here)) do out[#out + 1] = candOf(route, here) end
  return out
end
function R.FarmQuery(item)
  if not (item and R.Has(item)) then return nil end
  local name = itemName(item)
  return { id = "farm" .. item, label = "Farm: " .. name, icon = R.ItemIcon(item), itemID = item,
    spec = { kind = "farm", id = item }, kw = "farm route gather mine herb", farm = true,
    find = function(here) return R.Cands(item, here) end,
    buttons = {
      way = { label = "Routes", tip = "Every route for " .. name .. ", nearest at your level first.", fn = function(c) R.ShowList(item) end },
      guide = { label = "Start", tip = "Set a goal, then go: EyeKneed takes you to the route and leads you round it.",
        fn = function(c) if c and c.route and I.Run then I.Run.Ask(c.route) end end },
    },
    info = function()
      local s = R.Sources(item)
      local what = s.kind == "mining" and "veins" or s.kind == "herb" and "herbs" or s.kind == "fish" and "fishing pools" or s.kind == "clam" and "clams"
        or s.kind == "pickup" and "spots" or "creatures"
      return { ("Routes through the %s that give it, per zone - the nearest one you can do first."):format(what) }
    end }
end

-- ------------------------------------------------------------------ the routes window
local W, ROWS, ROW_H = 400, 7, 52
local win
local function build()
  win = CreateFrame("Frame", "EyeKneedRoutes", UIParent)
  win:SetSize(W, 96 + ROWS * ROW_H)
  T.Panel(win, true)
  win:SetFrameStrata("DIALOG")
  T.Front(win)
  win:SetPoint("CENTER", 0, 40)
  win:EnableMouse(true)
  win:SetMovable(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "EyeKneedRoutes")
  win.icon = win:CreateTexture(nil, "ARTWORK")
  win.icon:SetSize(28, 28)
  win.icon:SetPoint("TOPLEFT", 12, -10)
  win.title = T.Text(win, 14, T.c.gold)
  win.title:SetPoint("TOPLEFT", win.icon, "TOPRIGHT", 8, -1)
  win.sub = T.Text(win, 10, T.c.dim)
  win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -2)
  win.sub:SetPoint("RIGHT", win, "RIGHT", -34, 0)
  win.sub:SetJustifyH("LEFT")
  win.close = T.Button(win, "x", 20, 20)
  win.close:SetPoint("TOPRIGHT", -8, -8)
  win.close:SetScript("OnClick", function() win:Hide() end)
  win.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, win)
    r:SetSize(W - 20, ROW_H - 4)
    r:SetPoint("TOPLEFT", 10, -50 - (i - 1) * ROW_H)
    r.bg = T.RFill(r, "bg2")
    T.Border(r, T.c.line)
    r:EnableMouse(true)
    r.name = T.Text(r, 12, T.c.gold)
    r.name:SetPoint("TOPLEFT", 8, -5)
    r.name:SetPoint("RIGHT", r, "RIGHT", -82, 0)
    r.name:SetJustifyH("LEFT")
    r.l1 = T.Text(r, 10, T.c.text)
    r.l1:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.l1:SetPoint("RIGHT", r, "RIGHT", -82, 0)
    r.l1:SetJustifyH("LEFT")
    r.l1:SetWordWrap(false)
    r.l2 = T.Text(r, 10, T.c.dim)
    r.l2:SetPoint("TOPLEFT", r.l1, "BOTTOMLEFT", 0, -1)
    r.l2:SetPoint("RIGHT", r, "RIGHT", -82, 0)
    r.l2:SetJustifyH("LEFT")
    r.l2:SetWordWrap(false)
    r.start = T.Button(r, "Start", 70, 20)
    r.start:SetPoint("TOPRIGHT", -6, -5)
    r.start:SetScript("OnClick", function() if r.route and I.Run then win:Hide(); I.Run.Ask(r.route) end end)
    r.map = T.Button(r, "Map", 70, 18)
    r.map:SetPoint("TOPRIGHT", r.start, "BOTTOMRIGHT", 0, -3)
    r.map.tip = "Open the zone's map: the route is drawn on it."
    r.map:SetScript("OnClick", function() if r.route then R.ShowOnMap(r.route) end end)
    r:SetScript("OnMouseWheel", function(_, d) win.offset = math.max(0, math.min((win.offset or 0) - d, math.max(0, #win.list - ROWS))); win:Paint() end)
    r:EnableMouseWheel(true)
    r:SetScript("OnEnter", function(s)
      if not s.route then return end
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      GameTooltip:AddLine(s.route.zone, 1, 0.82, 0)
      for _, l in ipairs(R.Describe(s.route)) do GameTooltip:AddLine(l, 1, 1, 1, true) end
      local names = {}
      for k = 1, math.min(4, #s.route.keys) do
        local key = s.route.keys[k]
        local id = tonumber(key:sub(2))
        local nm = key:sub(1, 1) == "o" and (DB().obj[id] and DB().obj[id][1]) or (D:NPC(id) and D:NPC(id)[1])
        if nm then names[#names + 1] = nm end
      end
      if #names > 0 then GameTooltip:AddLine("From: " .. table.concat(names, ", "), 0.7, 0.7, 0.7, true) end
      if s.route.rec then GameTooltip:AddLine("A spot farming guides recommend for this.", 0.31, 0.82, 0.77, true) end
      if (s.route.dropped or 0) > 0 then
        GameTooltip:AddLine(s.route.dropped .. " out-of-the-way spots left out (a long walk, water or rough ground for a node or two).", 0.7, 0.7, 0.7, true)
      end
      if R.GATHER_KINDS[s.route.kind] or s.route.kind == "mixed" then
        GameTooltip:AddLine("Want herbs and ore on the same trip? Press Start - \"Also gather\" adds them.", 0.7, 0.7, 0.7, true)
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.rows[i] = r
  end
  win.foot = T.Text(win, 10, T.c.dim)
  win.foot:SetPoint("BOTTOMLEFT", 12, 12)
  win.foot:SetPoint("RIGHT", win, "RIGHT", -12, 0)
  win.foot:SetJustifyH("LEFT")
  win:EnableMouseWheel(true)
  win:SetScript("OnMouseWheel", function(_, d) win.offset = math.max(0, math.min((win.offset or 0) - d, math.max(0, #win.list - ROWS))); win:Paint() end)
  function win:Paint()
    local here = D:PlayerPos()
    for i = 1, ROWS do
      local r = self.rows[i]
      local route = self.list[(self.offset or 0) + i]
      r.route = route
      if route then
        local ok, why = R.Need(route)
        local _, d = R.Entry(route, here)
        local lt = R.LevelText(route)
        r.name:SetText((route.rec and "|TInterface\\COMMON\\FavoritesIcon:14|t " or "") .. route.zone .. (lt and ("  " .. lt) or ""))
        local desc = R.Describe(route)
        r.l1:SetText(desc[1])
        local far = d and (I.Yards(d) .. " away") or "another continent"
        r.l2:SetText((desc[2] or "") .. "  -  " .. (ok and far or ("|cffe05a4a" .. why .. "|r")))
        r:Show()
      else
        r:Hide()
      end
    end
    local n = #self.list
    self.foot:SetText(n == 0 and "No routes known for this yet." or
      (n .. (n == 1 and " route" or " routes") .. ", nearest at your level first. |TInterface\\COMMON\\FavoritesIcon:12|t = farming guides' pick."
        .. (n > ROWS and "  Scroll for more." or "")))
  end
  win:Hide()
end
function R.ShowList(item)
  if not win then build() end
  win.item = item
  win.list = R.Ordered(R.Build(item), D:PlayerPos())
  win.offset = 0
  win.icon:SetTexture(R.ItemIcon(item))
  win.title:SetText("Routes: " .. itemName(item))
  local s = R.Sources(item)
  win.sub:SetText(s.kind == "mining" and "Mining routes through every vein that gives it." or s.kind == "herb" and
    "Herbalism routes through every herb spot." or s.kind == "skin" and "Skinning: creatures that give it." or
    s.kind == "clam" and "Clams to open along the shore and under water." or s.kind == "fish" and "Fishing pools to fish from." or
    s.kind == "pickup" and "Spots where it lies about, to pick up." or
    "Creatures that drop it (or a clam / container with it inside).")
  win:Paint()
  win:Show()
  if I.Menu and I.Menu.Close then I.Menu:Close() end
end
R.Window = function() return win end

-- ------------------------------------------------------------------ the route on the world map
-- (the same way the arrow's map line is drawn: a frame of our own on the map's canvas, raised above the map's
-- tiles and pins - textures on the canvas itself sit under the tile frames and never show)
local wm = { lines = {}, dots = {} }
local mapHooked, shownRoute = false, nil
local function canvasOf()
  local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
  return (sc and sc.Child) or (WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas())
end
local function hideAll()
  for _, l in ipairs(wm.lines) do l.bg:Hide(); l.fg:Hide() end
  for _, d in ipairs(wm.dots) do d:Hide() end
end
local drawMapNow
local function drawMap() local ok, err = pcall(drawMapNow); if not ok and I.Debug then I:Debug(err) end end
R.Redraw = drawMap
function drawMapNow()
  hideAll()
  -- (one you asked to see comes before the one you're running)
  local route = shownRoute or (I.Run and I.Run.Route and I.Run.Route())
  if not (route and WorldMapFrame and WorldMapFrame:IsShown()) then return end
  local canvas = canvasOf()
  local map = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  if not (canvas and map) then return end
  if not wm.frame then
    wm.frame = CreateFrame("Frame", nil, canvas)
    wm.frame:SetAllPoints(canvas)
  end
  if wm.frame:GetParent() ~= canvas then wm.frame:SetParent(canvas); wm.frame:SetAllPoints(canvas) end
  wm.frame:SetFrameLevel(math.min(9000, (canvas:GetFrameLevel() or 1) + 2500))
  wm.frame:Show()
  local cw, ch = canvas:GetSize()
  if not (cw and cw > 0 and ch and ch > 0) then return end
  local scale = (canvas.GetScale and canvas:GetScale()) or 1
  local n = #route.stops
  local here = I.Run and I.Run.Route and I.Run.Route() == route and I.Run.Index and I.Run.Index() or nil
  local pts = {}
  for i = 1, n do
    local x, y = D:OnMap(R.Pt(route, i), map, true)
    pts[i] = x and { x, y } or false
  end
  local nl = 0
  local thick = math.max(2, 3 / scale)
  for i = 1, n do
    local a, b = pts[i], pts[i % n + 1]
    if a and b then
      nl = nl + 1
      local l = wm.lines[nl]
      if not l then
        l = { bg = wm.frame:CreateLine(nil, "OVERLAY", nil, 5), fg = wm.frame:CreateLine(nil, "OVERLAY", nil, 6) }
        l.bg:SetColorTexture(0, 0, 0, 0.6)
        l.fg:SetColorTexture(0.88, 0.69, 0.29, 0.95)
        wm.lines[nl] = l
      end
      l.bg:SetThickness(thick + 2)
      l.fg:SetThickness(thick)
      for _, ln in ipairs({ l.bg, l.fg }) do
        ln:SetStartPoint("TOPLEFT", canvas, a[1] * cw, -a[2] * ch)
        ln:SetEndPoint("TOPLEFT", canvas, b[1] * cw, -b[2] * ch)
        ln:Show()
      end
    end
  end
  local size = math.max(8, 12 / scale)
  local nd = 0
  for i = 1, n do
    local p = pts[i]
    if p then
      nd = nd + 1
      local d = wm.dots[nd]
      if not d then
        d = wm.frame:CreateTexture(nil, "OVERLAY", nil, 7)
        wm.dots[nd] = d
      end
      d:SetTexture("Interface\\COMMON\\Indicator-Gray")
      local cur = i == here
      local sz = route.stops[i].via and size * 0.5 or size
      d:SetSize(cur and size * 1.6 or sz, cur and size * 1.6 or sz)
      if cur then d:SetVertexColor(0.31, 0.82, 0.77) else d:SetVertexColor(1, 0.85, 0.3) end
      d:ClearAllPoints()
      d:SetPoint("CENTER", canvas, "TOPLEFT", p[1] * cw, -p[2] * ch)
      d:Show()
    end
  end
  -- (a creature camp: every creature's spot too - small red dots, like a quest's kill area)
  if route.mobs then
    local ms = math.max(5, 7 / scale)
    for _, m in ipairs(route.mobs) do
      local x, y = D:OnMap({ i = route.inst, x = m[1], y = m[2] }, map, true)
      if x then
        nd = nd + 1
        local d = wm.dots[nd]
        if not d then
          d = wm.frame:CreateTexture(nil, "OVERLAY", nil, 7)
          wm.dots[nd] = d
        end
        d:SetTexture("Interface\\COMMON\\Indicator-Red")
        d:SetVertexColor(1, 1, 1)
        d:SetSize(ms, ms)
        d:ClearAllPoints()
        d:SetPoint("CENTER", canvas, "TOPLEFT", x * cw, -y * ch)
        d:Show()
      end
    end
  end
end
R.DrawMap = drawMap
function R.Shown() return shownRoute end
R._wm = wm
function R.HookMap()
  if mapHooked or not WorldMapFrame then return end
  mapHooked = true
  WorldMapFrame:HookScript("OnShow", function() I.After(0.05, drawMap) end)
  if hooksecurefunc and WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", function() I.After(0.05, drawMap) end) end
  if hooksecurefunc and WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", function() I.After(0.05, drawMap) end) end
  WorldMapFrame:HookScript("OnHide", function() shownRoute = nil; hideAll() end)
end
-- (hooked as soon as the world map exists, so a running route shows whenever you open the map yourself)
I:On("PLAYER_LOGIN", function() R.HookMap() end)
I:On("ADDON_LOADED", function(name) if name == "Blizzard_WorldMap" then R.HookMap() end end)
function R.ShowOnMap(route)
  if I.InCombat() then I:Print("Not in a fight - open the map after it.") return end
  R.Finish(route)
  shownRoute = route
  R.HookMap()
  local ui = route.ui
  if not ui then ui = D:MapPos(R.Pt(route, 1)) end
  if ui then
    if WorldMapFrame and not WorldMapFrame:IsShown() then
      if OpenWorldMap then pcall(OpenWorldMap, ui) elseif ToggleWorldMap then pcall(ToggleWorldMap) end
      if not WorldMapFrame:IsShown() then
        if ShowUIPanel then pcall(ShowUIPanel, WorldMapFrame) else WorldMapFrame:Show() end
      end
    end
    if WorldMapFrame and WorldMapFrame.SetMapID then pcall(WorldMapFrame.SetMapID, WorldMapFrame, ui) end
  end
  I.After(0.1, drawMap)
end

I:Command("routes", "routes for an item: /eyekneed routes copper ore", function(rest)
  rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if rest == "" then I:Print("Which item? /eyekneed routes copper ore") return end
  for _, qr in ipairs(C:Search(rest, 10)) do
    if qr.farm then R.ShowList(qr.itemID) return end
  end
  I:Print("No routes known for \"" .. rest .. "\".")
end)
