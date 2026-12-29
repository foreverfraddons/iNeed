-- EyeKneed catalog: what you can ask for, and who / where it is.
-- Built from ForeverDB: NPC titles ("Innkeeper", "Stable Master", "Expert Leatherworker"), its class
-- and profession trainer lists, vendor stock, flight masters and mailboxes - and from what EyeKneed has
-- seen in game on this account (who really repairs, who sells food and drink, what a trainer charges).
-- A query: { id, label, icon, kind, find(here) -> candidates, info() -> lines }.
-- A candidate: { key = "c123", name, sub, pt, dist, far, sure, tags = {}, lines = {} }.
local I = EyeKneed
local D = I.Data
local C = {}
I.Catalog = C

local ICON = "Interface\\Icons\\"
C.ICONS = {
  repair = ICON .. "Trade_BlackSmithing",
  food = ICON .. "INV_Misc_Food_15",
  inn = ICON .. "INV_Misc_Rune_01",
  flight = ICON .. "Ability_Mount_Wyvern_01",
  stable = ICON .. "Ability_Hunter_BeastCall",
  class = ICON .. "INV_Misc_Book_09",
  trainer = ICON .. "INV_Misc_Book_11",
  vendor = ICON .. "INV_Misc_Bag_10",
  item = ICON .. "INV_Misc_Coin_02",
  npc = ICON .. "INV_Misc_Head_Human_01",
  mail = ICON .. "INV_Letter_15",
  moonwell = ICON .. "Spell_Nature_StarFall",
  trade = ICON .. "INV_Crate_02",
  auction = "Interface\\Minimap\\Tracking\\Auctioneer",
  lockpick = ICON .. "INV_Misc_Key_03",
  ammo = ICON .. "INV_Ammo_Arrow_02",
  reagent = ICON .. "INV_Misc_Rune_06",
  anvil = ICON .. "INV_Hammer_20",
  forge = ICON .. "Spell_Fire_FlameBlades",
  bank = ICON .. "INV_Misc_Bag_07",
  gbank = ICON .. "INV_Shirt_GuildTabard_01",
  weapon = ICON .. "INV_Sword_04",
  search = ICON .. "INV_Misc_Spyglass_03",
}

-- ------------------------------------------------------------------ professions
-- WoW Forever's ranks: skill you need, the character level for crafting / gathering professions
C.RANKS = {
  { id = 1, name = "Apprentice", cap = 75, skill = 0, level = 5, glevel = 0 },
  { id = 2, name = "Journeyman", cap = 150, skill = 50, level = 10, glevel = 0 },
  { id = 3, name = "Expert", cap = 225, skill = 125, level = 20, glevel = 10 },
  { id = 4, name = "Artisan", cap = 300, skill = 200, level = 35, glevel = 25, alias = "master" },
}
C.SKILLS = {
  [129] = "First Aid", [164] = "Blacksmithing", [165] = "Leatherworking", [171] = "Alchemy",
  [182] = "Herbalism", [185] = "Cooking", [186] = "Mining", [197] = "Tailoring", [202] = "Engineering",
  [333] = "Enchanting", [356] = "Fishing", [393] = "Skinning",
}
local GATHER = { [182] = true, [186] = true, [393] = true }
local SECONDARY = { [129] = true, [185] = true, [356] = true }
-- a trainer of one branch of a profession, not of its ranks
local SPECIAL = { "dragonscale", "elemental", "tribal", "goblin", "gnom", "armorsmith", "weaponsmith",
  "shadoweave", "mithril order", "phaseweave", "darkweaver", "transmutation" }
