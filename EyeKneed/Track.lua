-- EyeKneed tracking (r53): EverArrow leads the way.
-- User (2026-12-12): "Eyeneed should only be using everarrow for navigation, there is no need for a seperate
-- system, ship ever arrow with eyeneed". EverArrow ships in EyeKneed's package and is a required dependency.
-- Every place EyeKneed sends you to is handed to EverArrow as a target (source "EyeKneed"), and EverArrow does
-- the rest: the way round walls and up stairs (ForeverDB_Nav), flights, boats and your hearthstone, the
-- arrow, the heads up, the line on the maps, the pin and the marker in the world.
-- EyeKneed keeps only what it is pointing at (TK:Current) and, for its farming routes, when you reach a stop.
-- TK:Aim{ pt, label, key, npcName, icon, radius, mode, stay } / TK:Stop(why) / TK.onReach(aim, how)
local I = EyeKneed
local D = I.Data
local TK = {}
I.Track = TK

local aim
TK.onReach = nil

local function EA()
  local e = rawget(_G, "EverArrow")
  if type(e) == "table" and type(e.SetTarget) == "function" and type(e.ClearTarget) == "function" then return e end
end
TK.EA = EA
-- EverArrow's walking map (ForeverDB_Nav reader) and way-finder, for EyeKneed's farming routes (Routes.lua)
do
  local e0 = EA()
  if e0 then I.Mesh = e0.Mesh; I.Nav = e0.Nav end
end
-- (always, with EverArrow loaded - kept for callers that ask)
function TK:Handed() return EA() ~= nil end

local hooked
local function hook(e)
  if hooked or not e then return end
  hooked = true
  if e.RegisterProvider then pcall(e.RegisterProvider, e, "EyeKneed", 60) end   -- (over quests and TomTom; your own pin still wins)
  if e.RegisterCallback then
    pcall(e.RegisterCallback, e, "STOPPED", function(tg, why)
      if not (aim and type(tg) == "table" and tg.source == "EyeKneed") then return end
      if why == "arrived" then
        if TK.onReach then pcall(TK.onReach, aim, "near") else TK:Stop("arrived", true) end
      elseif why == "you" or why == "cleared" or why == "replaced" then
        TK:Stop(why == "you" and "you" or "everarrow", true)
      end
    end)
  end
end
I:On("PLAYER_LOGIN", function() I.After(1, function() hook(EA()) end) end)

-- ------------------------------------------------------------------ public
-- point at something: { pt, label, key ("c123" / "o456"), npcName, icon, radius, mode ("guide" / "waypoint"), stay }
function TK:Aim(a)
  local e = EA()
  if not e then
    I:Print("|cffff6152EverArrow isn't loaded - it leads the way for EyeKneed. Turn it on in the AddOns list.|r")
    return false
  end
  hook(e)
  -- (a fresh target each time: the same place again after you stopped it in EverArrow would stay stopped)
  aim = nil
  pcall(e.ClearTarget, e, "EyeKneed")
  aim = a
  local key = type(a.key) == "string" and a.key:match("^[co]%d+$") and a.key or nil   -- (an NPC / object: EverArrow lights it up)
  local ok, res, why = pcall(e.SetTarget, e, { source = "EyeKneed", pt = a.pt, title = a.label, key = key,
    npcName = a.npcName, icon = a.icon, mode = a.mode or "smart", stay = a.stay, quiet = true })
  if not ok or res == false then
    aim = nil
    I:Print("EverArrow couldn't lead there" .. (why and (": " .. tostring(why)) or (not ok and (": " .. tostring(res)) or "")) .. ".")
    return false
  end
  I:Fire("IN_AIM", a)
  return true
end
function TK:Current() return aim end
function TK:Stop(why, fromEverArrow)
  if not aim then return end
  aim = nil
  TK.onReach = nil
  local e = EA()
  if e and not fromEverArrow then pcall(e.ClearTarget, e, "EyeKneed") end
  I:Fire("IN_STOPPED", why)
end

-- ------------------------------------------------------------------ being there (farming route stops: stay = true)
local driver = CreateFrame("Frame")
local acc = 0
driver:SetScript("OnUpdate", function(_, el)
  if not (aim and aim.stay and TK.onReach) then return end
  acc = acc + el
  if acc < 0.25 then return end
  acc = 0
  local here = D:PlayerPos()
  -- (right under or over it on another floor isn't there: EverArrow's floors - any building, 2026-12-14)
  local F = EverArrow and EverArrow.Floors
  if here and here.i == aim.pt.i and D.Dist(here, aim.pt) <= (aim.radius or 6) and not I.OnTaxi()
    and not (F and F.Elsewhere and F.Elsewhere(here, aim.pt)) then
    pcall(TK.onReach, aim, "near")
  end
end)
-- talking to it is being there
for _, ev in ipairs({ "GOSSIP_SHOW", "MERCHANT_SHOW", "TRAINER_SHOW", "BANKFRAME_OPENED", "MAIL_SHOW",
  "PET_STABLE_SHOW", "AUCTION_HOUSE_SHOW", "QUEST_GREETING", "CONFIRM_BINDER", "TAXIMAP_OPENED" }) do
  I:On(ev, function()
    if not (aim and TK.onReach) then return end
    local here = D:PlayerPos()
    local npc = I.UnitKey("npc")
    local key = npc or I.UnitKey("target")
    -- (somebody else beside him isn't him)
    if npc and type(aim.key) == "string" and aim.key:find("^c%d") and npc:find("^c%d") and npc ~= aim.key then return end
    if (aim.key and key == aim.key) or (here and here.i == aim.pt.i and D.Dist(here, aim.pt) < 20) then
      pcall(TK.onReach, aim, "talk")
    end
  end)
end

-- ------------------------------------------------------------------ send you somewhere
-- mode: "waypoint" (straight to it) or "guide" (EverArrow plans the trip: flights, boats, hearthstone)
local function arrivedSound()
  if I.db.sound ~= false and PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.MAP_PING or 3175) end
end
function I:Go(c, mode, sure)
  if not (c and c.pt) then return end
  -- reputation check first (Catalog's C.RepBlock): say why before sending you to someone who won't deal with you
  if not sure and c.id and I.Catalog and I.Catalog.RepBlock then
    local why = c.repBlock or I.Catalog.RepBlock(c.id, c.repItem)
    if why and I.Teach and I.Teach.Confirm then
      I.Teach:Confirm(why .. ".\nGo to " .. c.name .. " anyway?", "Go anyway", function() I:Go(c, mode, true) end,
        nil, "Not now")
      return true
    elseif why then
      I:Print("|cffff6152" .. why .. ".|r")
    end
  end
  TK:Stop("new")
  local key = (c.id and ("c" .. c.id)) or c.key
  local ok = TK:Aim({ pt = c.pt, label = c.name, what = c.what, key = key, icon = c.icon,
    npcName = c.npcName or (c.key and c.key:sub(1, 1) == "c" and c.name) or nil,
    mode = mode == "waypoint" and "waypoint" or "guide" })
  if not ok then return false end
  TK.onReach = function()
    TK:Stop("arrived")
    arrivedSound()
    if mode == "waypoint" then I:Print("You're there: |cffe0b04a" .. c.name .. "|r.") end       -- (led there step by step: EverArrow says it)
  end
  I:Print((mode == "waypoint" and "Waypoint: " or "Leading you to ") .. "|cffe0b04a" .. c.name .. "|r"
    .. (D:ZoneName(c.pt) and (" in " .. D:ZoneName(c.pt)) or "") .. " (EverArrow).")
  return true
end
