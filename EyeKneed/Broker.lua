-- EyeKneed as a LibDataBroker launcher (user 2026-12-13: "Make icon compatible with ellesemere databar").
-- EllesmereUI DataBars' "Broker Plugin" block lists every LibDataBroker data object; so do Titan Panel, Bazooka,
-- ChocolateBar and friends. EyeKneed registers one named "EyeKneed" with its own icon:
--   left-click: the "I need..." list; right-click: stop what EyeKneed is leading you to, else the farm list;
--   shift-click: show / hide the EyeKneed button (on an EllesmereUI bar: fold the search box away).
-- Text: "EyeKneed", a running route's goals ("Copper Ore 12 / 20"), or where you're being led.
-- On an EllesmereUI data bar (user 2026-12-30: "Searchbar mode built into the bar but the icon has C features, but when you click it, it
-- provides the normal menu") the block is the icon, watching what runs low, and the search box beside it. EllesmereUI only draws a
-- block's icon and one line of text: the text is an empty stretch as wide as the box, and EyeKneed's own box is laid over it
-- (Menu.lua M:Dock). Which block is ours comes from the library's list of who listens to "EyeKneed"; its frames are only read, never
-- changed. Not found there (a newer EllesmereUI): icon and text as on every other bar, and EyeKneed's own bar stays on the screen.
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


-- ------------------------------------------------------------------ what runs low
-- each: state 0 fine / 1 low / 2 urgent, and the words for the tooltip; nil = nothing to say about it (not a hunter, no data yet)
local W = {}
local function limit(k)
  local d = I.db.dock
  return d and d.warn and tonumber(d.warn[k]) or 0
end
local function num(v) return type(v) == "number" and not I.Secret(v) and v or nil end
-- (the worst piece: that is the one that breaks)
function W.gear()
  if not GetInventoryItemDurability then return nil end
  local worst
  for slot = 1, 19 do
    local ok, cur, max = pcall(GetInventoryItemDurability, slot)
    cur, max = ok and num(cur) or nil, ok and num(max) or nil
    if cur and max and max > 0 and (not worst or cur / max < worst) then worst = cur / max end
  end
  if not worst then return nil end
  local lim, pct = limit("gear"), math.floor(worst * 100)
  return pct <= lim / 3 and 2 or pct < lim and 1 or 0, pct .. "%"
end
local function kindOf(id)
  local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if not (f and id) then return nil end
  local ok, _, _, _, _, _, class, sub = pcall(f, id)
  if ok then return num(class), num(sub) end
end
-- the bags once over: free slots (quivers and profession bags don't take loot), food and drink, arrows, bullets
local bags
local function countBags()
  if bags then return bags end
  local c = { free = 0, slots = 0, food = 0, [2] = 0, [3] = 0 }
  local slotsOf = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  local freeOf = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  local infoOf = C_Container and C_Container.GetContainerItemInfo
  if not (slotsOf and freeOf and infoOf) then return nil end
  for bag = 0, NUM_BAG_SLOTS or 4 do
    local n = num(slotsOf(bag)) or 0
    local free, family = freeOf(bag)
    if n > 0 and (num(family) or 0) == 0 then c.slots = c.slots + n; c.free = c.free + (num(free) or 0) end
    for slot = 1, n do
      local e = infoOf(bag, slot)
      local id = type(e) == "table" and num(e.itemID)
      if id then
        local class, sub = kindOf(id)
        local k = num(e.stackCount) or 1
        if class == 0 and sub == 5 then c.food = c.food + k elseif class == 6 and (sub == 2 or sub == 3) then c[sub] = c[sub] + k end
      end
    end
  end
  if c.slots == 0 then return nil end            -- (the bags aren't there yet: right after login)
  bags = c
  return c
end
-- a hunter's arrows or bullets, by what is in the ranged slot
local SHOOTS = { [2] = 2, [18] = 2, [3] = 3 }    -- (bow and crossbow: arrows, gun: bullets)
function W.ammo()
  if I.player.class ~= "HUNTER" or not GetInventoryItemID then return nil end
  local ok, id = pcall(GetInventoryItemID, "player", 18)
  local class, sub = kindOf(ok and num(id) or nil)
  local kind = class == 2 and SHOOTS[sub]
  local c = kind and countBags()
  if not c then return nil end
  local lim, n = limit("ammo"), c[kind]
  return lim > 0 and (n <= lim / 4 and 2 or n < lim and 1) or 0, n .. " left", kind == 2 and "Arrows" or "Bullets"
end
-- (only for those who carry some: once this character had food or drink on him, running out is worth a word)
function W.food()
  local c = countBags()
  if not c then return nil end
  if c.food > 0 then I.char.hadFood = true elseif not I.char.hadFood then return nil end
  return c.food < limit("food") and 1 or 0, c.food == 0 and "none" or c.food < limit("food") and c.food .. " left" or "Fine"
end
function W.bags()
  local c = countBags()
  if not c then return nil end
  local lim = limit("bags")
  return lim > 0 and (c.free == 0 and 2 or c.free < lim and 1) or 0, c.free .. " free"
end
-- your class trainer: the spells of the levels you gained since you last stood before one, that you don't have. ForeverDB is never
-- loaded for this, only read when it is there
local TITLE = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
local teacher, spells
local function myTeacher()
  if teacher ~= nil then return teacher end
  if not rawget(_G, "ForeverDB") or not I.Data:Load() then return nil end
  local db, best, most = I.Data.db, false, 0
  local title = (TITLE[I.player.class] or "?") .. " Trainer"
  -- (one whose window you opened goes first: that is the live list)
  local seen = I.Prof.BestRead(title)
  if seen then teacher = seen return seen end
  for id, t in pairs(db.trainer or {}) do
    local npc = db.npc[id]
    if type(t) == "table" and type(t.s) == "table" and npc and npc[2] == title then
      local f, n = I.Data:Faction(id), 0
      if f == nil or f:find(I.player.faction, 1, true) then
        for _ in pairs(t.s) do n = n + 1 end
        if n > most or (n == most and best and id < best) then best, most = id, n end
      end
    end
  end
  teacher = best
  return best
end
local talents
local function isTalent(name)
  if not talents or not next(talents) then           -- (nothing yet: asked again)
    talents = {}
    pcall(function()
      for tab = 1, GetNumTalentTabs() do for i = 1, GetNumTalents(tab) do local n = GetTalentInfo(tab, i); if type(n) == "string" then talents[n] = true end end end
    end)
  end
  return talents[name]
end
function W.spells()
  if not spells then
    local id = myTeacher()
    if not id then return nil end
    local lv = I.player.level or 1
    -- (not seen at a trainer yet: from the level you had when this was first asked - what you left out before that isn't known)
    if not I.char.trained and not I.char.trainFrom then I.char.trainFrom = lv end
    local from = I.char.trained or I.char.trainFrom
    if from >= lv then spells = 0
    else
      local ok, list = pcall(I.Prof.TeachList, id)
      if not ok or not list then return nil end
      spells = 0
      local have = {}
      for _, it in ipairs(list.knownList) do have[it.plain] = true end
      for _, it in ipairs(list.now) do
        -- (higher ranks of a talent's spell are only for those who took the talent)
        if it.level > from and (have[it.plain] or not isTalent(it.plain)) then spells = spells + 1 end
      end
    end
  end
  if spells == 0 and not I.char.trained then return nil end
  return spells > 0 and limit("spells") > 0 and 1 or 0, spells > 0 and spells .. " new" or "Nothing new"
end
I:On("TRAINER_SHOW", function()
  I.After(0.3, function()
    local key = I.UnitKey("npc")
    local id = key and tonumber(key:match("^c(%d+)$"))
    local npc = id and I.Data.db and I.Data.db.npc[id]
    if npc and npc[2] == (TITLE[I.player.class] or "?") .. " Trainer" then
      I.char.trained = I.player.level or 1
      spells = nil
    end
  end)
end)
I:On("IN_TAUGHT", function() teacher, spells = nil, nil end)
local LIST = { { "gear", "Repairs" }, { "ammo", "Arrows" }, { "food", "Food & water" }, { "bags", "Bags" }, { "spells", "Class trainer" } }
-- { { key, label, state, text } ... }, and the worst state of all
function B.Needs()
  local out, top = {}, 0
  if not (I.db and I.char) then return out, top end
  for _, e in ipairs(LIST) do
    local ok, state, text, label = pcall(W[e[1]])
    if not ok then I:Debug(state) elseif state then
      if limit(e[1]) == 0 then state = 0 end      -- (switched off: said, never warned about)
      out[#out + 1] = { key = e[1], label = label or e[2], state = state, text = text }
      top = math.max(top, state)
    end
  end
  return out, top
end
-- (the settings window)
function B.Settings(form, onoff)
  form.y = form.y - 4
  form.head("Warnings on the data bar icon")
  local function row(name, key, vals, word)
    local items = {}
    for _, v in ipairs(vals) do items[#items + 1] = { id = v, label = v == 0 and "Off" or word:format(v) } end
    form.dropdown(name, items, function() return limit(key) end, function(id) I.db.dock.warn[key] = id; B.Tick(true) end)
  end
  if rawget(_G, "EllesmereUI") then
    form.dropdown("Search box in the data bar", onoff, function() return I.db.dock.on end, function(id) I.db.dock.on = id; B.Tick(true) end)
  end
  row("Gear", "gear", { 50, 30, 20, 0 }, "below %d%%")
  row("Arrows and bullets", "ammo", { 400, 200, 100, 0 }, "below %d")
  row("Food and water", "food", { 10, 5, 3, 0 }, "below %d")
  row("Free bag slots", "bags", { 8, 4, 2, 0 }, "below %d")
  row("New spells at your trainer", "spells", { 1, 0 }, "On")
end

-- ------------------------------------------------------------------ the block on an EllesmereUI data bar
local GAP, BOX_W = 8, 190
-- an empty stretch in the text, as wide as the search box (an all clear corner of a picture of ours)
local function space(w) return ("|T%sglow:1:%d:0:0:64:64:0:1:0:1|t"):format(I.MEDIA, w) end
local found                     -- { inst, content, button, vertical, wide = there is room for the box }
local function readBlock(inst)
  if type(inst) ~= "table" or rawget(inst, "_dead") then return nil end
  local cfg, ctx, content = rawget(inst, "cfg"), rawget(inst, "ctx"), rawget(inst, "content")
  if type(cfg) ~= "table" or cfg.type ~= "ldb" or type(ctx) ~= "table" or type(ctx.IsVertical) ~= "function"
    or type(content) ~= "table" or type(content.GetChildren) ~= "function" then return nil end
  local button
  for _, f in ipairs({ content:GetChildren() }) do if f:GetObjectType() == "Button" then button = f break end end
  if not button then return nil end
  local s = type(cfg.settings) == "table" and cfg.settings or {}
  local w = tonumber(s.maxWidth)
  local vertical = ctx.IsVertical() and true or false
  local room = BOX_W
  -- (a bar that gives every block the same share: not over the neighbours)
  local slot = rawget(inst, "slot")
  if type(ctx.cfg) == "table" and ctx.cfg.sizingMode == "even" and type(slot) == "table" and slot.GetWidth then
    local have = (slot:GetWidth() or 0) / (content:GetScale() or 1) - 4
    if w and w > have or s.showLabel then room = 0 else room = math.floor(math.min(room, have - 23)) end
  end
  return { inst = inst, content = content, button = button, vertical = vertical, order = tostring(ctx.id) .. ":" .. tostring(cfg.id),
    space = room, wide = not vertical and s.showText ~= false and (not w or w >= 110) and room >= 87 }
end
local function findBlock(L)
  local cb = L.callbacks
  local events = type(cb) == "table" and cb.events
  local who = type(events) == "table" and rawget(events, "LibDataBroker_AttributeChanged_" .. NAME)
  if type(who) ~= "table" then return nil end
  local best
  for inst in pairs(who) do
    local b = readBlock(inst)
    -- (more than one: the one with room for the box, then always the same one)
    if b and (not best or (b.wide and not best.wide) or (b.wide == best.wide and b.order < best.order)) then best = b end
  end
  return best
end
-- the block's icon and the writing it uses
local function looksOf(button)
  local pad, font = 0, nil
  for _, r in ipairs({ button:GetRegions() }) do
    local kind = r:GetObjectType()
    if kind == "Texture" and pad == 0 and r:IsShown() and r:GetTexture() then pad = (r:GetWidth() or 0) + GAP
    elseif kind == "FontString" and not font then
      local f, size, flags = r:GetFont()
      if f and num(size) then font = { f, size, flags or "" } end
    end
  end
  return pad, font or { I.T.FONT, 13, "" }
end

local WHITE, GREEN, ORANGE, RED = { 1, 1, 1 }, { 0.05, 0.82, 0.62 }, { 1, 0.69, 0.25 }, { 1, 0.35, 0.35 }
local function put(k, v) if B.obj[k] ~= v then B.obj[k] = v end end    -- (LDB fires the change itself)
function B.Refresh()
  if not B.obj then return end
  local d = I.Menu.Docked()
  put("text", d and (d.box and space(d.space) or "") or textNow())
  if found then
    local _, top = B.Needs()
    local c = I.Track:Current() and GREEN or top == 2 and RED or top == 1 and ORANGE or WHITE
    put("icon", I.MEDIA .. "i_eyekneed")
    put("iconR", c[1]); put("iconG", c[2]); put("iconB", c[3])
  elseif B.obj.iconR then
    put("icon", I.MEDIA .. "icon")
    put("iconR", nil); put("iconG", nil); put("iconB", nil)
  end
end
-- is EyeKneed on a data bar, and does the box belong there now
function B.Tick(now)
  if not (B.obj and I.ready) then return end
  local L = lib()
  local ok, b = pcall(findBlock, L)
  if not ok then I:Debug(b); b = nil end
  local new = (b and b.inst) ~= (found and found.inst)
  found = b
  local want = b and I.db.dock.on and not (I.Layout and I.Layout:Active()) and not (I.Intro and I.Intro.Through and not I.Intro:Through())
  if want then
    local pad, font = looksOf(b.button)
    local h = b.content:GetHeight() or 30
    I.Menu:Dock({ content = b.content, button = b.button, box = b.wide and not I.db.dock.fold, room = b.wide, space = b.space, pad = pad, font = font,
      h = math.max(16, math.min(24, math.floor(h - 6))) })
    if not I.db.dock.told then
      I.db.dock.told = true
      I:Print("EyeKneed is on your data bar now, so its own search bar or button leaves the screen. To have it back there: click the icon, then the gear in the list.")
    end
  else
    I.Menu:Dock(nil)
  end
  local d = I.Menu.Docked()
  local is = d and (d.box and "box" .. d.space or "icon") or "off"
  if new or now ~= nil or is ~= B.was then B.was = is; B.Refresh() end
end

local function onClick(frame, button)
  if button == "RightButton" then
    if I.Track:Current() then I.Track:Stop("you")
    elseif I.Farm then I.Farm.Toggle() end
  elseif IsShiftKeyDown and IsShiftKeyDown() then
    I.Menu:ToggleButton()
  else
    I.Menu.from = type(frame) == "table" and frame.GetCenter and frame or nil
    I.Menu:Toggle()
    I.Menu.from = nil
  end
  B.Refresh()
end
local STATE = { [0] = { 1, 1, 1 }, ORANGE, { 1, 0.44, 0.44 } }
local function onTooltip(tt)
  local function pair(a, b, r, g, bl)
    if tt.AddDoubleLine then tt:AddDoubleLine(a, b, 0.72, 0.75, 0.77, r, g, bl) else tt:AddLine(a .. ": " .. b, r, g, bl) end
  end
  local led = I.Track:Current()
  local list = B.Needs()
  tt:AddLine("EyeKneed", 0.31, 0.82, 0.77)
  local name, info = I.Menu.RouteNow()
  if name then pair(led and not (I.Run and I.Run.Current and I.Run.Current()) and led.what or name, info or "", GREEN[1], GREEN[2], GREEN[3]) end
  if #list > 0 then
    tt:AddLine(" ")
    tt:AddLine("You need", 1, 1, 1)
    for _, e in ipairs(list) do local c = STATE[e.state]; pair(e.label, e.text, c[1], c[2], c[3]) end
  end
  tt:AddLine(" ")
  tt:AddLine("Left-click: what do you need?", 1, 1, 1)
  tt:AddLine(led and "Right-click: stop leading me" or "Right-click: farm list", 1, 1, 1)
  local d = I.Menu.Docked()
  if d and not d.room then return end
  tt:AddLine(d and (I.db.dock.fold and "Shift-click: show the search box" or "Shift-click: hide the search box")
    or "Shift-click: show / hide the EyeKneed button", 0.6, 0.6, 0.6)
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
  if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(0.5, function() B.Tick() end)
    C_Timer.NewTicker(2, B.Refresh)
  end
  return true
end

-- (at login every addon - and so whichever copy of the library wins - is loaded)
I:On("PLAYER_LOGIN", function() B.Register() end)
I:On("IN_READY", function() B.Register(); B.Tick() end)          -- (at once: the bar on the screen doesn't flash first)
I:On("IN_RUN_DONE", function() B.Refresh() end)
I:On("BAG_UPDATE_DELAYED", function() bags = nil; B.Refresh() end)
for _, ev in ipairs({ "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB" }) do I:On(ev, function() spells = nil end) end
I:On("IN_AIM", function() B.Refresh() end)
I:On("IN_STOPPED", function() B.Refresh() end)
