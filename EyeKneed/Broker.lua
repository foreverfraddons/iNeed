-- EyeKneed as a LibDataBroker launcher (user 2026-12-13: "Make icon compatible with ellesemere databar").
-- EllesmereUI DataBars' "Broker Plugin" block lists every LibDataBroker data object; so do Titan Panel, Bazooka,
-- ChocolateBar and friends. EyeKneed registers one named "EyeKneed" with its own icon:
--   left-click: the "I need..." list; right-click: stop what EyeKneed is leading you to, else the farm list;
--   shift-click: show / hide the EyeKneed button.
-- Text: "EyeKneed", a running route's goals ("Copper Ore 12 / 20"), or where you're being led.
-- The library is not shipped with EyeKneed: EllesmereUI ships it (and loads first - OptionalDeps), as do most
-- bars; without one, nothing happens here and the minimap button stays the way in.
local I = EyeKneed
local B = {}
I.Broker = B
local NAME = "EyeKneed"

local function lib()
  local LS = rawget(_G, "LibStub")
  if not LS then return nil end
  local ok, l = pcall(LS.GetLibrary, LS, "LibDataBroker-1.1", true)
  return ok and l or nil
end

local function textNow()
  local U = I.Run
  local r = U and U.Current and U.Current()
  if r and r.goals and U.GoalsText then
    local t = U.GoalsText(r, "  ")
    if t ~= "" then return t end
  end
  local cur = I.Track and I.Track.Current and I.Track:Current()
  if cur and (cur.label or cur.name) then return "-> " .. (cur.label or cur.name) end
  return NAME
end

function B.Refresh()
  if not B.obj then return end
  local t = textNow()
  if B.obj.text ~= t then B.obj.text = t end    -- (LDB fires the change itself)
end

local function onClick(frame, button)
  if button == "RightButton" then
    if I.Track:Current() then I.Track:Stop("you")
    elseif I.Farm then I.Farm.Toggle() end
  elseif IsShiftKeyDown and IsShiftKeyDown() then
    I.Menu:ShowButton(not I.db.button.shown)
  else
    I.Menu.from = type(frame) == "table" and frame.GetCenter and frame or nil
    I.Menu:Toggle()
    I.Menu.from = nil
  end
  B.Refresh()
end
local function onTooltip(tt)
  tt:AddLine("EyeKneed", 0.31, 0.82, 0.77)
  local t = textNow()
  if t ~= NAME then tt:AddLine(t, 1, 0.82, 0) end
  tt:AddLine("Left-click: what do you need?", 1, 1, 1)
  tt:AddLine(I.Track:Current() and "Right-click: stop leading me" or "Right-click: farm list", 1, 1, 1)
  tt:AddLine("Shift-click: show / hide the EyeKneed button", 0.6, 0.6, 0.6)
end

function B.Register()
  if B.obj then return true end
  local L = lib()
  if not L then return false end
  local obj = L:GetDataObjectByName(NAME)
  if not obj then
    local ok, o = pcall(L.NewDataObject, L, NAME, {
      type = "launcher",
      label = NAME,
      text = NAME,
      icon = I.MEDIA .. "icon",
      OnClick = onClick,
      OnTooltipShow = onTooltip,
    })
    obj = ok and o or nil
  end
  if not obj then return false end
  B.obj = obj
  B.Refresh()
  if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(2, B.Refresh) end
  return true
end

-- (at login every addon - and so whichever copy of the library wins - is loaded)
I:On("PLAYER_LOGIN", function() B.Register() end)
I:On("IN_READY", function() B.Register() end)
I:On("IN_RUN_DONE", function() B.Refresh() end)
I:On("BAG_UPDATE_DELAYED", function() B.Refresh() end)
