-- EyeKneed: core namespace, saved variables, events, player info, helpers.
-- "I need repairs / food / an innkeeper / a flight master / my trainer ...": one button, a short list,
-- and EverArrow (shipped with EyeKneed) leads you there: the way, flights, boats, hearthstone, arrow and map line.
local ADDON = ...
local I = {}
_G.EyeKneed = I
I.name = ADDON or "EyeKneed"
I.version = "1.6.73"
I.REV = 92
I.MEDIA = "Interface\\AddOns\\EyeKneed\\Media\\"

-- an item's name, link, ... (WoW Forever has it in C_Item only: the old global is gone)
function I.ItemInfo(item)
  local f = C_Item and C_Item.GetItemInfo or GetItemInfo
  if f and item then return f(item) end
end

-- WoW 12 "secret" values (GUIDs / names in some situations): never touch them as strings
function I.Secret(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) or false end
function I.ParseGUID(guid)
  if type(guid) ~= "string" or I.Secret(guid) then return end
  local ok, kind, _, _, _, _, id = pcall(strsplit, "-", guid)
  if not ok or I.Secret(kind) then return end
  return kind, tonumber(id)
end
function I.UnitGUID(unit)
  if not UnitGUID then return end
  local ok, g = pcall(UnitGUID, unit)
  if ok and not I.Secret(g) then return g end
end
-- "c123" / "o123" for the npc / object a unit is, or nil
function I.UnitKey(unit)
  local kind, id = I.ParseGUID(I.UnitGUID(unit))
  if not id then return end
  if kind == "Creature" or kind == "Vehicle" then return "c" .. id end
  if kind == "GameObject" then return "o" .. id end
end
function I.OnTaxi() return UnitOnTaxi and UnitOnTaxi("player") and true or false end
function I.InCombat() return InCombatLockdown and InCombatLockdown() and true or false end

