-- EyeKneed shopping list and favourites (user 2026-12-08).
-- Shopping list: anything that can go through the auction house is put on it from a row's right-click
-- menu, with how many you want. The cart at the bottom of the list opens it; "Take me to an auction house"
-- guides you to the quickest one to reach. When an auction house window opens, the list opens as a page
-- beside it: each row searches the auction house for its item (and opens its offers, cheapest first);
-- what you buy is counted off (commodities and single auctions bought there, or marked by hand), and
-- "Never mind" takes an item off. Favourites: any row can be starred; the star beside the search box
-- shows them. Saved in EyeKneedChar.shop (each character its own, r72) / EyeKneedChar.set.favs.
local I = EyeKneed
local T = I.T
local D = I.Data
local S = {}
I.Shop = S

local CART = I.MEDIA .. "cart"
local STAR = I.MEDIA .. "star"
S.CART, S.STAR = CART, STAR

local function db()
  I.db.favs = I.db.favs or {}
  return I.db
end
-- each character's own list (user 2026-12-24: "Shopping lists should be saved character specific"). It was one list
-- for the whole account: the first character to log in after the change takes that one over, the others start empty.
local function lists()
  local c = I.char
  if type(c.shop) ~= "table" then
    local old = I.db.shop
    c.shop = {}
    if type(old) == "table" and #old > 0 then c.shop, S.tookOver = old, #old end
    I.db.shop = nil
  end
  return c
end
I:On("IN_READY", function()
  lists()
  if S.tookOver then
    I:Print(("Every character has its own shopping list now. The one you had (%d) is on this character."):format(S.tookOver))
    S.tookOver = nil
  end
end)
local function changed() I:Fire("IN_SHOP_CHANGED") end

-- ------------------------------------------------------------------ favourites
local function sameSpec(a, b) return a and b and a.kind == b.kind and a.id == b.id end
function S.IsFav(spec)
  for _, f in ipairs(db().favs) do if sameSpec(f, spec) then return true end end
  return false