-- The rank in a trainer's title ("Expert Leatherworker"). In WoW Forever (user 2026-12-19) a trainer teaches the rank
-- of his title (and the ones under it), and won't talk to you - or train you - before you could learn that rank:
-- an Expert Leatherworker opens up at Leatherworking 125 and level 20 and teaches Expert; a Journeyman one at 50 and
-- level 10 and teaches Journeyman. (Ranks EyeKneed or ForeverDB saw in a trainer's list only ever add to that: the
-- list you see can hide what you can't learn yet.)
local TITLE = { apprentice = 1, junior = 1, journeyman = 2, expert = 3, artisan = 4, master = 4 }
local function titleRank(sub)
  local low = (sub or ""):lower()
  for _, w in ipairs(SPECIAL) do if low:find(w, 1, true) then return nil, true end end
  local first = low:match("^(%a+)")
  return first and TITLE[first] or nil, false
end
C.TitleRank = function(npc) local n = D:NPC(npc); return (titleRank(n and n[2])) end
-- does this trainer teach rank r of skill line `line`?  true / "maybe" / false
function C.Teaches(npc, line, r)
  local seen = I.db and I.db.teaches and I.db.teaches[npc]
  if seen and seen >= r then return true end
  -- ForeverDB's own list of what he teaches, when the database carries it (ptrn)
  local pt = D.db.ptrn and D.db.ptrn[npc]
  if type(pt) == "table" and pt[r] ~= nil then return true end
  local n = D:NPC(npc)
  local t, special = titleRank(n and n[2])
  if special then return false end
  -- ("Junior Herbalism Trainer": the first rank only, gathering too)
  if t == 1 and (n[2] or ""):lower():find("^junior") then return r == 1 end
  if GATHER[line] then return true end           -- any gathering trainer teaches every rank
  if not t then
    if type(pt) == "table" then return false end -- (ForeverDB has his whole list and it isn't in it)
    return "maybe"                               -- no rank in the title ("Leatherworking Trainer"), or only what
  end                                            -- you could see in his list (it can hide what you can't learn yet)
  return t >= r
end
-- will this trainer talk to you? -> true, or false + what he wants ("Leatherworking 125, level 20")
-- (the gate the owner confirmed is Expert and up - Journeyman / Apprentice trainers talk to anyone; the needs: this
-- trainer's own from ForeverDB, else the rank's over all trainers, else WoW Forever's table)
local function rankNeeds(npc, line, t)
  local e = D.db.ptrn and D.db.ptrn[npc] and D.db.ptrn[npc][t]
  if type(e) == "table" and e[2] then return e[2], e[3] or 0 end
  local info = C.RankInfo and C.RankInfo(line, t)
  if info and info.skill then return info.skill, info.level or 0 end
  local R = C.RANKS[t]
  return R.skill, R.level
end
function C.TalksTo(npc, line)
  local t = C.TitleRank(npc)
  if not t or t < 3 or GATHER[line] then return true end
  local needS, needL = rankNeeds(npc, line, t)
  local have = C.MySkill(line) or 0
  local lv = I.player and I.player.level or 1
  local okS, okL = have >= needS, lv >= needL
  local R = { skill = needS, level = needL }
  if okS and okL then return true end
  local need = {}
  if not okS then need[#need + 1] = (C.SKILLS[line] or "skill") .. " " .. R.skill end
  if not okL then need[#need + 1] = "level " .. R.level end
  return false, table.concat(need, ", ")
end
-- the highest trainer rank that talks to you in a profession (1 = apprentice / untitled ones)
function C.MyTrainerRank(line)
  if GATHER[line] then return 4 end
  local have = C.MySkill(line) or 0
  local lv = I.player and I.player.level or 1
  local top = 2                                  -- (Journeyman trainers talk to anyone)
  for r = 3, 4 do
    local R = C.RANKS[r]
    if have >= R.skill and lv >= R.level then top = r end
  end
  return top
end

-- your skill in a profession: rank, max (nil when you don't have it)
function C.MySkill(line)
  local p = I.Prof and I.Prof.Of(line)
  if p then return p.rank, p.max end
end

-- ------------------------------------------------------------------ the index
local built
local byService = {}        -- service id -> { [npc] = true / "maybe" }
local subs = {}             -- lower title -> { label, ids = {} }
local names                 -- { lower name, npc }  (built on the first search that needs it)
local profs = {}            -- skill line -> { npc ids }
local foodV, drinkV = {}, {}

-- whose ground a point is on, from ForeverDB's zone outlines and area table (area[id][5]: 2 = Alliance,
-- 4 = Horde, 0 = nobody's): true = yours, false = the other side's, nil = contested / not known
local SIDE = { A = 2, H = 4 }
local function sideOf(pt)
  if pt.side ~= nil then return pt.side or nil end
  pt.side = false
  local area = D.db.area
  if not (area and D.ZoneAt) then return nil end
  local function mask(id) local a = id and id ~= 0 and area[id]; return a and a[5] or 0 end
  local ok, z = pcall(D.ZoneAt, D, pt.i, pt.x, pt.y)
  local ok2, sz = pcall(D.SubZoneAt, D, pt.i, pt.x, pt.y)
  local m = (ok2 and mask(sz) ~= 0 and mask(sz)) or (ok and mask(z)) or 0
  if m == 0 then return nil end
  pt.side = (m == SIDE[I.player.faction]) and "mine" or "theirs"
  return pt.side
end
-- the same person in both sides' camps (the travelling auctioneer): only the camps that aren't the other side's are yours
local CAMPS = { [258878] = "there now and then", [258880] = false }
local function mine(id)
  local f = D:Faction(id)
  if f == nil then return true, false end         -- not known: allowed, but not sure (see npcCands)
  return f:find(I.player.faction, 1, true) ~= nil, true
end

-- what a vendor sells, from ForeverDB (every table that names him: D:VendorTable)
local stock
local function stockOf(npc)
  if not stock then
    stock = {}
    for item, list in pairs(D:VendorTable()) do
      for _, v in ipairs(list) do
        local t = stock[v]
        if not t then t = {}; stock[v] = t end
        t[#t + 1] = item
      end
    end
  end
  return stock[npc]
end
C.StockOf = stockOf
-- what one of an item costs at a vendor, and the stack it's sold in: seen by you (EyeKneedDB.price) >
-- ForeverDB vendx / vp (seen by players: vp[npc][item] = { copper, stack }) > the item's list price
-- (iprice). nil = not known yet.
function C.Price(npc, item)
  local DB = D.db
  local own = I.db.price and I.db.price[npc] and I.db.price[npc][item]
  if own then return own[1], own[2] end
  local x = DB.vendx and DB.vendx[npc] and DB.vendx[npc][item]
  if x and x.p then return x.p, x.s end
  local v = DB.vp and DB.vp[npc] and DB.vp[npc][item]
  if v and v[1] then return v[1], v[2] end
  local full = _G.ForeverDBFull and _G.ForeverDBFull.iprice or DB.iprice
  local ip = full and full[item]
  -- (its third number: how many that price is for - since ForeverDB 2026.12.26.338)
  if ip and ip[1] and ip[1] > 0 then return ip[1], (ip[3] or 1) > 1 and ip[3] or nil, true end
end
-- ------------------------------------------------------------------ reputation (ForeverDB repitem / rprice / nrep,
-- Kovarel's reputation reference filling the gaps - reputation reference: Kovarel, kovarel.com)
C.STANDING = { [1] = "Hated", [2] = "Hostile", [3] = "Unfriendly", [4] = "Neutral", [5] = "Friendly",
  [6] = "Honored", [7] = "Revered", [8] = "Exalted" }
-- (ForeverDB counts standings 4 Friendly .. 7 Exalted; the game counts 5 Friendly .. 8 Exalted)
local repNeed
-- the faction and ForeverDB standing (4 Friendly .. 7 Exalted) an item needs, or nil
function C.RepNeed(item)
  if not repNeed then
    repNeed = {}
    local function fill(t)
      for fac, byStanding in pairs(t or {}) do
        for st, items in pairs(byStanding) do
          for _, it in ipairs(items) do
            local list = repNeed[it]
            if not list then list = {}; repNeed[it] = list end
            local dup
            for _, x in ipairs(list) do if x[1] == fac then dup = true end end
            if not dup then list[#list + 1] = { fac, tonumber(st) } end
          end
        end
      end
    end
    fill(D.db.repitem)
    fill(_G.ForeverDBFull and _G.ForeverDBFull.kovrep)
  end
  local list = repNeed[item]
  if not list then return end
  -- (the same reward is often listed for each side's own faction - Darkspear Raiders and its Alliance
  -- twin: yours first, by ForeverDB rfaci's side, then one you already have standing with)
  local side = I.player.faction == "H" and "h" or "a"
  local best
  for _, x in ipairs(list) do
    local fi = D.db.rfaci and D.db.rfaci[x[1]]
    local s = type(fi) == "table" and fi[1]
    if s == side then best = best or x end
  end
  if not best then for _, x in ipairs(list) do if C.MyStanding(x[1]) then best = x break end end end
  best = best or list[1]
  return best[1], best[2]
end
function C.FactionName(fac)
  local n = D.db.rfac and D.db.rfac[fac]
  if n then return n end
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local ok, d = pcall(C_Reputation.GetFactionDataByID, fac)
    if ok and type(d) == "table" and type(d.name) == "string" and not I.Secret(d.name) then return d.name end
  end
  return "faction " .. tostring(fac)
end
-- your standing with a faction in ForeverDB's numbers (1 Unfriendly-or-worse .. 7 Exalted; 3 = Neutral), nil = unknown
function C.MyStanding(fac)
  local reaction
  if C_Reputation and C_Reputation.GetFactionDataByID then
    local ok, d = pcall(C_Reputation.GetFactionDataByID, fac)
    if ok and type(d) == "table" and type(d.reaction) == "number" and not I.Secret(d.reaction) then reaction = d.reaction end
  end
  if not reaction and GetFactionInfoByID then
    local ok, _, _, st = pcall(GetFactionInfoByID, fac)
    if ok and type(st) == "number" and not I.Secret(st) then reaction = st end
  end
  if reaction then return reaction - 1 end
end
-- what you'd pay for a reputation vendor's item at your standing (rprice: base, Friendly .. Exalted)
function C.RepPrice(npc, item)
  local fac = D.db.nrep and D.db.nrep[npc]
  local rp = D.db.rprice and D.db.rprice[item]
  if not (fac and rp) then return nil end
  local st = C.MyStanding(fac)
  if not st then return nil end
  return rp[math.max(1, math.min(5, st - 2))], fac
end

-- ------------------------------------------------------------------ reputation check before sending you (user 2026-12-10:
-- "Make sure to do a rep req check on vendors before sending players to them")
-- An NPC of a reputation faction (ForeverDB nrep) won't deal with you below Neutral (Unfriendly NPCs don't open
-- their window, Hostile ones attack); a few only from a higher standing. ForeverDB's numbers: 3 Neutral, 4 Friendly.
C.NPC_MIN = { [12944] = { 4, 59 } }  -- { standing, faction }: Lokhtos Darkbargainer trades only with Friendly Thorium Brotherhood
local NEUTRAL = 3
-- why you can't get it there yet ("Pattern: X needs Honored with Cenarion Circle - you're Friendly"), faction, standing; or nil.
-- item = also the item's own standing (repitem / Kovarel). A faction you have no standing with counts as Neutral.
function C.RepBlock(npc, item)
  local DB = D.db
  local min = C.NPC_MIN[npc]
  local fac = (DB.nrep and DB.nrep[npc]) or (min and min[2])
  if fac then
    local st = C.MyStanding(fac)
    local need = min and min[1] or NEUTRAL
    if fac and st and st < need then
      local n = D:NPC(npc)
      return (n and n[1] or "This NPC") .. " won't deal with you below " .. C.STANDING[need + 1] .. " with "
        .. C.FactionName(fac) .. " - you're " .. (C.STANDING[st + 1] or "below Neutral"), fac, need
    end
  end
  if item then
    local rf, rst = C.RepNeed(item)
    if rf and rst then
      local st = C.MyStanding(rf) or NEUTRAL
      if st < rst then
        return (C.ItemName(item) or "That item") .. " needs " .. C.STANDING[rst + 1] .. " with " .. C.FactionName(rf)
          .. " - you're " .. (C.STANDING[st + 1] or "below Neutral"), rf, rst
      end
    end
  end
end
-- (the short tag in the list)
local function repTag(c)
  local _, fac, need = C.RepBlock(c.id, c.repItem)
  c.tags[#c.tags + 1] = "|cffff6152needs " .. (C.STANDING[(need or NEUTRAL) + 1] or "") .. " " .. C.FactionName(fac) .. "|r"
end

-- is this NPC one of a service's ("repair", "food", "inn", "stable", "class", "bank", "auction")?
function C.Is(service, npc) C:Build(); return byService[service] ~= nil and byService[service][npc] ~= nil end
-- an item's class, sub class and slot: ForeverDB's item row, else the game's own item table
local INV = { INVTYPE_TABARD = 19, INVTYPE_BODY = 4, [""] = 0 }
local function itemClass(id)
  local t = D.db.item and D.db.item[id]
  if t and t[5] then return t[5], t[6], t[7] end
  local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if f then
    local ok, _, _, _, loc, _, class, sub = pcall(f, id)
    if ok and class then return class, sub, INV[loc or ""] or 1 end
  end
end
-- how many real weapons and pieces of armor he sells: the vendors who do are the ones who repair
-- (not tabards and shirts, not fishing poles and tools, not flowers and other things held in the hand)
local function gearCount(npc)
  local n = 0
  for _, item in ipairs(stockOf(npc) or {}) do
    local class, sub, inv = itemClass(item)
    if (class == 2 and sub ~= 20 and sub ~= 14) or (class == 4 and inv ~= 19 and inv ~= 4 and inv ~= 0 and inv ~= 23) then n = n + 1 end
  end
  return n
end
C.GearCount = gearCount
local function junk(name, sub)
  local s = (name .. " " .. (sub or "")):lower()
  return s:find("[", 1, true) or s:find("^zz") or s:find("*temp*", 1, true) or s:find("<temp>", 1, true)
    or s:find("%f[%a]ptr%f[%A]") or s:find("%f[%a]test%f[%A]") or s:find("%f[%a]nyi%f[%A]")
    or s:find("(old)", 1, true) or s:find("unused", 1, true) or s:find("%(only gm") or false
end

local REPAIR_WORDS = { "repair", "armor", "weapon", "smith", "blade", "axe ", "bow ", "bowyer", "fletcher",
  "gun", "staff", "staves", "mace", "sword", "dagger", "shield" }
local SELLER_WORDS = { "merchant", "vendor", "supplies", "smith", "armorer", "crafter", "quartermaster",
  "dealer", "repair", "salesman", "peddler", "bowyer", "fletcher" }
local function hasAny(s, words)
  for _, w in ipairs(words) do if s:find(w, 1, true) then return true end end
  return false
end
local function looksRepair(low)
  if low:find("trainer", 1, true) or low:find("weapon master", 1, true) or low:find("wand", 1, true) then return false end
  local first = low:match("^(%a+)")
  if first == "journeyman" or first == "expert" or first == "artisan" or first == "master" then return false end
  return hasAny(low, REPAIR_WORDS) and hasAny(low, SELLER_WORDS)
end
-- people who only stand there during a holiday or the fair (ForeverDB has no event spawns yet): never
-- the answer to "nearest ...", still found by name / title
local EVENT_WORDS = { "treats", "smokywood", "holiday", "darkmoon", "festival", "fireworks", "lunar", "winter veil",
  "brewfest", "midsummer", "harvest", "noblegarden", "hallow", "love is", "children's week", "redemption" }
local FOOD_WORDS = { "food", "baker", "bread", "butcher", "meat", "fruit", "mushroom", "fungus", "grocer",
  "pie ", "cheese", "ice cream", "fishmonger", "fish merchant", "fish vendor", "cook" }
local DRINK_WORDS = { "drink", "bartender", "wine", "beverage", "barmaid" }

local TRADE_WORDS = { "trade good", "trade suppl", "tradesman", "tradeswoman" }
local AMMO_WORDS = { "ammunition", "bowyer", "fletch", "gunsmith" }
-- the arrows and bullets vendors sell (their ForeverDB rows carry no item class)
local AMMO = { arrow = { 2512, 2515, 3030, 11285, 19316 }, bullet = { 2516, 2519, 3033, 11284, 19317 } }
-- the spell reagents vendors sell, by the class that uses them (user 2026-12-23: "Add reagent vendor to main list")
C.REAGENTS = {
  MAGE = { 17020, 17031, 17032 },                             -- Arcane Powder, Runes of Teleportation / Portals
  PRIEST = { 17028, 17029 },                                  -- Holy / Sacred Candle
  PALADIN = { 17033, 21177 },                                 -- Symbol of Divinity / Kings
  DRUID = { 17034, 17035, 17036, 17037, 17038, 17021, 17026 }, -- seeds, Wild Berries, Wild Thornroot
  SHAMAN = { 17030 },                                         -- Ankh
  WARLOCK = { 5565, 16583 },                                  -- Infernal Stone, Demonic Figurine
  ROGUE = { 5140 },                                           -- Flash Powder: poison vendors and shady dealers
}
-- classes that shoot a bow, a gun or a crossbow
C.AMMO_CLASS = { HUNTER = true, WARRIOR = true, ROGUE = true }

function C:Build()
  if built then return true end
  if not D:Load() then return false end
  built = true
  local DB = D.db
  local spf = DB.spf or {}
  local learnedRep, learnedSell = I.db.repair or {}, I.db.sells or {}
  for _, k in ipairs({ "repair", "food", "inn", "stable", "class", "bank", "auction", "trade", "ammo", "reagent" }) do byService[k] = {} end
  -- who sells arrows / bullets: the vendor ammunition and any item of the Projectile class
  local arrowV, bulletV = {}, {}
  C.ARROWS, C.BULLETS = {}, {}
  for _, it in ipairs(AMMO.arrow) do C.ARROWS[it] = true end
  for _, it in ipairs(AMMO.bullet) do C.BULLETS[it] = true end
  for it, row in pairs(DB.item or {}) do
    if row[5] == 6 then
      if row[6] == 2 then C.ARROWS[it] = true elseif row[6] == 3 then C.BULLETS[it] = true end
    end
  end
  for it in pairs(C.ARROWS) do for _, v in ipairs(D:Sellers(it)) do arrowV[v] = true end end
  for it in pairs(C.BULLETS) do for _, v in ipairs(D:Sellers(it)) do bulletV[v] = true end end
  -- who sells spell reagents: a rogue's are sold by other people than everyone else's, so those only count for rogues
  local reagV, myReag = {}, {}
  for _, it in ipairs(C.REAGENTS[I.player.class] or {}) do myReag[it] = true end
  for cls, l in pairs(C.REAGENTS) do
    if cls ~= "ROGUE" or I.player.class == "ROGUE" then
      for _, it in ipairs(l) do
        for _, v in ipairs(D:Sellers(it)) do
          reagV[v] = reagV[v] or {}
          if myReag[it] then reagV[v].mine = true end
        end
      end
    end
  end
  for _, id in ipairs(spf.Food or {}) do for _, v in ipairs(D:Sellers(id)) do foodV[v] = true end end
  for _, id in ipairs(spf.Drink or {}) do for _, v in ipairs(D:Sellers(id)) do drinkV[v] = true end end
  local classSub = (I.player.className or ""):lower() .. " trainer"
  local profT = spf.ProfessionTrainers or {}
  for id, n in pairs(DB.npc) do
    local name, sub = n[1], n[2]
    if name and (sub or learnedRep[id] or learnedSell[id] or foodV[id] or drinkV[id] or stockOf(id)
      or (DB.nsvc and DB.nsvc[id]) or (DB.fvend and DB.fvend[id])) and mine(id) and not junk(name, sub) and not C.Gone(id) then
      local low = (sub or ""):lower()
      if sub and not profT[id] then
        local g = subs[low]
        if not g then g = { label = sub, ids = {} }; subs[low] = g end
        g.ids[#g.ids + 1] = id
      end
      -- ForeverDB's own word on what he does (nsvc: v vendor, r repairs, i innkeeper, t trainer, b banker,
      -- a auctioneer, s stable master, f flight master) and whether he's only there during a game event
      -- (nevent). NPCs the server databases don't have (WoW Forever's new ones) have no nsvc entry: for
      -- those only, his stock and his title decide, marked "likely".
      local svc = DB.nsvc and DB.nsvc[id]
      local known = type(svc) == "string"
      local function does(letter) return known and svc:find(letter, 1, true) ~= nil end
      -- (WoW Forever's own copies of the holiday vendors aren't in nevent: those by their title)
      local event = (DB.nevent and DB.nevent[id] ~= nil) or hasAny(low, EVENT_WORDS)
      -- repairs: seen in game > ForeverDB nsvc > (no entry) stock / title
      if learnedRep[id] == true then byService.repair[id] = true
      elseif learnedRep[id] == nil and not event then
        if known then
          if does("r") then byService.repair[id] = true end
        elseif not profT[id] and not low:find("trainer", 1, true) then
          local gear = gearCount(id)
          if gear >= 2 then byService.repair[id] = "stock"
          elseif looksRepair(low) then byService.repair[id] = "maybe" end
        end
      end
      -- food and drink: seen in game > ForeverDB fvend (every vendor of a food / drink item) > (when the
      -- database has no fvend, or no entry for him at all) the capped vendor lists and his title
      local ls = learnedSell[id]
      local fv = DB.fvend and DB.fvend[id]
      local food, drink, general
      if ls then food, drink = ls.food, ls.drink
      elseif fv then food, drink = fv:find("f", 1, true) ~= nil, fv:find("d", 1, true) ~= nil
      elseif not (DB.fvend and known) then
        food = foodV[id] or low == "innkeeper" or hasAny(low, FOOD_WORDS)
        drink = drinkV[id] or low == "innkeeper" or hasAny(low, DRINK_WORDS)
        general = low:find("general goods", 1, true) or low:find("general supplies", 1, true)
        if DB.fvend and (food or drink) then general, food, drink = true, nil, nil end   -- (by title only: not sure)
      end
      if event and not ls then food, drink, general = nil, nil, nil end
      if food or drink then byService.food[id] = { food = food and true or nil, drink = drink and true or nil }
      elseif general then byService.food[id] = { maybe = true } end
      if not event then
        -- trade goods (thread, flux, vials, dyes ...): by title; ammunition: by stock, else by title
        if hasAny(low, TRADE_WORDS) then byService.trade[id] = true end
        if arrowV[id] or bulletV[id] then byService.ammo[id] = { arrow = arrowV[id], bullet = bulletV[id] }
        elseif hasAny(low, AMMO_WORDS) then byService.ammo[id] = { maybe = true } end
        -- spell reagents: by stock, else by title ("Reagent Vendor")
        if reagV[id] then byService.reagent[id] = reagV[id]
        elseif low:find("reagent", 1, true) then byService.reagent[id] = { maybe = true } end
        if does("i") or (not known and low == "innkeeper") then byService.inn[id] = true end
        if does("s") or (not known and (low == "stable master" or low:find("^stablemaster"))) then byService.stable[id] = true end
        if does("b") or (not known and low == "banker") then byService.bank[id] = true end
        if does("a") or (not known and low == "auctioneer") then byService.auction[id] = true end
      end
      if low == classSub then byService.class[id] = true end
    end
  end
  local portal = spf.PortalTrainers or {}
  for id, cls in pairs(spf.ClassTrainers or {}) do
    local n = DB.npc[id]
    if cls == I.player.classID and n and not portal[id] and mine(id) and not junk(n[1], n[2]) then byService.class[id] = true end
  end
  for id in pairs(portal) do byService.class[id] = nil end
  for id, line in pairs(profT) do
    local n = DB.npc[id]
    if n and mine(id) and not junk(n[1], n[2]) then
      profs[line] = profs[line] or {}
      table.insert(profs[line], id)
    end
  end
  for line, prof in pairs(C.SKILLS) do
    local low = prof:lower() .. " trainer"
    local g = subs[low]
    if g then
      profs[line] = profs[line] or {}
      for _, id in ipairs(g.ids) do table.insert(profs[line], id) end
      subs[low] = nil
    end
  end
  return true
end
-- what EyeKneed learned in game changed: build again next time
-- a creature that drops it (and has a spot) - the drop list is creature / chance pairs
local function dropper(DB, id)
  local d = DB.drop and DB.drop[id] or {}
  for k = 1, #d - 1, 2 do
    local c = d[k]
    if type(c) == "number" and (DB.spw["c" .. c] or (DB.spm and DB.spm["c" .. c])) then return true end
  end
  return false
end
-- (mailboxes and guild banks placed while a map gave no position)
function C.ForgetPlaces() C.mail, C.vaults = nil, nil end
function C:Forget() built = nil; byService = {}; subs = {}; profs = {}; foodV, drinkV = {}, {}; names = nil; C.queries = nil; C.mail = nil; C.vaults = nil; if C.ForgetSold then C.ForgetSold() end end

-- ------------------------------------------------------------------ candidates
local MAXC = 12
-- the nearest spot of each npc in `ids` (a list, or a set with a value per npc)
local function npcCands(ids, here, each)
  local out = {}
  local function add(id, v)
    local n = D:NPC(id)
    if not n then return end
    local pts = D:Points("c" .. id)
    if CAMPS[id] ~= nil then
      local own = {}
      for _, p in ipairs(pts) do if sideOf(p) ~= "theirs" then own[#own + 1] = p end end
      pts = own
    end
    if #pts == 0 then return end
    local best, bd
    if here then
      -- (one you can walk to before one on an island)
      local walk
      for _, p in ipairs(pts) do
        if p.i == here.i then
          local d, w = D.Dist(here, p), D.CanWalk(here, p)
          if not bd or w and not walk or w == walk and d < bd then best, bd, walk = p, d, w end
        end
      end
    end
    local _, sureFaction = mine(id)
    local pt = best or pts[1]
    if not sureFaction then
      -- ForeverDB has no side for him: the ground he stands on says (a town of the other side = not for you)
      local side = sideOf(pt)
      if side == "theirs" then return end
      if side == "mine" then sureFaction = true end
    end
    local c = { key = "c" .. id, id = id, name = n[1], sub = n[2], pt = pt, dist = bd,
      far = best == nil, sure = sureFaction, tags = {}, lines = {}, pts = best == nil and #pts > 1 and pts or nil }
    if CAMPS[id] then c.tags[#c.tags + 1] = CAMPS[id]; c.down = true end
    -- only there during a game event (ForeverDB nevent / gevent): said, and ranked after the others
    local ev = D.db.nevent and D.db.nevent[id]
    if ev then
      local name = D.db.gevent and D.db.gevent[ev[1]]
      c.tags[#c.tags + 1] = "only during " .. (name or "an event")
      c.down = true
    end
    if each and each(c, v, id) == false then return end
    -- reputation: an NPC (or, for items, the item) you can't deal with yet goes last, tagged; I:Go asks first
    c.repBlock = C.RepBlock(id, c.repItem)
    if c.repBlock then repTag(c) end
    out[#out + 1] = c
  end
  if #ids > 0 then for _, id in ipairs(ids) do add(id, true) end
  else for id, v in pairs(ids) do add(id, v) end end
  return out
end
-- nearest first; the ones you can't walk to (other continent, an island) after, by travel time
local function sortCands(list, here)
  local near = 0
  for _, c in ipairs(list) do
    if c.far or (here and not D.CanWalk(here, c.pt)) then c.far = true
    elseif (c.rankAdd or 0) < 1e6 then near = near + 1 end          -- (the ones put last for good leave room for a far one)
  end
  -- (about how long the trip takes, for the ones you can't walk to - only when there is room for any of them; they counted as equally far
  -- before, so the first by name won: R-3. The ones the list shows are timed properly, Menu.lua)
  local reach = here and near < MAXC and near < #list and I.Travel and I.Travel.Reach and I.Travel:Reach(here)
  for _, c in ipairs(list) do
    local s
    if c.far and reach then
      s = reach(c.pt)
      for _, p in ipairs(c.pts or {}) do local v = reach(p); if v and (not s or v < s) then s, c.pt = v, p end end
    end
    c.pts = nil
    c.rank = c.far and 1e6 + (s and math.min(4e5, s * 7) or 5e5) or (c.dist or 9e5)
    if c.sure == false then c.rank = c.rank + 150 end       -- a little way back: not confirmed
    if c.rankAdd then c.rank = c.rank + c.rankAdd end
    if c.down then c.rank = c.rank + 1e5 end
    if c.repBlock then c.rank = c.rank + 2e5 end
  end
  table.sort(list, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.name < b.name end)
  for k = #list, MAXC + 1, -1 do list[k] = nil end
  return list
end
C.NpcCands, C.SortCands = npcCands, sortCands

-- ------------------------------------------------------------------ the quick ones
local function q(id, label, icon, find, extra)
  local t = extra or {}
  t.id, t.label, t.icon, t.find = id, label, icon, find
  return t
end

local function findRepair(here)
  return sortCands(npcCands(byService.repair, here, function(c, v)
    if v == "maybe" then c.sure = false; c.tags[#c.tags + 1] = "likely repairs"
    elseif v == "stock" then c.lines[#c.lines + 1] = "Sells weapons / armor (ForeverDB), so he repairs." end
  end), here)
end
-- the best food / drink for your level a vendor has (ForeverDB: his stock, the items' required levels, prices)
local foodSet, drinkSet
local function bestFor(npc, set)
  local lv = I.player.level or 1
  local best, bl
  for _, item in ipairs(stockOf(npc) or {}) do
    if set[item] then
      local t = D.db.item[item]
      local need = t and t[3] or 0
      if need <= lv and (not bl or need > bl) then best, bl = item, need end
    end
  end
  if not best then return end
  local price, stack = C.Price(npc, best)
  local per = stack and stack > 1 and (" for " .. stack) or ""
  return (D.db.item[best][1] or "?") .. " (level " .. bl .. (price and (", " .. I.Money(price) .. per) or "") .. ")"
end
local function findFood(here)
  if not foodSet then
    foodSet, drinkSet = {}, {}
    for _, it in ipairs((D.db.spf or {}).Food or {}) do foodSet[it] = true end
    for _, it in ipairs((D.db.spf or {}).Drink or {}) do drinkSet[it] = true end
  end
  local list = sortCands(npcCands(byService.food, here, function(c, v)
    if v.maybe then c.sure = false; c.tags[#c.tags + 1] = "may sell food"
    elseif v.food and v.drink then c.tags[#c.tags + 1] = "food and drink"
    elseif v.food then c.tags[#c.tags + 1] = "food"
    else c.tags[#c.tags + 1] = "drink" end
  end), here)
  for _, c in ipairs(list) do
    local f, d = bestFor(c.id, foodSet), bestFor(c.id, drinkSet)
    if f then c.lines[#c.lines + 1] = "Food for your level: " .. f end
    if d then c.lines[#c.lines + 1] = "Drink for your level: " .. d end
  end
  return list
end
local function findAmmo(here)
  local list = sortCands(npcCands(byService.ammo, here, function(c, v)
    if v.maybe then c.sure = false; c.tags[#c.tags + 1] = "may sell ammunition"
    elseif v.arrow and v.bullet then c.tags[#c.tags + 1] = "arrows and bullets"
    elseif v.arrow then c.tags[#c.tags + 1] = "arrows"
    else c.tags[#c.tags + 1] = "bullets" end
  end), here)
  for _, c in ipairs(list) do
    local a, b = bestFor(c.id, C.ARROWS), bestFor(c.id, C.BULLETS)
    if a then c.lines[#c.lines + 1] = "Arrows for your level: " .. a end
    if b then c.lines[#c.lines + 1] = "Bullets for your level: " .. b end
  end
  return list
end
-- the ones who sell your class's reagents first; the others are listed too, after them
local function findReagent(here)
  local own = C.REAGENTS[I.player.class]
  local list = sortCands(npcCands(byService.reagent, here, function(c, v)
    if v.maybe then
      c.sure = false
      c.tags[#c.tags + 1] = "may sell reagents"
      if own then c.rankAdd = 3000 end
    elseif own and not v.mine then
      c.rankAdd = 5e6          -- (no use to you: after every one who does sell them, however far)
      c.tags[#c.tags + 1] = "not known to sell your class's reagents"
    end
  end), here)
  if own then
    for _, c in ipairs(list) do
      local have, names = {}, {}
      for _, it in ipairs(stockOf(c.id) or {}) do have[it] = true end
      for _, it in ipairs(own) do
        if have[it] then names[#names + 1] = D.db.item[it] and D.db.item[it][1] or C.ItemName(it) end
      end
      if #names > 0 then c.lines[#c.lines + 1] = "For your class: " .. table.concat(names, ", ") end
    end
  end
  return list
end
-- auctioneers: kind "neutral" = the goblins' houses both sides use (ForeverDB nfac "AH": Booty Bay,
-- Gadgetzan, Everlook), "faction" = your own side's, nil = any
function C.FindAuction(here, kind)
  local DB = D.db
  local me = I.player.faction
  return sortCands(npcCands(byService.auction, here, function(c, _, id)
    local f = DB.nfac and DB.nfac[id]
    local neutral = type(f) == "string" and f:find("A", 1, true) and f:find("H", 1, true)
    if kind == "neutral" and not neutral then return false end
    if kind == "faction" and (neutral or not (type(f) == "string" and f:find(me, 1, true))) then return false end
    c.tags[#c.tags + 1] = neutral and "neutral" or ((me == "H" and "Horde") or "Alliance")
  end), here)
end
local function findClass(here)
  local caps = (D.db.spf or {}).ClassTrainerCaps or {}
  local lv = I.player.level or 1
  return sortCands(npcCands(byService.class, here, function(c, _, id)
    local cap = caps[id]
    if cap and cap < 60 then
      c.tags[#c.tags + 1] = "teaches up to level " .. cap
      if cap < lv then c.down = true; c.sure = false end   -- nothing new for you there
    end
  end), here)
end
local function findFlight(here)
  local out = {}
  local TR = I.Travel
  for _, n in ipairs(TR:Nodes()) do
    if TR.Mine(n) then
      local pt = TR.MasterPoint(n)
      local c = { key = "taxi" .. n.id, name = n.name, sub = "Flight master", pt = pt, node = n,
        dist = here and here.i == pt.i and D.Dist(here, pt) or nil, sure = true, tags = {}, lines = {} }
      c.far = c.dist == nil
      if not TR:Known(n.id) then c.tags[#c.tags + 1] = "you don't have this flight path yet" end
      -- (the flight master standing there, to light up)
      if pt.npc then c.id = pt.npc; c.npcName = pt.npcName
      -- (nobody was ever seen standing there - the Plaguelands' towers: after the others)
      elseif not TR:Known(n.id) then c.rankAdd = 4000; c.tags[#c.tags + 1] = "no flight master seen there" end
      out[#out + 1] = c
    end
  end
  return sortCands(out, here)
end
local function findMail(here)
  -- (some map gave no world position when the list was made: made again, 10 s later at the earliest)
  if C.mail and C.mailMiss and (GetTime and GetTime() or 0) - C.mailMiss > 10 then C.mail = nil end
  if not C.mail then
    C.mail = {}
    local miss0 = D.mapMiss
    -- whose town a mailbox is in: the nearest innkeeper / banker / stable master of a known side
    local anchors = {}
    for _, k in ipairs({ "inn", "bank", "stable" }) do
      for id in pairs(byService[k]) do
        for _, p in ipairs(D:Points("c" .. id)) do anchors[#anchors + 1] = p end
      end
    end
    local all = {}                       -- every one placed so far, the other side's too: { i, x, y, obj }
    local function same(p) for _, q in ipairs(all) do if q.i == p.i and D.Dist(q, p) < 15 and not (q.z and p.z and math.abs(q.z - p.z) > 8) then return q end end end
    local function add(p, obj, ms)
      all[#all + 1] = p
      p.mail = { pt = p, obj = obj }
      -- ForeverDB mside: "a" / "h" = that side's, "" = neutral (Booty Bay, Gadgetzan ...): anyone's
      -- (older database: your side's ground = yours; contested ground = one next to your side's people)
      local side = ms == nil and sideOf(p)
      if ms ~= nil then
        if ms == "" or ms == I.player.faction:lower() then C.mail[#C.mail + 1] = p.mail end
      elseif side == "mine" then C.mail[#C.mail + 1] = p.mail
      elseif side == nil then
        local _, d = D.Nearest(p, anchors)
        if d < 300 then C.mail[#C.mail + 1] = p.mail end
      end
    end
    for _, mb in pairs((D.db.spf or {}).Mailboxes or {}) do
      add({ i = mb.map, x = mb.x, y = mb.y, z = type(mb.z) == "number" and mb.z or nil }, mb.id, D.db.mside and D.db.mside[mb.id])
    end
    -- (user 2026-12-25, Undercity: "Why am I not being directed to the mailbox right infront of me lol") That list has 59, one of the
    -- Undercity's seven. The others are objects called Mailbox, most of them seen by players
    local ids = {}
    for id, name in pairs(D.db.obj or {}) do
      if type(name) == "table" then name = name[1] end
      if name == "Mailbox" then ids[#ids + 1] = id end
    end
    -- (WoW Forever's own, the highest numbers, first)
    table.sort(ids, function(a, b) return a > b end)
    local Mh = type(_G.EverArrow) == "table" and _G.EverArrow.Mesh or nil
    for _, id in ipairs(ids) do
      for _, p in ipairs(D:MailSpots("o" .. id)) do
        -- (a height kept by a player on the bare ground under a city: everybody round it stands higher - Orgrimmar's west gate, 12 where the street is at 47,
        -- and "you're there" never came. Better none)
        if p.z and Mh and Mh.SpawnHeights then
          local okH, hs = pcall(Mh.SpawnHeights, p.i, math.floor(p.x), math.floor(p.y), 30)
          if not (okH and type(hs) == "table") then hs = {} end
          local near = #hs == 0
          for _, h in ipairs(hs) do if h - p.z <= 8 then near = true break end end
          if not near then p.z = nil end
        end
        local q = same(p)
        if not q then add(p, id)
        -- (that list numbers them its own way: the object's number lets EverArrow light it up)
        elseif not q.real then q.mail.obj = id end
        local one = q or p
        one.real = true
      end
    end
    for _, p in ipairs(all) do p.mail, p.real = nil, nil end
    C.mailMiss = D.mapMiss > miss0 and (GetTime and GetTime() or 0) or nil
  end
  local out = {}
  for _, m in ipairs(C.mail) do
    if not here or m.pt.i == here.i then
      out[#out + 1] = { key = "o" .. tostring(m.obj), name = "Mailbox", sub = D:ZoneName(m.pt), pt = m.pt,
        dist = here and D.Dist(here, m.pt) or nil, sure = true, tags = {}, lines = {} }
    end
  end
  return sortCands(out, here)
end

-- (user 2026-12-25: "Guild banks don't show up in the list") the objects called Guild Vault, beside the bankers of the capitals and of the
-- goblins' towns: WoW Forever's own, so ForeverDB has them only from players who stood at one
local function findVault(here)
  if C.vaults and C.vaultMiss and (GetTime and GetTime() or 0) - C.vaultMiss > 10 then C.vaults = nil end
  if not C.vaults then
    C.vaults = {}
    local miss0, me = D.mapMiss, I.player.faction
    local bankers = {}
    for id in pairs(byService.bank) do
      for _, z in ipairs(D.db.spwz and D.db.spwz["c" .. id] or {}) do
        if type(z[2]) == "number" and type(z[3]) == "number" then bankers[#bankers + 1] = { i = z[1], x = z[2], y = z[3], z = z[4], id = id } end
      end
      for _, p in ipairs(D:Points("c" .. id)) do bankers[#bankers + 1] = { i = p.i, x = p.x, y = p.y, id = id } end
    end
    for id, name in pairs(D.db.obj or {}) do
      if type(name) == "table" then name = name[1] end
      if name == "Guild Vault" then
        local key = "o" .. id
        for _, p in ipairs(D.db.ihz and D.db.ihz[key] and D:MailSpots(key) or D:SeenSpots(key)) do
          -- the bankers beside it say whose it is, and how high it stands
          local b, bd
          for _, k in ipairs(bankers) do
            local d = k.i == p.i and D.Dist(k, p)
            if d and d < 60 and (not bd or d < bd) then b, bd = k, d end
          end
          if not p.z then
            local zd
            for _, k in ipairs(bankers) do
              local d = k.i == p.i and type(k.z) == "number" and D.Dist(k, p)
              if d and d < 60 and (not zd or d < zd) then p.z, zd = k.z, d end
            end
          end
          local f = b and D:Faction(b.id)
          local side
          if f then side = f:find(me, 1, true) and "mine" or "theirs" else side = sideOf(p) end
          -- (Darnassus has two objects 19 yards apart: one row)
          local twin
          for _, v in ipairs(C.vaults) do if v.pt.i == p.i and D.Dist(v.pt, p) < 40 then twin = true break end end
          if side ~= "theirs" and not twin then
            C.vaults[#C.vaults + 1] = { pt = p, key = key, sure = side == "mine", neutral = f and f:find("A", 1, true) and f:find("H", 1, true) and true or nil }
          end
        end
      end
    end
    C.vaultMiss = D.mapMiss > miss0 and (GetTime and GetTime() or 0) or nil
  end
  local out = {}
  for _, v in ipairs(C.vaults) do
    local near = here and v.pt.i == here.i
    out[#out + 1] = { key = v.key, name = "Guild Vault", sub = D:ZoneName(v.pt), pt = v.pt, dist = near and D.Dist(here, v.pt) or nil, far = not near or nil,
      sure = v.sure, tags = { v.neutral and "neutral" or nil }, lines = {} }
  end
  return sortCands(out, here)
end

-- ------------------------------------------------------------------ weapon masters
-- (user 2026-12-25: "WHen I search sword training it should point me to the nearest trainer to learn that and likewise for any other
-- weapon training") - each teaches only some weapons: ForeverDB's lists (trainer / trn), and what you saw in their windows
-- what a row stands for: { its name, the skills behind it, more words for the search, icon }
local WEAPONS = {
  { "sword", "Sword", { "One-Handed Swords", "Two-Handed Swords" }, "swords 1h 2h one-handed two-handed blade", "INV_Sword_04" },
  { "axe", "Axe", { "One-Handed Axes", "Two-Handed Axes" }, "axes 1h 2h one-handed two-handed", "INV_Axe_01" },
  { "mace", "Mace", { "One-Handed Maces", "Two-Handed Maces" }, "maces 1h 2h one-handed two-handed hammer hammers", "INV_Mace_01" },
  { "sword1", "One-Handed Sword", { "One-Handed Swords" }, "swords 1h onehanded one hand", "INV_Sword_04" },
  { "sword2", "Two-Handed Sword", { "Two-Handed Swords" }, "swords 2h twohanded two hand greatsword", "INV_Sword_04" },
  { "axe1", "One-Handed Axe", { "One-Handed Axes" }, "axes 1h onehanded one hand", "INV_Axe_01" },
  { "axe2", "Two-Handed Axe", { "Two-Handed Axes" }, "axes 2h twohanded two hand", "INV_Axe_01" },
  { "mace1", "One-Handed Mace", { "One-Handed Maces" }, "maces 1h onehanded one hand hammer", "INV_Mace_01" },
  { "mace2", "Two-Handed Mace", { "Two-Handed Maces" }, "maces 2h twohanded two hand hammer", "INV_Mace_01" },
  { "dagger", "Dagger", { "Daggers" }, "daggers knife knives", "INV_Weapon_ShortBlade_05" },
  { "staff", "Staff", { "Staves" }, "staves staffs stave", "INV_Staff_08" },
  { "polearm", "Polearm", { "Polearms" }, "polearms spear spears halberd", "INV_Spear_06" },
  { "fist", "Fist weapon", { "Fist Weapons" }, "fists weapons fist claw claws unarmed", "INV_Gauntlets_04" },
  { "bow", "Bow", { "Bows" }, "bows archery", "INV_Weapon_Bow_07" },
  { "crossbow", "Crossbow", { "Crossbows" }, "crossbows xbow", "INV_Weapon_Crossbow_01" },
  { "gun", "Gun", { "Guns" }, "guns rifle rifles", "INV_Weapon_Rifle_01" },
  { "thrown", "Thrown weapon", { "Thrown" }, "throwing weapons throw knives", "INV_ThrowingKnife_02" },
}
-- the plain plural typed by itself ("swords"): learning them, before any item or person of a name like it (user 2026-12-29: "yes put training first")
local PLURAL = { swords = "sword", axes = "axe", maces = "mace", daggers = "dagger", staves = "staff", polearms = "polearm", bows = "bow", crossbows = "crossbow", guns = "gun" }
local SKILLNAME = {}
for _, w in ipairs(WEAPONS) do for _, s in ipairs(w[3]) do SKILLNAME[s] = true end end
-- who can learn what (classic's rules: a word of warning only, WoW Forever may let you)
local function set(t) local o = {} for w in t:gmatch("[^,]+") do o[w] = true end return o end
local CAN = {
  PALADIN = set("One-Handed Swords,Two-Handed Swords,One-Handed Axes,Two-Handed Axes,One-Handed Maces,Two-Handed Maces,Polearms"),
  HUNTER = set("One-Handed Swords,Two-Handed Swords,One-Handed Axes,Two-Handed Axes,Daggers,Staves,Polearms,Fist Weapons,Bows,Crossbows,Guns,Thrown"),
  ROGUE = set("One-Handed Swords,One-Handed Maces,Daggers,Fist Weapons,Bows,Crossbows,Guns,Thrown"),
  PRIEST = set("One-Handed Maces,Daggers,Staves"),
  SHAMAN = set("One-Handed Axes,Two-Handed Axes,One-Handed Maces,Two-Handed Maces,Daggers,Staves,Fist Weapons"),
  MAGE = set("One-Handed Swords,Daggers,Staves"),
  WARLOCK = set("One-Handed Swords,Daggers,Staves"),
  DRUID = set("One-Handed Maces,Two-Handed Maces,Daggers,Staves,Fist Weapons"),
}
local spellOf                    -- [skill's name] = the spell you have once you know it
local function knows(skill)
  if not spellOf then
    spellOf = {}
    for _, t in pairs(D.db.tspell or {}) do if type(t) == "table" and SKILLNAME[t.n] and t.learn then spellOf[t.n] = t.learn end end
  end
  local sp = spellOf[skill]
  if not sp then return false end
  for _, f in ipairs({ IsPlayerSpell or false, IsSpellKnown or false }) do
    if f then
      local ok, v = pcall(f, sp)
      if ok and not I.Secret(v) and v then return true end
    end
  end
  return false
end
-- what a weapon master teaches: { [skill] = { copper, level } }, or nil when nobody has seen his list
local function weaponsOf(id)
  local out = {}
  local t = D.db.trainer and D.db.trainer[id]
  for sp, e in pairs(type(t) == "table" and t.s or {}) do
    local n = D.db.tspell and D.db.tspell[sp] and D.db.tspell[sp].n
    if SKILLNAME[n] then out[n] = { e[1], e[4] } end
  end
  for n, e in pairs(D.db.trn and D.db.trn[id] or {}) do
    if SKILLNAME[n] then out[n] = { type(e) == "table" and e[1] or nil, out[n] and out[n][2] or (type(e) == "table" and e[4]) or 0 } end
  end
  for n, e in pairs(I.db.weapons and I.db.weapons[id] or {}) do
    if SKILLNAME[n] then out[n] = { e[1], e[2] or out[n] and out[n][2] } end
  end
  return next(out) and out or nil
end
C.WeaponsOf = weaponsOf
local function weaponMasters()
  local ids = {}
  for _, title in ipairs({ "weapon master", "weapons trainer" }) do
    for _, id in ipairs(subs[title] and subs[title].ids or {}) do ids[#ids + 1] = id end
  end
  return ids
end
local SHORT = { ["One-Handed Swords"] = "one-handed", ["One-Handed Axes"] = "one-handed", ["One-Handed Maces"] = "one-handed",
  ["Two-Handed Swords"] = "two-handed", ["Two-Handed Axes"] = "two-handed", ["Two-Handed Maces"] = "two-handed" }
-- skills: the ones asked for (nil = any weapon)
local function findWeapon(skills)
  return function(here)
    local can = CAN[I.player.class or ""]
    -- (what you could still learn of it; nothing left = all of it)
    local open = {}
    for _, s in ipairs(skills or {}) do if (not can or can[s]) and not knows(s) then open[s] = true end end
    local found = sortCands(npcCands(weaponMasters(), here, function(c, _, id)
      local has = weaponsOf(id)
      if not has then
        c.sure, c.unknown = false, true
        c.tags[#c.tags + 1] = skills and "may teach it" or "weapons not known"
        return
      end
      local order = {}
      for _, w in ipairs(WEAPONS) do if #w[3] == 1 and has[w[3][1]] then order[#order + 1] = w[3][1] end end
      local mine, new, words = 0, false, {}
      for _, s in ipairs(skills or order) do
        local e = has[s]
        if e then
          mine = mine + 1
          new = new or open[s]
          words[#words + 1] = skills and SHORT[s] or s
          if skills and (e[2] or 0) > (I.player.level or 1) then c.tags[#c.tags + 1] = "from level " .. e[2] end
          c.lines[#c.lines + 1] = s .. (e[1] and e[1] > 0 and (": " .. I.Money(e[1])) or "") .. ((e[2] or 0) > 1 and (", from level " .. e[2]) or "")
            .. (knows(s) and " - you know it" or "")
        end
      end
      if mine == 0 then return false end
      if skills then
        if #skills > 1 then c.tags[#c.tags + 1] = #words > 1 and "one- and two-handed" or words[1] .. " only" end
        -- (nothing new for you there, but at another one: after those)
        if next(open) and not new then c.known = true end
        local rest = {}
        for _, s in ipairs(order) do
          local asked = false
          for _, k in ipairs(skills) do if k == s then asked = true end end
          if not asked then rest[#rest + 1] = s end
        end
        if #rest > 0 then c.lines[#c.lines + 1] = "Also: " .. table.concat(rest, ", ") end
      else
        c.tags[#c.tags + 1] = mine .. " weapons"
      end
    end), here)
    -- first those who surely have something new for you, then those with nothing new, last those whose list nobody has seen
    local out = {}
    for k = 1, 3 do
      for _, c in ipairs(found) do if (c.unknown and 3 or c.known and 2 or 1) == k then out[#out + 1] = c end end
    end
    return out
  end
end
local function weaponLines(skills)
  local can, known, no = CAN[I.player.class or ""], {}, 0
  for _, s in ipairs(skills) do
    if knows(s) then known[#known + 1] = s elseif can and not can[s] then no = no + 1 end
  end
  local lines = {}
  if #known > 0 then lines[#lines + 1] = "You know already: " .. table.concat(known, ", ") .. "." end
  if no == #skills then lines[#lines + 1] = "In classic a " .. (I.player.className or "character"):lower() .. " can't learn this, so he may have nothing for you." end
  return lines
end

-- who stands near a point: how many NPCs that are only the Alliance's, only the Horde's, and both sides'
-- (ForeverDB nfac + spawns, indexed once in 200-yard squares)
local grid
function C.Company(pt, r)
  if not grid then
    local grid_, n = {}, 0          -- (in bites; handed over when it is whole)
    for id, f in pairs(D.db.nfac or {}) do
      local mineToo = f        -- "A", "H" or "AH"
      n = n + 1
      if n % 40 == 0 then I.Tick() end
      for _, p in ipairs(D:Points("c" .. id)) do
        local k = p.i .. ":" .. math.floor(p.x / 200) .. ":" .. math.floor(p.y / 200)
        local t = grid_[k]
        if not t then t = {}; grid_[k] = t end
        t[#t + 1] = { p.x, p.y, mineToo }
      end
    end
    grid = grid_
  end
  local onlyA, onlyH, both = 0, 0, 0
  local cx, cy = math.floor(pt.x / 200), math.floor(pt.y / 200)
  local reach = math.ceil(r / 200)
  for ix = cx - reach, cx + reach do
    for iy = cy - reach, cy + reach do
      for _, e in ipairs(grid[pt.i .. ":" .. ix .. ":" .. iy] or {}) do
        local dx, dy = e[1] - pt.x, e[2] - pt.y
        if dx * dx + dy * dy <= r * r then
          if e[3] == "A" then onlyA = onlyA + 1 elseif e[3] == "H" then onlyH = onlyH + 1 else both = both + 1 end
        end
      end
    end
  end
  return onlyA, onlyH, both
end
-- the two sides' crests, for "Safe for: ..." lines
local CREST = {
  A = "|TInterface\\FriendsFrame\\PlusManz-Alliance:14:14|t",
  H = "|TInterface\\FriendsFrame\\PlusManz-Horde:14:14|t",
}
C.CREST = CREST

-- anvils and forges: the objects ForeverDB lists under the spell focus of that name (sfocus / sfobj -
-- what the game itself checks for blacksmithing and smelting), with their spots; not the ones on the
-- other side's ground. One per spot (a smithy often has several within a few steps).
local focusSpots = {}
local function findFocus(kind)
  return function(here)
    local spots = focusSpots[kind]
    if not spots then
      spots = {}
      focusSpots[kind] = spots
      for f, fname in pairs(D.db.sfocus or {}) do
        if type(fname) == "string" and fname:lower() == kind then
          for _, o in ipairs(D.db.sfobj and D.db.sfobj[f] or {}) do
            local ob = D.db.obj and D.db.obj[o]
            local name = (type(ob) == "table" and ob[1]) or (type(ob) == "string" and ob) or (kind:gsub("^%l", string.upper))
            for _, p in ipairs(D:Points("o" .. o)) do
              local dup
              for _, w in ipairs(spots) do
                if w.pt.i == p.i and math.abs(w.pt.x - p.x) < 25 and math.abs(w.pt.y - p.y) < 25 then dup = true break end
              end
              if not dup then spots[#spots + 1] = { pt = p, obj = o, name = name } end
            end
          end
        end
      end
    end
    -- the nearest ones first (on your continent when there are any), the side checked only for those
    local near = {}
    for _, w in ipairs(spots) do
      local d = here and here.i == w.pt.i and D.Dist(here, w.pt) or nil
      near[#near + 1] = { w, d or 9e9 }
    end
    table.sort(near, function(x, y) return x[2] < y[2] end)
    local out = {}
    for _, e in ipairs(near) do
      local w = e[1]
      if w.side == nil then w.side = sideOf(w.pt) or false end
      if w.side ~= "theirs" then
        local c = { key = "o" .. w.obj, name = w.name, sub = D:ZoneName(w.pt), pt = w.pt,
          dist = e[2] < 9e9 and e[2] or nil, sure = true, tags = {}, lines = {} }
        c.far = c.dist == nil
        out[#out + 1] = c
        if #out >= 40 then break end
      end
    end
    return sortCands(out, here)
  end
end

-- lockpicking practice (rogues): the boxes you can pick again and again. What a lock needs comes from
-- ForeverDB's `lockpicking` (WoW Forever's own locks, since ForeverDB .108); the classic numbers below are
-- only used when it doesn't have the box. A lock gives skill-ups for about 100 points above that.
-- The notes are the user's guide (2026-12-06).
local LOCKBOX = {
  [178244] = 1, [178245] = 1, [178246] = 1,                    -- Practice Lockbox (Alther's Mill, Redridge)
  [123330] = 1, [123331] = 1, [123332] = 1, [123333] = 1,      -- Buccaneer's Strongbox (the ship south of Ratchet)
  [179486] = 70, [179487] = 70,                                -- Battered (Wetlands) / Waterlogged (Redridge)
  [179488] = 110, [179489] = 110,                              -- Battered (Hillsbrad, Wetlands) / Waterlogged (Zoram Strand)
  [179490] = 150, [179491] = 150,                              -- Battered (Angor Fortress) / Waterlogged (Desolace)
  [179492] = 175, [179493] = 175,                              -- Dented (Angor Fortress) / Mossy (Swamp of Sorrows)
  [179496] = 200,                                              -- Dented (Lost Rigger Cove, the Slag Pit's lower level)
  [179494] = 225, [179497] = 225,                              -- Dented (the Slag Pit) / Mossy (Azshara)
  [179498] = 250,                                              -- Scarlet (Tyr's Hand)
}
local LOCK_NOTE = {
  [123330] = "Leave The Jewel of the Southsea chest at the bottom of the ship alone at low level: it calls an elite.",
  [179492] = "Level 38-42 elites patrol the lower rooms.",
  [179498] = "Packed with level 55+ elites: Distract, Sap and Vanish.",
}
LOCK_NOTE[123331], LOCK_NOTE[123332], LOCK_NOTE[123333] = LOCK_NOTE[123330], LOCK_NOTE[123330], LOCK_NOTE[123330]
local LOCK_SPAN = 100
-- your Lockpicking skill (nil when the game doesn't say)
function C.Lockpicking()
  if GetNumSkillLines and GetSkillLineInfo then
    local okN, n = pcall(GetNumSkillLines)
    for i = 1, (okN and n or 0) do
      local ok, name, header, _, rank, _, _, max = pcall(GetSkillLineInfo, i)
      if ok and not header and type(name) == "string" and not I.Secret(name) and name:lower():find("lockpick", 1, true)
        and type(rank) == "number" and not I.Secret(rank) then return rank, max end
    end
  end
end
function C.LockpickLines()
  local skill, max = C.Lockpicking()
  local out = {}
  if skill then out[#out + 1] = ("Lockpicking: %d%s."):format(skill, max and (" / " .. max) or "") end
  out[#out + 1] = "Boxes that still give you skill-ups come first, the nearest on top; then the ones you can't pick yet; then the ones too easy to teach you anything."
  if not (D.db.lockpicking or D.db.oskill) then
    out[#out + 1] = "|cffb79f80What a lock needs is the classic number - this ForeverDB doesn't have WoW Forever's own yet.|r"
  end
  return out
end
local lockSpots
local function findLockpick(here)
  if not lockSpots then
    lockSpots = {}
    local forever = D.db.lockpicking or D.db.oskill or {}
    for obj, classic in pairs(LOCKBOX) do
      local need = tonumber(forever[obj]) or classic
      local ob = D.db.obj and D.db.obj[obj]
      local name = (type(ob) == "table" and ob[1]) or (type(ob) == "string" and ob) or "Lockbox"
      for _, p in ipairs(D:Points("o" .. obj)) do
        -- one spot for the boxes of one kind that stand together (a camp, a shore, a deck)
        local spot
        for _, sp in ipairs(lockSpots) do
          if sp.need == need and sp.name == name and sp.pts[1].i == p.i and D.Dist(sp.pts[1], p) < 400 then spot = sp break end
        end
        if not spot then spot = { need = need, name = name, obj = obj, pts = {} }; lockSpots[#lockSpots + 1] = spot end
        spot.pts[#spot.pts + 1] = p
      end
    end
  end
  local skill = C.Lockpicking()
  local out = {}
  for _, sp in ipairs(lockSpots) do
    -- (the box of the spot nearest you)
    local pt, bd = sp.pts[1], nil
    if here then
      for _, p in ipairs(sp.pts) do
        if p.i == here.i then
          local d = D.Dist(here, p)
          if not bd or d < bd then pt, bd = p, d end
        end
      end
    end
    if sideOf(pt) ~= "theirs" then
      local c = { key = "o" .. sp.obj, name = sp.name, sub = D:ZoneName(pt), pt = pt, dist = bd, sure = true, tags = {}, lines = {} }
      c.far = bd == nil
      local top = sp.need + LOCK_SPAN
      if not skill then
        c.tags[#c.tags + 1] = "skill " .. sp.need .. "-" .. top
      elseif skill < sp.need then
        c.rankAdd = 30000 + (sp.need - skill) * 100
        c.tags[#c.tags + 1] = "|cffff6152needs " .. sp.need .. "|r"
      elseif skill >= top then
        c.rankAdd = 60000
        c.tags[#c.tags + 1] = "too easy now"
      else
        c.tags[#c.tags + 1] = "|cff7fdc5askill-ups to " .. top .. "|r"
      end
      c.note = (#sp.pts) .. (#sp.pts == 1 and " box" or " boxes") .. "  -  needs " .. sp.need
      if LOCK_NOTE[sp.obj] then c.lines[#c.lines + 1] = LOCK_NOTE[sp.obj] end
      out[#out + 1] = c
    end
  end
  return sortCands(out, here)
end

-- moonwells: ForeverDB's objects called "... Moonwell" (obj + their spawns); the corrupted ones and
-- the invisible spell markers aren't wells you can use
local wells
local function findMoonwell(here)
  if not wells then
    wells = {}
    -- (the objects that count as a moonwell for spells - ForeverDB sfocus / sfobj - whatever they're called)
    local isWell = {}
    for f, fname in pairs(D.db.sfocus or {}) do
      if type(fname) == "string" and fname:lower() == "moonwell" then
        for _, o in ipairs(D.db.sfobj and D.db.sfobj[f] or {}) do isWell[o] = true end
      end
    end
    for id, o in pairs(D.db.obj or {}) do
      local name = type(o) == "table" and o[1] or o
      local low = type(name) == "string" and name:lower() or ""
      if isWell[id] and not low:find("moonwell", 1, true) and low ~= "" then low = low .. " moonwell" end
      if low:find("moonwell", 1, true) and not (low:find("focus", 1, true) or low:find("corrupt", 1, true)
        or low:find("dnd", 1, true) or low:find("vile", 1, true)) then
        for _, p in ipairs(D:Points("o" .. id)) do
          -- (one well is often several objects on the same spot: once)
          local dup
          for _, w in ipairs(wells) do
            if w.pt.i == p.i and D.Dist(w.pt, p) < 40 then
              dup = true
              if #name > #w.name then w.name, w.obj = name, id end      -- "Ashenvale Moonwell" over "Moonwell"
              break
            end
          end
          if not dup then wells[#wells + 1] = { pt = p, obj = id, name = name } end
        end
      end
    end
  end
  -- one per zone: the nearest you can walk to, whoever's ground it is on (user 2026-12-29: "Show closest moonwell, regardless of faction"). The line
  -- under it still says for which side it is safe. Where nothing is near (another continent): the safest one of the zone - fewest of the
  -- other side's people (guards, townsfolk: ForeverDB nfac + spawns) within 150 yd, then the most of your own
  local me = I.player.faction
  local out, byZone = {}, {}
  for _, w in ipairs(wells) do
    if w.safeA == nil then
      local onlyA, onlyH, both = C.Company(w.pt, 150)
      -- whose ground it stands on (nil = contested / nobody's)
      local side = sideOf(w.pt)
      local owner = side and ((side == "mine") == (me == "A") and "A" or "H") or nil
      w.safeA = onlyH == 0 and owner ~= "H"
      w.safeH = onlyA == 0 and owner ~= "A"
      w.nA, w.nH, w.nBoth = onlyA, onlyH, both
    end
    local safe = (me == "A" and w.safeA) or (me == "H" and w.safeH) or false
    local foes = me == "A" and w.nH or w.nA
    local friends = (me == "A" and w.nA or w.nH) + w.nBoth
    local c = { key = "o" .. w.obj, name = w.name, sub = D:ZoneName(w.pt), pt = w.pt,
      dist = here and here.i == w.pt.i and D.Dist(here, w.pt) or nil, sure = true, tags = {}, lines = {},
      foes = foes, friends = friends }
    c.far = c.dist == nil
    -- "Safe for: <crest><crest>" - the sides with none of the other side's people within 150 yd and
    -- not on the other side's ground
    local crests = (w.safeA and CREST.A or "") .. (w.safeH and CREST.H or "")
    c.note = "Safe for: " .. (crests ~= "" and crests or "|cffff6152nobody|r")
    c.noteInRoot = true
    c.unsafe = not safe
    if not here and c.unsafe then c.rankAdd = 20000 end          -- (the game doesn't say where you are: nothing is closest)
    local k = (c.sub or "?") .. ":" .. w.pt.i
    local e = byZone[k]
    local function better(x, y)
      if x.dist and y.dist then
        local wx, wy = D.CanWalk(here, x.pt) and true or false, D.CanWalk(here, y.pt) and true or false
        if wx ~= wy then return wx end
        return x.dist < y.dist
      end
      if x.unsafe ~= y.unsafe then return y.unsafe end
      if x.foes ~= y.foes then return x.foes < y.foes end
      return x.friends > y.friends
    end
    if not e then
      byZone[k] = c
      out[#out + 1] = c
    elseif better(c, e) then
      for f in pairs(e) do e[f] = nil end
      for f, v in pairs(c) do e[f] = v end
    end
  end
  return sortCands(out, here)
end

-- ------------------------------------------------------------------ profession trainers
-- is this trainer service the rank itself ("Expert Leatherworker", or "Leatherworking" with "Expert"
-- under it) and not a recipe?  -> rank 1-4
local function rankOfService(text, line)
  local prof = (C.SKILLS[line] or ""):lower():sub(1, 3)
  if prof == "" or not text:find(prof, 1, true) then return end
  for r, R in ipairs(C.RANKS) do
    if text:find(R.name:lower(), 1, true) then return r end
  end
end
C.RankOfService = rankOfService
-- what a rank costs according to ForeverDB's recorded trainer lists (trn: [npc] = { [service] = { copper, level } })
local dbCost
function C.DbRankCost(line, r)
  if not dbCost then
    dbCost = {}
    local profT = (D.db.spf or {}).ProfessionTrainers or {}
    for npc, ranks in pairs(D.db.ptrn or {}) do
      local l = profT[npc]
      for rr, v in pairs(l and type(ranks) == "table" and ranks or {}) do
        if type(v) == "table" and tonumber(v[1]) and v[1] > 0 then dbCost[l] = dbCost[l] or {}; dbCost[l][rr] = v[1] end
      end
    end
    for npc, list in pairs(D.db.trn or {}) do
      local l = profT[npc]
      if l and type(list) == "table" then
        for name, v in pairs(list) do
          local rr = type(name) == "string" and rankOfService(name:lower(), l)
          if rr and type(v) == "table" and tonumber(v[1]) and v[1] > 0 then
            dbCost[l] = dbCost[l] or {}
            dbCost[l][rr] = v[1]
          end
        end
      end
    end
  end
  return dbCost[line] and dbCost[line][r]
end
-- your class trainer: what's new for you around your level, where ForeverDB has the trainer's list
local function classLines()
  local list = D.db.train and D.db.train[I.player.class]
  local lv = I.player.level or 1
  local lines = {}
  if type(list) ~= "table" then return lines end
  local names, total = {}, 0
  for name, v in pairs(list) do
    local need = type(v) == "table" and tonumber(v[2])
    if need and need <= lv and need >= lv - 1 and tonumber(v[1]) then
      names[#names + 1] = name .. " (" .. I.Money(v[1]) .. ")"
      total = total + v[1]
    end
  end
  if #names > 0 then
    table.sort(names)
    lines[#lines + 1] = "New at level " .. lv .. ": " .. table.concat(names, ", ")
    lines[#lines + 1] = "All of it: " .. I.Money(total) .. " (before any reputation discount)"
  end
  return lines
end
-- what a rank needs and costs in ForeverDB (ptrn), over all its trainers: skill, level, lowest price
local dbRank
local function dbRankInfo(line, r)
  if not dbRank then
    dbRank = {}
    local profT = (D.db.spf or {}).ProfessionTrainers or {}
    for npc, ranks in pairs(D.db.ptrn or {}) do
      local l = profT[npc]
      for rr, e in pairs(l and type(ranks) == "table" and ranks or {}) do
        if type(e) == "table" then
          local k = l * 10 + rr
          local t = dbRank[k] or {}
          dbRank[k] = t
          if (e[1] or 0) > 0 and (not t.cost or e[1] < t.cost) then t.cost = e[1] end
          if e[2] and (not t.skill or e[2] < t.skill) then t.skill = e[2] end
          if e[3] and (not t.level or e[3] < t.level) then t.level = e[3] end
        end
      end
    end
  end
  return dbRank[line * 10 + r]
end
C.RankInfo = dbRankInfo
C.IsGather = function(line) return GATHER[line] == true end
local function rankLines(line, r)
  local R = C.RANKS[r]
  local prof = C.SKILLS[line]
  local lines = {}
  local info = dbRankInfo(line, r)
  -- (the database's own numbers when it has them; else WoW Forever's general rank table)
  if info and info.skill then R = { name = R.name, cap = R.cap, skill = info.skill, level = info.level or 0, glevel = info.level or 0 } end
  local needLv = GATHER[line] and R.glevel or R.level
  local lv = I.player.level or 1
  local have, max = C.MySkill(line)
  local okSkill = R.skill == 0 or (have and have >= R.skill)
  local okLv = lv >= needLv
  local function col(ok) return ok and "|cff7fdc5a" or "|cffff6152" end
  local req = {}
  if R.skill > 0 then req[#req + 1] = col(okSkill) .. prof .. " " .. R.skill .. "|r" end
  if needLv > 0 then req[#req + 1] = col(okLv) .. "level " .. needLv .. "|r" end
  lines[#lines + 1] = "Needs: " .. (#req > 0 and table.concat(req, ", ") or "nothing") .. "  (raises the cap to " .. R.cap .. ")"
  if have then
    local already = max and max >= R.cap
    lines[#lines + 1] = already and ("You already have it (" .. have .. " / " .. max .. ").")
      or ("You: " .. have .. " / " .. (max or "?")
        .. ((R.skill > have) and (" - " .. (R.skill - have) .. " more points first") or ""))
  elseif r > 1 then
    lines[#lines + 1] = "You haven't learned " .. prof .. " yet (Apprentice comes first)."
  end
  local cost = (I.db.rankCost and I.db.rankCost[line] and I.db.rankCost[line][r]) or C.DbRankCost(line, r)
  local seen = I.db.rankCost and I.db.rankCost[line] and I.db.rankCost[line][r]
  lines[#lines + 1] = cost and ("Cost: " .. I.Money(cost) .. (seen and " (as you last saw it at a trainer)" or " (before any reputation discount)"))
    or "Cost: not seen yet - EyeKneed notes it the first time you open one of these trainers."
  if SECONDARY[line] and r >= 3 then
    lines[#lines + 1] = "|cffb79f80Secondary professions may need a book or a quest for this rank.|r"
  end
  return lines, (okSkill and okLv)
end
-- the Expert and Artisan ranks of Cooking, First Aid and Fishing aren't taught by trainers: Expert is a book somebody sells, Artisan somebody's
-- quest (wow-professions.com and warcrafttavern.com's WoW Forever guides, 2026-12-26). { book = item, by = its sellers' line } / { quest = npcs }
local BY_BOOK = { [185] = { [3] = { book = 16072 }, [4] = { quest = { 8125 } } }, [129] = { [3] = { book = 16084 }, [4] = { quest = { 12939, 12920 } } },
  [356] = { [3] = { book = 16083 }, [4] = { quest = { 12919 } } } }
C.BY_BOOK = BY_BOOK
local findItem
local function findProf(line, r)
  return function(here)
    local by = r and BY_BOOK[line] and BY_BOOK[line][r]
    if by then
      -- (a trainer ForeverDB has seen it at, all the same)
      local l = npcCands(profs[line] or {}, here, function(c, _, id) if C.Teaches(id, line, r) ~= true then return false end end)
      if by.book then
        for _, c in ipairs(findItem(by.book)(here)) do c.rankAdd = nil; c.note = "Sells the book: " .. C.ItemName(by.book); c.lines[#c.lines + 1] = c.note .. "."; l[#l + 1] = c end
      else
        for _, c in ipairs(npcCands(by.quest, here, function(_, _, id) return mine(id) end)) do c.note = "His quest teaches it"; c.lines[#c.lines + 1] = c.note .. "."; l[#l + 1] = c end
      end
      if #l > 0 then return sortCands(l, here) end
    end
    local myTop = C.MyTrainerRank(line)
    return sortCands(npcCands(profs[line] or {}, here, function(c, _, id)
      -- (a trainer above you won't talk to you yet: behind every other one, even across the sea, saying when he
      -- will - 2026-12-19)
      local talks, why = C.TalksTo(id, line)
      if not talks then
        c.rankAdd = (c.rankAdd or 0) + 3e6
        c.tags[#c.tags + 1] = "won't talk to you before " .. why
      end
      local n = D:NPC(id)
      local tr, special = titleRank(n and n[2])
      if not r then
        -- (any trainer: the one for your rank first - the ones under it don't teach your recipes; a specialist
        -- (Elemental Leatherworking, Gnomish Engineering ...) after every rank trainer)
        if special then
          c.rankAdd = (c.rankAdd or 0) + 2e4
          c.tags[#c.tags + 1] = "specialist"
        elseif talks and tr and tr < myTop and tr >= 2 then
          c.rankAdd = (c.rankAdd or 0) + 3000 * (myTop - tr)
          c.tags[#c.tags + 1] = C.RANKS[tr].name .. " trainer"
        end
      end
      if r then
        local t = C.Teaches(id, line, r)
        if t == false then return false end
        if t == "maybe" then c.sure = false; c.tags[#c.tags + 1] = "may not teach " .. C.RANKS[r].name end
        -- this trainer's own price and needs (ForeverDB ptrn: { copper, skill, level })
        local e = D.db.ptrn and D.db.ptrn[id] and D.db.ptrn[id][r]
        if type(e) == "table" then
          if (e[1] or 0) > 0 then c.tags[#c.tags + 1] = I.Money(e[1]) end
          local need = {}
          if (e[2] or 0) > 0 then need[#need + 1] = C.SKILLS[line] .. " " .. e[2] end
          if (e[3] or 0) > 0 then need[#need + 1] = "level " .. e[3] end
          if #need > 0 then c.lines[#c.lines + 1] = "Needs " .. table.concat(need, ", ") end
        end
      end
    end), here)
  end
end

-- ------------------------------------------------------------------ vendor items
findItem = function(item)
  return function(here)
    local DB = D.db
    return sortCands(npcCands(D:Sellers(item), here, function(c, _, id)
      if not mine(id) then return false end
      if C.Gone(id) then return false end
      c.repItem = item
      local x = DB.vendx and DB.vendx[id] and DB.vendx[id][item]
      local p, stack = C.Price(id, item)
      stack = stack or x and x.s
      if p then c.tags[#c.tags + 1] = I.Money(p) .. ((stack and stack > 1) and (" for " .. stack) or "") end
      for _, r in ipairs((x and x.r) or {}) do c.lines[#c.lines + 1] = r end
      -- (only a few in stock: said, he may be sold out)
      local lim = DB.vlim and DB.vlim[id] and DB.vlim[id][item]
      local few = type(lim) == "table" and tonumber(lim[1]) or x and tonumber(x.n)
      if few and few > 0 then
        c.tags[#c.tags + 1] = "only " .. few .. " in stock"
        local back = type(lim) == "table" and tonumber(lim[2])
        if back and back > 0 then c.lines[#c.lines + 1] = "Limited stock: one more about every " .. I.Time(back) .. "." end
      end
      -- (holiday vendors the event list doesn't know: by their title, after everybody else)
      -- (fireworks are sold all year in Stormwind, Ironforge and Booty Bay)
      local low = (c.sub or ""):lower()
      if not c.down and not (I.db.sells or {})[id] and not (I.db.price or {})[id] and not low:find("firework", 1, true) and hasAny(low, EVENT_WORDS) then
        c.down = true; c.tags[#c.tags + 1] = "only during a holiday"
      end
    end), here)
  end
end

-- ------------------------------------------------------------------ queries
-- everything you can ask for by name (the six quick ones first)
function C:Queries()
  if C.queries then return C.queries end
  if not C:Build() then return {} end
  local list = {}
  local cls = I.player.className or "Class"
  -- (user 2026-12-19) the dungeons, first by default: a click opens "Which dungeon are you looking for?"
  if I.Dungeons then list[#list + 1] = I.Dungeons.Query(q) end
  list[#list + 1] = q("repair", "Repairs", C.ICONS.repair, findRepair, { quick = true, kw = "repair armor fix durability" })
  list[#list + 1] = q("food", "Food & water", C.ICONS.food, findFood, { quick = true, kw = "food water drink eat vendor" })
  list[#list + 1] = q("inn", "Innkeeper", C.ICONS.inn, function(here) return sortCands(npcCands(byService.inn, here), here) end,
    { quick = true, kw = "inn innkeeper hearthstone home rest" })
  list[#list + 1] = q("flight", "Flight master", C.ICONS.flight, findFlight, { quick = true, kw = "flight master path taxi wind rider gryphon bat hippogryph" })
  list[#list + 1] = q("stable", "Stable master", C.ICONS.stable, function(here) return sortCands(npcCands(byService.stable, here), here) end,
    { quick = true, kw = "stable stables pet hunter" })
  list[#list + 1] = q("trade", "Trade goods", C.ICONS.trade, function(here) return sortCands(npcCands(byService.trade, here), here) end,
    { quick = true, kw = "trade goods supplies tradesman thread flux vial dye salt reagent materials" })
  list[#list + 1] = q("reagent", "Reagent vendor", C.ICONS.reagent, findReagent,
    { quick = true, kw = "reagent reagents vendor spell rune candle symbol ankh seed powder arcane holy teleportation portals flash" })
  -- (ammunition: in the list for the classes that shoot, in the hidden list for the others - C.NEED)
  list[#list + 1] = q("ammo", "Ammunition", C.ICONS.ammo, findAmmo, { quick = true, kw = "ammunition ammo arrows bullets shot bowyer gunsmith fletcher" })
  list[#list + 1] = q("class", cls .. " trainer", C.ICONS.class, findClass,
    { quick = true, kw = "class trainer spells train " .. cls:lower(), info = classLines })
  list[#list + 1] = q("anvil", "Anvil", C.ICONS.anvil, findFocus("anvil"), { quick = true, bare = true, kw = "anvil blacksmithing smith hammer craft" })
  list[#list + 1] = q("forge", "Forge", C.ICONS.forge, findFocus("forge"), { quick = true, bare = true, kw = "forge smelting smelt ore bars mining" })
  list[#list + 1] = q("moonwell", "Moonwell", C.ICONS.moonwell, findMoonwell, { quick = true, bare = true, kw = "moonwell moon well water phial" })
  -- (lockpicking practice: rogues - C.NEED)
  list[#list + 1] = q("lockpick", "Lockpick practice", ((D.db.spf or {}).ProfessionIcons and D.db.spf.ProfessionIcons[633]) or C.ICONS.lockpick, findLockpick,
    { quick = true, skillRow = true, kw = "lockpick lockpicking practice lockbox footlocker strongbox pick lock rogue",
      info = function() return C.LockpickLines() end })
  list[#list + 1] = q("mail", "Mailbox", C.ICONS.mail, findMail, { kw = "mail mailbox post" })
  list[#list + 1] = q("bank", "Banker", C.ICONS.bank, function(here) return sortCands(npcCands(byService.bank, here), here) end, { kw = "bank banker vault" })
  list[#list + 1] = q("auction", "Auction house", C.ICONS.auction, function(here) return C.FindAuction(here) end,
    { quick = true, kw = "auction house ah auctioneer neutral goblin" })
  -- (in the list for those in a guild - C.NEED; plain: "bank" typed is the banker first)
  list[#list + 1] = q("gbank", "Guild bank", C.ICONS.gbank, findVault, { quick = true, plain = true, kw = "guild bank vault gbank guildbank" })
  -- profession trainers: any, and by rank
  local icons = (D.db.spf or {}).ProfessionIcons or {}
  for line, prof in pairs(C.SKILLS) do
    if profs[line] then
      local low = prof:lower()
      list[#list + 1] = q("prof" .. line, prof .. " trainer", icons[line] or C.ICONS.trainer, findProf(line), { kw = low .. " trainer profession learn", prof = line })
      for r, R in ipairs(C.RANKS) do
        list[#list + 1] = q("prof" .. line .. "r" .. r, R.name .. " " .. prof .. " training", icons[line] or C.ICONS.trainer, findProf(line, r),
          { kw = R.name:lower() .. " " .. low .. " trainer profession " .. (R.alias or ""), prof = line, rank = r,
            info = function() return rankLines(line, r) end })
      end
    end
  end
  -- weapon training: any, and by weapon
  if #weaponMasters() > 0 then
    list[#list + 1] = q("sub:weapon master", "Weapon training", C.ICONS.weapon, findWeapon(), { weapon = "all", kw = "weapon master masters weapons trainer trainers skill skills learn lesson lessons" })
    for _, w in ipairs(WEAPONS) do
      list[#list + 1] = q("weapon:" .. w[1], w[2] .. " training", ICON .. w[5], findWeapon(w[3]),
        { weapon = w[1]:find("[12]$") and "hand" or "all", kw = w[4] .. " weapon weapons trainer trainers train master learn teach skill skills lesson lessons", info = function() return weaponLines(w[3]) end })
    end
  end
  -- every other title in the game: "Reagent Vendor", "Guild Master" ...
  for low, g in pairs(subs) do
    if low ~= "innkeeper" and low ~= "stable master" and low ~= "banker" and low ~= "auctioneer"
      and low ~= cls:lower() .. " trainer" and low ~= "reagent vendor" and low ~= "reagents vendor"
      and low ~= "weapon master" and low ~= "weapons trainer" then
      -- (only the ones standing somewhere ForeverDB knows)
      local ids = {}
      for _, id in ipairs(g.ids) do
        if D.db.spw["c" .. id] or (D.db.spm and D.db.spm["c" .. id]) then ids[#ids + 1] = id end
      end
      if #ids > 0 then
      list[#list + 1] = q("sub:" .. low, g.label, (low:find("trainer", 1, true) and C.ICONS.trainer) or C.ICONS.vendor,
        function(here) return sortCands(npcCands(ids, here), here) end, { kw = low, n = #ids })
      end
    end
  end
  -- (Crafting.lua: your profession cooldowns - searchable, not on the quick list)
  if I.Craft then list[#list + 1] = I.Craft.CooldownQuery() end
  C.queries = list
  C.byId = {}
  for _, e in ipairs(list) do e.low = e.label:lower(); C.byId[e.id] = e end
  -- (a favourite saved from the old "Weapons Trainer" row)
  C.byId["sub:weapons trainer"] = C.byId["sub:weapons trainer"] or C.byId["sub:weapon master"]
  -- (these titles are the "Reagent vendor" row now: favourites saved under the old names become it, once)
  local favs, has = I.db and I.db.favs or {}, false
  for i = 1, #favs do
    local f = favs[i]
    if f.id == "sub:reagent vendor" or f.id == "sub:reagents vendor" then f.id = "reagent" end
  end
  for i = #favs, 1, -1 do
    if favs[i].id == "reagent" and (favs[i].kind or "q") == "q" then
      if has then table.remove(favs, i) end
      has = true
    end
  end
  return list
end
-- the short list: the quick ones, then a row for each profession this character has (Professions.lua),
-- then the anvil, the forge and the moonwell
-- Rows that are only of use to some characters: shown by default when you can use them, otherwise
-- kept in the hidden list (from where you can bring them out anyway).
local function hasProf(...)
  local P = I.Prof
  if not (P and P.Of) then return false end
  for _, line in ipairs({ ... }) do if P.Of(line) then return true end end
  return false
end
C.NEED = {
  -- (ForeverDB: the only recipe that needs a moonwell is Tailoring's Mooncloth - spell 18560, learned
  -- from Pattern: Mooncloth at skill 250. The other moonwell spells are the night elf quests' phials.)
  moonwell = { function()
    local t = I.Prof and I.Prof.Of and I.Prof.Of(197)
    if not t then return false end
    if I.Prof.Knows and I.Prof.Knows(18560, "Mooncloth") then return true end
    return (t.rank or 0) >= 250
  end, "for tailors making Mooncloth (250+)" },
  anvil = { function() return hasProf(164, 202) end, "for blacksmiths and engineers" },
  forge = { function() return hasProf(186, 164, 202) end, "for miners, blacksmiths and engineers" },
  ammo = { function() return C.AMMO_CLASS[I.player.class] == true end, "for hunters, warriors and rogues" },
  lockpick = { function() return I.player.class == "ROGUE" end, "for rogues" },
  stable = { function() return I.player.class == "HUNTER" end, "for hunters" },
  gbank = { function() return not IsInGuild or IsInGuild() and true or false end, "for guild members" },
}
-- can this character use the row? (rows without a condition: always)
function C.Usable(e)
  local n = C.NEED[e.id]
  if not n then return true end
  local ok, yes = pcall(n[1])
  return ok and yes and true or false
end
function C.NeedText(e) local n = C.NEED[e.id]; return n and n[2] or nil end
-- hidden: you slid it away, or it isn't for this character and you haven't asked for it
function C.IsHidden(e)
  local key = C.OrderKey(e)
  if I.db.hidden and I.db.hidden[key] then return true end
  if not C.Usable(e) and not (I.db.shown and I.db.shown[key]) then return true end
  return false
end
-- a row's name in the saved order (a profession row's id carries the skill: its line is the key)
function C.OrderKey(e) return (e.mine and e.prof and ("my" .. e.prof)) or e.id end
-- the quick list; `all` = with the rows you've hidden too (for the hidden list)
function C:Quick(all)
  local out, last, skillRows = {}, {}, {}
  for _, e in ipairs(C:Queries()) do
    if e.quick then
      if e.skillRow then skillRows[#skillRows + 1] = e
      elseif e.id == "moonwell" or e.id == "anvil" or e.id == "forge" then last[#last + 1] = e else out[#out + 1] = e end
    end
  end
  if I.Prof and I.Prof.Queries then
    local ok, list = pcall(I.Prof.Queries)
    for _, e in ipairs(ok and list or {}) do out[#out + 1] = e end
  end
  -- (lockpicking sits with your professions, with its skill in the title like theirs)
  for _, e in ipairs(skillRows) do
    if e.id == "lockpick" then
      local skill, max = C.Lockpicking()
      e.label = "Lockpick practice" .. (skill and ("  " .. skill .. (max and (" / " .. max) or "")) or "")
    end
    out[#out + 1] = e
  end
  for _, e in ipairs(last) do out[#out + 1] = e end
  -- your own order (dragged in the list: EyeKneedDB.order = { key, ... }); rows it doesn't name yet (a
  -- new profession, a new kind of row) keep their usual place after the ones it does
  local order = I.db and I.db.order
  if type(order) == "table" and #order > 0 then
    local pos = {}
    for i, k in ipairs(order) do pos[k] = i end
    -- (the dungeons row, new 2026-12-19: on top until you move it)
    for i, e in ipairs(out) do e._at = pos[C.OrderKey(e)] or (e.id == "dungeons" and 0)
      -- (the reagent row, new 2026-12-23: right under Trade goods until you move it)
      or (e.id == "reagent" and pos.trade and pos.trade + 0.5)
      -- (the guild bank row, new 2026-12-25: right under Auction house until you move it)
      or (e.id == "gbank" and pos.auction and pos.auction + 0.5) or (1000 + i) end
    table.sort(out, function(x, y) return x._at < y._at end)
  end
  -- (without the hidden ones: slid away - EyeKneedDB.hidden - or not for this character)
  if not all and I.db then
    local kept = {}
    for _, e in ipairs(out) do if not C.IsHidden(e) then kept[#kept + 1] = e end end
    out = kept
  end
  return out
end
function C.ProfTrainers(line) C:Build(); return profs[line] or {} end
function C:Get(id) C:Queries(); return C.byId and C.byId[id] end

-- ------------------------------------------------------------------ search
local items                 -- { lower name, item id }
-- NPCs that only stand in the world during a one-time or invasion event (the AQ War Effort's collectors
-- "<Copper Bar Collector>", the Scourge Invasion, the Elemental Invasion ...): left out of the search unless you've
-- met one (its window seen). Holidays that come back every year (Darkmoon Faire, Lunar Festival, Winter Veil ...)
-- stay, marked "only during ..."
local ONE_TIME = { "AQ War Effort", "Scourge Invasion", "Elemental Invasion", "Dragons of Nightmare", "Popularity Contest",
  "Southshore Assassins", "The Maul" }
local goneCache = {}
-- NPCs ForeverDB lists that aren't in WoW Forever (user 2026-12-10: "Rune vendor doesn't exist" - Season of
-- Discovery's Rune Brokers came in with map spots from another game version). ForeverDB dropped them itself
-- (.212, 2026-12-13), so the list is empty now; kept for the next one ForeverDB hasn't caught yet.
C.NOT_IN_FOREVER = {}
function C.Gone(id)
  local v = goneCache[id]
  if v ~= nil then return v end
  v = C.NOT_IN_FOREVER[id] == true or D.SUMMONED[id] == true          -- (a repair bot somebody threw down: not there any more)
  if v then goneCache[id] = v; return v end
  local evs = D.db.nevent and D.db.nevent[id]
  if evs and not ((I.db.sells or {})[id] or (I.db.repair or {})[id] ~= nil) then
    v = true
    for _, e in ipairs(evs) do
      local name = D.db.gevent and D.db.gevent[e]
      local once = false
      for _, w in ipairs(ONE_TIME) do if name and name:find(w, 1, true) then once = true end end
      if not once then v = false end          -- (one of its events comes back: a holiday - kept)
    end
  end
  goneCache[id] = v
  return v
end
local function buildNames()
  local names, items, k = {}, {}, 0          -- (handed over whole at the end: a search in between doesn't see half of it)
  local function tick() k = k + 1; if k % 40 == 0 then I.Tick() end end
  local DB = D.db
  for id, n in pairs(DB.npc) do
    tick()
    local f = DB.nfac and DB.nfac[id]
    if n[1] and (n[2] or f) and (f == nil or f:find(I.player.faction, 1, true)) and not junk(n[1], n[2])
      and (DB.spw["c" .. id] or (DB.spm and DB.spm["c" .. id])) and not C.Gone(id) then
      names[#names + 1] = { n[1]:lower(), id }
    end
  end
  -- items you can buy, and items that drop from creatures with a known spot (their Farm row - Routes.lua)
  local seen = {}
  for id in pairs(D:VendorTable()) do
    tick()
    local it = DB.item and DB.item[id]
    if it and it[1] and C.Sold(id) then items[#items + 1] = { it[1]:lower(), id }; seen[id] = true end
  end
  for id in pairs(DB.drop or {}) do
    tick()
    local it = not seen[id] and DB.item and DB.item[id]
    if it and it[1] and dropper(DB, id) then items[#items + 1] = { it[1]:lower(), id }; seen[id] = true end
  end
  -- what recipes make (bars, cloth, transmutes ...)
  for _, id in pairs(DB.smake or {}) do
    tick()
    local it = type(id) == "number" and not seen[id] and DB.item and DB.item[id]
    if it and it[1] then items[#items + 1] = { it[1]:lower(), id }; seen[id] = true end
  end
  -- disenchanted / raid / container materials (Crafting.lua)
  if I.Craft then
    for id in pairs(I.Craft.ExtraItems()) do
      local it = not seen[id] and DB.item and DB.item[id]
      if it and it[1] then items[#items + 1] = { it[1]:lower(), id }; seen[id] = true end
    end
  end
  -- and what you gather from veins and herbs (farming routes)
  if I.Routes then
    for id in pairs(I.Routes.Gatherable()) do
      local it = not seen[id] and DB.item and DB.item[id]
      if it and it[1] then items[#items + 1] = { it[1]:lower(), id }; seen[id] = true end
    end
  end
  return names, items
end
-- the names to search in, got ready while the box is clicked into: a search that comes before that waits for the rest
local naming
function C:Ready()
  if names or naming or not (D.db and debugprofilestop) then return end
  naming = I.Slice(function() local a, b = buildNames(); names, items = a, b end, function() naming = nil end, true)
end
local function needNames()
  if naming then naming:Finish() end
  if not names then names, items = buildNames() end
end
-- (the full data came in: the item names again, with every recipe's reagents)
I:On("IN_FULL_LOADED", function() if naming then naming:Stop(); naming = nil end names, items = nil, nil end)
-- how well `hay` answers the words; nil = not at all
local function score(hay, words, whole)
  local s = 0
  for _, w in ipairs(words) do
    local a = hay:find(w, 1, true)
    if not a then return nil end
    s = s + ((a == 1 or hay:sub(a - 1, a - 1):find("[%s%p]")) and 3 or 1)
  end
  if hay:sub(1, #whole) == whole then s = s + 4 end
  return s - #hay / 200
end
-- ------------------------------------------------------------------ rows made from an item / a person
-- (search results, favourites and the shopping list all make them the same way; `spec` says how to make
-- the row again later: { kind = "q" / "item" / "drop" / "npc", id })
local function itemIcon(id)
  return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or C.ICONS.item
end
function C.ItemName(id)
  local row = D:Load() and D.db.item and D.db.item[id]
  if row and row[1] then return row[1] end
  local n = I.ItemInfo(id)
  return (type(n) == "string" and not I.Secret(n)) and n or ("Item " .. tostring(id))
end
-- is the item sold by a vendor that's really there (a spawn or map spot, not left out by C.Gone)?
local soldCache = {}
C.ForgetSold = function() wipe(soldCache); wipe(goneCache) end
function C.Sold(id)
  local v = soldCache[id]
  if v ~= nil then return v end
  v = false
  local DB = D.db
  for _, npc in ipairs(D:Sellers(id)) do
    if (DB.spw["c" .. npc] or (DB.spm and DB.spm["c" .. npc])) and not C.Gone(npc) then v = true break end
  end
  soldCache[id] = v
  return v
end
function C.BuyQuery(id)
  if not D.db or not C.Sold(id) then return nil end
  return q("item" .. id, "Buy: " .. C.ItemName(id), itemIcon(id), findItem(id), { itemID = id, spec = { kind = "item", id = id }, none = function() return C.WhyNot(id) end })
end
-- nobody you can walk up to sells it: why (ForeverDB knows who does)
local INSIDE = { [30] = "Alterac Valley", [449] = "Champions' Hall (Stormwind)", [450] = "the Hall of Legends (Orgrimmar)" }
function C.WhyNot(id)
  local other, where = false, nil
  local world = D:World()
  for _, npc in ipairs(D:Sellers(id)) do
    if not C.Gone(npc) then
      if not mine(npc) then other = true
      else
        for _, g in ipairs(D.db.spw["c" .. npc] or {}) do
          if not world[g[1]] then
            local e = D.db.spf and D.db.spf.Entrances and D.db.spf.Entrances[g[1]]
            where = where or INSIDE[g[1]] or e and e.name
          end
        end
      end
    end
  end
  if where then return "Sold inside " .. where end
  if other then return "Only the " .. (I.player.faction == "H" and "Alliance" or "Horde") .. "'s vendors sell it" end
end
-- (user 2026-12-13: no "Kill for" rows - every item that really drops from creatures has a Farm row instead
-- (Routes.lua, real drop / skinning chances, routes like every other farm). A saved favourite of one is skipped.)
function C.NpcQuery(id)
  local n = D:NPC(id)
  if not n then return nil end
  return q("npc" .. id, n[1] .. (n[2] and ("  <" .. n[2] .. ">") or ""), C.ICONS.npc,
    function(here) return sortCands(npcCands({ id }, here), here) end, { npcID = id, spec = { kind = "npc", id = id } })
end
-- a row again from what was saved of it (favourites)
function C.FromSpec(s)
  if type(s) ~= "table" then return nil end
  if s.kind == "q" then
    local e = C:Get(s.id)
    if not e and I.Prof and I.Prof.Queries then
      for _, p in ipairs(I.Prof.Queries() or {}) do if p.id == s.id then e = p end end
    end
    return e
  elseif s.kind == "item" then return C.BuyQuery(s.id)
  elseif s.kind == "drop" then return nil          -- (an old "Kill for" favourite: those rows are gone)
  elseif s.kind == "npc" then return C.NpcQuery(s.id)
  elseif s.kind == "farm" then return I.Routes and I.Routes.FarmQuery(s.id)
  elseif s.kind == "make" then return I.Craft and I.Craft.MakeQuery(s.id)
  elseif s.kind == "get" then return I.Craft and I.Craft.GetQuery(s.id) end
end
function C.SpecOf(e)
  if not e then return nil end
  if e.spec then return e.spec end
  if e.id then return { kind = "q", id = e.id } end
end
-- can it go through the auction house? (not soulbound on pick-up, not a quest item; unknown = yes)
function C.CanAuction(id)
  local full = _G.ForeverDBFull and _G.ForeverDBFull.iinfo
  local info = full and full[id]
  local bond = type(info) == "table" and tonumber(info[1]) or nil
  if not bond then
    local ok, _, _, _, _, _, _, _, _, _, _, _, _, _, b = pcall(I.ItemInfo, id)
    if ok and type(b) == "number" and not I.Secret(b) then bond = b end
  end
  return not (bond == 1 or bond == 4)
end

local SMALL = {}
for w in ("a an the to for of in at my me i is are how where who can do use using with near nearest closest find get need want some"):gmatch("%S+") do SMALL[w] = true end
function C:Search(text, limit)
  if not C:Build() then return {} end
  local whole = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local words = {}
  for w in whole:gmatch("%S+") do words[#words + 1] = w end
  if #words == 0 then return {} end
  limit = limit or 30
  -- a profession's name typed (3+ letters of it): its trainers only - no items, no NPC names, nothing else
  local profWord, lines = false, {}
  for _, w in ipairs(words) do
    if #w >= 3 then
      for line, name in pairs(C.SKILLS) do
        for part in name:lower():gmatch("%S+") do
          if part:sub(1, #w) == w then profWord = true; lines[line] = true end
        end
      end
    end
  end
  if profWord then
    local only = {}
    for _, e in ipairs(C:Queries()) do
      if e.prof and lines[e.prof] and score(e.low .. " " .. (e.kw or ""), words, whole) then only[#only + 1] = e end
    end
    if #only > 0 then
      table.sort(only, function(x, y)
        local nx, ny = C.SKILLS[x.prof] or "", C.SKILLS[y.prof] or ""
        if nx ~= ny then return nx < ny end
        return (x.rank or 0) < (y.rank or 0)
      end)
      for k = #only, limit + 1, -1 do only[k] = nil end
      return only
    end
  end
  local hits = {}
  -- ("swords": both kinds in one row first; "2h sword": that kind first)
  local hand = whole:find("hand", 1, true) or whole:find("%f[%w][12]h") or whole:find("%f[%w]one%f[%W]") or whole:find("%f[%w]two%f[%W]")
  for _, e in ipairs(C:Queries()) do
    local s = score(e.low .. " " .. (e.kw or ""), words, whole)
    if s and e.weapon and (e.weapon == "hand") == (hand ~= nil) then s = s + 0.6 end
    local kind = PLURAL[whole]
    if s and kind and e.weapon and e.id:gsub("[12]$", "") == "weapon:" .. kind then s = s + 100 end
    if s then hits[#hits + 1] = { e, s + (e.quick and not e.plain and 6 or 0) + (e.rank and 3 or 0) + (e.prof and 1 or 0) + 2 } end
  end
  if #whole >= 3 then
    needNames()
    for _, it in ipairs(items) do
      local s = score(it[1], words, whole)
      if s then hits[#hits + 1] = { { item = it[2] }, s + 0.5 } end
    end
    for _, n in ipairs(names) do
      local s = score(n[1], words, whole)
      if s then hits[#hits + 1] = { { npc = n[2] }, s } end
    end
  end
  table.sort(hits, function(a, b) return a[2] > b[2] end)
  local out = {}
  for k = 1, math.min(limit, #hits) do
    local e = hits[k][1]
    if e.item then
      local b = C.BuyQuery(e.item)
      local f = I.Routes and I.Routes.FarmQuery(e.item)
      -- (gathered: the farming route first; else Make, Buy, then Farm (creatures))
      local kind = f and I.Routes.Sources(e.item, true).kind
      local gathered = f and kind ~= "kill" and kind ~= "skin"
      local mk = I.Craft and I.Craft.MakeQuery(e.item)
      if f and gathered then out[#out + 1] = f end
      if mk then out[#out + 1] = mk end
      if b then out[#out + 1] = b end
      if f and not gathered then out[#out + 1] = f end
      -- (nothing above: how to get it - disenchanting, a raid, inside a container)
      if not (b or f or mk) and I.Craft then
        local g = I.Craft.GetQuery(e.item)
        if g then out[#out + 1] = g end
      end
      e = nil
    elseif e.npc then
      e = C.NpcQuery(e.npc)
    end
    if e then out[#out + 1] = e end
  end
  for k = #out, limit + 1, -1 do out[k] = nil end
  -- ("learn to use swords", "where is a mailbox": nothing found word for word - once more without the small words)
  if #out == 0 and #words > 1 then
    local rest = {}
    for _, w in ipairs(words) do if not SMALL[w] then rest[#rest + 1] = w end end
    if #rest > 0 and #rest < #words then return C:Search(table.concat(rest, " "), limit) end
  end
  return out
end

-- ------------------------------------------------------------------ learning in game
-- a vendor's window: does he repair? does he sell food / drink?
local mFood, mDrink
local function merchant()
  local key = I.UnitKey("npc") or I.UnitKey("target")
  local id = key and key:sub(1, 1) == "c" and tonumber(key:sub(2))
  if not id or not D:Ready() then return end
  local changed
  local rep = CanMerchantRepair and CanMerchantRepair() and true or false
  if I.db.repair[id] ~= rep then I.db.repair[id] = rep; changed = true end
  if not mFood then
    mFood, mDrink = {}, {}
    for _, it in ipairs((D.db.spf or {}).Food or {}) do mFood[it] = true end
    for _, it in ipairs((D.db.spf or {}).Drink or {}) do mDrink[it] = true end
  end
  local food, drink
  local n = GetMerchantNumItems and GetMerchantNumItems() or 0
  local seen
  for i = 1, n do
    local it = GetMerchantItemID and GetMerchantItemID(i)
    if it and mFood[it] then food = true end
    if it and mDrink[it] then drink = true end
    -- (the price and the stack he sells it in, for "what they sell")
    if type(it) == "number" and not I.Secret(it) then
      local price, stack
      if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local ok, info = pcall(C_MerchantFrame.GetItemInfo, i)
        if ok and type(info) == "table" then price, stack = info.price, info.stackCount end
      elseif GetMerchantItemInfo then
        local ok, _, _, p, q = pcall(GetMerchantItemInfo, i)
        if ok then price, stack = p, q end
      end
      if type(price) == "number" and not I.Secret(price) and price > 0 then
        seen = seen or {}
        seen[it] = { price, (type(stack) == "number" and not I.Secret(stack)) and stack or 1 }
      end
    end
  end
  if seen then
    I.db.price = I.db.price or {}
    I.db.price[id] = seen
    -- (he sells something nobody had seen at him: from now on he counts for it)
    -- (a summoned repair bot or somebody the database doesn't know is never on the lists)
    local have = {}
    for _, it in ipairs(stockOf(id) or {}) do have[it] = true end
    for it in pairs(D:NPC(id) and not D.SUMMONED[id] and seen or {}) do
      if not have[it] then D:ForgetSellers(); stock = nil; wipe(soldCache); changed = true break end
    end
  end
  local old = I.db.sells[id]
  if (food or drink or old) and not (old and old.food == food and old.drink == drink) then
    I.db.sells[id] = (food or drink) and { food = food, drink = drink } or nil
    changed = true
  end
  if changed then C:Forget() end
end
I:On("MERCHANT_SHOW", function() pcall(merchant) end)

-- a profession trainer's list: which ranks he teaches and what they cost
local function trainer()
  local key = I.UnitKey("npc") or I.UnitKey("target")
  local id = key and key:sub(1, 1) == "c" and tonumber(key:sub(2))
  if not id or not D:Ready() or not (GetNumTrainerServices and GetTrainerServiceInfo) then return end
  -- (a weapon master: the weapons he teaches, what they cost)
  local title = D:NPC(id)
  title = title and type(title[2]) == "string" and title[2]:lower()
  if title == "weapon master" or title == "weapons trainer" then
    for i = 1, GetNumTrainerServices() do
      local ok, name = pcall(GetTrainerServiceInfo, i)
      if ok and type(name) == "string" and not I.Secret(name) and SKILLNAME[name] then
        local okC, cost = pcall(GetTrainerServiceCost, i)
        local okL, lv = pcall(GetTrainerServiceLevelReq or function() end, i)
        I.db.weapons = I.db.weapons or {}
        I.db.weapons[id] = I.db.weapons[id] or {}
        I.db.weapons[id][name] = { okC and type(cost) == "number" and not I.Secret(cost) and cost or nil, okL and type(lv) == "number" and not I.Secret(lv) and lv or nil }
      end
    end
    return
  end
  local line = D.db.spf and D.db.spf.ProfessionTrainers and D.db.spf.ProfessionTrainers[id]
  if not line then return end
  local top = 0
  for i = 1, GetNumTrainerServices() do
    local ok, name, sub = pcall(GetTrainerServiceInfo, i)
    if ok and type(name) == "string" and not I.Secret(name) then
      local text = (name .. " " .. (type(sub) == "string" and sub or "")):lower()
      local r = rankOfService(text, line)
      if r then
        top = math.max(top, r)
        local okC, cost = pcall(GetTrainerServiceCost, i)
        if okC and type(cost) == "number" and cost > 0 then
          I.db.rankCost[line] = I.db.rankCost[line] or {}
          I.db.rankCost[line][r] = cost
        end
      end
    end
  end
  if top > 0 then
    I.db.teaches = I.db.teaches or {}
    I.db.teaches[id] = math.max(I.db.teaches[id] or 0, top)
  end
end
I:On("TRAINER_SHOW", function() I.After(0.3, function() pcall(trainer) end) end)
