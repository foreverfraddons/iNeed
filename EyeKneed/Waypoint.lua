-- EyeKneed map pin (from Questicus' Waypoint.lua): puts the game's own waypoint on what you're being led
-- to, so it shows on the world map, the minimap and in the world (Beacon.lua).
-- Your own pins win, the way they do in Questicus: a pin you put on the map (or a map link in chat)
-- while EyeKneed is leading you somewhere is left alone; when it's gone, EyeKneed's pin comes back.
-- With Questicus installed the pin is handed to it as "one of your own pins", so its route doesn't put
-- its step's pin over EyeKneed's, and goes back to its route when EyeKneed is done.
local I = EyeKneed
local D = I.Data
local W = {}
I.Waypoint = W

local setAt                 -- { m, x, y } of the waypoint EyeKneed put down itself
local want                  -- { pt, label } what EyeKneed wants pinned right now

local function canPin(map)
  if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
  if C_Map.CanSetUserWaypointOnMap then
    local ok, can = pcall(C_Map.CanSetUserWaypointOnMap, map)
    return ok and can
  end
  return true
end
local function track()
  local on = C_SuperTrack and C_SuperTrack.IsSuperTrackingUserWaypoint and C_SuperTrack.IsSuperTrackingUserWaypoint()
  -- (super tracking set again makes the game rebuild its quest log, so only when it isn't on already)
  if not on and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
    pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
  end
end
local function current()
  local wp = C_Map and C_Map.GetUserWaypoint and C_Map.GetUserWaypoint()
  if not wp or not wp.position then return end
  local x, y = wp.position.x, wp.position.y
  if wp.position.GetXY then x, y = wp.position:GetXY() end
  return wp.uiMapID, x, y
end
local function same(m, x, y, m2, x2, y2)
  return m and m == m2 and math.abs(x - x2) < 0.0005 and math.abs(y - y2) < 0.0005
end
-- Questicus' own pin keeper, when it is running
local function theirs()
  local Q = _G.Questicus
  local QW = Q and Q.Waypoint
  return (QW and QW.PinUser and QW.Dismiss) and QW or nil
end

-- is the waypoint on the map the one EyeKneed put there?
function W:IsOurs()
  local m, x, y = current()
  return m and setAt and same(m, x, y, setAt.m, setAt.x, setAt.y) or false
end

local function put(pt, label)
  local map, mx, my = D:MapPos(pt)
  if not map or not canPin(map) then return false end
  setAt = { m = map, x = mx, y = my, t = GetTime and GetTime() or 0 }
  local QW = theirs()
  if QW then
    local ok, res = pcall(QW.PinUser, QW, map, mx, my, label, true)
    if ok and res then return true end
  end
  local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, mx, my))
  if ok then track() end
  return ok
end

-- pin a point (a world point from Data). Returns true when pinned.
function W:Pin(pt, label)
  if not pt then return false end
  want = { pt = pt, label = label }
  W.foreign = nil
  return put(pt, label)
end

-- EyeKneed is done with it: its own pin goes (yours, or Questicus' route pin, stays)
function W:Clear()
  want = nil
  W.foreign = nil
  if W:IsOurs() then
    local QW = theirs()
    if QW and QW.manual then pcall(QW.Dismiss, QW)            -- back to Questicus' route
    elseif C_Map and C_Map.ClearUserWaypoint then pcall(C_Map.ClearUserWaypoint) end
  end
  setAt = nil
end

-- pins put down some other way while EyeKneed is leading you: yours win; EyeKneed's comes back after
I:On("USER_WAYPOINT_UPDATED", function()
  I.After(0, function()
    if not want then return end
    local m, x, y = current()
    if m and setAt and same(m, x, y, setAt.m, setAt.x, setAt.y) then return end    -- EyeKneed's own
    if m then
      W.foreign = true                       -- a pin of yours (or the route's): left alone
      return
    end
    -- no pin any more: yours was cleared -> EyeKneed's again; EyeKneed's was cleared by hand -> it stays off
    -- (the arrow and the line still lead you; a new target pins again)
    if W.foreign then
      W.foreign = nil
      I.After(0.3, function() if want and not current() then put(want.pt, want.label) end end)
    end
  end)
end)