end
function S.ToggleFav(spec)
  if not spec then return end
  local favs = db().favs
  for i, f in ipairs(favs) do
    if sameSpec(f, spec) then table.remove(favs, i); I:Fire("IN_FAVS_CHANGED") return false end
  end
  favs[#favs + 1] = { kind = spec.kind, id = spec.id }
  I:Fire("IN_FAVS_CHANGED")
  return true
end
-- the favourite rows, made again from what was saved (a row that can't be made any more is skipped)
function S.FavQueries()
  local out = {}
  for _, f in ipairs(db().favs) do
    local ok, e = pcall(I.Catalog.FromSpec, f)
    if ok and e then out[#out + 1] = e end
  end
  return out
end

-- ------------------------------------------------------------------ the list
-- entries: { item, want, got, added, suffix, name }. suffix: one version of an item with a random enchantment (user 2026-12-24:
-- "It made me buy bracers of healing instead of what it was supposed to") - all versions share the item's number, the enchantment is
-- one of the bonus ids in the link. No suffix on an entry: any version will do.
function S.List() return lists().shop end
-- the entry of an item (or the entry itself, handed in); suffix: of that version alone
function S.Find(item, suffix)
  local first, at
  for i, e in ipairs(lists().shop) do
    if e == item then return e, i end
    if e.item == item then
      if e.suffix == suffix then return e, i end
      -- (by the number alone: the entry for any version is meant, before one for a certain version)
      if suffix == nil and not first then first, at = e, i end
    end
  end
  return first, at
end
-- an item with one of its enchantments, as a link the game knows (its name and stats)
function S.VersionLink(item, suffix)
  if not suffix then return ("item:%d"):format(item) end
  return ("item:%d::::::::%d::::1:%d"):format(item, UnitLevel and UnitLevel("player") or 60, suffix)
end
-- is that link's item the version wanted? (no version wanted: any is)
function S.IsVersion(link, suffix)
  if not suffix then return true end
  local str = type(link) == "string" and not I.Secret(link) and link:match("item:([%-%d:]+)")
  if not str then return false end
  -- (the 13th field says how many bonus ids follow)
  local n, count = 0, nil
  for f in (str .. ":"):gmatch("([^:]*):") do
    n = n + 1
    if n == 13 then count = tonumber(f) or 0 end
    if n > 13 and n <= 13 + count and tonumber(f) == suffix then return true end
  end
  return false
end
-- an entry's name, with its enchantment
function S.NameOf(e)
  local base = I.Catalog.ItemName(e.item)
  if not e.suffix then return base end
  local full = I.ItemInfo(S.VersionLink(e.item, e.suffix))
  if type(full) == "string" and not I.Secret(full) and full ~= base then return full end
  return e.name or base
end
-- its lowest price at the last look at the auction house -> { min, t }, the house. A version's own price is known by Questicus alone
-- (EyeKneed's prices are by item number: the cheapest of all its versions)
function S.PriceOf(e)
  local pr, h
  if I.Prices then pr, h = I.Prices.Get(e.item) end
  if not e.suffix then return pr, h end
  local GV = Questicus and Questicus.GearLevel
  local ok, up = pcall(GV and GV.OnSale or function() end, e.item)
  local p = ok and type(up) == "table" and up[e.suffix]
  if p then return { min = p, t = h and h.scanned }, h end
end
function S.Done(e) return (e.got or 0) >= (e.want or 1) end
function S.Open()                                   -- how many still to buy
  local n = 0
  for _, e in ipairs(lists().shop) do if not S.Done(e) then n = n + 1 end end
  return n
end
function S.Add(item, want, quiet, suffix, name)
  if not item then return end
  -- (another version of it on the list is another thing to buy)
  local e
  for _, x in ipairs(lists().shop) do if x.item == item and x.suffix == suffix then e = x; break end end
  if e then
    e.want = math.min(9999, (e.want or 1) + (want or 1))
  else
    e = { item = item, want = math.min(9999, want or 1), got = 0, added = time and time() or 0, suffix = suffix, name = suffix and name or nil }
    table.insert(lists().shop, e)
  end
  if not quiet then I:Print(("On your shopping list: %s x%d."):format(S.NameOf(e), e.want)) end
  changed()
  return e
end
-- what is missing for something (a recipe's materials): the list has that many still to buy, not that many more with every click
function S.TopUp(item, missing, quiet)
  local e = S.Find(item)
  if not e or e.suffix then return S.Add(item, missing, quiet) end
  local open = math.max(0, (e.want or 1) - (e.got or 0))
  if missing > open then e.want = math.min(9999, (e.got or 0) + missing) end
  if not quiet then I:Print(("On your shopping list: %s x%d."):format(S.NameOf(e), e.want)) end
  changed()
  return e
end
function S.Remove(item)
  local _, i = S.Find(item)
  if i then table.remove(lists().shop, i); changed() end
end
function S.SetWant(item, n)
  local e = S.Find(item)
  if e then e.want = math.max(1, math.min(9999, n)); changed() end
end
-- bought: counted off; when it is all there the row is ticked. link: what it was, for an item that comes in versions: only the
-- version on the list counts. -> the entry it was for
function S.Bought(item, n, link, name)
  if not n or n <= 0 then return end
  local e, other, had
  for _, x in ipairs(lists().shop) do
    if x.item == item then
      if S.Done(x) then had = had or x
      elseif not S.IsVersion(link, x.suffix) and not (x.suffix and type(link) ~= "string" and name and name == S.NameOf(x)) then other = x
      elseif not e or x.suffix and not e.suffix then e = x end          -- (the very version before "any")
    end
  end
  if not e then
    if other and not had then I:Print(("That was another version - still on your list: %s."):format(S.NameOf(other))) end
    return
  end
  local was = S.Done(e)
  e.got = math.min(e.want, (e.got or 0) + n)
  if S.Done(e) and not was then
    I:Print(("Ticked off your shopping list: %s."):format(S.NameOf(e)))
    if I.db.sound ~= false and PlaySound then pcall(PlaySound, 878) end
  end
  changed()
  return e
end
function S.Tick(item)
  local e = S.Find(item)
  if not e then return end
  -- (undone: what you had before it, not nothing)
  if S.Done(e) then e.got, e.was = math.min(e.was or 0, math.max(0, (e.want or 1) - 1)), nil else e.was, e.got = e.got, e.want end
  changed()
end
function S.ClearBought()
  local keep = {}
  for _, e in ipairs(lists().shop) do if not S.Done(e) then keep[#keep + 1] = e end end
  lists().shop = keep
  changed()
end
-- the next thing still to buy (after `after`, wrapping)
function S.Next(after)
  local list = lists().shop
  local start = 1
  if after then for i, e in ipairs(list) do if e == after or e.item == after then start = i + 1; break end end end
  for k = 0, #list - 1 do
    local e = list[((start - 1 + k) % #list) + 1]
    if not S.Done(e) then return e end
  end
end

-- ------------------------------------------------------------------ to an auction house
-- the quickest one to reach (flights / boats counted), either kind; then search on arrival
function S.GoToAuction(item)
  local here = D:PlayerPos()
  if not here then I:Print("The game doesn't say where you are in here - try again outside.") return end
  local list = I.Catalog.FindAuction(here) or {}
  local best, bt = list[1], nil
  for i = 1, math.min(6, #list) do
    local ok, secs = pcall(I.Travel.Estimate, I.Travel, here, list[i].pt, { quick = true })
    if ok and type(secs) == "number" and (not bt or secs < bt) then best, bt = list[i], secs end
  end
  if not best then I:Print("No auction house found.") return end
  S.pending = item or S.Next()
  if I.Menu then I.Menu:Close() end
  I:Go(best, "guide")
end

-- ------------------------------------------------------------------ the auction house
local AH = {}
S.AH = AH
local function ahFrame() return rawget(_G, "AuctionHouseFrame") end
function AH.IsOpen() local f = ahFrame(); return f and f:IsShown() or false end
-- search the auction house for an entry of the list (or an item): its name in the search bar, and when the results come in its own
-- offers are opened (the game lists those cheapest first). base: by the item's plain name (nothing came up under the version's)
local function query(name)
  AH.asked = name
  local f = ahFrame()
  local bar = f.SearchBar
  local ok = pcall(function()
    if bar.SearchBox then bar.SearchBox:SetText(name) end
    if bar.StartSearch then bar:StartSearch()
    elseif bar.SearchButton then bar.SearchButton:Click() end
  end)
  if not ok and C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
    pcall(C_AuctionHouse.SendBrowseQuery, { searchString = name, sorts = { { sortOrder = 0, reverseSort = false } },
      filters = {}, itemClassFilters = {} })
  end
end
function AH.Search(what, base)
  local f = ahFrame()
  if not (f and f:IsShown()) then return false end
  local e = type(what) == "table" and what or S.Find(what) or { item = what }
  AH.want = { e = e, item = e.item, suffix = e.suffix, base = base, at = GetTime and GetTime() or 0, more = 0 }
  AH.cur, AH.curEntry, AH.curKey, AH.note = e.item, e, nil, nil
  pcall(function()
    if f.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then
      f:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
    end
  end)
  query(base and I.Catalog.ItemName(e.item) or S.NameOf(e))
  if S.page then S.page:Refresh() end
  return true
end
-- the name the auction house gives a result (a version has its own there)
function AH.KeyName(key)
  local ok, info = pcall(C_AuctionHouse.GetItemKeyInfo or function() end, key)
  local n = ok and type(info) == "table" and info.itemName
  return type(n) == "string" and not I.Secret(n) and n or nil
end
-- does the item come with random enchantments? (Questicus knows)
function S.HasVersions(item)
  local GV = Questicus and Questicus.GearLevel
  local ok, v = pcall(GV and GV.IsRandom or function() end, item)
  return ok and v and true or false
end
-- which of the results is the one wanted -> the result, sure (false: it may hold several versions); nil and why: "none" (the item isn't
-- there), "wait" (names still loading), "gone" (only other versions), "pick" (several, and any would do)
function AH.Pick(results, item, suffix, name)
  local base = I.Catalog.ItemName(item)
  local all, exact, open, wait = 0, nil, {}, false
  for _, r in ipairs(results) do
    if r.itemKey and r.itemKey.itemID == item then
      all = all + 1
      local n = AH.KeyName(r.itemKey)
      if n and suffix and n == name and name ~= base then exact = exact or r
      elseif not n or n == base or suffix and name == base then open[#open + 1] = r end
      if not n then wait = true end
    end
  end
  if all == 0 then return nil, "none" end
  if suffix then
    if exact then return exact, true end
    if wait then return #open == 1 and open[1] or nil, "wait" end
    if #open == 1 then return open[1], false end
    return nil, #open == 0 and "gone" or "pick"
  end
  if all == 1 and #open == 1 and not S.HasVersions(item) then return open[1], true end
  if all == 1 and not S.HasVersions(item) then for _, r in ipairs(results) do if r.itemKey and r.itemKey.itemID == item then return r, true end end end
  return nil, "pick"
end
-- the browse results are in: open the wanted item's offers
local browsed
function browsed()
  local w = AH.want
  if not (w and C_AuctionHouse and C_AuctionHouse.GetBrowseResults) then return end
  if (GetTime and GetTime() or 0) - w.at > 15 or I.Upgrades and I.Upgrades.IsShown() then AH.want = nil return end      -- (that search is long over: these are somebody else's)
  local ok, results = pcall(C_AuctionHouse.GetBrowseResults)
  if not ok or type(results) ~= "table" then return end
  local r, how = AH.Pick(results, w.item, w.suffix, S.NameOf(w.e))
  local full = true
  if C_AuctionHouse.HasFullBrowseResults then
    local okF, v = pcall(C_AuctionHouse.HasFullBrowseResults)
    if okF and v == false then full = false end
  end
  if how == "wait" and (w.waits or 0) < 5 then
    if not w.waiting then
      w.waiting, w.waits = true, (w.waits or 0) + 1
      I.After(0.4, function() w.waiting = nil; if AH.want == w then browsed() end end)
    end
    return
  end
  -- (a long list comes in pieces: only the very version is sure before all of it is there)
  if not full and not (r and how == true) and w.more < 10 and C_AuctionHouse.RequestMoreBrowseResults then
    w.more = w.more + 1
    pcall(C_AuctionHouse.RequestMoreBrowseResults)
    return
  end
  if r then
    AH.want = nil
    AH.note = how ~= true and "check" or nil
    local f = ahFrame()
    if f and f.SelectBrowseResult then pcall(f.SelectBrowseResult, f, r) end
    if S.page then S.page:Refresh() end
    return
  end
  if how == "none" then
    -- (a results list that is empty for a moment, while the search runs, is no answer yet)
    if w.suffix and not w.base and not w.again then
      w.again = true
      I.After(1.5, function() if AH.want == w and AH.IsOpen() and not (I.Upgrades and I.Upgrades.IsShown()) then AH.Search(w.e, true) end end)
    end
    return
  end
  -- several versions and none is surely the right one: never the first best, you pick
  AH.want = nil
  AH.note = how == "gone" and "gone" or "pick"
  if S.page then S.page:Refresh() end
end
I:On("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", browsed)
I:On("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", browsed)

-- what you buy there, counted off the list
local hooked
local bids = {}
local function hookAH()
  if hooked or not C_AuctionHouse then return end
  hooked = true
  if C_AuctionHouse.StartCommoditiesPurchase then
    hooksecurefunc(C_AuctionHouse, "StartCommoditiesPurchase", function(itemID, quantity)
      AH.commodity = { item = itemID, n = quantity, at = AH.moving or 0 }
    end)
  end
  if C_AuctionHouse.SendSearchQuery then
    hooksecurefunc(C_AuctionHouse, "SendSearchQuery", function(itemKey)
      if type(itemKey) == "table" and itemKey.itemID then
        -- (you opened something else: the list doesn't take you away from it)
        if itemKey.itemID ~= AH.cur then AH.moving = (AH.moving or 0) + 1 end
        AH.cur, AH.curKey = itemKey.itemID, itemKey
      end
    end)
  end
  -- a search of your own ends the list's
  if C_AuctionHouse.SendBrowseQuery then
    hooksecurefunc(C_AuctionHouse, "SendBrowseQuery", function(q)
      if type(q) == "table" and q.searchString ~= AH.asked then
        AH.want, AH.curEntry, AH.cur, AH.curKey, AH.note = nil, nil, nil, nil, nil
        AH.moving = (AH.moving or 0) + 1
        if S.page and S.page:IsShown() then S.page:Refresh() end
      end
    end)
  end
  if C_AuctionHouse.PlaceBid then
    hooksecurefunc(C_AuctionHouse, "PlaceBid", function(auctionID)
      -- (only an auction among the offers that are open: buying out a bid of yours on something else isn't the list's)
      local item, n, link, found = AH.cur, 1, nil, false
      local name = AH.curKey and AH.KeyName(AH.curKey)
      -- (how many are in that auction: its row in the item's offers)
      pcall(function()
        local key = AH.curKey or C_AuctionHouse.MakeItemKey and C_AuctionHouse.MakeItemKey(item)
        local cnt = key and C_AuctionHouse.GetNumItemSearchResults(key) or 0
        for i = 1, cnt do
          local info = C_AuctionHouse.GetItemSearchResultInfo(key, i)
          if info and info.auctionID == auctionID then found = true; n = info.quantity or 1; link = info.itemLink; item = (info.itemKey and info.itemKey.itemID) or item end
        end
      end)
      if item and found then bids[auctionID] = { item = item, n = n, link = link, name = name, at = AH.moving or 0 } end
    end)
  end
end
AH.Hook = hookAH
-- (a purchase made from the Upgrades tab, Upgrades.lua: it knows exactly what it bought)
function AH.Expect(auctionID, item, link) bids[auctionID] = { item = item, n = 1, link = link, tab = true } end
-- is one of the game's own buying pages in front? (not selling, not another addon's tab)
function AH.Buying()
  if not AH.IsOpen() or I.Upgrades and I.Upgrades.IsShown() then return false end
  local M, m = AuctionHouseFrameDisplayMode, ahFrame().displayMode
  if type(M) ~= "table" then return true end
  return m ~= nil and (m == M.Buy or m == M.ItemBuy or m == M.CommoditiesBuy)
end
-- the thing is bought: on to the next one of the list by itself (user 2026-12-24)
-- at: AH.moving when you bought it (a search of yours between the click and the answer counts, too)
local function onward(e, at)
  if not e or not S.Done(e) then return end
  if not S.Next(e) then I:Print("Everything on your shopping list is bought.") return end
  if not AH.Buying() or at and at ~= (AH.moving or 0) then return end
  AH.moving = (AH.moving or 0) + 1
  local m = AH.moving
  I.After(1, function()
    local nx = S.Next(e)
    -- (you searched or opened something yourself since, closed the window, or went to another tab: left alone)
    if m ~= AH.moving or not nx or not AH.Buying() then return end
    AH.Search(nx)
  end)
end
I:On("COMMODITY_PURCHASE_SUCCEEDED", function()
  local c = AH.commodity
  AH.commodity = nil
  if c then onward(S.Bought(c.item, c.n), c.at) end
end)
I:On("AUCTION_HOUSE_PURCHASE_COMPLETED", function(auctionID)
  local b = bids[auctionID]
  bids[auctionID] = nil
  if not b then return end
  local e = S.Bought(b.item, b.n, b.link, b.name)
  I:Fire("IN_AH_BOUGHT", auctionID, b.item, b.link)
  if not b.tab then onward(e, b.at) end
end)
-- (the event can come before the window is made: a moment later then)
local function whenOpen(fn, n)
  local f = ahFrame()
  if f and f:IsShown() then return fn() end
  if (n or 0) < 20 then I.After(0.1, function() whenOpen(fn, (n or 0) + 1) end) end
end
I:On("AUCTION_HOUSE_SHOW", function() whenOpen(function()
  hookAH()
  -- (as you left it the last time; never opened here: closed, the icon on the window's edge opens it)
  if I.db.shopTab.open or (S.page and S.page:IsShown()) then S.ShowPage(true) end
  -- (guided here for something: search it at once; else the first thing still to buy)
  local item = S.pending or S.Next()
  S.pending = nil
  if item then I.After(0.6, function() if not (I.Upgrades and I.Upgrades.IsShown()) then AH.Search(item) end end) end
end) end)
I:On("AUCTION_HOUSE_CLOSED", function() AH.cur, AH.want, AH.curEntry, AH.curKey, AH.note = nil, nil, nil, nil, nil; if S.page then S.page:Hide() end end)

-- ------------------------------------------------------------------ the list window / the auction house page
local ROWS, ROW_H, W = 9, 34, 420
local NOTES = {
  pick = "It comes in several versions: pick the one you want.",
  gone = "That version isn't up for sale - only others are.",
  check = "Check the name before you buy: it has several versions.",
}
local function itemLink(e)
  local plain = S.VersionLink(e.item, e.suffix)
  local _, link = I.ItemInfo(e.suffix and plain or e.item)
  if type(link) == "string" and not I.Secret(link) then return link end
  return plain
end
local function smallButton(parent, text, w, tip)
  local b = T.Button(parent, text, w, 18, true)
  b.tip = tip
  return b
end
local function build()
  local f = CreateFrame("Frame", "EyeKneedShop", UIParent)
  S.page = f
  f:SetSize(W, 112 + ROWS * ROW_H)
  f:SetFrameStrata("DIALOG")
  T.Front(f)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) if not s.docked then s:StartMoving() end end)
  f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing() end)
  T.Panel(f, true)
  if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedShop") end
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetTexture(CART)
  f.icon:SetSize(18, 18)
  f.icon:SetPoint("TOPLEFT", 12, -10)
  f.icon:SetVertexColor(T.rgba(T.c.gold))
  f.title = T.Text(f, 14, T.c.gold)
  f.title:SetPoint("LEFT", f.icon, "RIGHT", 6, 0)
  f.title:SetText("EyeKneed: Shopping list")
  local close = CreateFrame("Button", nil, f)
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", -8, -8)
  close.x = T.Text(close, 15, T.c.dim)
  close.x:SetPoint("CENTER")
  close.x:SetText("x")
  close:SetScript("OnClick", function() if f.docked then I.db.shopTab.open = false end f:Hide() end)
  f.sub = T.Text(f, 10, T.c.dim)
  f.sub:SetPoint("TOPLEFT", 12, -32)
  f.sub:SetPoint("RIGHT", f, "RIGHT", -12, 0)
  f.sub:SetJustifyH("LEFT")
  f.offset = 0
  f.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Button", nil, f)
    r:SetSize(W - 20, ROW_H - 4)
    r:SetPoint("TOPLEFT", 10, -48 - (i - 1) * ROW_H)
    r.bg = T.RFill(r, "bg2S")
    T.Border(r, T.c.line)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(24, 24)
    r.icon:SetPoint("LEFT", 4, 0)
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.check = r:CreateTexture(nil, "OVERLAY")
    r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    r.check:SetSize(22, 22)
    r.check:SetPoint("CENTER", r.icon, "CENTER")
    r.name = T.Text(r, 11, T.c.text)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -206, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.count = T.Text(r, 10, T.c.dim)
    r.count:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 6, 0)
    r.count:SetPoint("RIGHT", r, "RIGHT", -206, 0)
    r.count:SetJustifyH("LEFT")
    r.count:SetWordWrap(false)
    -- quantity: - / a box you can type in (user 2026-12-20) / +
    r.minus = smallButton(r, "-", 18, "One fewer")
    r.minus:SetPoint("RIGHT", r, "RIGHT", -184, 0)
    local box = CreateFrame("EditBox", nil, r)
    r.amount = box
    box:SetSize(32, 18)
    box:SetPoint("LEFT", r.minus, "RIGHT", 2, 0)
    box.bg = T.RFill(box, "bg2")
    T.Border(box, T.c.line)
    box:SetFontObject(ChatFontNormal)
    box:SetJustifyH("CENTER")
    box:SetNumeric(true)
    box:SetMaxLetters(4)
    box:SetAutoFocus(false)
    box:EnableMouse(true)
    -- the item is remembered when typing starts, so a scroll or a re-sort
    -- while typing can't send the amount to another row's item (review r67)
    local function commit(b)
      local item = b.item or r.e; b.item = nil
      if b.cancel then return end
      local e = item and S.Find(item)
      if not e then return end
      local n = tonumber(b:GetText())
      if n and n > 0 then S.SetWant(item, n) else b:SetText(tostring(e.want or 1)) end
    end
    box:SetScript("OnEnterPressed", function(b) commit(b); b:ClearFocus() end)
    box:SetScript("OnEditFocusLost", function(b) commit(b) end)
    box:SetScript("OnEscapePressed", function(b)
      local it = b.item or r.e; b.item = nil
      local e = it and S.Find(it)
      if e then b:SetText(tostring(e.want or 1)) end
      b:ClearFocus()
    end)
    box:SetScript("OnEditFocusGained", function(b) b.item = r.e; b:HighlightText() end)
    box:SetTextInsets(2, 2, 0, 0)
    box:SetScript("OnEnter", function(b) GameTooltip:SetOwner(b, "ANCHOR_TOP"); GameTooltip:SetText("How many you want - type it, Enter to set", 1, 1, 1); GameTooltip:Show() end)
    box:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.plus = smallButton(r, "+", 18, "One more (Shift: 5 more)")
    r.plus:SetPoint("LEFT", box, "RIGHT", 2, 0)
    r.minus:SetScript("OnClick", function() if r.e then S.SetWant(r.e, (r.e.want or 1) - 1) end end)
    r.plus:SetScript("OnClick", function() if r.e then S.SetWant(r.e, (r.e.want or 1) + (IsShiftKeyDown and IsShiftKeyDown() and 5 or 1)) end end)
    r.search = smallButton(r, "Search", 56, "Search the auction house for it - its offers open cheapest first")
    r.search:SetPoint("RIGHT", r, "RIGHT", -70, 0)
    r.search:SetScript("OnClick", function() if r.e then AH.Search(r.e) end end)
    r.tick = smallButton(r, "Got it", 46, "Tick it off (click again to put it back)")
    r.tick:SetPoint("RIGHT", r, "RIGHT", -22, 0)
    r.tick:SetScript("OnClick", function() if r.e then S.Tick(r.e) end end)
    r.drop = CreateFrame("Button", nil, r)
    r.drop:SetSize(18, 18)
    r.drop:SetPoint("RIGHT", r, "RIGHT", -3, 0)
    r.drop.x = T.Text(r.drop, 13, T.c.dim)
    r.drop.x:SetPoint("CENTER")
    r.drop.x:SetText("x")
    r.drop:SetScript("OnEnter", function(s) GameTooltip:SetOwner(s, "ANCHOR_TOP"); GameTooltip:SetText("Never mind - take it off the list", 1, 1, 1); GameTooltip:Show() end)
    r.drop:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.drop:SetScript("OnClick", function() if r.e then S.Remove(r.e) end end)
    r:SetScript("OnEnter", function(s)
      if not s.e then return end
      GameTooltip:SetOwner(s, "ANCHOR_LEFT")
      local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, itemLink(s.e))
      if not ok then GameTooltip:SetText(S.NameOf(s.e), 1, 1, 1) end
      GameTooltip:AddLine(("Want %d, have %d bought."):format(s.e.want or 1, s.e.got or 0), 0.88, 0.69, 0.29)
      local pr = S.PriceOf(s.e)
      if pr then
        local left = math.max(0, (s.e.want or 1) - (s.e.got or 0))
        if left > 1 then GameTooltip:AddLine(("About %s for the %d still to buy (at the lowest price)."):format(I.Money(pr.min * left), left), 1, 1, 1) end
      end
      GameTooltip:AddLine("Shift-click: link it in chat", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", function(s)
      if s.e and IsShiftKeyDown and IsShiftKeyDown() and ChatEdit_InsertLink then ChatEdit_InsertLink(itemLink(s.e)) end
    end)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, d) f:Scroll(d) end)
    f.rows[i] = r
  end
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, d) f:Scroll(d) end)
  -- bottom: to an auction house / the next one / clear the ticked ones
  f.go = T.Button(f, "Take me to an auction house", 190, 22, true)
  f.go:SetPoint("BOTTOMLEFT", 10, 10)
  f.go.tip = "Guides you to the auction house that's quickest to reach; when its window opens, the next thing on your list is searched."
  f.go:SetScript("OnClick", function() S.GoToAuction() end)
  f.nextBtn = T.Button(f, "Search next", 190, 22, true)
  f.nextBtn:SetPoint("BOTTOMLEFT", 10, 10)
  f.nextBtn.tip = "Search the next thing still to buy."
  f.nextBtn:SetScript("OnClick", function()
    local e = S.Next(AH.curEntry or AH.cur)
    if e then AH.Search(e) end
  end)
  f.clear = T.Button(f, "Clear ticked", 106, 22, true)
  f.clear:SetPoint("BOTTOMRIGHT", -10, 10)
  f.clear:SetScript("OnClick", function() S.ClearBought() end)
  -- (user 2026-12-19) what the rest of the list costs, at the last prices seen, and when they were seen
  f.total = T.Text(f, 10, T.c.text)
  f.total:SetPoint("BOTTOMLEFT", 12, 40)
  f.total:SetPoint("RIGHT", f, "RIGHT", -12, 0)
  f.total:SetJustifyH("LEFT")
  f.total:SetWordWrap(false)
  f.empty = T.Text(f, 11, T.c.dim)
  f.empty:SetPoint("TOPLEFT", 14, -60)
  f.empty:SetWidth(W - 28)
  f.empty:SetWordWrap(true)
  f.empty:SetJustifyH("LEFT")
  f.empty:SetText("Nothing on your list yet. Right-click an item in EyeKneed's list (search for it by name) and pick \"Add to shopping list\".")

  function f:Scroll(d)
    local n = #S.List()
    local o = math.max(0, math.min(math.max(0, n - ROWS), self.offset - d))
    if o ~= self.offset then self.offset = o; self:Refresh() end
  end
  function f:Refresh()
    local list = S.List()
    -- (still to buy first, ticked ones after)
    local sorted = {}
    for _, e in ipairs(list) do if not S.Done(e) then sorted[#sorted + 1] = e end end
    for _, e in ipairs(list) do if S.Done(e) then sorted[#sorted + 1] = e end end
    self.offset = math.max(0, math.min(self.offset, math.max(0, #sorted - ROWS)))
    local atAH = AH.IsOpen()
    for i, r in ipairs(self.rows) do
      local e = sorted[self.offset + i]
      -- the list moved under the box while typing: drop the typing (no commit from inside a repaint)
      if r.amount:HasFocus() and e ~= r.e then r.amount.cancel = true; r.amount:ClearFocus(); r.amount.cancel = nil end
      r.e = e
      if e then
        local done = S.Done(e)
        r.icon:SetTexture((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.item)) or 134400)
        r.icon:SetDesaturated(done)
        r.check:SetShown(done)
        local here = atAH and (AH.curEntry == e or not AH.curEntry and e.item == AH.cur)
        r.name:SetText(S.NameOf(e))
        r.name:SetTextColor(T.rgba(done and T.c.dim or (here and T.c.gold) or T.c.text))
        local pr = S.PriceOf(e)
        r.count:SetText(("%d / %d"):format(e.got or 0, e.want or 1) .. (pr and not done and ("   " .. I.Money(pr.min) .. " each") or ""))
        r.search:SetShown(atAH and not done)
        r.minus:SetShown(not done); r.plus:SetShown(not done); r.amount:SetShown(not done)
        if not r.amount:HasFocus() then r.amount:SetText(tostring(e.want or 1)) end
        r.tick.label:SetText(done and "Undo" or "Got it")
        T.SetBorderColor(r, T.rgba(here and T.c.accent or T.c.line))
        r:Show()
      else
        r:Hide()
      end
    end
    local open = S.Open()
    local tot, at, miss = S.Total()
    if open > 0 then
      local when = at and ((date and date("%b %d, %H:%M", at)) or tostring(at))
      self.total:SetText(("Total: %s%s%s"):format(I.Money(tot),
        when and ("  |cff9a9a9a(as of " .. when .. ")|r") or "  |cff9a9a9a(no auction house scan yet)|r",
        miss > 0 and ("  |cffe05a4a+" .. miss .. " unpriced|r") or ""))
      self.total:Show()
    else
      self.total:Hide()
    end
    self.empty:SetShown(#list == 0)
    local note = atAH and AH.curEntry and NOTES[AH.note or ""]
    self.sub:SetText(#list == 0 and "" or note and ("|cffffa050" .. note .. "|r") or (open > 0 and ("%d to buy%s"):format(open, atAH and " - Search opens its offers, cheapest first" or "")
      or "All bought."))
    self.go:SetShown(not atAH)
    self.nextBtn:SetShown(atAH and open > 0)
    self.clear:SetShown(#list - open > 0)
  end
  f:SetScript("OnShow", function(s) s:Refresh() end)
  f:HookScript("OnShow", function() S.PlaceTab(); S.PaintTab() end)       -- (the icon on the auction house window)
  f:HookScript("OnHide", function() S.PlaceTab(); S.PaintTab() end)
  f:HookScript("OnHide", function(s) for _, r in ipairs(s.rows) do if r.amount:HasFocus() then r.amount:ClearFocus() end end end)
  f:Hide()
  return f
end
-- what is still to buy costs at the lowest price last seen -> copper, the newest auction house scan those prices
-- come from (time), how many items have no price yet
function S.Total()
  local tot, at, miss = 0, nil, 0
  for _, e in ipairs(S.List()) do
    local left = (e.want or 1) - (e.got or 0)
    if left > 0 then
      local pr, h = S.PriceOf(e)
      if pr and pr.min then
        tot = tot + pr.min * left
        local t = pr.t or (h and h.scanned)   -- (when that price was seen: a full scan or a search since)
        if t and (not at or t > at) then at = t end
      else
        miss = miss + 1
      end
    end
  end
  return tot, at, miss
end
function S.Frame() return S.page or build() end
-- beside the auction house window (docked) or on its own
function S.ShowPage(atAH)
  local f = S.Frame()
  f:Raise()
  f:ClearAllPoints()
  f.where = nil
  local ah = ahFrame()
  if atAH and ah and ah:IsShown() then
    f.docked = true
    f:SetPoint("TOPLEFT", ah, "TOPRIGHT", 0, 0)       -- (S.PlaceTab: where there is room)
  else
    f.docked = nil
    f:SetPoint("CENTER", UIParent, "CENTER", 260, 40)
  end
  f:Show()
  f:Refresh()
  S.PlaceTab()
end
function S.Toggle()
  local f = S.Frame()
  local on = not f:IsShown()
  -- (at the auction house: kept for the next visit. Escape and leaving close it too, but that isn't you closing the list)
  if AH.IsOpen() then I.db.shopTab.open = on end
  if on then S.ShowPage(AH.IsOpen()) else f:Hide() end
end
I:On("IN_SHOP_CHANGED", function() if S.page and S.page:IsShown() then S.page:Refresh() end end)
I:On("IN_PRICES", function() if S.page and S.page:IsShown() then S.page:Refresh() end end)

-- ------------------------------------------------------------------ the icon on the auction house window
-- (user 2026-12-30: "AH Icon need to be attached and remember if it was open or closed the last time visited if no memery of which,
-- closed by default, icon needs to move around just like mefirst, and if there is items in the list have a number one the icon")
-- It sits on an edge of the window; Alt + hold left click moves it along the nearest one (as MeFirst's tab does); a click opens and
-- closes the list, and that is kept. I.db.shopTab = { open, edge = right / left / top / bottom, at = how far along it }
local TAB = 32
local function rectOf(f)                          -- in the auction house window's own units
  local k = f:GetEffectiveScale() / ahFrame():GetEffectiveScale()
  local l, r, t, b = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
  if l and r and t and b then return l * k, r * k, t * k, b * k end
end
local function spotOf()
  local s = I.db.shopTab
  local e = s.edge
  if (e == "right" or e == "left" or e == "top" or e == "bottom") and type(s.at) == "number" and s.at == s.at then return e, s.at end
  return "right", 40
end
-- what else sticks out of that edge where the icon could sit (the window's own tabs, MeFirst's, other addons'), as stretches along it
local function taken(edge, l, r, t, b, l0, t0)
  local list, seen = {}, 0
  local flat = edge == "top" or edge == "bottom"
  local function look(f, depth)
    if seen > 400 or type(f) ~= "table" or f == S.tab or f == S.page then return end
    seen = seen + 1
    if (f.IsForbidden and f:IsForbidden()) or not f:IsVisible() then return end
    local fl, fr, ft, fb = rectOf(f)
    if fl and f ~= ahFrame() then
      local out
      if edge == "right" then out = fr > r + 4 and fl < r + TAB and fl > r - 14
      elseif edge == "left" then out = fl < l - 4 and fr > l - TAB and fr < l + 14
      elseif edge == "top" then out = ft > t + 4 and fb < t + TAB and fb > t - 14
      else out = fb < b - 4 and ft > b - TAB and ft < b + 14 end
      local long = flat and fr - fl or ft - fb
      if out and long >= 8 and long <= 300 then list[#list + 1] = flat and { fl - l0, fr - l0 } or { t0 - ft, t0 - fb } return end
    end
    if depth < 2 and f.GetChildren then for _, c in ipairs({ f:GetChildren() }) do look(c, depth + 1) end end
  end
  pcall(look, ahFrame(), 0)
  if type(_G.MeFirstTab) == "table" then pcall(look, _G.MeFirstTab, 2) end
  return list
end
-- the free place along the edge nearest to the one you gave it
local function freeSpot(want, most, list)
  local function free(x)
    for _, n in ipairs(list) do if x < n[2] + 1.5 and x + TAB > n[1] - 1.5 then return false end end
    return true
  end
  want = math.max(0, math.min(most, want))
  if free(want) then return want end
  local best
  for _, n in ipairs(list) do
    for _, x in ipairs({ n[2] + 2, n[1] - 2 - TAB }) do
      if x >= 0 and x <= most and free(x) and (not best or math.abs(x - want) < math.abs(best - want)) then best = x end
    end
  end
  return best or want
end
-- how far MeFirst's open drawer (and its tab, if asked) reaches out of an edge: the icon and the list go past it, not over it
local function drawer(edge, l, r, t, b, withTab)
  local far = 0
  local function reach(f, near)
    if type(f) ~= "table" or not f.IsVisible or not f:IsVisible() then return end
    local fl, fr, ft, fb = rectOf(f)
    if not fl or fb > t or ft < b and edge ~= "bottom" then return end
    if edge == "right" and fl > r - 14 and fl < r + near then far = math.max(far, fr - r)
    elseif edge == "left" and fr < l + 14 and fr > l - near then far = math.max(far, l - fl)
    elseif edge == "top" and fb > t - 14 and fb < t + near then far = math.max(far, ft - t)
    elseif edge == "bottom" and ft < b + 14 and ft > b - near then far = math.max(far, b - fb) end
  end
  pcall(reach, _G.MeFirstFrame, 14)
  if withTab then pcall(reach, _G.MeFirstTab, far + 14) end
  return far
end
-- the icon on its edge, and the list beside it: outside the window when the screen has the room, else over it. With the list
-- outside on the icon's side the icon rides on the list's far edge
function S.PlaceTab()
  local ah, b, f = ahFrame(), S.tab, S.page
  if not (ah and b and ah:IsShown()) then return end
  local l, r, t, bo = rectOf(ah)
  if not l then return end
  local edge, at = spotOf()
  local open = f and f:IsShown() and f.docked
  local side, dx, past = nil, 0, drawer(edge, l, r, t, bo)
  if open then
    local k = f:GetEffectiveScale() / ah:GetEffectiveScale()
    local sl, sr = rectOf(UIParent)
    local w = W * k
    local pr, pl = drawer("right", l, r, t, bo, true), drawer("left", l, r, t, bo, true)
    -- (no room past MeFirst's drawer: over the drawer, and only without room there either over the window itself)
    if r + pr + w + TAB + 4 > sr then pr = 0 end
    if l - pl - w - TAB - 4 < sl then pl = 0 end
    local fits = { right = r + pr + w + TAB + 4 <= sr, left = l - pl - w - TAB - 4 >= sl }
    side = edge == "left" and (fits.left and "left") or edge ~= "left" and fits.right and "right" or nil
    local where = ("%s %s %.1f %.1f"):format(tostring(side), edge, pr, pl)
    if f.where ~= where then
      f.where = where
      f:ClearAllPoints()
      if side == "right" then f:SetPoint("TOPLEFT", ah, "TOPRIGHT", pr / k, 0)
      elseif side == "left" then f:SetPoint("TOPRIGHT", ah, "TOPLEFT", -pl / k, 0)
      elseif edge == "left" then f:SetPoint("TOPLEFT", ah, "TOPLEFT", 0, 0)
      else f:SetPoint("TOPRIGHT", ah, "TOPRIGHT", 0, 0) end
    end
    if side == edge then dx = w; past = side == "right" and pr or pl end
    if dx > 0 then at = math.min(at, f:GetHeight() * k - TAB) end
  end
  local flat = edge == "top" or edge == "bottom"
  local most = math.max(0, (flat and r - l or t - bo) - TAB)
  at = dx > 0 and math.max(0, math.min(most, at)) or freeSpot(at, most,
    taken(edge, l - (edge == "left" and past or 0), r + (edge == "right" and past or 0), t + (edge == "top" and past or 0), bo - (edge == "bottom" and past or 0), l, t))
  dx = dx + past
  local where = ("%s %.1f %.1f"):format(edge, at, dx)
  if b.where == where then return end
  b.where = where
  b:ClearAllPoints()
  if edge == "right" then b:SetPoint("TOPLEFT", ah, "TOPRIGHT", dx - 1, -at)
  elseif edge == "left" then b:SetPoint("TOPRIGHT", ah, "TOPLEFT", 1 - dx, -at)
  elseif edge == "top" then b:SetPoint("BOTTOMLEFT", ah, "TOPLEFT", at, dx - 1)
  else b:SetPoint("TOPLEFT", ah, "BOTTOMLEFT", at, 1 - dx) end
end
function S.PaintTab()
  local b = S.tab
  if not b then return end
  local n = S.Open()
  b.num:SetText(n > 99 and "99+" or tostring(n))
  b.badge:SetWidth(math.max(15, (b.num:GetStringWidth() or 6) + 7))
  b.badge:SetShown(n > 0)
  T.SetBorderColor(b, T.rgba((b.moving or b.over) and T.c.accent or T.c.line))
end
-- the icon follows the mouse along the nearest edge
local function follow(b)
  local ah = ahFrame()
  local l, r, t, bo = rectOf(ah)
  local x, y = GetCursorPosition()
  if not (l and x) then return end
  local k = ah:GetEffectiveScale()
  x, y = x / k, y / k
  local m = b.moving
  -- (a still hand moves nothing)
  if not m.going then
    if math.abs(x - m.x) < 4 and math.abs(y - m.y) < 4 then return end
    m.going = true
  end
  local function far(px, py) return math.sqrt((x - px) ^ 2 + (y - py) ^ 2) end
  local cx, cy = math.max(l, math.min(r, x)), math.max(bo, math.min(t, y))
  local d = { right = far(r, cy), left = far(l, cy), top = far(cx, t), bottom = far(cx, bo) }
  local now = spotOf()
  local best = now
  -- (a little stickiness: it doesn't flicker at a corner)
  for _, e in ipairs({ "right", "left", "top", "bottom" }) do if d[e] < d[best] - (best == now and 12 or 0) then best = e end end
  local at = (best == "right" or best == "left") and t - y or x - l
  I.db.shopTab.edge, I.db.shopTab.at = best, math.floor(math.max(0, at - TAB / 2) + 0.5)
  S.PlaceTab()
end
local function drop(b)
  local m = b.moving
  if not m then return end
  b.moving = nil
  if m.open and AH.IsOpen() then S.ShowPage(true) end
  S.PaintTab()
end
local function buildTab(ah)
  local b = CreateFrame("Button", "EyeKneedShopTab", ah)
  S.tab = b
  b:SetSize(TAB, TAB)
  b:SetFrameStrata("DIALOG")
  b:SetClampedToScreen(true)
  T.Panel(b, true)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetTexture(CART)
  b.icon:SetSize(20, 20)
  b.icon:SetPoint("CENTER")
  b.icon:SetVertexColor(T.rgba(T.c.gold))
  -- how many are still to buy
  b.badge = CreateFrame("Frame", nil, b)
  b.badge:SetHeight(15)
  b.badge:SetPoint("CENTER", b, "TOPRIGHT", -5, -5)
  T.RFill(b.badge, T.c.bad, 7)
  b.num = T.Text(b.badge, 11, { 1, 1, 1 }, "OUTLINE")
  b.num:SetPoint("CENTER", 0, 0)
  b.num:SetJustifyH("CENTER")
  b:SetScript("OnClick", function(s)
    if s.dragged then s.dragged = nil return end        -- (letting go after a move isn't a click)
    GameTooltip:Hide()
    S.Toggle()
  end)
  b:SetScript("OnEnter", function(s)
    s.over = true
    S.PaintTab()
    if s.moving then return end
    local n = S.Open()
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:SetText("EyeKneed: Shopping list", 1, 0.82, 0)
    GameTooltip:AddLine(n > 0 and n .. " to buy" or "Nothing to buy", 1, 1, 1)
    GameTooltip:AddLine("Click to " .. (S.page and S.page:IsShown() and "close it." or "open it."), 1, 1, 1)
    GameTooltip:AddLine("Alt + hold left click to move this icon.", 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(s) s.over = nil; S.PaintTab(); GameTooltip:Hide() end)
  b:SetScript("OnMouseDown", function(s, mouse)
    if mouse ~= "LeftButton" then return end
    s.dragged = nil
    if not (IsAltKeyDown and IsAltKeyDown()) then return end
    local x, y = GetCursorPosition()
    local k = ah:GetEffectiveScale()
    s.dragged = true
    s.moving = { x = x / k, y = y / k, open = S.page and S.page:IsShown() }
    GameTooltip:Hide()
    if S.page then S.page:Hide() end                     -- (it comes back beside the icon's new place)
    S.PaintTab()
  end)
  b:SetScript("OnMouseUp", function(s, mouse) if mouse == "LeftButton" then drop(s) end end)
  b:SetScript("OnHide", function(s) if s.moving then s.moving.open = false; drop(s) end end)
  local t = 0
  b:SetScript("OnUpdate", function(s, el)
    if s.moving then
      if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then drop(s) else follow(s) end
      return
    end
    -- (tabs of others that come, go or move)
    t = t + el
    if t < 0.3 then return end
    t = 0
    S.PlaceTab()
  end)
end
I:On("AUCTION_HOUSE_SHOW", function() whenOpen(function()
  if not S.tab then buildTab(ahFrame()) end
  S.PlaceTab(); S.PaintTab()
end) end)
I:On("IN_SHOP_CHANGED", function() S.PaintTab() end)

I:Command("shop", "your shopping list", function() S.Toggle() end)
