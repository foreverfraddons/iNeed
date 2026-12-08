-- EyeKneed in EllesmereUI's Unlock Mode (user 2026-12-08: "if Ellesmere is installed allow unlock mode to
-- move the UI elements around, but label them clearly so the user knows what they belong to (EyeKneed)").
-- Only EllesmereUI's documented API (AddOns\EllesmereUI\PLUGINS_API.md): EllesmereUI.MakeUnlockElement,
-- :RegisterUnlockElements(list, "EyeKneed"), :RegisterUnlockModeListener("EyeKneed", fn). Every call is
-- checked and pcall'd; nothing happens without EllesmereUI. Spots are kept where EyeKneed keeps them, so
-- EyeKneed's own layout mode and Unlock Mode move the same things. Every mover says "EyeKneed: ...", in
-- its own "EyeKneed" group. The arrow is left out while EverArrow has it (EverArrow registers its own).
local I = EyeKneed
local E = {}
I.Ellesmere = E
local FOLDER = "EyeKneed"

local function EUI()
  if rawget(_G, "EUI_CLIENT_BLOCKED") then return nil end
  local e = rawget(_G, "EllesmereUI")
  return type(e) == "table" and e or nil
end
function E.On() return EUI() ~= nil end

-- the real frame of each element, built when it isn't there yet
local FRAMES = {
  button = function() return _G.EyeKneedButton end,
  menu = function()
    if not _G.EyeKneedMenu and I.Menu then pcall(I.Menu.Open, I.Menu); pcall(I.Menu.Close, I.Menu) end
    return _G.EyeKneedMenu
  end,
  arrow = function() return I.Track.Frame and I.Track.Frame() or _G.EyeKneedArrow end,
  guide = function() return I.Guide.Frame and I.Guide.Frame() or _G.EyeKneedGuide end,
}
local HIDDEN = {
  button = function() return not I.db.button.shown end,
  arrow = function() return (I.Track.Handed and I.Track:Handed()) or I.db.arrow.shown == false end,
}

local function sizeOf(el, f)
  if el.size then return el.size() end
  if f and f.GetSize then
    local w, h = f:GetSize()
    if w and w > 0 then return w, h end
  end
  return el.w, el.h
end

local registered
function E.Register()
  local e = EUI()
  local LM = I.Layout
  if registered or not (e and e.RegisterUnlockElements and e.MakeUnlockElement and LM and LM.ELEMS) then return end
  registered = true
  local list = {}
  for i, el in ipairs(LM.ELEMS) do
    local getF = FRAMES[el.key]
    if getF then                         -- (the detail window only exists while it is open: not a mover)
      local opts = {
        key = "EyeKneed_" .. el.key,
        label = "EyeKneed: " .. el.label,
        group = "EyeKneed",
        order = i,
        noInitHook = true,               -- (EyeKneed places its frames itself)
        getFrame = function() local ok, f = pcall(getF); return ok and f or nil end,
        getSize = function() local ok, f = pcall(getF); return sizeOf(el, ok and f or nil) end,
        isHidden = function() local h = HIDDEN[el.key]; return h and h() or false end,
        loadPos = function()
          local at = el.get()
          if not (at and at[1]) then return nil end
          return { point = at[1], relPoint = at[1], x = at[2] or 0, y = at[3] or 0 }
        end,
        savePos = function(_, point, relPoint, x, y)
          if not point then return end
          local ok, f = pcall(getF)
          f = ok and f or nil
          if f then
            -- put it there, then keep the spot the way EyeKneed keeps every spot moved in its layout mode
            pcall(function()
              f:ClearAllPoints()
              f:SetPoint(point, UIParent, relPoint or point, x or 0, y or 0)
            end)
            local s = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
            local left, top = f:GetLeft(), f:GetTop()
            if left and top then
              local sc = el.scale() or 1
              el.set({ "TOPLEFT", left * s / sc, (top * s - (UIParent:GetHeight() or 900)) / sc })
              return
            end
          end
          el.set({ point, x or 0, y or 0 })
        end,
        clearPos = function() el.set(nil) end,
        applyPos = function() if LM.Apply then pcall(LM.Apply, el) end end,
      }
      local ok, made = pcall(e.MakeUnlockElement, opts)
      list[#list + 1] = (ok and type(made) == "table") and made or opts
    end
  end
  pcall(e.RegisterUnlockElements, e, list, FOLDER)
  -- while Unlock Mode is open: the list open and the arrow / step card with an example, so you see what you move
  if e.RegisterUnlockModeListener then
    pcall(e.RegisterUnlockModeListener, e, FOLDER, function(active)
      E.unlock = active and true or nil
      if active then
        if LM:Active() then LM:Leave() end
        if I.Intro and I.Intro.Active and I.Intro:Active() then I.Intro:Stop() end
        LM.PreviewAll(true)
      else
        LM.PreviewAll(false)
        for _, el in ipairs(LM.ELEMS) do if LM.Apply then pcall(LM.Apply, el) end end
      end
    end)
  end
end

-- EllesmereUI loads before or after EyeKneed: try at login and once more a little later
I:On("PLAYER_LOGIN", function() I.After(2, function() pcall(E.Register) end) end)
I:On("ADDON_LOADED", function(name) if name == "EllesmereUI" then I.After(1, function() pcall(E.Register) end) end end)
