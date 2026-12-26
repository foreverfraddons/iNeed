-- EyeKneed crafting (user 2026-12-08): "Check all the professions for crafting popular items, things used in profession
-- cooldowns etc, do some research - players should be able to open their profession, look at what's needed and find
-- it through EyeKneed."
--   * the profession window (WoW Forever: ProfessionsFrame, like Retail) gets an "EyeKneed: materials" button
--     beside the recipe's reagents. It opens the materials window: every reagent with what you have / need and
--     how to get it - vendors, a farming route, made by a recipe, dropped by creatures, the auction house price -
--     with "Find" (EyeKneed's list, searching it) and "+" (the shopping list, what's missing).
--   * search: a crafted item ("Arcanite Bar", "Mooncloth", "Thorium Bar") gets a "Make: X" row - the recipe, its
--     materials window.
--   * profession cooldowns (WoW Forever: Transmute: Arcanite / Legionite 47 h, the element transmutes 23 h,
--     Mooncloth 95 h - Kami Labs / Timesaver, Nov-Dec 2026; the durations come from ForeverDB's spell table):
--     tracked per character when you craft them or open the profession window; "Profession cooldowns" in the
--     search lists them - ready or when, and their materials.
-- Data: ForeverDB `smake` (what a recipe makes), `sla` (which profession), ForeverDB_Full `spell` (reagents, cooldown).
local I = EyeKneed
local D, C, T = I.Data, I.Catalog, I.T
local K = {}
I.Craft = K

local function itemName(id) return C.ItemName and C.ItemName(id) or tostring(id) end
local function icon(id) return I.Routes and I.Routes.ItemIcon(id) or 134400 end
local function now() return time and time() or 0 end
local function bagCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  if not f then return 0 end
  local ok, n = pcall(f, id, true)
  return (ok and type(n) == "number" and not I.Secret(n)) and n or 0
end
local CD_MIN = 3600 * 1000           -- ms: a recipe with this or longer is a "profession cooldown"

-- ------------------------------------------------------------------ recipes
local made                           -- { [item] = { spell, ... } }
function K.Made(item)
  if not made then
    made = {}
    local sla = D.db.sla or {}
    for spell, it in pairs(D.db.smake or {}) do
      if sla[spell] and type(it) == "number" then
        local l = made[it]
        if not l then l = {}; made[it] = l end
        l[#l + 1] = spell
      end
    end
  end
  return made[item]
end
function K.Line(spell)
  D:Load()
  local r = D.db and D.db.sla and D.db.sla[spell]
  return r and r[1] and r[1][1]
end
function K.Prof(spell) local l = K.Line(spell); return l and C.SKILLS and C.SKILLS[l] or "Crafting" end
function K.Spell(spell)
  local t = D:Table("spell")
  if not (t and t[spell]) then local f = D:Full(); t = f and f.spell end
  return t and t[spell]
end
function K.Name(spell)
  local s = K.Spell(spell)
  if s and s.n then return s.n end
  if GetSpellInfo then local ok, n = pcall(GetSpellInfo, spell); if ok and n then return n end end
  if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, spell); if ok and n then return n end end
  return "Recipe " .. spell
end
-- { { item, count }, ... } most needed first
function K.Reagents(spell)
  local s = K.Spell(spell)
  local out = {}
  for it, n in pairs(s and s.reag or {}) do out[#out + 1] = { tonumber(it), n } end
  table.sort(out, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  return out
end
function K.CooldownOf(spell)
  local s = K.Spell(spell)
  local cd = s and math.max(s.cd or 0, s.ccd or 0) or 0
  return cd >= CD_MIN and cd / 1000 or nil
end
-- every profession recipe with a cooldown (Transmutes, Mooncloth, ...): { spell, ... }
local cdList
function K.CooldownSpells()
  if cdList then return cdList end
  if not D:Load() then return {} end
  local f = D:Full(true)
  if not f and D.light then                 -- (the full data isn't in yet: the ones this character has been seen with)
    local out = {}
    for spell in pairs(I.char and I.char.cds or {}) do out[#out + 1] = spell end
    table.sort(out)
    return out
  end
  local sp = f and f.spell
  if not sp then return {} end               -- (it couldn't be loaded now, in a fight: asked again next time)
  local cdList_ = {}
  for spell in pairs(D.db.sla or {}) do
    local s = sp[spell]
    if s and math.max(s.cd or 0, s.ccd or 0) >= CD_MIN and D.db.smake and D.db.smake[spell] then cdList_[#cdList_ + 1] = spell end
  end
  table.sort(cdList_, function(a, b) return K.Name(a) < K.Name(b) end)
  cdList = cdList_
  return cdList
end

-- ------------------------------------------------------------------ how to get an item
-- materials no table has a source for (raids, bosses): what the guides say
K.NOTES = {
  [274030] = "disenchant gear from the Tier 1 raids (Hyjal Summit, The Barrow Deeps)",   -- Malleable Essence of Nature
  [22682] = "Naxxramas",                                       -- Frozen Rune
  [15410] = "skin Onyxia (Onyxia's Lair)",                     -- Scale of Onyxia
  [12938] = "Eastern Plaguelands: pick it up at the Blood of Heroes spots",
  [13180] = "Stratholme: the Holy Water crates",
  [15409] = "a Salt Shaker (Leatherworking) turns Deeprock Salt into it - a cooldown",
  [12811] = "Stratholme and Scholomance",                      -- Righteous Orb
}
-- disenchanting: which items give an enchanting material (ForeverDB `dloot` + `idis`)
local deBy
local QNAME = { [2] = "green", [3] = "blue", [4] = "purple" }
function K.Disenchant(item)
  if deBy == nil then
    deBy = {}
    local dl, idis = D:Table("dloot"), D:Table("idis")
    if not (dl and idis) then return nil end
    local range = {}
    for it, loot in pairs(idis) do
      local row = D.db.item and D.db.item[it]
      local lv, q = row and tonumber(row[4]), row and tonumber(row[2])
      if lv and q and lv > 0 then
        local r = range[loot]
        if not r then r = { lo = lv, hi = lv, q = {} }; range[loot] = r end
        if lv < r.lo then r.lo = lv end
        if lv > r.hi then r.hi = lv end
        r.q[q] = true
      end
    end
    for loot, rows in pairs(dl) do
      for _, res in ipairs(rows) do
        local mat, ch = res[1], res[2] or 0
        local r = range[loot]
        if r and type(mat) == "number" then
          local cur = deBy[mat]
          if not cur or ch > cur.ch or (ch == cur.ch and r.lo < cur.lo) then
            local qs = {}
            for q in pairs(r.q) do if QNAME[q] then qs[#qs + 1] = q end end
            table.sort(qs)
            local qn = {}
            for _, q in ipairs(qs) do qn[#qn + 1] = QNAME[q] end
            deBy[mat] = { ch = ch, lo = r.lo, hi = r.hi, q = table.concat(qn, " / ") }
          end
        end
      end
    end
  end
  local d = deBy[item]
  if not d then return nil end
  return ("disenchant %s items, item level %d-%d"):format(d.q ~= "" and d.q or "green", d.lo, d.hi)
end
local function fishy(item)
  local it = D.db.item and D.db.item[item]
  local n = it and it[1] or ""
  return n:find("^Raw ") or n:find("Fish") or n:find("Lobster") or n:find("Eel$") or n:find("Snapper") or n:find("Sagefish")
    or n:find("Mightfish") or n:find("Smallfish") or n:find("Salmon") or n:find("Catfish")
end
-- { { kind, text }, ... }: vendor, farm (a route), make (a recipe), drop, ah
function K.Ways(item)
  local out = {}
  if D:Sellers(item)[1] then out[#out + 1] = { "buy", "vendors sell it" } end
  if I.Routes and I.Routes.Has(item) then
    local k = I.Routes.Sources(item, true).kind
    out[#out + 1] = { "farm", k == "mining" and "mining route" or k == "herb" and "herb route" or k == "skin" and "skinning route" or
      k == "clam" and "clams" or k == "fish" and "fishing route" or k == "pickup" and "pick-up route" or "farming route" }
  end
  local m = K.Made(item)
  if m then out[#out + 1] = { "make", "made: " .. K.Prof(m[1]) } end
  -- (skinned from creatures that have no route: in dungeons, rare)
  local sk = D:Table("skin")
  sk = sk and sk[item]
  if sk and #out == 0 then
    local names = {}
    for k = 1, math.min(#sk, 6) - 1, 2 do local n = D:NPC(sk[k]); if n and n[1] then names[#names + 1] = n[1] end end
    if #names > 0 then out[#out + 1] = { "skin", "skin " .. table.concat(names, ", ") } end
  end
  -- (inside something: a container, a clam, a sack)
  local inside = D:Table("idrop")
  inside = inside and inside[item]
  if inside and #out == 0 then
    local names = {}
    for k = 1, math.min(#inside, 6) - 1, 2 do
      local box = D.db.item and D.db.item[inside[k]]
      if box and box[1] then names[#names + 1] = box[1] end
    end
    if #names > 0 then out[#out + 1] = { "box", "inside " .. table.concat(names, ", ") } end
  end
  local de = K.Disenchant(item)
  if de then out[#out + 1] = { "de", de } end
  if K.NOTES[item] then out[#out + 1] = { "note", K.NOTES[item] } end
  if #out == 0 and fishy(item) then out[#out + 1] = { "fish", "fishing" } end
  local pr = I.Prices and I.Prices.Get(item)
  if pr then out[#out + 1] = { "ah", "AH " .. I.Money(pr.min) } end
  return out
end
function K.WaysText(item)
  local t = {}
  for _, w in ipairs(K.Ways(item)) do t[#t + 1] = w[2] end
  return #t > 0 and table.concat(t, "  -  ") or "|cffe05a4ano known source - the auction house, or someone who makes it|r"
end

-- ------------------------------------------------------------------ cooldowns (per character)
local function cds()
  EyeKneedChar.cds = EyeKneedChar.cds or {}
  return EyeKneedChar.cds
end
function K.Ready(spell)
  local c = cds()[spell]
  if not c then return nil end
  return math.max(0, (c.at or 0) - now())
end
function K.NoteCooldown(spell, left)
  if not spell then return end
  local c = cds()[spell] or {}
  c.at = now() + math.max(0, left or 0)
  c.n = K.Name(spell)
  cds()[spell] = c
end
-- the game's own answer, when the profession window is open (closed, it knows nothing: that is not "ready")
local function gameCooldown(spell)
  if not (C_TradeSkillUI and C_TradeSkillUI.GetRecipeCooldown) then return nil end
  local ok, left = pcall(C_TradeSkillUI.GetRecipeCooldown, spell)
  if ok and type(left) == "number" and not I.Secret(left) then return left end
  local f = rawget(_G, "ProfessionsFrame")
  if ok and left == nil and f and f:IsShown() then return 0 end
end
local function scanKnown()
  for _, spell in ipairs(K.CooldownSpells()) do
    local known = false
    if C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo then
      local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spell)
      known = ok and type(info) == "table" and info.learned == true
    end
    if known then K.NoteCooldown(spell, gameCooldown(spell) or 0) end
  end
end
I:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" or type(spell) ~= "number" or I.Secret(spell) then return end
  -- (every spell you cast comes by here: only recipes are looked up, and never by loading the full data for it)
  if not (D.db and D.db.sla and D.db.sla[spell]) then return end
  local was = D.light
  D.light = true
  local ok, cd = pcall(K.CooldownOf, spell)
  local s = K.Spell(spell)
  D.light = was
  if not (ok and cd) then return end
  K.NoteCooldown(spell, cd)
  -- (transmutes share theirs: the others you know wait with it)
  if s and (s.ccd or 0) >= CD_MIN and K.Name(spell):find("^Transmute") then
    for other in pairs(cds()) do
      local o = other ~= spell and K.Spell(other)
      if o and (o.ccd or 0) >= CD_MIN and K.Name(other):find("^Transmute") then K.NoteCooldown(other, o.ccd / 1000) end
    end
  end
end)
-- a cooldown's length: 47 h, 95 h, 23 h, 1 h
function K.Dur(secs)
  if secs >= 3600 then return math.floor(secs / 3600 + 0.5) .. " h" end
  return math.ceil(secs / 60) .. " min"
end
function K.FmtLeft(left)
  if not left then return "not known yet" end
  if left <= 0 then return "|cff4fd1c5ready|r" end
  if left < 3600 then return "ready in " .. math.ceil(left / 60) .. " min" end
  local h = math.floor(left / 3600)
  if h < 48 then return ("ready in %dh %02dm"):format(h, math.floor(left / 60) % 60) end
  return ("ready in %dd %dh"):format(math.floor(h / 24), h % 24)
end

-- ------------------------------------------------------------------ the materials window
local W, ROWS = 440, 10
local AH_ICON = "Interface\\Icons\\INV_Misc_Coin_01"
-- a small icon button: left / right click, tooltip lines from tipFn
local function iconBtn(parent, tex, onClick, tipFn)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(22, 22)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  if tex then b.icon:SetTexture(tex) end
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints()
  b.hl:SetColorTexture(1, 1, 1, 0.18)
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    tipFn(s)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end
local win
local function find(item)
  if win then win:Hide() end
  if I.Menu then I.Menu:Open(itemName(item)) end
end
K.Find = find
local function build()
  win = CreateFrame("Frame", "EyeKneedMats", UIParent)
  win:SetSize(W, 120)
  T.Panel(win, true)
  win:SetFrameStrata("DIALOG")
  T.Front(win)
  win:SetPoint("CENTER")
  win:EnableMouse(true)
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  tinsert(UISpecialFrames, "EyeKneedMats")
  win.icon = win:CreateTexture(nil, "ARTWORK")
  win.icon:SetSize(30, 30)
  win.icon:SetPoint("TOPLEFT", 12, -10)
  win.title = T.Text(win, 14, T.c.gold)
  win.title:SetPoint("TOPLEFT", win.icon, "TOPRIGHT", 8, 0)
  win.title:SetPoint("RIGHT", win, "RIGHT", -34, 0)
  win.title:SetJustifyH("LEFT")
  win.title:SetWordWrap(false)
  win.sub = T.Text(win, 10, T.c.dim)
  win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -3)
  win.sub:SetPoint("RIGHT", win, "RIGHT", -34, 0)
  win.sub:SetJustifyH("LEFT")
  win.close = T.Button(win, "x", 20, 20)
  win.close:SetPoint("TOPRIGHT", -8, -8)
  win.close:SetScript("OnClick", function() win:Hide() end)
  win.rows = {}
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, win)
    r:SetSize(W - 20, 38)
    r:SetPoint("TOPLEFT", 10, -50 - (i - 1) * 40)
    r.bg = T.RFill(r, "bg2")
    T.Border(r, T.c.line)
    r:EnableMouse(true)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(26, 26)
    r.icon:SetPoint("LEFT", 6, 0)
    r.name = T.Text(r, 11, T.c.text)
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 7, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -156, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.ways = T.Text(r, 10, T.c.dim)
    r.ways:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 7, 0)
    r.ways:SetPoint("RIGHT", r, "RIGHT", -156, 0)
    r.ways:SetJustifyH("LEFT")
    r.ways:SetWordWrap(false)
    r.count = T.Text(r, 12, T.c.gold)
    r.count:SetPoint("RIGHT", r, "RIGHT", -112, 0)
    r.count:SetJustifyH("RIGHT")
    -- (user 2026-12-13) two ways to get it, each shown only when it applies: a gold coin for the auction house,
    -- the gathering / hunting icon for farming it
    r.ah = iconBtn(r, AH_ICON, function(b, button)
      if not r.item or not I.Shop then return end
      local missing = math.max(1, (r.need or 1) - bagCount(r.item))
      if button == "RightButton" then I.Shop.TopUp(r.item, missing); I.Shop.GoToAuction(r.item)
      else I.Shop.TopUp(r.item, missing); win:Paint() end
    end, function(b)
      GameTooltip:AddLine("Auction house", 1, 0.82, 0)
      GameTooltip:AddLine("Click: put what's missing on your shopping list.", 0.85, 0.85, 0.85)
      GameTooltip:AddLine("Right-click: that, and take me to the nearest auction house.", 0.85, 0.85, 0.85)
    end)
    r.ah:SetPoint("RIGHT", -6, 0)
    r.farm = iconBtn(r, nil, function(b, button)
      if not (r.item and I.Farm) then return end
      if button == "RightButton" then I.Routes.ShowList(r.item)
      else
        -- (what's missing; nothing missing: 20 more - T-0018 had x1 when you already had enough)
        local miss = (r.need or 1) - bagCount(r.item)
        I.Farm.Add(r.item, miss > 0 and miss or 20); I.Farm.Open()
      end
    end, function(b)
      GameTooltip:AddLine("Farm it", 0.3, 0.82, 0.77)
      GameTooltip:AddLine("Click: put what's missing on your farm list (one route for the whole list).", 0.85, 0.85, 0.85)
      GameTooltip:AddLine("Right-click: Where - every place to farm it, with its levels.", 0.85, 0.85, 0.85)
    end)
    r.farm:SetPoint("RIGHT", -32, 0)
    r.find = T.Button(r, "Find", 46, 20)
    r.find:SetPoint("RIGHT", -58, 0)
    r.find.tip = "Look it up in EyeKneed: where to buy it, farm it, make it or kill for it."
    r.find:SetScript("OnClick", function() if r.item then find(r.item) end end)
    r:SetScript("OnEnter", function(s)
      if not s.item then return end
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      if GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, s.item) else GameTooltip:AddLine(itemName(s.item)) end
      GameTooltip:AddLine(" ")
      for _, w in ipairs(K.Ways(s.item)) do GameTooltip:AddLine("- " .. w[2], 0.85, 0.85, 0.85) end
      local m = K.Made(s.item)
      if m then
        local parts = {}
        for _, rg in ipairs(K.Reagents(m[1])) do parts[#parts + 1] = rg[2] .. " " .. itemName(rg[1]) end
        if #parts > 0 then GameTooltip:AddLine(K.Name(m[1]) .. ": " .. table.concat(parts, ", "), 0.6, 0.8, 1, true) end
      end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.rows[i] = r
  end
  win.missing = T.Button(win, "Missing -> shopping list", 160, 22)
  win.missing:SetPoint("BOTTOMLEFT", 10, 10)
  win.missing:SetScript("OnClick", function()
    if not I.Shop then return end
    local n, rest = 0, {}
    for _, rg in ipairs(win.reag or {}) do
      local want = rg[2] * (win.times or 1) - bagCount(rg[1])
      if want > 0 then
        if not C.CanAuction or C.CanAuction(rg[1]) then I.Shop.TopUp(rg[1], want); n = n + 1 else rest[#rest + 1] = itemName(rg[1]) end
      end
    end
    if #rest > 0 then I:Print("Not sold at the auction house: " .. table.concat(rest, ", ") .. ".") end
    if n > 0 or #rest == 0 then I:Print(n > 0 and (n .. (n == 1 and " material" or " materials") .. " put on your shopping list.") or "You have everything for this.") end
    win:Paint()
  end)
  win.farmAll = T.Button(win, "Missing -> farm list", 140, 22)
  win.farmAll:SetPoint("LEFT", win.missing, "RIGHT", 6, 0)
  win.farmAll.tip = "Put every missing material you can farm on the farm list; plan one route for all of it."
  win.farmAll:SetScript("OnClick", function()
    if not I.Farm then return end
    local n = 0
    for _, rg in ipairs(win.reag or {}) do
      local want = rg[2] * (win.times or 1) - bagCount(rg[1])
      if want > 0 and I.Farm.CanFarm(rg[1]) then I.Farm.Add(rg[1], want); n = n + 1 end
    end
    if n > 0 then I.Farm.Open() else I:Print("Nothing missing that can be farmed.") end
  end)
  win.times = 1
  win.minus = T.Button(win, "-", 20, 22)
  win.plus = T.Button(win, "+", 20, 22)
  win.timesText = T.Text(win, 11, T.c.text)
  win.plus:SetPoint("BOTTOMRIGHT", -10, 10)
  win.timesText:SetPoint("RIGHT", win.plus, "LEFT", -4, 0)
  win.minus:SetPoint("RIGHT", win.timesText, "LEFT", -4, 0)
  win.minus.tip, win.plus.tip = "Craft it fewer times (Shift: 5)", "Craft it more times (Shift: 5)"
  win.minus:SetScript("OnClick", function() win.times = math.max(1, win.times - (IsShiftKeyDown and IsShiftKeyDown() and 5 or 1)); win:Paint() end)
  win.plus:SetScript("OnClick", function() win.times = win.times + (IsShiftKeyDown and IsShiftKeyDown() and 5 or 1); win:Paint() end)
  function win:Paint()
    local shown = 0
    for i, r in ipairs(self.rows) do
      local rg = self.reag[i]
      r.item = rg and rg[1]
      if rg then
        shown = i
        local need = rg[2] * self.times
        local have = bagCount(rg[1])
        r.need = need
        r.icon:SetTexture(icon(rg[1]))
        r.name:SetText(itemName(rg[1]))
        r.count:SetText(("|cff%s%d|r / %d"):format(have >= need and "4fd1c5" or "e05a4a", have, need))
        r.ways:SetText(K.WaysText(rg[1]))
        local short = have < need
        r.ah:SetShown(I.Shop ~= nil and (not C.CanAuction or C.CanAuction(rg[1])))
        r.ah.icon:SetDesaturated(not short)
        local canFarm = I.Farm and I.Farm.CanFarm(rg[1])
        r.farm:SetShown(canFarm and true or false)
        if canFarm then r.farm.icon:SetTexture(I.Farm.KindIcon(rg[1])); r.farm.icon:SetDesaturated(not short) end
        r:Show()
      else
        r:Hide()
      end
    end
    self.timesText:SetText("x" .. self.times)
    self:SetHeight(50 + math.max(1, shown) * 40 + 40)
    self.sub:SetText((self.subText or "") .. (shown == 0 and "  -  no materials known for this recipe" or ""))
  end
  win:Hide()
end
-- show a recipe's materials. reag = { {item, n}, ... } (the game's own list from the profession window), else ForeverDB's
function K.Show(spell, reag, anchor)
  if not D:Load() then I:Print("ForeverDB isn't there: no materials to show.") return end
  if not win then build() end
  win.spell = spell
  win.reag = reag or K.Reagents(spell)
  local out = D.db.smake and D.db.smake[spell]
  win.icon:SetTexture(out and icon(out) or 134400)
  win.title:SetText(K.Name(spell))
  local cd = K.CooldownOf(spell)
  local sub = K.Prof(spell) .. (out and ("  -  makes " .. itemName(out)) or "")
  if cd then sub = sub .. "  -  cooldown " .. K.Dur(cd) .. ", " .. K.FmtLeft(gameCooldown(spell) or K.Ready(spell)) end
  win.subText = sub
  win.times = 1
  win:ClearAllPoints()
  if anchor and anchor.IsShown and anchor:IsShown() then win:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0) else win:SetPoint("CENTER", 0, 60) end
  win:Paint()
  win:Show()
  if I.Menu and I.Menu.Close then I.Menu:Close() end
end
K.Window = function() return win end
I:On("BAG_UPDATE_DELAYED", function() if win and win:IsShown() then win:Paint() end end)

-- ------------------------------------------------------------------ the profession window (ProfessionsFrame)
local hooked
local function current(form)
  local ok, info = pcall(form.GetRecipeInfo, form)
  if not ok or type(info) ~= "table" or not info.recipeID then return nil end
  local reag = {}
  if C_TradeSkillUI and C_TradeSkillUI.GetRecipeSchematic then
    local ok2, sch = pcall(C_TradeSkillUI.GetRecipeSchematic, info.recipeID, false)
    if ok2 and type(sch) == "table" then
      local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
      for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
        local r1 = slot.reagents and slot.reagents[1]
        if r1 and r1.itemID and (basic == nil or slot.reagentType == basic) and (slot.quantityRequired or 0) > 0 then
          reag[#reag + 1] = { r1.itemID, slot.quantityRequired }
        end
      end
    end
  end
  if #reag == 0 then reag = K.Reagents(info.recipeID) end
  return info.recipeID, reag
end
local function hookProfessions()
  if hooked or not (ProfessionsFrame and ProfessionsFrame.CraftingPage and ProfessionsFrame.CraftingPage.SchematicForm) then return end
  hooked = true
  local form = ProfessionsFrame.CraftingPage.SchematicForm
  local b = T.Button(form, "EyeKneed: materials", 136, 20)
  b.tip = "Every material for this recipe, what you have, and how to get the rest - vendors, farming routes, recipes, the auction house."
  if form.Reagents then b:SetPoint("BOTTOMRIGHT", form.Reagents, "TOPRIGHT", 0, 2) else b:SetPoint("TOPRIGHT", form, "TOPRIGHT", -10, -40) end
  b:SetScript("OnClick", function()
    local spell, reag = current(form)
    if spell then K.Show(spell, reag, ProfessionsFrame) end
  end)
  K.button = b
  local function update()
    local spell, reag = current(form)
    b:SetShown(spell ~= nil and reag ~= nil and #reag > 0)
    if win and win:IsShown() and spell and win.spell ~= spell then K.Show(spell, reag, ProfessionsFrame) end
  end
  if form.Init then hooksecurefunc(form, "Init", function() pcall(update) end) end
  ProfessionsFrame:HookScript("OnShow", function() I.After(0.3, function() pcall(scanKnown) end) end)
  ProfessionsFrame:HookScript("OnHide", function() if win and win:IsShown() then win:Hide() end end)
end
K.HookProfessions = hookProfessions
I:On("ADDON_LOADED", function(name) if name == "Blizzard_Professions" then hookProfessions() end end)
I:On("TRADE_SKILL_SHOW", function() hookProfessions(); I.After(0.3, function() pcall(scanKnown) end) end)
I:On("PLAYER_LOGIN", function() hookProfessions() end)

-- ------------------------------------------------------------------ search rows
-- "Make: Arcanite Bar" - one candidate per recipe that makes it
function K.MakeQuery(item)
  local spells = K.Made(item)
  if not spells then return nil end
  return { id = "make" .. item, label = "Make: " .. itemName(item), icon = icon(item), itemID = item,
    spec = { kind = "make", id = item }, kw = "make craft recipe",
    find = function()
      local out = {}
      for _, spell in ipairs(spells) do
        local parts = {}
        for _, rg in ipairs(K.Reagents(spell)) do parts[#parts + 1] = rg[2] .. " " .. itemName(rg[1]) end
        local cd = K.CooldownOf(spell)
        out[#out + 1] = { key = "make:" .. spell, make = spell, name = K.Name(spell), sub = K.Prof(spell), sure = true, tags = {},
          lines = { table.concat(parts, ", ") }, note = (#parts > 0 and table.concat(parts, ", ") or rawget(_G, "ForeverDBFull") and "materials not known" or "click to see the materials") ..
            (cd and ("  -  " .. K.Dur(cd) .. " cooldown") or "") }
      end
      return out
    end }
end
-- "Get: Illusion Dust" - for a material nothing else in the search covers (disenchanting, raids, containers):
-- how to get it, the shopping list, the auction house
function K.GetQuery(item)
  if #K.Ways(item) == 0 then return nil end
  return { id = "get" .. item, label = "Get: " .. itemName(item), icon = icon(item), itemID = item,
    spec = { kind = "get", id = item }, kw = "get material",
    find = function()
      return { { key = "get:" .. item, get = item, name = itemName(item), sub = "How to get it", sure = true, tags = {}, lines = {},
        note = K.WaysText(item) } }
    end }
end
-- items the search should know although nothing sells / drops / makes them: disenchanted, raid, container materials
function K.ExtraItems()
  local out = {}
  for _, rows in pairs(D:Table("dloot") or {}) do for _, r in ipairs(rows) do if type(r[1]) == "number" then out[r[1]] = true end end end
  for id in pairs(K.NOTES) do out[id] = true end
  for id in pairs(D:Table("skin") or {}) do out[id] = true end
  -- (every recipe's reagents, once the full data is loaded: fish, scales, containers' contents ...)
  local f = rawget(_G, "ForeverDBFull")
  if f and f.spell then
    for spell in pairs(D.db.sla or {}) do
      local s = f.spell[spell]
      for it in pairs(s and s.reag or {}) do out[tonumber(it)] = true end
    end
  end
  return out
end
-- "Profession cooldowns": your cooldown crafts, ready or when
function K.CooldownQuery()
  return { id = "cooldowns", label = "Profession cooldowns", icon = "Interface\\Icons\\INV_Misc_PocketWatch_02",
    kw = "cooldown cooldowns transmute mooncloth arcanite legionite salt shaker daily", spec = { kind = "q", id = "cooldowns" },
    find = function()
      local out = {}
      local mine = {}
      for _, p in ipairs(I.Prof and I.Prof.Mine() or {}) do mine[p.line] = true end
      for _, spell in ipairs(K.CooldownSpells()) do
        local left = K.Ready(spell)
        if left or mine[K.Line(spell)] then
          out[#out + 1] = { key = "cd:" .. spell, make = spell, cd = true, name = K.Name(spell), sub = K.Prof(spell), sure = true,
            tags = {}, lines = {}, note = left and K.FmtLeft(left) or "open your profession window to read it", left = left or 1e9 }
        end
      end
      table.sort(out, function(a, b) return a.left < b.left end)
      return out
    end }
end
function K.Buttons(c)
  if c and c.get then
    local item = c.get
    return { way = { label = "Shopping list", tip = "Put it on your shopping list.", fn = function() if I.Shop then I.Shop.Add(item, 1) end end },
      guide = { label = "Auction house", tip = "Put it on your shopping list and go to the nearest auction house.",
        fn = function() if I.Shop then I.Shop.Add(item, 1); I.Shop.GoToAuction(item) end end } }
  end
  if not (c and c.make) then return nil end
  local spell = c.make
  return { way = { label = "Materials", tip = "What it takes, what you have, and how to get the rest.", fn = function() K.Show(spell) end },
    guide = { label = "Find", tip = "Look up the first material you're missing.", fn = function()
      for _, rg in ipairs(K.Reagents(spell)) do
        if bagCount(rg[1]) < rg[2] then find(rg[1]) return end
      end
      I:Print("You have every material for " .. K.Name(spell) .. ".")
    end } }
end

I:Command("cooldowns", "your profession cooldowns", function()
  local any = false
  for _, spell in ipairs(K.CooldownSpells()) do
    local left = K.Ready(spell)
    if left then any = true; I:Print(K.Name(spell) .. ": " .. K.FmtLeft(left)) end
  end
  if not any then I:Print("No profession cooldowns known for this character yet - open your profession window once.") end
end)
I:Command("mats", "a recipe's materials: /eyekneed mats arcanite bar", function(rest)
  rest = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  for _, qr in ipairs(C:Search(rest, 15)) do
    if qr.id and qr.id:sub(1, 4) == "make" then K.Show(K.Made(qr.itemID)[1]) return end
  end
  I:Print("No recipe found that makes \"" .. rest .. "\".")
end)
