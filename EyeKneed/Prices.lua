-- EyeKneed auction house prices (user 2026-12-08): "Auto scan the auction house and store the prices to be
-- displayed for item costs with last scan date in the tooltip, sort and send all auction house data to the
-- collector so the database can create an economic history for each specific rule set."
-- - When an auction house window opens (and the last full scan of that house is 15+ minutes old), the whole
--   house is read with C_AuctionHouse.ReplicateItems (the game's one-shot full listing) and worked through a
--   few thousand rows a frame. Browse results you search yourself are taken in too (their lowest price).
-- - Per house (realm + the house's side: Alliance / Horde / Neutral, + the realm's rules) per item: the lowest
--   and median price for one, how many are up, how many auctions - EyeKneedCollect.ah[house]; one sample a
--   day per item is kept for a history (EyeKneedCollect.ahDay, 30 days).
-- - Item tooltips: "Auction house: 1g 20s each (34 up)" + when it was scanned.
-- - Each finished scan is handed to ForeverDB's collector (DBCollector:Auction(house, snapshot)) when that
--   function exists (ForeverDB_Collector 2026.12.08+, which also scans by itself for people without EyeKneed).
local I = EyeKneed
local D = I.Data
local P = {}
I.Prices = P

local COOLDOWN = 15 * 60
local PER_FRAME = 2500

local function now() return time and time() or 0 end
local function store()
  EyeKneedCollect.ah = EyeKneedCollect.ah or {}
  EyeKneedCollect.ahDay = EyeKneedCollect.ahDay or {}
  return EyeKneedCollect.ah, EyeKneedCollect.ahDay
end

-- ------------------------------------------------------------------ which house, which rules
-- (everything the game says about the realm's rules is kept with each scan, so the database can tell
-- rule sets apart: realm, region, hardcore / season / game mode where the client has them)
function P.Rules()
  local r = {}
  local function try(k, f, ...)
    if type(f) ~= "function" then return end
    local ok, v = pcall(f, ...)
    if ok and v ~= nil and not I.Secret(v) and type(v) ~= "table" then r[k] = v end
  end
  try("realm", GetRealmName)
  try("region", GetCurrentRegion)
  if C_GameRules then
    try("hardcore", C_GameRules.IsHardcoreActive)
    try("mode", C_GameRules.GetActiveGameMode)
    try("selfFound", C_GameRules.IsSelfFoundAllowed)
  end
  if C_Seasons then try("season", C_Seasons.GetActiveSeason) end
  try("build", function() return (select(1, GetBuildInfo())) end)
  return r
end
-- the side of the house you're at: the auctioneer's (ForeverDB nfac "AH" = neutral), else your own
local function sideOf(npc)
  local f = npc and D.db and D.db.nfac and D.db.nfac[npc]
  if type(f) == "string" and f:find("A", 1, true) and f:find("H", 1, true) then return "Neutral" end
  local mine = UnitFactionGroup and UnitFactionGroup("player")
  return (type(mine) == "string" and not I.Secret(mine)) and mine or "?"
end
P.current = nil            -- { key, realm, side, rules }
local function houseKey(rules, side)
  local bits = { rules.realm or "?", side }
  if rules.hardcore then bits[#bits + 1] = "hc" end
  if rules.season then bits[#bits + 1] = "s" .. tostring(rules.season) end
  if rules.mode then bits[#bits + 1] = "m" .. tostring(rules.mode) end
  return table.concat(bits, "|")
end

-- ------------------------------------------------------------------ reading
local scan                 -- { i, n, items = { [id] = { prices... } }, started }
local function add(items, id, unit, qty)
  if not (id and unit and unit > 0) then return end
  local e = items[id]
  if not e then e = { p = {}, qty = 0, n = 0 }; items[id] = e end
  e.p[#e.p + 1] = unit
  e.qty = e.qty + (qty or 1)
  e.n = e.n + 1
end
local function summary(e)
  table.sort(e.p)
  local n = #e.p
  local med = n % 2 == 1 and e.p[(n + 1) / 2] or math.floor((e.p[n / 2] + e.p[n / 2 + 1]) / 2)
  return { min = e.p[1], med = med, qty = e.qty, n = e.n }
end
-- keep a finished reading: the house's prices now, one sample a day for the history, to the collector
local function keep(house, items, full)
  local ah, day = store()
  local h = ah[house.key] or { realm = house.realm, side = house.side }
  ah[house.key] = h
  h.rules = house.rules
  h.items = full and {} or (h.items or {})
  local t = now()
  local today = math.floor(t / 86400)
  local dh = day[house.key] or {}
  day[house.key] = dh
  local count = 0
  for id, e in pairs(items) do
    local s = summary(e)
    s.t = t
    h.items[id] = s
    count = count + 1
    -- (the history: one sample a day per item - the day's lowest - 30 days)
    local hist = dh[id]
    if not hist then hist = {}; dh[id] = hist end
    local last = hist[#hist]
    if last and last[1] == today then
      if s.min < last[2] then last[2] = s.min end
      last[3] = s.med; last[4] = s.qty
    else
      hist[#hist + 1] = { today, s.min, s.med, s.qty }
      while #hist > 30 do table.remove(hist, 1) end
    end
  end
  if full then h.scanned = t; h.count = count end
  h.seen = t
  -- ForeverDB's collector (sorted by item id), when it takes auction data
  if full then
    local dbc = rawget(_G, "DBCollector")
    if type(dbc) == "table" and type(dbc.Auction) == "function" and I.db.collect ~= false then
      local ids = {}
      for id in pairs(h.items) do ids[#ids + 1] = id end
      table.sort(ids)
      local rows = {}
      for _, id in ipairs(ids) do local s = h.items[id]; rows[#rows + 1] = { id, s.min, s.med, s.qty, s.n } end
      pcall(dbc.Auction, dbc, { key = house.key, realm = house.realm, side = house.side, rules = house.rules,
        t = t, by = "EyeKneed", rows = rows })
    end
  end
  I:Fire("IN_PRICES", house.key)
  return count
end
P.Keep = keep

-- the full listing came in: worked through PER_FRAME rows a frame
local worker = CreateFrame("Frame")
worker:Hide()
worker:SetScript("OnUpdate", function(self)
  if not scan then self:Hide() return end
  local last = math.min(scan.n, scan.i + PER_FRAME - 1)
  for i = scan.i, last do
    local ok, _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = pcall(C_AuctionHouse.GetReplicateItemInfo, i)
    if ok and type(itemID) == "number" and not I.Secret(itemID) and type(buyout) == "number" and not I.Secret(buyout)
      and buyout > 0 then
      count = (type(count) == "number" and not I.Secret(count) and count > 0) and count or 1
      add(scan.items, itemID, math.floor(buyout / count), count)
    end
  end
  scan.i = last + 1
  if scan.i > scan.n then
    local s = scan
    scan = nil
    self:Hide()
    local n = keep(s.house, s.items, true)
    I:Print(("Auction house scanned: %d items, %d auctions (%s)."):format(n, s.n, s.house.side))
  end
end)
I:On("REPLICATE_ITEM_LIST_UPDATE", function()
  if not (scan and scan.waiting) then return end
  scan.waiting = nil
  local ok, n = pcall(C_AuctionHouse.GetNumReplicateItems)
  scan.n = (ok and type(n) == "number") and n or 0
  scan.i = 0
  if scan.n == 0 then scan = nil return end
  worker:Show()
end)

function P.Scanning() return scan ~= nil end
function P.Scan(force)
  if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems and C_AuctionHouse.GetReplicateItemInfo) then return false, "no API" end
  local house = P.current
  if not house or scan then return false end
  local ah = store()
  local h = ah[house.key]
  if not force and h and h.scanned and now() - h.scanned < COOLDOWN then return false, "recent" end
  scan = { house = house, items = {}, waiting = true, started = now() }
  local ok = pcall(C_AuctionHouse.ReplicateItems)
  if not ok then scan = nil return false end
  -- (no answer in a minute: given up)
  I.After(60, function() if scan and scan.waiting then scan = nil end end)
  return true
end

I:On("AUCTION_HOUSE_SHOW", function()
  local key = I.UnitKey and (I.UnitKey("npc") or I.UnitKey("target"))
  local npc = key and key:sub(1, 1) == "c" and tonumber(key:sub(2)) or nil
  local rules = P.Rules()
  local side = sideOf(npc)
  P.current = { key = houseKey(rules, side), realm = rules.realm, side = side, rules = rules }
  if I.db.ahscan ~= false then I.After(2, function() if P.current then P.Scan() end end) end
end)
I:On("AUCTION_HOUSE_CLOSED", function() P.current = nil end)
-- ForeverDB's collector reads the auction house itself when no addon does; while EyeKneed scans, it leaves it
-- to EyeKneed (one read of the house, not two) and takes EyeKneed's scans instead
I:On("PLAYER_LOGIN", function()
  local dbc = rawget(_G, "DBCollector")
  if type(dbc) == "table" and type(dbc.TakeOver) == "function" then
    pcall(dbc.TakeOver, dbc, "ah", function() return I.db.ahscan ~= false end)
  end
end)
-- what you browse yourself: the lowest price of each item in the results
I:On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", function()
  if not (P.current and C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
  local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
  if not ok or type(results) ~= "table" then return end
  local items = {}
  for _, r in ipairs(results) do
    local id = r.itemKey and r.itemKey.itemID
    if type(id) == "number" and type(r.minPrice) == "number" and not I.Secret(r.minPrice) then
      add(items, id, r.minPrice, r.totalQuantity)
    end
  end
  if next(items) then keep(P.current, items, false) end
end)

-- ------------------------------------------------------------------ reading prices back
-- the newest price of an item: your side's house first, then any; -> s = { min, med, qty, n, t }, house
function P.Get(item)
  local ah = EyeKneedCollect and EyeKneedCollect.ah
  if not (ah and item) then return nil end
  local mine = UnitFactionGroup and UnitFactionGroup("player")
  local best, bh
  for key, h in pairs(ah) do
    local s = h.items and h.items[item]
    if s then
      local pref = (h.side == mine) and 1 or 0
      local bpref = bh and ((bh.side == mine) and 1 or 0) or -1
      if not best or pref > bpref or (pref == bpref and (s.t or 0) > (best.t or 0)) then best, bh = s, h end
    end
  end
  return best, bh
end
local function ago(t)
  local d = now() - (t or 0)
  if d < 3600 then return math.max(1, math.floor(d / 60)) .. " min ago" end
  if d < 86400 then return math.floor(d / 3600) .. " h ago" end
  return math.floor(d / 86400) .. " days ago"
end
P.Ago = ago
local function dateOf(t) return date and date("%b %d, %H:%M", t) or tostring(t) end
function P.TooltipLines(tt, item)
  local s, h = P.Get(item)
  if not s then return end
  tt:AddDoubleLine("Auction house", I.Money(s.min) .. " each", 0.31, 0.82, 0.77, 1, 1, 1)
  if s.med and s.med ~= s.min then tt:AddDoubleLine("  usual price", I.Money(s.med), 0.6, 0.6, 0.6, 0.8, 0.8, 0.8) end
  tt:AddDoubleLine("  " .. (s.qty or 0) .. " up, " .. (h.side or "?") .. " house", "scanned " .. dateOf(s.t) .. " (" .. ago(s.t) .. ")",
    0.6, 0.6, 0.6, 0.6, 0.6, 0.6)
end
-- every item tooltip
local function onItem(tt, id)
  if type(id) ~= "number" or I.Secret(id) or I.db.ahtip == false then return end
  pcall(P.TooltipLines, tt, id)
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, data)
    if tt == GameTooltip or tt == ItemRefTooltip then onItem(tt, data and data.id) end
  end)
elseif GameTooltip and GameTooltip.HookScript then
  GameTooltip:HookScript("OnTooltipSetItem", function(tt)
    local _, link = tt:GetItem()
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    onItem(tt, id)
  end)
end

I:Command("scan", "scan the auction house now (while its window is open)", function()
  if not P.current then I:Print("Open an auction house first.") return end
  local ok, why = P.Scan(true)
  if not ok then I:Print(why == "no API" and "This client can't read the whole auction house at once." or "A scan is already running.") end
end)
