-- EyeKneed: the Upgrades tab of the auction house window (user 2026-12-24: "build a tab into the auction house for this feature
-- specifically, where it looks exactly like the character page in questicus but you can directly buy the upgrades available from
-- auctionhouse with the click of one button"; "always ask are you sure same size and scroll").
-- What is better than what you wear, the scores, the prices of the last scan and the drawing board are Questicus' (GearLevel.lua,
-- GearGuide.lua, Kit.lua): nothing of it is worked out twice. Without Questicus the tab says what it needs. What a click buys is
-- looked up live first (Offer.lua), shown with its real price, and bought only after your Yes.
local I = EyeKneed
local S, O = I.Shop, I.Offer
local U = {}
I.Upgrades = U
local floor, max, min = math.floor, math.max, math.min

local GREEN = { 0.25, 1, 0.35 }
local LEFT = { { "Head", 1 }, { "Neck", 2 }, { "Shoulders", 3 }, { "Back", 15 }, { "Chest", 5 }, { "Wrists", 9 }, { "Main hand", 16 }, { "Off hand", 17 }, { "Ranged", 18 } }
local RIGHT = { { "Hands", 10 }, { "Waist", 6 }, { "Legs", 7 }, { "Feet", 8 }, { "Ring", 11 }, { "Ring", 12 }, { "Trinket", 13 }, { "Trinket", 14 } }
local ICON = { [1] = "INV_Helmet_08", [2] = "INV_Jewelry_Necklace_01", [3] = "INV_Shoulder_02", [15] = "INV_Misc_Cape_01", [5] = "INV_Chest_Plate16", [9] = "INV_Bracer_16",
  [10] = "INV_Gauntlets_10", [6] = "INV_Belt_09", [7] = "INV_Pants_03", [8] = "INV_Boots_07", [11] = "INV_Jewelry_Ring_19", [12] = "INV_Jewelry_Ring_19", [13] = "INV_Misc_Rune_01",
  [14] = "INV_Misc_Rune_01", [16] = "INV_Sword_04", [17] = "INV_Misc_Flower_04", [18] = "INV_Weapon_Bow_02" }
-- which of Questicus' slots go where on the body
local INVS = { head = { 1 }, neck = { 2 }, shoulder = { 3 }, back = { 15 }, chest = { 5 }, wrist = { 9 }, hands = { 10 }, waist = { 6 }, legs = { 7 }, feet = { 8 },
  finger = { 11, 12 }, trinket = { 13, 14 }, onehand = { 16 }, twohand = { 16 }, offhand = { 17 }, ranged = { 18 }, relic = { 18 } }
local SLOTS = {}
for s, l in pairs(INVS) do for _, inv in ipairs(l) do SLOTS[inv] = SLOTS[inv] or {}; table.insert(SLOTS[inv], s) end end
for _, l in pairs(SLOTS) do table.sort(l) end
local NAME = {}
for _, l in ipairs({ LEFT, RIGHT }) do for _, e in ipairs(l) do NAME[e[2]] = e[1] end end

local win, sel, dirty, mark
local live, liveAt, spent = {}, {}, 0          -- prices seen since the scan by a look of our own ([key] = copper / false: none left); spent this visit
local data = { rows = {}, by = {} }
local msg, msgCol
local READING = "Reading the auction house..."
local preview                      -- the row you clicked: tried on, not on the list
local seen = {}                    -- [key] = the row an item was last shown with, this visit
local function Q() return type(Questicus) == "table" and Questicus or nil end
local function ready()
  local q = Q()
  return q and q.T and q.T.Kit and q.GearLevel and q.GearLevel.Options and q.GearLevel.Suffixes and q.GearLevel.OnSale and q.GearBudget and q.GearGuide and q.Gear
    and q.Data and q.Data.db and q.player and q.char and q.prefs and q or nil