-- ------------------------------------------------------------------ events
local ev = CreateFrame("Frame")
local handlers = {}
function I:On(event, fn)
  local list = handlers[event]
  if not list then
    list = {}
    handlers[event] = list
    -- (our own messages start with "IN_"; anything else is a game event)
    if event:sub(1, 3) ~= "IN_" then pcall(ev.RegisterEvent, ev, event) end
  end
  list[#list + 1] = fn
end
function I:Fire(event, ...)
  local list = handlers[event]
  if not list then return end
  for i = 1, #list do
    local ok, err = pcall(list[i], ...)
    if not ok then I:Debug("error in " .. event .. ": " .. tostring(err)) end
  end
end
ev:SetScript("OnEvent", function(_, event, ...) I:Fire(event, ...) end)

function I.After(sec, fn)
  if C_Timer and C_Timer.After then C_Timer.After(sec, fn) else fn() end
end
-- work in small bites (user 2026-12-26: "The game is also lagging REALLY bad when I search anything up"): fn runs a few ms a frame - it
-- calls I.Tick() where it can pause (never inside a pcall or a sort). j = I.Slice(fn, done): done(ok) at the end; j:Finish() = the rest at
-- once; j:Stop(). light: nothing in it may load the full database (D:Full).
local jobs, jobFrame, active, since = {}, nil, nil, 0
local SLICE = 4
local function clock() return debugprofilestop and debugprofilestop() or 0 end
function I.Tick()
  if active and not active.whole and coroutine.running() == active.co and clock() - since > SLICE then coroutine.yield() end
end
-- (nothing more this frame)
function I.Pause() if active and not active.whole and coroutine.running() == active.co then coroutine.yield() end end
local function step(j)
  local was, light = active, I.Data and I.Data.light
  active, since = j, clock()
  if I.Data then I.Data.light = j.light or light end
  local ok, err = coroutine.resume(j.co)
  if I.Data then I.Data.light = light end
  active = was
  if ok and coroutine.status(j.co) ~= "dead" then return end
  j.over = true
  for k = #jobs, 1, -1 do if jobs[k] == j then table.remove(jobs, k) end end
  if not ok then I:Debug("background work: " .. tostring(err)) end
  if j.done then j.done(ok) end
end
function I.Slice(fn, done, light)
  local j = { co = coroutine.create(fn), done = done, light = light }
  function j:Finish() self.whole = true; while not self.over do step(self) end end
  function j:Stop() self.over = true; for k = #jobs, 1, -1 do if jobs[k] == self then table.remove(jobs, k) end end end
  jobs[#jobs + 1] = j
  if not jobFrame then
    jobFrame = CreateFrame("Frame")
    jobFrame:SetScript("OnUpdate", function(s)
      if #jobs == 0 then s:Hide() return end
      -- (one bite a frame, whoever's turn it is)
      local k = table.remove(jobs, 1)
      jobs[#jobs + 1] = k
      step(k)
    end)
  end
  jobFrame:Show()
  return j
end
-- run fn once, `sec` after the first call with this key
local pending = {}
function I.Throttle(key, sec, fn)
  if pending[key] then return end
  pending[key] = true
  I.After(sec, function() pending[key] = nil; fn() end)
end

-- ------------------------------------------------------------------ output
function I:Print(msg)
  if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff4fd1c5Eye|r|cffe0b04aKneed|r: " .. tostring(msg)) end
end
function I:Debug(msg)
  if EyeKneedDB and EyeKneedDB.debug then I:Print("|cff888888" .. tostring(msg) .. "|r") end
end
function I.Money(c)
  c = math.floor((tonumber(c) or 0) + 0.5)
  -- (the game's own coin icons when it offers them)
  local f = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
  if f then
    local ok, str = pcall(f, c)
    if ok and type(str) == "string" and not I.Secret(str) then return str end
  end
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = "|cffffd700" .. g .. "g|r" end
  if s > 0 then out[#out + 1] = "|cffc7c7cf" .. s .. "s|r" end
  if k > 0 or #out == 0 then out[#out + 1] = "|cffeda55f" .. k .. "c|r" end
  return table.concat(out, " ")
end
function I.Yards(d)
  if not d then return "" end
  if d >= 1000 then return ("%.1fk yd"):format(d / 1000) end
  return ("%d yd"):format(math.floor(d + 0.5))
end
function I.Time(sec)
  sec = math.floor((sec or 0) + 0.5)
  if sec >= 60 then return ("%d min"):format(math.floor(sec / 60 + 0.5)) end
  return sec .. " s"
end

-- text: English as written. I.L["phrase"] / I.L("format %s", ...) - the shape Questicus' code expects,
-- so a language pack can slot in later.
I.L = setmetatable({}, {
  __index = function(_, k) return k end,
  __call = function(_, fmt, ...) return select("#", ...) > 0 and fmt:format(...) or fmt end,
})

-- ------------------------------------------------------------------ saved variables
local DEFAULT_GLOBAL = {
  debug = false,
  button = { shown = true, locked = false, scale = 1 },   -- the EyeKneed button (Menu.lua)
  bar = { on = true, w = 340, scale = 1 },                -- the search bar in its place (+ at, menuAt); new characters start with it (r92)
  arrow = { shown = true, locked = false, scale = 1, style = 1, side = "left" },    -- the direction arrow (Track.lua)
  guide = { scale = 1 },                                  -- the step card (Guide.lua)
  minimap = { hide = false, angle = 232 },                -- minimap button (Host.lua)
  collect = true,          -- learn the ground you walk for the pathing (EyeKneedCollect)
  -- the in-world waypoint marker (Beacon.lua; the same settings as Questicus')
  beacon = {
    on = true, waypoint = true, pinpoint = true, navigator = true,
    beam = true, beamAlpha = 0.7, footer = true, info = "all", footerAlpha = 1, subAlpha = 0.8,
    scale = 1, worldScale = true, minScale = 0.6, maxScale = 1.2, alpha = 1,
    pinpointAt = 60, hideAt = 4, ppInfo = true, ppExtended = true, ppIcon = true, ppScale = 1,
    navArrow = true, navIcon = true, navScale = 1, navArrowScale = 1,
    rightClear = true, fadeHover = true, alwaysShow = false, meters = false,
    customColor = false, tintIcon = true,
    sound = true, proximity = true, proxDist = 20, sounds = {},
  },
  line = true,             -- the way drawn on the world map and the minimap
  glow = true,             -- light the target up when you're close
  plates = true,           -- ... by showing friendly name plates while you're close to it (put back after)
  sound = true,
  -- learned in game (this account): who repairs, who sells food / drink, what trainers charge
  -- how it looks (the settings panel, Menu.lua): theme, panel transparency, borders, corners, the
  -- slim list, the sizes of the list and the detail window
  look = { theme = "classic", alpha = 1, border = "theme", square = false, compact = false, menuScale = 1, winScale = 1,
    grid = true, snap = false, gridSize = 32 },      -- (+ menuAt, winAt: spots given in the layout mode)
  hidden = {},             -- rows of the list you slid away: [order key] = true
  shown = {},              -- rows that aren't for this character but you brought into the list anyway
  repair = {},             -- [npc] = true / false   (MERCHANT_SHOW: CanMerchantRepair)
  sells = {},              -- [npc] = { food = true, drink = true }
  rankCost = {},           -- [skill line] = { [rank 1-4] = copper }   (profession trainers)
  teaches = {},            -- [npc] = the highest profession rank seen in his list
}
local DEFAULT_CHAR = {
  taxi = {},               -- flight masters this character knows (read when a flight map opens)
  recipes = {},            -- recipe names seen in your profession windows (lower case)
  -- hearth = { i, x, y, name }   where your hearthstone takes you (learned when you set / use it)
  -- mountSpeed = yards a second, the fastest seen while mounted
}

local function fill(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then dst[k] = {} end
      fill(dst[k], v)
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
  return dst
end
I.fill = fill

I.player = { faction = "H", class = "WARRIOR", classID = 1, className = "Warrior", level = 1 }
local CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
I.CLASS_ID = CLASS_ID
local function readPlayer()
  local p = I.player
  local f = UnitFactionGroup and UnitFactionGroup("player")
  if f == "Alliance" then p.faction = "A" elseif f == "Horde" then p.faction = "H" end
  if UnitClass then
    local name, token, id = UnitClass("player")
    if token then p.class = token; p.classID = CLASS_ID[token] or id or p.classID; p.className = name or token end
  end
  p.level = (UnitLevel and UnitLevel("player")) or p.level
  if type(p.level) ~= "number" or I.Secret(p.level) then p.level = 1 end
end
I.ReadPlayer = readPlayer

-- each character has its own settings and lists (user 2026-12-24: "each character should have their own identity for
-- everything"): these live in EyeKneedChar.set. What was learned about the world (prices, vendors, trainers, flight
-- costs) stays shared by the account: it's the same for everybody.
local PERSONAL = {}
for k in ("button bar arrow guide minimap collect beacon line glow plates sound look hidden shown order runAt goalAt favs farm runs ahscan ahtip introDone hideTipSeen"):gmatch("%a+") do PERSONAL[k] = true end
I.PERSONAL = PERSONAL
local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end
-- a character's first time: it starts from the settings the account had (EyeKneedDB keeps them as they were, for the
-- next new character); the farm list and the finished runs go to the first character only
local function ownSettings(played)
  local c, g = EyeKneedChar, EyeKneedDB
  if type(c.set) ~= "table" then
    c.set = {}
    for k in pairs(PERSONAL) do if k ~= "farm" and k ~= "runs" and k ~= "bar" then c.set[k] = copy(g[k]) end end
    if type(g.farm) == "table" and #g.farm > 0 then I.tookFarm = #g.farm end
    c.set.farm, c.set.runs, g.farm, g.runs = g.farm, g.runs, nil, nil
  end
  -- (user 2026-12-26: "Search bar mode should be default". A character that has been played with EyeKneed keeps the button it knows)
  if type(c.set.bar) ~= "table" then c.set.bar = { on = not played } end
  local def = {}
  for k, v in pairs(DEFAULT_GLOBAL) do if PERSONAL[k] then def[k] = v end end
  fill(c.set, def)
end
local view = setmetatable({}, {
  __index = function(_, k) if PERSONAL[k] then return EyeKneedChar.set[k] end return EyeKneedDB[k] end,
  __newindex = function(_, k, v) if PERSONAL[k] then EyeKneedChar.set[k] = v else EyeKneedDB[k] = v end end,
})

function I:InitDB()
  local played = type(EyeKneedChar) == "table" and next(EyeKneedChar) ~= nil
  EyeKneedDB = fill(EyeKneedDB or {}, DEFAULT_GLOBAL)
  EyeKneedChar = fill(EyeKneedChar or {}, DEFAULT_CHAR)
  -- what EyeKneed learns about the ground as you walk (account): trail, zcross, pathk, avoid
  EyeKneedCollect = type(EyeKneedCollect) == "table" and EyeKneedCollect or {}
  ownSettings(played)
  I.db, I.char = view, EyeKneedChar
  -- (once: the flight masters read off the world map were all of them, learned or not - EverArrow keeps the real list)
  if I.char.taxiV ~= 2 then I.char.taxi = {}; I.char.taxiV = 2 end
end

I:On("ADDON_LOADED", function(name)
  if name ~= I.name then return end
  I:InitDB()
  I:Fire("IN_LOADED")
end)
I:On("PLAYER_LOGIN", function()
  if not I.db then I:InitDB() end
  readPlayer()
  I.ready = true
  if I.tookFarm then
    I:Print(("Every character has its own settings and lists now. The farm list you had (%d) is on this character."):format(I.tookFarm))
    I.tookFarm = nil
  end
  I:Fire("IN_READY")
end)
I:On("PLAYER_LEVEL_UP", function(level)
  if type(level) == "number" then I.player.level = level else readPlayer() end
end)

-- ------------------------------------------------------------------ slash
local commands, order = {}, {}
function I:Command(word, help, fn)
  commands[word] = { help = help, fn = fn }
  order[#order + 1] = word
end
SLASH_EYEKNEED1 = "/eyekneed"
SLASH_EYEKNEED2 = "/need"
SlashCmdList.EYEKNEED = function(msg)
  msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local word, rest = msg:match("^(%S*)%s*(.-)$")
  local c = commands[(word or ""):lower()]
  if c then c.fn(rest or "") return end
  if msg == "" then
    if I.Menu then I.Menu:Toggle() end
    return
  end
  if msg:lower() == "help" or msg == "?" then
    I:Print("/eyekneed - open the list.  /eyekneed <words> - search (\"/eyekneed expert leatherworking\").")
    for _, w in ipairs(order) do I:Print("/eyekneed " .. w .. " - " .. commands[w].help) end
    return
  end
  -- anything else is a search
  if I.Menu then I.Menu:Open(msg) end
end
