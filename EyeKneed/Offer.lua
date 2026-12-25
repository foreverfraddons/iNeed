-- EyeKneed: the cheapest offer of exactly one thing at the auction house, looked up live (user 2026-12-24: "directly buy the
-- upgrades available from auctionhouse with the click of one button"; "It made me buy bracers of healing instead of what it was
-- supposed to"). Items with a random enchantment share one item number, so every offer's own link is read: only the version asked
-- for counts. Nothing is bought here without a click of yours (Buy is called from a button).
local I = EyeKneed
local S = I.Shop
local O = {}
I.Offer = O

local STEP = 8                    -- seconds without an answer: given up
local job                         -- { item, suffix, name, base, fn, keys, at, best }
local function A() return C_AuctionHouse end
local function now() return GetTime and GetTime() or 0 end
local function call(name, ...)
  local f = A() and A()[name]
  if not f then return nil end
  local ok, v = pcall(f, ...)
  if ok and not I.Secret(v) then return v end
end
local function order(k, d) local E = Enum and Enum.AuctionHouseSortOrder; return E and E[k] or d end

local function done(offer, why)
  local j = job
  job = nil
  if j then j.fn(offer, why) end
end
function O.Cancel() job = nil end
function O.Busy() return job ~= nil end
-- one question at a time, and only when the auction house takes one
local function ask(j, fn)
  j.t = now()
  local tries = 0
  local function go()
    if job ~= j then return end
    if call("IsThrottledMessageSystemReady") == false and tries < 30 then tries = tries + 1; j.t = now(); I.After(0.2, go) return end
    fn()
  end
  go()
end
local function watch(j)
  I.After(1, function()
    if job ~= j then return end
    if now() - j.t > STEP then done(nil, "silent") else watch(j) end
  end)
end

local browse, offers
function browse(j, base)
  j.step, j.base, j.more, j.waits, j.empty, j.later = "browse", base, 0, 0, nil, nil
  j.run = (j.run or 0) + 1
  ask(j, function()
    local ok = pcall(function()
      A().SendBrowseQuery({ searchString = base and I.Catalog.ItemName(j.item) or j.name,
        sorts = { { sortOrder = order("Price", 0), reverseSort = false } }, filters = {}, itemClassFilters = {} })
    end)
    if not ok then done(nil, "silent") end
  end)
end
function offers(j)
  j.at = (j.at or 0) + 1
  local key = j.keys[j.at]
  if not key then
    if j.best then done(j.best) elseif not j.base and j.suffix then browse(j, true) else done(nil, j.unsure and "silent" or "gone") end
    return
  end
  j.step, j.more, j.waits, j.later = "offers", 0, 0, nil
  ask(j, function()
    if not pcall(A().SendSearchQuery, key, { { sortOrder = order("Buyout", 4), reverseSort = false } }, true) then offers(j) end
  end)
end
-- the kinds of this item that are up
local function browsed()
  local j = job
  if not (j and j.step == "browse") then return end
  local res = call("GetBrowseResults")
  if type(res) ~= "table" then return end
  local full = call("HasFullBrowseResults") ~= false
  local keys, exact, wait = {}, {}, false
  for _, r in ipairs(res) do
    local k = r.itemKey
    if k and k.itemID == j.item then
      local n = S.AH.KeyName(k)
      if not n then wait = true end
      keys[#keys + 1] = k
      if j.suffix and n == j.name then exact[#exact + 1] = k end
    end
  end
  -- (names load a moment later; the list comes in pieces; it is empty for a moment while the search runs)
  local run = j.run
  local function later(sec) j.t = now(); I.After(sec, function() if job == j and j.step == "browse" and j.run == run then j.later = nil; browsed() end end) end
  if #exact == 0 and wait and j.suffix and j.waits < 5 then
    if not j.later then j.later = true; j.waits = j.waits + 1; later(0.3) end
    return
  end
  if not full and j.more < 10 and A().RequestMoreBrowseResults then
    j.more, j.t = j.more + 1, now()
    pcall(A().RequestMoreBrowseResults)
    return
  end
  if #keys == 0 and not j.empty then j.empty = true; later(1) return end
  if #keys == 0 then
    if not j.base and j.suffix then browse(j, true) else done(nil, "gone") end
    return
  end
  j.keys, j.at = #exact > 0 and exact or keys, 0
  -- (never dozens of questions for one item)
  for i = #j.keys, 31, -1 do j.keys[i] = nil; j.unsure = true end
  offers(j)
end
local function sameKey(a, b)
  return type(a) == "table" and a.itemID == b.itemID and (a.itemSuffix or 0) == (b.itemSuffix or 0) and (a.itemLevel or 0) == (b.itemLevel or 0)
end
-- the offers of one of them
local function listed(key)
  local j = job
  if not (j and j.step == "offers" and sameKey(key, j.keys[j.at])) then return end
  key = j.keys[j.at]
  local n = call("GetNumItemSearchResults", key) or 0
  local miss = false
  -- (no version named, but it has some: none of them is surely what you want)
  if not j.suffix and S.HasVersions(j.item) then done(nil, "versions") return end
  for i = 1, n do
    local o = call("GetItemSearchResultInfo", key, i)
    local price = type(o) == "table" and o.buyoutAmount
    if type(price) == "number" and not I.Secret(price) and price > 0 and o.auctionID and not o.containsOwnerItem and (o.quantity or 1) == 1 then
      if j.suffix and type(o.itemLink) ~= "string" then miss = true
      elseif S.IsVersion(o.itemLink, j.suffix) and (not j.best or price < j.best.price) then
        j.best = { id = o.auctionID, price = price, link = o.itemLink, item = j.item, suffix = j.suffix, name = j.name }
      end
    end
  end
  if miss then
    if j.waits < 5 then
      if not j.later then j.later = true; j.waits = j.waits + 1; j.t = now(); I.After(0.4, function() j.later = nil; if job == j then listed(key) end end) end
      return
    end
    j.unsure = true
  end
  if not j.best and call("HasFullItemSearchResults", key) == false and j.more < 10 and A().RequestMoreItemSearchResults then
    j.more, j.t = j.more + 1, now()
    pcall(A().RequestMoreItemSearchResults, key)
    return
  end
  offers(j)
end
I:On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", browsed)
I:On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", browsed)
I:On("ITEM_SEARCH_RESULTS_UPDATED", listed)
I:On("ITEM_SEARCH_RESULTS_ADDED", listed)

-- fn(offer) - { id, price, link, item, suffix, name } - or fn(nil, "gone" / "silent")
function O.Find(item, suffix, name, fn)
  if not (A() and A().SendBrowseQuery and A().SendSearchQuery and S.AH.IsOpen()) then fn(nil, "silent") return end
  S.AH.want = nil                 -- (the shopping list's own search would open its results over this one)
  job = { item = item, suffix = suffix, name = name, fn = fn }
  watch(job)
  browse(job)
end

-- ------------------------------------------------------------------ buying it (from a click)
local buying                      -- { offer, fn, gold }
local open = {}                   -- [auction id] = the same, till the game says it is bought: an error or a silence may be about something else
local function bought(ok, why)
  local b = buying
  buying = nil
  if b then b.fn(ok, why) end
end
function O.Buying() return buying ~= nil end
function O.Buy(offer, fn)
  if buying then return end
  local b = { offer = offer, fn = fn, gold = GetMoney and GetMoney() or 0 }
  buying = b
  S.AH.Hook()
  if not pcall(A().PlaceBid, offer.id, offer.price) then bought(false, "refused") return end
  open[offer.id] = b
  S.AH.Expect(offer.id, offer.item, offer.link)
  I.After(12, function() if buying == b then bought(false, "silent") end end)
end
-- fn(true) can come after fn(false, ...): the purchase went through after all
I:On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(id)
  local b = open[id]
  if not b then return end
  open[id] = nil
  if buying == b then buying = nil end
  b.fn(true)
end)
-- (an error doesn't say what it is about: a moment later your gold tells)
I:On("AUCTION_HOUSE_SHOW_ERROR", function()
  local b = buying
  if not b or b.err then return end
  b.err = true
  I.After(2, function() if buying == b then bought(false, (GetMoney and GetMoney() or 0) >= b.gold and "refused" or "silent") end end)
end)
I:On("AUCTION_HOUSE_CLOSED", function() job = nil; if buying then bought(false, "closed") end end)