end
local function found(k, v) live[k], liveAt[k] = v, GetTime and GetTime() or 0 end
local function key(id, suffix) return id .. ":" .. (suffix or 0) end
local function coin(c) return I.Money(c) end
-- the same in letters: narrow enough for a button (coins with their pictures were cut off, user 2026-12-24)
local function short(c, rough)
  local g, s, k = floor(c / 10000), floor(c / 100) % 100, c % 100
  local t = {}
  if g > 0 then t[#t + 1] = "|cffffd700" .. g .. "g|r" end
  if s > 0 then t[#t + 1] = "|cffd8d8d8" .. s .. "s|r" end
  if k > 0 and not (rough and (g > 0 or s > 0)) then t[#t + 1] = "|cffe09a60" .. k .. "c|r" end
  return #t > 0 and table.concat(t, " ") or "0c"
end
local function plus(q, v) local f = q.Gear.Num; return f and f(v, true) or ("%+.1f"):format(v) end

-- ------------------------------------------------------------------ what you bought here and don't wear yet
-- { [key] = { slot, score, role, t } }: only better things are suggested for that slot till you wear it (or 30 days, the mail's time)
local function mine() local c = I.char; if type(c.ahgot) ~= "table" then c.ahgot = {} end return c.ahgot end
local function tidy(q)
  local t = time and time() or 0
  for k, b in pairs(mine()) do
    local id, sid = k:match("^(%d+):(%d+)$")
    id, sid = tonumber(id), tonumber(sid)
    local ok, worn = pcall(q.GearLevel.IsWorn, id, sid ~= 0 and sid or nil)
    if not id or t - (b.t or 0) > 30 * 86400 or ok and worn then mine()[k] = nil end
  end
end
-- the scores of what waits for a slot, best first
local function waiting(slot, role)
  local out = {}
  for _, b in pairs(mine()) do if b.slot == slot and b.role == role then out[#out + 1] = b.score or 0 end end
  table.sort(out, function(a, b) return a > b end)
  return out
end

-- two of them (rings, trinkets): what a new one has to beat is the weaker of the best two among those you wear and those that wait
local function pair(q, slot, role)
  local l = INVS[slot]
  if not l or #l < 2 then return nil end
  local pool = waiting(slot, role)
  for _, inv in ipairs(l) do
    local ok, v = pcall(q.Gear.WornScore, inv, role)
    pool[#pool + 1] = ok and type(v) == "number" and v or 0
  end
  table.sort(pool, function(a, b) return a > b end)
  return pool
end

-- ------------------------------------------------------------------ what is up for sale and better
local function add(out, q, slot, id, suffix, gain, score, need, stats)
  local k = key(id, suffix)
  local p = live[k]
  if p == nil then
    if suffix then p = (q.GearLevel.OnSale(id) or {})[suffix] else p = q.GearGuide.OnSale(id) end
  end
  local cap = q.GearBudget.Cap()
  if not p or cap and p > cap or not (gain > 0.05) or mine()[k] then return end
  local base = q.GearGuide.Name(id) or I.Catalog.ItemName(id)
  local full = suffix and q.GearLevel.FullName({ id = id, suffix = suffix }, base) or nil
  if full == base then full = nil end
  local row = { k = k, id = id, suffix = suffix, slot = slot, gain = gain, score = score or gain, need = need or 0, price = p, stats = stats, base = base,
    of = suffix and (q.GearLevel.SuffixName(id, suffix)) or nil, name = full or base }
  seen[k] = row
  out[#out + 1] = row
end
-- a slot's upgrades up for sale, for levels lo to hi, best first; 2nd: still loading; 3rd: names of versions that are up but no better
local sufs, sufsFor = {}, nil      -- (every version of an item, scored: worked out once a scan, spec and set of gear)
local function versions(q, x, st)
  if sufsFor ~= st then sufs, sufsFor = {}, st end
  local k = key(x.id, x.suffix) .. ":" .. tostring(x.slot)          -- (a weapon scores otherwise in the off hand)
  local l = sufs[k]
  if not l then l = q.GearLevel.Suffixes(x) or {}; sufs[k] = l end
  return l
end
local state
local function offers(q, slot, lo, hi)
  local GV, GG = q.GearLevel, q.GearGuide
  local out, other = {}, {}
  local loading = false
  local st = state(q)
  if GV.On() then
    local l, ld = GV.Options(slot, lo, hi, { a = true })
    loading = ld
    for _, x in ipairs(l) do
      if x.suffix then
        for _, o in ipairs(versions(q, x, st)) do
          if o.price then
            local gain = x.gain + o.score - x.score
            if gain > 0.05 then
              if not GV.BagLink(x.id, o.id) and not GV.IsWorn(x.id, o.id) then add(out, q, slot, x.id, o.id, gain, o.score, x.need, o.text) end
            elseif #other < 3 then other[#other + 1] = GV.FullName({ id = x.id, suffix = o.id }, GG.Name(x.id) or "") end
          end
        end
      elseif not x.worn and not GV.Own(x) then add(out, q, slot, x.id, nil, x.gain, x.score, x.need) end
      if out[#out] and out[#out].id == x.id then out[#out].q = x.e and x.e.q end
    end
    for _, r in ipairs(out) do local e = GV.Item(r.id); r.q = e and e.q end
  else
    -- (60: the lists for it, before raids and raids)
    local role, seen = GG.Role(), {}
    for _, page in ipairs({ "pre", "raid" }) do
      for _, e in ipairs(GG.List(role, slot, page)) do
        if not seen[e[1]] and GG.OnSale(e[1]) then
          seen[e[1]] = true
          if GV.IsRandom and GV.IsRandom(e[1]) then
            -- (a random enchantment: each version that is up, with its own score)
            for sid in pairs(GV.OnSale(e[1]) or {}) do
              local c = q.Gear.Compare(S.VersionLink(e[1], sid), 60, false, role, true)
              if c == nil then loading = true end
              if c and (c.gain or 0) > 0.05 and not GV.IsWorn(e[1], sid) and not GV.BagLink(e[1], sid) then add(out, q, slot, e[1], sid, c.gain, c.new or c.score or c.gain, 60) end
            end
          else
            local g, _, _, pts = GG.Gain(e[1])
            if g == nil then loading = true end
            if type(g) == "number" and not GG.Have(e[1]) then add(out, q, slot, e[1], nil, g, pts, 60) end
          end
        end
      end
    end
  end
  -- (better than what waits in your mailbox for it, too: two rings may wait)
  local pool = pair(q, slot, GG.Role())
  local top = pool and pool[2] or not pool and waiting(slot, GG.Role())[1] or nil
  if pool then for _, r in ipairs(out) do if r.score then r.gain = min(r.gain, r.score - top) end end end
  if top then for i = #out, 1, -1 do if out[i].score <= top + 0.05 then table.remove(out, i) end end end
  table.sort(out, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.price < b.price end)
  return out, loading, other
end
-- everything worth buying now: one a slot (two rings, two trinkets), best first, within your budget
local function gather(q)
  local GV, GG, B = q.GearLevel, q.GearGuide, q.GearBudget
  local lv = q.player.level or 1
  tidy(q)
  local got, loading = {}, false
  for _, s in ipairs(GG.SLOTS) do
    if INVS[s] then
      local l, ld = offers(q, s, GV.On() and GV.Floor(lv) or 60, lv)
      loading = loading or ld or false
      -- (an epic for a fortune isn't the next thing to get: the slot's own list has it)
      local o = {}
      for _, x in ipairs(l) do if not (GV.On() and (x.q or 0) >= 4) then o[#o + 1] = x end end
      got[s] = o
    end
  end
  -- (one weapon can't go in both hands, and a two-hander takes both)
  local function g(s) return got[s] and got[s][1] and got[s][1].gain or 0 end
  if got.onehand and got.onehand[1] and got.offhand then
    for i = #got.offhand, 1, -1 do if got.offhand[i].k == got.onehand[1].k then table.remove(got.offhand, i) end end
  end
  -- (one of them waits in your mailbox: only what beats it)
  local role = GG.Role()
  local function sc(s) return got[s] and got[s][1] and got[s][1].score or 0 end
  local w2, w1, wo = waiting("twohand", role)[1], waiting("onehand", role)[1], waiting("offhand", role)[1]
  if w2 and sc("onehand") + sc("offhand") <= w2 + 0.05 then got.onehand, got.offhand = nil, nil end
  if (w1 or wo) and sc("twohand") <= max(w1 or 0, sc("onehand")) + max(wo or 0, sc("offhand")) + 0.05 then got.twohand = nil end
  if g("twohand") > g("onehand") + g("offhand") then got.onehand, got.offhand = nil, nil else got.twohand = nil end
  local all = {}
  for s, l in pairs(got) do
    local pool = pair(q, s, role)
    if not pool then
      if l[1] then l[1].inv = INVS[s][1]; all[#all + 1] = l[1] end
    else
      -- (the second one replaces what is left after the first: often the better one you wear)
      local k = 0
      for _, x in ipairs(l) do
        if k < #INVS[s] and x.score > pool[2] + 0.05 then
          k = k + 1
          x.inv, x.gain = INVS[s][k], min(x.gain, x.score - pool[2])
          all[#all + 1] = x
          pool[#pool + 1] = x.score
          table.sort(pool, function(a, b) return a > b end)
        end
      end
    end
  end
  table.sort(all, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.k < b.k end)
  local total = B.Total()
  local left, sum, rows, out = total and total - spent, 0, {}, 0
  for _, x in ipairs(all) do
    if not left or x.price <= left then rows[#rows + 1] = x; sum = sum + x.price; if left then left = left - x.price end
    else out = out + 1 end
  end
  if B.Sorting() == "cheap" then table.sort(rows, function(a, b) if a.price ~= b.price then return a.price < b.price end return a.k < b.k end) end
  local by = {}
  for _, x in ipairs(rows) do by[x.inv] = x end
  return { rows = rows, by = by, sum = sum, over = out, loading = loading }
end
-- Questicus reads the versions ("of the Bear") from the list after the prices are in. Until it has, those of the last reading count
-- (user 2026-12-26: "Auction house scans need to be faster"): the list stays, and Buy looks up the real price anyway.
-- fn runs with them lent; -> what pcall says
local lending
local function due(q)
  local good, at, house = pcall(q.ProfGuide.LastScan)
  local all = type(q.db) == "table" and q.db.ahsuf
  local s = good and at and house and type(all) == "table" and all[house]
  if type(s) == "table" and type(s.items) == "table" and s.t ~= at and (time and time() or 0) - at < 60 then return s, at end
end
local function lend(q, fn)
  local s, at = due(q)
  local t = s and s.t
  lending = s ~= nil
  if s then s.t = at end
  local ok, err = pcall(fn)
  if s then s.t = t end
  lending = nil
  return ok, err
end
-- what the tab stands on: when any of it changes, it is worked out again
function state(q)
  local B = q.GearBudget
  local at, house = q.ProfGuide.LastScan()
  return table.concat({ tostring(at), tostring(house), tostring(q.GearLevel.sales), tostring(q.Gear.ver), tostring(q.player.level), tostring(q.GearGuide.Role()),
    tostring(B.Max()), tostring(B.Total()), B.Sorting(), tostring(lending or due(q) ~= nil) }, "/")
end
-- is there anything to go by? -> nil, or what to say instead of the list
local function notYet(q)
  local at, house = q.ProfGuide.LastScan()
  local cur = I.Prices.current
  if cur and cur.side == "Neutral" then return "This is a neutral auction house. The upgrades shown here come from your own faction's, so go to one of those to buy them." end
  -- (read before: those prices are shown while it is read again, and Buy looks up the real one)
  if not at or cur and house ~= cur.key then
    if I.Prices.Scanning() or I.Prices.Soon() then return READING end
    if I.db.ahscan ~= false and cur then return "The auction house didn't give its list. The game allows that about every 15 minutes: try \"Look again\" a little later." end
    return I.db.ahscan == false and "Click \"Look again\" to read the auction house." or "Reading the auction house..."
  end
  if q.GearLevel.On() then
    local ok, ah = pcall(function() return q.db.ahsuf and q.db.ahsuf[house] end)
    if not (ok and type(ah) == "table" and ah.t == at) and (time and time() or 0) - at < 60 then return "Reading the versions (\"of the Bear\") that are up..." end
  end
end

-- ------------------------------------------------------------------ trying on (user 2026-12-24: "Click and items should preview it on the
-- character ... plus sign added next to buy to add it to the list and keep it displayed on the character ... it collectively shows the
-- stat changes of everything selected, if you want to buy an item you should have to press buy")
-- What is kept on are the entries of the shopping list with `wear` (Questicus' slot): off the list = off the character.
local paint, soon
local function say(text, bad) msg, msgCol = text, bad and { 1, 0.6, 0.45 } or GREEN; soon() end
local function entryOf(id, suffix) for _, e in ipairs(S.List()) do if e.item == id and e.suffix == suffix then return e end end end
local function kept(row) local e = entryOf(row.id, row.suffix); return e and e.wear and e or nil end
local function twoHander(link) return link and select(9, I.ItemInfo(link)) == "INVTYPE_2HWEAPON" end
-- what can't stay on beside a new one: { entry, ... }
local function against(slot, id, suffix)
  local same, out = {}, {}
  for _, e in ipairs(S.List()) do
    if e.wear and not (e.item == id and e.suffix == suffix) then
      if e.wear == slot then same[#same + 1] = e
      elseif slot == "twohand" and (e.wear == "onehand" or e.wear == "offhand") or e.wear == "twohand" and (slot == "onehand" or slot == "offhand")
        or slot == "relic" and e.wear == "ranged" or slot == "ranged" and e.wear == "relic" then out[#out + 1] = e end
    end
  end
  for i = 1, #same - #(INVS[slot] or {}) + 1 do out[#out + 1] = same[i] end
  return out
end
-- off the character; off the list too when it is only there because of the plus (true then)
local function drop(e)
  e.wear = nil
  -- (one more of something bought before: no more of it)
  if e.again and not S.Done(e) and (e.got or 0) > 0 then e.want = e.got end
  e.again = nil
  if e.plus and (e.want or 1) <= 1 and not S.Done(e) then S.Remove(e) return true end
  e.plus = nil
  I:Fire("IN_SHOP_CHANGED")
end
local function wear(e, slot)
  local names = {}
  for _, o in ipairs(against(slot, e.item, e.suffix)) do names[#names + 1] = S.NameOf(o); if not drop(o) then names.stay = true end end
  e.wear = slot
  I:Fire("IN_SHOP_CHANGED")
  return names
end
-- a click on a row: on you, or off again
function U.Try(row) preview = not (preview and preview.k == row.k) and row or nil; msg = nil; soon() end
-- its plus / minus
function U.Pick(row)
  local e = kept(row)
  if preview and preview.k == row.k then preview = nil end
  if e then say((drop(e) and "Off your list: %s." or "Off your character, still on your shopping list: %s."):format(row.name)) return end
  e = entryOf(row.id, row.suffix)
  if not e then e = S.Add(row.id, 1, true, row.suffix, row.name); e.plus = true
  elseif S.Done(e) then e.want, e.again = (e.got or 0) + 1, true end          -- (one bought before: another one)
  local off = wear(e, row.slot)
  say(#off > 0 and ("On your list: %s, instead of %s."):format(row.name, table.concat(off, " and ") .. (off.stay and " (still on the list, not on you)" or "")) or ("On your list: %s."):format(row.name))
end
-- what you would wear -> { [inv] = { id, suffix, slot, k, name, entry } or false (nothing: the weapon in the other hand takes both) }: the
-- list's things, then the one you try on
local function outfit(q)
  local fit, GG = {}, q.GearGuide
  local function put(it)
    local invs = INVS[it.slot]
    if not invs then return end
    local at = invs[1]
    if #invs == 2 then
      -- (two rings: a free finger before one with a ring from the list, the weaker ring you wear first)
      local best
      for _, inv in ipairs(invs) do
        local ok, sc = pcall(q.Gear.WornScore, inv, GG.Role())
        sc = GG.WornAt(inv) and (ok and tonumber(sc) or 0) or -1
        if fit[inv] then sc = sc + 1e6 end
        if not best or sc < best then best, at = sc, inv end
      end
    end
    fit[at] = it
    if it.slot == "twohand" then fit[17] = false
    elseif at == 17 then
      local main = fit[16]
      if main and main.slot == "twohand" or main == nil and twoHander((select(2, GG.WornAt(16)))) then fit[16] = false end
    elseif at == 16 and fit[17] == false then fit[17] = nil end
  end
  for _, e in ipairs(S.List()) do
    if e.wear then
      local ok, worn = pcall(q.GearLevel.IsWorn, e.item, e.suffix)
      -- (bought and put on: it is what you wear now, and stays gone when you change it later)
      if S.Done(e) and ok and worn then e.wear = nil else put({ id = e.item, suffix = e.suffix, slot = e.wear, k = key(e.item, e.suffix), name = S.NameOf(e), entry = e }) end
    end
  end
  if preview and not kept(preview) then put({ id = preview.id, suffix = preview.suffix, slot = preview.slot, k = preview.k, name = preview.name }) end
  return fit
end
-- the stats of an item, in Questicus' keys; nil: the game hasn't loaded it
local statsOf = {}
local function itemStats(q, id, suffix)
  local k = key(id, suffix)
  if statsOf[k] then return statsOf[k] end
  local link = S.VersionLink(id, suffix)
  if not I.ItemInfo(link) then
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return nil
  end
  local out = {}
  for st, v in pairs(q.Gear.Inner.stats(link)) do out[st] = v end
  -- (a version whose enchantment the game leaves out: from Questicus' list)
  local GV = q.GearLevel
  local ok, e = pcall(GV.Item, id)
  if suffix and GV.With and ok and e and e.p then
    local base = q.Gear.Inner.stats(S.VersionLink(id))
    for st, v in pairs(GV.With({ base = {}, p = e.p }, suffix)) do if (out[st] or 0) <= (base[st] or 0) then out[st] = (base[st] or 0) + v end end
  end
  statsOf[k] = out
  return out
end
local WORN = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
local STAT = { STR = 1, AGI = 2, STA = 3, INT = 4, SPI = 5 }
-- what the game's own character page says; nil: a stat it doesn't have, or that nobody can read (what your gear gives is shown then)
local function real(q, k)
  local function sum(f, ...) if f then local a, b, c = f(...); return a + (b or 0) + (c or 0) end end
  local kind = q.GearWeights and q.GearWeights.Kind and q.GearWeights.Kind(q.player.class, q.GearGuide.Role())
  local ok, v = pcall(function()
    if STAT[k] then return UnitStat and (select(2, UnitStat("player", STAT[k])))
    elseif k == "ARMOR" then return UnitArmor and (select(2, UnitArmor("player")))
    elseif k == "AP" then return sum(UnitAttackPower, "player")
    elseif k == "RAP" then return sum(UnitRangedAttackPower, "player")
    elseif k == "CRIT" then
      if kind == "caster" or kind == "heal" then return GetSpellCritChance and GetSpellCritChance(2) end
      return kind == "ranged" and GetRangedCritChance and GetRangedCritChance() or GetCritChance and GetCritChance()
    elseif k == "DODGE" then return GetDodgeChance and GetDodgeChance()
    elseif k == "PARRY" then return GetParryChance and GetParryChance()
    elseif k == "BLOCKPCT" then return GetBlockChance and GetBlockChance() end
  end)
  if ok and type(v) == "number" and not I.Secret(v) then return v end
end
local SHORT = { RAP = "Ranged power", DPS = "Weapon", RDPS = "Ranged", ODPS = "Off hand", SPEN = "Spell pen." }
-- your stats now and with the outfit -> { { k, now, new, d }, ... }, still loading
local function compare(q, fit)
  local G, GS = q.Gear, q.GearSets
  local loading = false
  local function sum(with)
    local t, sets = {}, {}
    for _, inv in ipairs(WORN) do
      local it = with and fit[inv]
      local st, id
      if it then st, id = itemStats(q, it.id, it.suffix), it.id
      elseif not with or it == nil then
        id = q.GearGuide.WornAt(inv)
        local e = id and G.Inner.wornIn(inv)
        st = e and e.st
      end
      if id and not st then loading = true end
      for k, v in pairs(st or {}) do
        if k == "DPS" then k = inv == 17 and "ODPS" or inv == 18 and "RDPS" or "DPS" end
        if type(v) == "number" then t[k] = (t[k] or 0) + v end
      end
      local sid = id and GS and GS.Of and GS.Of(id)
      if sid then sets[sid] = (sets[sid] or 0) + 1 end
    end
    for sid, n in pairs(sets) do
      for _, b in ipairs(GS.SETS and GS.SETS[sid] and GS.SETS[sid][4] or {}) do if b[1] <= n and not b[3] then for k, v in pairs(b[2]) do t[k] = (t[k] or 0) + v end end end
    end
    return t
  end
  local a, b = sum(false), sum(true)
  local rows, done = {}, {}
  local function row(k)
    if done[k] then return end
    done[k] = true
    local now, d = a[k] or 0, (b[k] or 0) - (a[k] or 0)
    local v = (now ~= 0 or d ~= 0 or STAT[k] or k == "ARMOR") and real(q, k)
    if v then now = v end
    if math.abs(d) < 0.005 then d = 0 end
    if now ~= 0 or d ~= 0 then rows[#rows + 1] = { k = k, now = now, new = now + d, d = d, gear = not v } end
  end
  for _, k in ipairs(G.STAT_ORDER) do row(k) end
  local rest = {}
  for k in pairs(G.STAT_NAMES) do if not done[k] and (a[k] or b[k]) then rest[#rest + 1] = k end end
  table.sort(rest)
  for _, k in ipairs(rest) do row(k) end
  return rows, loading
end
function U.Compare() local q = ready(); if q then return compare(q, outfit(q)) end end
function U.Outfit() local q = ready(); return q and outfit(q) or {} end

-- ------------------------------------------------------------------ buying: look, ask, buy
local box                          -- { step = "look" / "ask" / "buy" / "say", row, offer, text }
local function close() if O.Busy() then O.Cancel() end box = nil; soon() end
local function start(row)
  if box or O.Buying() or not row then return end
  local b = { step = "look", row = row }
  box = b
  O.Find(row.id, row.suffix, row.name, function(offer, why)
    if box ~= b then return end
    if not offer then
      if why == "gone" then found(row.k, false); dirty = true end
      b.step, b.text = "say", why == "gone" and "Nobody sells it any more." or why == "versions" and "It comes in several versions. Pick the one you want on the Buy tab."
        or "The auction house didn't answer. Try again in a moment."
    else
      if offer.price ~= row.price then found(row.k, offer.price); dirty = true end
      b.offer, b.step = offer, "ask"
      local gold = GetMoney and GetMoney() or 0
      if gold < offer.price then b.step, b.text = "say", ("It costs %s now - you need %s more."):format(coin(offer.price), coin(offer.price - gold)) end
    end
    soon()
  end)
  soon()
end
U.Start = start
-- (the click on Yes: the game lets nothing be bought without one)
local function yes()
  local b = box
  if not (b and b.step == "ask") then return end
  b.step = "buy"
  O.Buy(b.offer, function(ok, why)
    if ok then
      local q = Q()
      mine()[b.row.k] = { slot = b.row.slot, score = b.row.score, role = q and q.GearGuide and q.GearGuide.Role(), t = time and time() or 0 }
      live[b.row.k] = nil
      if preview and preview.k == b.row.k then preview = nil end
      spent = spent + b.offer.price
      dirty = true
      -- (it may come late, with the question for the same thing open again: never bought twice)
      if box and (box == b or box.row.k == b.row.k and box.step ~= "buy") then O.Cancel(); box = nil end
      say(("Bought: %s for %s. It is in your mailbox."):format(b.row.name, coin(b.offer.price)))
      I:Print(msg)
    elseif box == b then
      b.step = "say"
      b.text = why == "refused" and "The auction house refused: it was probably just sold. Your gold is still there; if it goes down, look in your mailbox."
        or "No confirmation from the auction house. Look in your mailbox before you buy it again."
    end
    -- (not known whether it went through: not offered again till the next scan)
    if not ok and why ~= "refused" then found(b.row.k, false); dirty = true end
    soon()
  end)
  soon()
end
U.Yes, U.Close = yes, close

-- ------------------------------------------------------------------ drawing
local function slotPick(inv) sel = sel ~= inv and inv or nil; if win and win.side then win.side.scroll:SetVerticalScroll(0) end soon() end
local function drawSlot(q, c, e, x, y, w, h, rev)
  local GG, K = q.GearGuide, q.T.Kit
  local inv = e[2]
  local id, link = GG.WornAt(inv)
  local on, up, it = sel == inv, data.by[inv], win.fit[inv]
  if it then id, link = it.id, S.VersionLink(it.id, it.suffix) elseif it == false then id, link = nil, nil end
  local nm, icon, col = e[1], "Interface\\Icons\\" .. ICON[inv], "dim"
  if id then local there; nm, icon, col, there = K.ItemLook(id); if not there then data.loading = true end end
  if it then nm = it.name end
  local mail = it and it.entry and S.Done(it.entry)
  local tip
  if it then
    tip = { mail and "Bought: it is in your mailbox." or it.entry and "On your list, not bought yet." or "You are trying it on.",
      it.entry and not mail and "Right-click: take it off the list" or "Right-click: take it off" }
  elseif not id then tip = { e[1], it == false and "The weapon in the other hand takes both hands" or "Nothing worn there yet" } end
  local s = h - 7
  c:Card(x, y, w, h, { flat = not on, sel = on, item = id, link = link, fn = function() slotPick(inv) end, tip = tip,
    right = it and function() if it.entry then drop(it.entry) else preview = nil end soon() end or nil })
  c:Icon(rev and x + w - s - 4 or x + 4, y + 3, s, icon, id and col or true, not id and { grey = true, alpha = 0.35 } or nil)
  local tx, tw = rev and x + w - s - 12 or x + s + 12, w - s - 18
  c:Text(tx, y + floor(h / 2) - 14, tw, nm, 12, col, { right = rev })
  local sub, k = id and e[1] or "nothing worn", "dim"
  local wait = 0
  for _, sl in ipairs(SLOTS[inv]) do wait = wait + #waiting(sl, GG.Role()) end
  if it then sub, k = mail and "bought, in the mail" or it.entry and "on your list" or "trying it on", "accent"
  elseif it == false then sub = "off: both hands full"
  elseif up then sub, k = plus(q, up.gain) .. " for " .. short(up.price, true), GREEN
  elseif wait > 0 and (inv ~= 12 and inv ~= 14 or wait > 1) then sub, k = "bought, in the mail", GREEN end
  c:Text(tx, y + floor(h / 2) + 1, tw, sub, 12, k, { right = rev })
end
-- a row: a click tries it on, + keeps it on and puts it on the list, Buy buys; returns its height
local function drawOffer(q, c, x, x0, y, w)
  local _, icon, col = q.T.Kit.ItemLook(x.id)
  local stats = sel and x.stats
  local h = 48 + (stats and 14 or 0)
  local on, tried = kept(x), preview and preview.k == x.k
  c:Card(x0 + 5, y, w - 10, h, { flat = not tried and not on, sel = tried, line = on and "accent" or nil, item = x.id, link = x.suffix and S.VersionLink(x.id, x.suffix) or nil,
    fn = function() U.Try(x) end, tip = { ("%s against what you wear"):format(plus(q, x.gain)), on and "On your list: you have it on" or tried and "Click: take it off again" or "Click: try it on" } })
  c:Icon(x0 + 11, y + 7, 34, icon, col)
  c:Text(x0 + 52, y + 5, w - 64, x.name, 12, col)
  if stats then c:Text(x0 + 52, y + 45, w - 64, stats, 11, "dim") end
  local lv = q.player.level or 1
  local bw = 88
  c:Button(x0 + w - 10, y + 21, bw, 22, "Buy " .. short(x.price), function() start(x) end, { right = true, dim = x.need > lv,
    tip = { "Buy it (it asks first)", coin(x.price), x.need > lv and ("For level %d"):format(x.need) or false } })
  c:Button(x0 + w - 13 - bw, y + 21, 24, 22, on and "-" or "+", function() U.Pick(x) end, { right = true, sel = on and true or nil,
    tip = on and "Take it off the list" or "Put it on the list and keep it on" })
  c:Text(x0 + 52, y + 25, w - 64 - bw - 32, plus(q, x.gain) .. " |cffa6a6a6" .. (NAME[INVS[x.slot][1]] or "") .. "|r", 12, GREEN)
  return h + 2
end
local function field(q, c, x, y, label, k, tip)
  local B = q.GearBudget
  local fs = c:Text(x, y + 5, 0, label, 12, "dim")
  local tw = fs:GetStringWidth()
  tw = floor((type(tw) == "number" and not I.Secret(tw) and tw or 70) + 0.5)
  c:Input(x + tw + 6, y, 52, 22, B.Text(tonumber(q.char[k])), function(t)
    local v = B.Parse(t)
    if v == false then say("Type an amount like 5g, 2g 50s or 80s. Empty: no limit.", true) else B.Set(k, v) end
    dirty = true; soon()
  end, { hint = "none", tip = { label, tip, "Type an amount like 5g, 2g 50s or 80s. Empty: no limit." } })
  return x + tw + 6 + 52 + 10
end
local function drawPanel(q, c, x, y, w, least)
  local GV, GG, B = q.GearLevel, q.GearGuide, q.GearBudget
  local yy = y + 11
  local list, note, other = data.rows, notYet(q), nil
  if sel then
    c:Text(x + 12, yy, w - 110, "Best for: " .. NAME[sel], 13, "accent")
    c:Button(x + w - 8, y + 6, 0, 22, "All upgrades", function() slotPick(sel) end, { right = true, dim = true })
    yy = yy + 24
    local id = GG.WornAt(sel)
    if id then
      local nm, _, col = q.T.Kit.ItemLook(id)
      local ok, sc = pcall(q.Gear.WornScore, sel, GG.Role())
      c:Text(x + 12, yy, w - 84, "You wear: " .. nm, 12, col)
      c:Text(x + w - 10, yy, 70, ok and type(sc) == "number" and q.Gear.Num(sc) or "...", 12, "text", { right = true })
    else c:Text(x + 12, yy, w - 24, "Nothing worn there yet", 12, "dim") end
    yy = yy + 22
    local lo, hi = 60, 60
    if GV.On() then
      lo, hi = GV.Range()
      local bx = x + 12
      c:Text(bx, yy + 4, 0, "Levels", 12, "dim"); bx = bx + 48
      for i, wh in ipairs({ "lo", "hi" }) do
        local function b(t, by) c:Button(bx, yy, 20, 20, t, function() GV.Shift(wh, by * (IsShiftKeyDown and IsShiftKeyDown() and 5 or 1)); soon() end, { tip = "Shift: 5 levels at a time" }); bx = bx + 20 end
        b("-", -1); c:Text(bx, yy + 4, 26, tostring(i == 1 and lo or hi), 12, "text", { center = true }); bx = bx + 26; b("+", 1)
        if i == 1 then c:Text(bx, yy + 4, 16, "-", 12, "dim", { center = true }); bx = bx + 16 end
      end
      yy = yy + 26
    end
    list, other = {}, {}
    for _, s in ipairs(SLOTS[sel]) do
      local l, ld, o = offers(q, s, lo, hi)
      if ld then data.loading = true end
      for _, r in ipairs(l) do list[#list + 1] = r end
      for _, n in ipairs(o) do other[#other + 1] = n end
    end
    if B.Sorting() == "cheap" then table.sort(list, function(a, b) if a.price ~= b.price then return a.price < b.price end return a.k < b.k end)
    else table.sort(list, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.k < b.k end) end
  else
    c:Text(x + 12, yy, w - 90, "Upgrades up for sale", 13, "accent")
    c:Text(x + w - 12, yy, 70, not note and tostring(#list) or "", 13, "text", { right = true })
    yy = yy + 21
    local at = q.ProfGuide.LastScan()
    local _, h = c:Text(x + 12, yy, w - 24, (at and ("Prices as of %s. "):format(q.ProfGuide.When(at)) or "") .. "Click a slot for all that is up for it.", 11, "dim", { wrap = true })
    yy = yy + h + 8
  end
  local bx = field(q, c, x + 12, yy, "Per item", "gearMax", "Things that cost more aren't suggested.")
  field(q, c, bx, yy, "Budget", "gearBudget", "The suggested things together cost no more than this.")
  yy = yy + 28
  c:Button(x + 12, yy, 0, 20, B.Sorting() == "cheap" and "Sort: cheapest first" or "Sort: best first", function() B.Turn(); dirty = true; soon() end, { sel = B.Sorting() == "cheap" })
  yy = yy + 26
  -- (the big button: what you try on, else the first thing on your list, else the best one)
  local lead = not note and list[1] or nil
  if not note then
    for i = #S.List(), 1, -1 do
      local e = S.List()[i]
      local row = e.wear and not S.Done(e) and seen[key(e.item, e.suffix)]
      if row and live[row.k] ~= false then lead = row end
    end
    if preview and seen[preview.k] and live[preview.k] ~= false then lead = seen[preview.k] end
  end
  win.lead = lead
  if note or #list == 0 then
    local _, h = c:Text(x + 12, yy, w - 24, note or data.loading and "Loading items..." or sel and "Nothing better is up for sale for this slot." or "Nothing better than what you wear is up for sale right now.", 12, "dim", { wrap = true })
    yy = yy + h + 8
  else
    for i = 1, min(#list, 20) do yy = yy + drawOffer(q, c, list[i], x, yy, w) end
  end
  if not note and not sel and #list > 0 then
    c:Text(x + 12, yy + 6, w - 24, "Together: " .. coin(data.sum), 12, "gold"); yy = yy + 24
  end
  if not note and not sel and data.over > 0 then
    local _, h = c:Text(x + 12, yy, w - 24, ("%d more would go over your budget."):format(data.over), 11, "dim", { wrap = true }); yy = yy + h + 6
  end
  if not note and other and #other > 0 then
    for i = 4, #other do other[i] = nil end
    local _, h = c:Text(x + 12, yy + 4, w - 24, "Also up, but no upgrade for your spec: " .. table.concat(other, ", ") .. ".", 11, "dim", { wrap = true }); yy = yy + h + 10
  end
  local h = max(least, yy - y + 6)
  c:Card(x, y, w, h, { under = true })
  return h
end
local function drawModel(q, c, x, y, w, h)
  local m = win.model
  if not m then
    m = CreateFrame("DressUpModel", nil, c.body)
    m:EnableMouse(false)
    win.model = m
    m:SetScript("OnShow", function(s) s.key = nil end)
  end
  win.drawn = true
  c:Card(x, y, w, h, { fill = "bg" })
  m:SetFrameLevel(c.lv + 5)
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", c.body, "TOPLEFT", x + 2, -y - 2)
  m:SetSize(w - 4, h - 4)
  if not m:IsShown() then m:Show() end
  -- (you, with what is on the list and what you try on)
  local gear, k = {}, {}
  for inv = 1, 19 do local ok, id = pcall(GetInventoryItemID or function() end, "player", inv); gear[inv] = ok and not I.Secret(id) and tostring(id) or "" end
  gear = table.concat(gear, "/")
  for _, inv in ipairs(WORN) do local it = win.fit[inv]; k[#k + 1] = it and it.k .. (I.ItemInfo(S.VersionLink(it.id, it.suffix)) and "" or "?") or it == false and "-" or "" end
  k = table.concat(k, "/")
  if k:find("?", 1, true) then data.loading = true end
  if m.key == k and m.gear == gear then return end
  -- (back to what you wear, then the rest over it: without loading the model again where the game can)
  if m.gear ~= gear or not m.key or not (m.Dress and pcall(m.Dress, m)) then pcall(m.SetUnit, m, "player") end
  m.key, m.gear = k, gear
  if not m.TryOn then return end
  for _, inv in ipairs(WORN) do
    local it = win.fit[inv]
    if it then
      local link = S.VersionLink(it.id, it.suffix)
      -- (a weapon for the off hand has to be told so)
      local loc = inv == 17 and select(9, I.ItemInfo(link))
      if loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND" then pcall(m.TryOn, m, link, "SECONDARYHANDSLOT") else pcall(m.TryOn, m, link) end
    elseif it == false and m.UndressSlot then pcall(m.UndressSlot, m, inv) end
  end
end
-- your stats, always in sight under you: how they are, and what the outfit makes of them
local ROOM = 12
local function drawStats(q, c, w, h)
  local n, tried = 0, nil
  for _, inv in ipairs(WORN) do local it = win.fit[inv]; if it and it.entry then n = n + 1 elseif it then tried = it end end
  local head = n > 0 and ("with %d %s from your list"):format(n, n == 1 and "thing" or "things") or nil
  if tried then head = (head and head .. " and " or "with ") .. tried.name end
  local rows, loading = compare(q, win.fit)
  if loading then data.loading = true end
  -- (all of them in the tooltip; twelve have room: the ones that change first, in their usual order)
  local G = q.Gear
  local function text(r, full)
    return "|cffa6a6a6" .. tostring(not full and SHORT[r.k] or q.L[G.STAT_NAMES[r.k] or r.k]) .. (full and r.gear and " (gear)" or "") .. "|r |cffffffff" .. G.StatText(r.k, r.new) .. "|r"
      .. (r.d ~= 0 and (r.d > 0 and " |cff40ff59" or " |cffff6152") .. G.StatText(r.k, r.d, true) .. "|r" or "")
  end
  local tip, change = { "Your stats " .. (head or "as you are now") }, 0
  for _, r in ipairs(rows) do tip[#tip + 1] = text(r, true); if r.d ~= 0 then change = change + 1 end end
  tip[#tip + 1] = "(gear): what your items give. The change counts what the items and sets say; what your class makes of it (health from Stamina, attack power from Strength) comes on top."
  c:Card(0, 0, w, h - 17, { tip = tip })
  c:Text(10, 7, w - 20, "Your stats " .. (head and "|cffffffff" .. head .. "|r" or "|cffa6a6a6as you are now|r") .. (loading and "  |cffa6a6a6(loading)|r" or ""), 12, "accent")
  local plain, i = max(0, ROOM - change), 0
  local cw = floor((w - 20) / 3)
  for _, r in ipairs(rows) do
    if i < ROOM and (r.d ~= 0 or plain > 0) then
      if r.d == 0 then plain = plain - 1 end
      c:Text(10 + (i % 3) * cw, 24 + floor(i / 3) * 14, cw - 6, text(r), 11, "text")
      i = i + 1
    end
  end
  c:Text(0, h - 13, w, msg or "Click a thing: try it on. + : keep it on, onto your list. Only Buy buys, and it asks first.", 11, msg and msgCol or "dim")
end
local function drawPick(q, c, w)
  local G, GG = q.Gear, q.GearGuide
  local _, h = c:Text(0, 0, w, "Which spec do you play? The upgrades are worked out for it.", 13, "dim", { wrap = true })
  local y = h + 12
  for _, k in ipairs(G.ROLES[q.player.class] or {}) do
    local on = q.prefs.role == k
    c:Card(0, y, w, 40, { sel = on, fn = function() GG.role = nil; G.PickSpec(k); GG.Stale(); win.picking = nil; dirty = true; soon() end })
    c:Text(14, y + 13, w - 160, q.L[G.RoleName(k)], 14, "gold")
    if on then c:Text(w - 14, y + 14, 120, "your spec", 12, "good", { right = true }) end
    y = y + 46
  end
  return y
end
local function drawPage(q, c, w)
  local SH, colW = 37, 166
  local midX, midW = colW + 4, w - 2 * (colW + 4)
  for i, e in ipairs(LEFT) do drawSlot(q, c, e, 0, (i - 1) * SH, colW, SH - 1, false) end
  for i, e in ipairs(RIGHT) do drawSlot(q, c, e, midX + midW + 4, (i - 1) * SH, colW, SH - 1, true) end
  drawModel(q, c, midX, 0, midW, 9 * SH - 1)
  local h = 9 * SH + 5
  if q.GearLevel.On() and q.Hub and q.Hub.Gauge then
    local ok, gh = pcall(q.Hub.Gauge, c, 0, h, w)
    if ok and type(gh) == "number" then h = h + gh end
  end
  return h + 4
end
-- "are you sure?" over the page
local function drawAsk(q)
  local c, b = win.askC, box
  win.ask:SetShown(b ~= nil)
  if not b then return end
  local w, x = 340, b.row
  local _, icon, col = q.T.Kit.ItemLook(x.id)
  c:Begin()
  c:Icon(16, 16, 40, icon, col)
  c:Text(68, 16, w - 84, x.base, 14, col)
  -- (what the offer's own link says it is)
  local real = b.offer and b.offer.link and I.ItemInfo(b.offer.link)
  local second = type(real) == "string" and not I.Secret(real) and real ~= x.base and (real:find(x.base, 1, true) == 1 and real:sub(#x.base + 2) or real) or x.of
  c:Text(68, 36, w - 84, second or NAME[INVS[x.slot][1]], 13, second and col or "dim")
  local y = 68
  if x.stats then local _, h = c:Text(16, y, w - 32, x.stats, 12, GREEN, { wrap = true }); y = y + h + 8 end
  if b.step == "ask" then
    c:Text(16, y, w - 32, "Are you sure? Buy it for " .. coin(b.offer.price) .. "?", 14, "gold"); y = y + 24
    if b.offer.price > x.price then c:Text(16, y, w - 32, ("The cheapest one costs more now: it was %s."):format(coin(x.price)), 12, { 1, 0.6, 0.45 }); y = y + 20
    elseif b.offer.price < x.price then c:Text(16, y, w - 32, ("Cheaper than before: it was %s."):format(coin(x.price)), 12, "good"); y = y + 20 end
    c:Text(16, y, w - 32, "You keep " .. coin((GetMoney and GetMoney() or 0) - b.offer.price) .. ".", 12, "dim"); y = y + 26
    c:Button(16, y, 150, 28, "Yes, buy it", yes, { sel = true })
    c:Button(174, y, 150, 28, "No", close, { dim = true })
  elseif b.step == "say" then
    local _, h = c:Text(16, y, w - 32, b.text or "", 13, "text", { wrap = true }); y = y + h + 14
    c:Button(16, y, 308, 28, "OK", close)
  else
    c:Text(16, y, w - 32, b.step == "buy" and "Buying it..." or "Looking for the cheapest one...", 13, "text"); y = y + 28
    if b.step == "look" then c:Button(16, y, 308, 28, "Cancel", close, { dim = true }) end
  end
  y = y + 44
  c:Card(0, 0, w, y, { under = true, line = "accent" })
  c:Finish(y)
  win.askHost:SetSize(w, y)
end
local function note(text)
  win.plain:SetText(text or "")
  win.plain:SetShown(text ~= nil)
  for _, k in ipairs({ "headF", "pageF", "sideF", "statF", "footF" }) do if win[k] then win[k]:SetShown(text == nil) end end
  if text and win.ask then win.ask:Hide() end
end
local function boards(q)
  if win.page then return end
  local Kit = q.T.Kit
  local W = win:GetWidth() or 788
  win.headF = CreateFrame("Frame", nil, win); win.headF:SetPoint("TOPLEFT", 60, 32); win.headF:SetSize(W - 72, 28)
  win.head = Kit.New(win.headF, W - 72); win.head.scroll:SetAllPoints()
  -- on the left you (it scrolls) with your stats under it (they stay), on the right what's for sale (it scrolls by itself) with the button
  local R, H = 266, win:GetHeight() or 446
  local L = W - R - 36
  win.statH = 98
  local function board(name, w, h, ...)
    local f = CreateFrame("Frame", nil, win); f:SetPoint(...); f:SetSize(w, h)
    local c = Kit.New(f, w); c.scroll:SetAllPoints()
    win[name .. "F"], win[name] = f, c
  end
  board("page", L, H - 18 - win.statH, "TOPLEFT", 10, -8)
  board("stat", L, win.statH, "BOTTOMLEFT", 10, 4)
  board("side", R, H - 46, "TOPRIGHT", -12, -8)
  board("foot", R, 28, "BOTTOMRIGHT", -12, 5)
  win.ask = CreateFrame("Frame", nil, win); win.ask:SetAllPoints(); win.ask:SetFrameLevel((win:GetFrameLevel() or 1) + 60)
  win.ask:EnableMouse(true); win.ask:EnableMouseWheel(true); win.ask:SetScript("OnMouseWheel", function() end)
  local d = win.ask:CreateTexture(nil, "BACKGROUND"); d:SetAllPoints(); d:SetColorTexture(0, 0, 0, 0.7)
  win.askHost = CreateFrame("Frame", nil, win.ask); win.askHost:SetPoint("CENTER", 0, 20); win.askHost:SetSize(340, 160)
  win.askC = Kit.New(win.askHost, 340); win.askC.scroll:SetAllPoints()
  win.ask:Hide()
end
function paint()
  if not U.IsShown() then return end
  local q = ready()
  if not q then
    note(Q() and "Questicus is still loading, or too old for this tab. Update Questicus if this stays."
      or "This tab shows the gear upgrades that are up for sale, worked out by Questicus. Install Questicus (free, on CurseForge) to use it.")
    return
  end
  note(nil)
  boards(q)
  local T = q.T
  local bg = T.c.bg
  win.bg:SetColorTexture(bg[1], bg[2], bg[3], 1)
  local GG = q.GearGuide
  GG.Hold(true)
  local ok, err = lend(q, function()
    local picked = q.Gear.SpecPicked()
    local s = state(q)
    if picked and (dirty or s ~= mark) and not (box and mark) then
      if s:match("^[^/]*/[^/]*") ~= (mark or ""):match("^[^/]*/[^/]*") then
        -- (a new scan knows better - than what was looked up before it was asked for)
        seen = {}
        for k in pairs(live) do if not I.Prices.listAt or (liveAt[k] or 0) < I.Prices.listAt then live[k] = nil end end
      end
      dirty, mark = false, s
      data = gather(q)
      win.tries = data.loading and (win.tries or 0) + 1 or 0
      if data.loading and win.tries < 15 then I.After(1, function() dirty = true; soon() end) end
    end
    local h, w = win.head, win.head.w
    h:Begin()
    h:Text(0, 4, w - 330, picked and ("%s gear"):format(q.L[q.Gear.RoleName(GG.Role())]) or "Your character", 16, "accent")
    h:Tabs(w, 2, { { "Look again", function()
        local _, why = I.Prices.Scan(false)
        if why == "recent" then say("Prices are less than 15 minutes old. Buy always looks up the real price first.") elseif I.Prices.Scanning() then say(READING) else say("The auction house can't be read right now.", true) end
      end, false, "Reads the whole auction house again (the game allows it every 15 minutes)." },
      { "Shopping list", function() S.Toggle() end }, { "Change spec", function() win.picking = not win.picking or nil; soon() end, win.picking } })
    h:Finish(28)
    win.lead = nil
    win.drawn = false
    win.fit = outfit(q)
    win.page:Begin(); win.side:Begin(); win.stat:Begin()
    if win.picking or not picked then win.page:Finish(drawPick(q, win.page, win.page.w)); win.side:Finish(1); win.stat:Finish(1)
    else
      win.side:Finish(drawPanel(q, win.side, 0, 0, win.side.w, (win.sideF:GetHeight() or 400) - 2))
      win.page:Finish(drawPage(q, win.page, win.page.w))
      drawStats(q, win.stat, win.stat.w, win.statH)
      win.stat:Finish(win.statH)
    end
    if win.model and not win.drawn then win.model:Hide() end
    -- (something still on its way from the game: looked at again)
    win.late = data.loading and (win.late or 0) + 1 or 0
    if data.loading and win.late < 15 then I.Throttle("upgradesLate", 1, function() data.loading = false; dirty = true; soon() end) end
    local f = win.foot
    f:Begin()
    local x = win.lead
    if x then f:Button(f.w, 0, f.w, 28, ("Buy %s, %s"):format(x.name, short(x.price)), function() start(x) end, { right = true, sel = true, tip = { x.name, coin(x.price) } }) end
    f:Finish(28)
    drawAsk(q)
  end)
  GG.Hold(false)
  if not ok then
    I:Debug("upgrades: " .. tostring(err)); U.err = err
    note("Something went wrong while drawing this tab. /reload and try again - and tell us with /bug if it stays.")
  end
end
U.Paint = function() paint() end
function soon() if U.IsShown() then I.Throttle("upgrades", 0.03, function() paint() end) end end
function U.IsShown() return win and win:IsVisible() and true or false end
function U.Data() return data, box, win end
function U.Select(inv) sel = inv; soon() end

-- ------------------------------------------------------------------ the tab
-- (the game's own tabs aren't touched: every other display goes away with SetDisplayMode({}), and ours when one of theirs is picked.
-- Auctionator brings a small library for that, LibAHTab: with it ours stands beside its tabs)
local function deselect(b) if b and PanelTemplates_DeselectTab then pcall(PanelTemplates_DeselectTab, b) end end
local function build(ah)
  win = CreateFrame("Frame", "EyeKneedUpgrades", ah)
  win:SetPoint("TOPLEFT", ah, "TOPLEFT", 6, -62)
  win:SetPoint("BOTTOMRIGHT", ah, "BOTTOMRIGHT", -6, 30)
  local w, h = ah:GetWidth(), ah:GetHeight()
  if type(w) == "number" and not I.Secret(w) and w > 400 then win:SetSize(w - 12, h - 92) else win:SetSize(788, 446) end
  win:EnableMouse(true)
  win.bg = win:CreateTexture(nil, "BACKGROUND")
  win.bg:SetAllPoints()
  win.bg:SetColorTexture(0.07, 0.07, 0.06, 1)
  win.plain = I.T.Text(win, 13, I.T.c.text)
  win.plain:SetPoint("CENTER")
  win.plain:SetWidth(460)
  win.plain:SetWordWrap(true)
  win.plain:Hide()
  win:SetScript("OnShow", function() S.AH.want = nil; S.AH.moving = (S.AH.moving or 0) + 1; dirty, msg = true, nil; if I.Prices.Scanning() then say(READING) end paint() end)
  win:SetScript("OnHide", function() preview = nil; if box then close() end if GameTooltip then GameTooltip:Hide() end end)
  local acc = 0
  win:SetScript("OnUpdate", function(_, el)
    acc = acc + el
    if acc < 0.5 then return end
    acc = 0
    local q = ready()
    if q and not box and q.Gear.SpecPicked() then local ok, s = pcall(state, q); if ok and s ~= mark then soon() end end
  end)
  win:Hide()
  local lib = LibStub and LibStub("LibAHTab-1-0", true)
  if lib and lib.CreateTab and pcall(lib.CreateTab, lib, "EyeKneedUpgrades", win, "Upgrades", "Upgrades") then
    U.Open = function() lib:SetSelected("EyeKneedUpgrades") end
    return
  end
  local tabs = ah.Tabs
  local last = type(tabs) == "table" and tabs[#tabs]
  if not last then return end
  local ok, b = pcall(CreateFrame, "Button", "EyeKneedUpgradesTab", ah, "AuctionHouseFrameDisplayModeTabTemplate")
  if not ok or not b then return end
  win.tab = b
  b:SetText("Upgrades")
  if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, b, 20, nil, 70) end
  b:SetPoint("TOPLEFT", last, "TOPRIGHT", 3, 0)
  deselect(b)
  hooksecurefunc(ah, "SetDisplayMode", function(_, mode) if type(mode) == "table" and #mode > 0 then win:Hide(); deselect(b) end end)
  U.Open = function()
    ah:SetDisplayMode({})
    ah.displayMode = nil
    for _, t in ipairs(tabs) do deselect(t) end
    if PanelTemplates_SelectTab then pcall(PanelTemplates_SelectTab, b) end
    if ah.SetTitle then ah:SetTitle("Upgrades") end
    win:Show()
  end
  b:SetScript("OnClick", function() U.Open() end)
end
I:On("AUCTION_HOUSE_SHOW", function()
  local ah = AuctionHouseFrame
  spent = 0
  local function make()
    ah = AuctionHouseFrame
    if ah and not win then local ok, err = pcall(build, ah); if not ok then I:Debug("upgrades tab: " .. tostring(err)); U.err = err end end
  end
  make()
  -- (the game loads its auction house window with this very event: it may not be there yet)
  if not ah then I.After(0.1, make) end
end)
I:On("AUCTION_HOUSE_CLOSED", function() box = nil; if win and win.ask then win.ask:Hide() end if win then win:Hide() end end)
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP" }) do I:On(e, function() if U.IsShown() then I.Throttle("upgradesBags", 1, function() dirty = true; soon() end) end end) end
I:On("IN_SHOP_CHANGED", function() soon() end)
I:On("IN_SCAN", function(on)
  if not U.IsShown() then return end
  if on then say(READING) elseif msg == READING then msg = nil end
  soon()
end)
-- (put on what you bought, wherever you are: it isn't tried on any more)
I:On("PLAYER_EQUIPMENT_CHANGED", function()
  local q = ready()
  if q and I.char then for _, e in ipairs(S.List()) do
    if e.wear and S.Done(e) then local ok, worn = pcall(q.GearLevel.IsWorn, e.item, e.suffix); if ok and worn then e.wear = nil end end
  end end
end)
I:On("GET_ITEM_INFO_RECEIVED", function() if U.IsShown() and data.loading then I.Throttle("upgradesItems", 0.7, function() dirty = true; soon() end) end end)

-- ------------------------------------------------------------------ Questicus puts an item on the shopping list: with its version
-- (its Buy hands over the item's number alone; the option it was clicked on knows the enchantment)
local hooked
local function hookGo()
  local q = Q()
  local GV = q and q.GearLevel
  if hooked or not (GV and GV.Go) then return end
  hooked = true
  local go = GV.Go
  GV.Go = function(x, ...)
    if type(x) ~= "table" or x.kind ~= "a" then return go(x, ...) end
    -- (an upgrade put on the list in Questicus is on your character in the Upgrades tab, too)
    local function keep(e) if e and x.slot and INVS[x.slot] then wear(e, x.slot) end end
    if not x.suffix then
      local what = go(x, ...)
      if what == "shop" then keep(entryOf(x.id, nil)) end
      return what
    end
    local before = {}
    for _, e in ipairs(S.List()) do if e.item == x.id then before[e] = e.want or 1 end end
    local what = go(x, ...)
    if what ~= "shop" then return what end
    -- (by the number alone it may have asked for more of another version, or added "any": as it was, and the very one instead)
    for i = #S.List(), 1, -1 do
      local e = S.List()[i]
      if e.item == x.id then if before[e] then e.want = before[e] else table.remove(S.List(), i) end end
    end
    local base = I.Catalog.ItemName(x.id)
    local name = GV.FullName and GV.FullName(x, base) or base
    local e, any
    for _, v in ipairs(S.List()) do if v.item == x.id then if v.suffix == x.suffix then e = v elseif not v.suffix and not S.Done(v) then any = v end end end
    if e then if S.Done(e) then e.want = (e.got or 0) + 1 end
    elseif any and (any.want or 1) - (any.got or 0) > 1 then
      -- (more than one of any kind wanted: this version is one of them)
      any.want = any.want - 1
      S.Add(x.id, 1, true, x.suffix, name)
    elseif any then any.suffix, any.name, any.want = x.suffix, name, (any.got or 0) + 1
    else S.Add(x.id, 1, true, x.suffix, name) end
    keep(entryOf(x.id, x.suffix))
    I:Fire("IN_SHOP_CHANGED")
    return what
  end
end
-- bought on the game's own page: it waits in the mail just the same
I:On("IN_AH_BOUGHT", function(_, item, link)
  local q = ready()
  if not q or not q.Gear.SpecPicked() then return end
  local GV, role = q.GearLevel, q.GearGuide.Role()
  local sid = GV.SuffixOf and GV.SuffixOf(link) or nil
  local k = key(item, sid)
  if mine()[k] then return end
  local hit
  for _, r in ipairs(data.rows) do if r.k == k then hit = r end end
  if not hit and GV.On() then
    local x = GV.Of(item)
    if x and x.suffix and sid then for _, o in ipairs((GV.Suffixes(x))) do if o.id == sid and x.gain + o.score - x.score > 0.05 then hit = { slot = GV.Item(item).slot, score = o.score } end end
    elseif x and not x.suffix and x.gain > 0.05 then hit = { slot = GV.Item(item).slot, score = x.score } end
  end
  if hit then mine()[k] = { slot = hit.slot, score = hit.score, role = role, t = time and time() or 0 }; dirty = true; soon() end
end)
I:On("PLAYER_LOGIN", function() I.After(1, hookGo) end)
I:On("AUCTION_HOUSE_SHOW", hookGo)
