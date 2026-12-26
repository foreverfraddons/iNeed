-- EyeKneed enchant shopping (user 2026-12-19): "Add Enchant Shopping icon at bottom that lists every enchant in the
-- game, sorted by slot and searchable, each enchant with a button that instantly adds all mats required for that
-- enchant to your shopping list".
-- Every Enchanting recipe in ForeverDB (`recipe[spell]`: s = skill line 333, l = learnable at, m = what it makes,
-- re = { [reagent] = count }, t = trainers, i = recipe items) whose name is "Enchant <slot> - <effect>" - on Forever
-- an enchant makes a scroll item of that name. Grouped by slot (Weapon, 2H Weapon, Shield, Off-Hand, Chest, Cloak,
-- Bracer, Gloves, Boots, Necklace ...), searchable by name, effect, slot or reagent. "+ Mats" puts every reagent on the
-- shopping list (Shop.lua) once; Shift-click adds them 5 times.
local I = EyeKneed
local T = I.T
local D = I.Data
local E = {}
I.Enchants = E

local SLOT_ORDER = { "Weapon", "2H Weapon", "Shield", "Off-Hand", "Chest", "Cloak", "Bracer", "Gloves", "Boots",
  "Necklace", "Ring" }
local ORDER = {}
for k, v in ipairs(SLOT_ORDER) do ORDER[v] = k end

local function itemName(id) return I.Catalog.ItemName(id) end
local function spellName(sp)
  if C_Spell and C_Spell.GetSpellName then local ok, n = pcall(C_Spell.GetSpellName, sp); if ok and type(n) == "string" then return n end end
  if GetSpellInfo then local ok, n = pcall(GetSpellInfo, sp); if ok and type(n) == "string" then return n end end
end
local function known(sp)
  if IsPlayerSpell then local ok, v = pcall(IsPlayerSpell, sp); if ok then return v end end
  return false
end

-- { { spell, name, slot, effect, lvl (skill), re = { {item, n}, ... }, src = "trainer" / "recipe" }, ... } sorted
function E.List()
  if E.list then return E.list end
  local out = {}
  for sp, r in pairs((D.db and D.db.recipe) or {}) do
    if type(r) == "table" and r.s == 333 and type(r.re) == "table" then
      local name = (r.m and D.db.item and D.db.item[r.m] and D.db.item[r.m][1]) or spellName(sp)
      local slot, eff = (name or ""):match("^Enchant (.-) %- (.+)$")
      if slot then
        local re = {}
        for item, n in pairs(r.re) do re[#re + 1] = { item, n } end
        table.sort(re, function(a, b) return a[1] < b[1] end)
        out[#out + 1] = { spell = sp, name = name, slot = slot, effect = eff, lvl = r.l or 0, re = re,
          src = (r.t and #r.t > 0) and "trainer" or (r.i and #r.i > 0) and "recipe" or nil, recipeItem = r.i and r.i[1] }
      end
    end
  end
  table.sort(out, function(a, b)
    local oa, ob = ORDER[a.slot] or 99, ORDER[b.slot] or 99
    if oa ~= ob then return oa < ob end
    if a.slot ~= b.slot then return a.slot < b.slot end
    if a.lvl ~= b.lvl then return a.lvl < b.lvl end
    return a.effect < b.effect
  end)
  if #out > 0 then E.list = out end        -- (ForeverDB not loaded yet: try again next time)
  return out
end

-- every reagent of an enchant onto the shopping list (times n)
function E.AddMats(e, n)
  if not (e and I.Shop) then return end
  n = n or 1
  local parts = {}
  local rest = {}
  local can = I.Catalog and I.Catalog.CanAuction
  for _, rg in ipairs(e.re) do
    local text = (rg[2] * n) .. " " .. itemName(rg[1])
    if can and not can(rg[1]) then rest[#rest + 1] = text
    else I.Shop.Add(rg[1], rg[2] * n, true); parts[#parts + 1] = text end
  end
  if #rest > 0 then I:Print("Not sold at the auction house: " .. table.concat(rest, ", ") .. ".") end
  if #parts > 0 then I:Print(("Shopping list + %s: %s."):format(e.name .. (n > 1 and (" x" .. n) or ""), table.concat(parts, ", "))) end
end

-- what the search matches: name, slot, effect, reagent names
function E.Hit(hay, words)
  for _, w in ipairs(words) do if not hay:find(w, 1, true) then return false end end
  return true
end
local function matches(e, words)
  if #words == 0 then return true end
  if not e.hay then
    local t, ready = { e.name, e.slot }, true
    for _, rg in ipairs(e.re) do
      local n = itemName(rg[1])
      if not n or n:find("^Item %d") then ready = false end
      t[#t + 1] = n or ""
    end
    local hay = table.concat(t, " "):lower()
    if not ready then return E.Hit(hay, words) end   -- (a name the game hasn't sent yet: don't keep it)
    e.hay = hay
  end
  for _, w in ipairs(words) do if not e.hay:find(w, 1, true) then return false end end
  return true
end

-- the shown rows: a slot header before each slot's enchants
local function rows(query)
  local words = {}
  for w in (query or ""):lower():gmatch("%S+") do words[#words + 1] = w end
  local out, last = {}, nil
  for _, e in ipairs(E.List()) do
    if matches(e, words) then
      if e.slot ~= last then out[#out + 1] = { head = e.slot }; last = e.slot end
      out[#out + 1] = e
    end
  end
  return out
end

-- ------------------------------------------------------------------ the window
local W, ROWS, RH = 480, 14, 24
local function build()
  local win = CreateFrame("Frame", "EyeKneedEnchants", UIParent)
  E.win = win
  win:SetSize(W, 92 + ROWS * RH)
  T.Panel(win, true)
  win:SetFrameStrata("DIALOG")
  T.Front(win)
  win:SetPoint("CENTER", 0, 40)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", win.StopMovingOrSizing)
  win:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "EyeKneedEnchants")
  win.title = T.Text(win, 14, T.c.gold)
  win.title:SetPoint("TOPLEFT", 12, -10)
  win.title:SetText("Enchants")
  win.close = T.Button(win, "x", 20, 20)
  win.close:SetPoint("TOPRIGHT", -8, -8)
  win.close:SetScript("OnClick", function() win:Hide() end)

  local box = CreateFrame("EditBox", "EyeKneedEnchantSearch", win)
  win.search = box
  box:SetSize(W - 24, 22)
  box:SetPoint("TOPLEFT", 12, -34)
  box.bg = T.RFill(box, "bg2")
  T.Border(box, T.c.line)
  box:SetFontObject(ChatFontNormal)
  box:SetTextInsets(6, 6, 0, 0)
  box:SetAutoFocus(false)
  box:EnableMouse(true)
  box.hint = T.Text(box, 11, T.c.dim)
  box.hint:SetPoint("LEFT", 7, 0)
  box.hint:SetText("Search: bracer, agility, crusader, Strange Dust ...")
  box:SetScript("OnTextChanged", function(s)
    s.hint:SetShown(s:GetText() == "")
    win.offset = 0
    win:Paint()
  end)
  box:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)

  win.rows = {}
  local function scroll(d)
    local n = #(win.shown or {})
    win.offset = math.max(0, math.min((win.offset or 0) - d * 3, math.max(0, n - ROWS)))
    win:Paint()
  end
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, win)
    r:SetSize(W - 24, RH - 2)
    r:SetPoint("TOPLEFT", 12, -62 - (i - 1) * RH)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.bg:SetColorTexture(1, 1, 1, 0.04)
    r:EnableMouse(true)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, d) scroll(d) end)
    r.head = T.Text(r, 12, T.c.accent)
    r.head:SetPoint("LEFT", 4, 0)
    r.name = T.Text(r, 11, T.c.text)
    r.name:SetPoint("LEFT", 6, 0)
    r.name:SetPoint("RIGHT", r, "RIGHT", -250, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.mats = T.Text(r, 10, T.c.dim)
    r.mats:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
    r.mats:SetPoint("RIGHT", r, "RIGHT", -70, 0)
    r.mats:SetJustifyH("LEFT")
    r.mats:SetWordWrap(false)
    r.add = T.Button(r, "+ Mats", 62, 18)
    r.add:SetPoint("RIGHT", -3, 0)
    r.add.tip = "Put every material for this enchant on your shopping list (Shift: 5 times)."
    r.add:SetScript("OnClick", function()
      if r.e then E.AddMats(r.e, (IsShiftKeyDown and IsShiftKeyDown()) and 5 or 1) end
    end)
    r:SetScript("OnEnter", function(s)
      local e = s.e
      if not e then return end
      GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
      GameTooltip:AddLine(e.name, 1, 0.82, 0)
      GameTooltip:AddLine(("Enchanting %d%s"):format(e.lvl, known(e.spell) and "  -  you know it" or ""), 0.85, 0.85, 0.85)
      if e.src == "recipe" and e.recipeItem then
        GameTooltip:AddLine("Learned from: " .. itemName(e.recipeItem), 0.85, 0.85, 0.85)
      elseif e.src == "trainer" then
        GameTooltip:AddLine("Learned from an Enchanting trainer", 0.85, 0.85, 0.85)
      end
      GameTooltip:AddLine(" ")
      for _, rg in ipairs(e.re) do GameTooltip:AddLine(rg[2] .. " x " .. itemName(rg[1]), 1, 1, 1) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.rows[i] = r
  end
  win:EnableMouseWheel(true)
  win:SetScript("OnMouseWheel", function(_, d) scroll(d) end)
  win.foot = T.Text(win, 10, T.c.dim)
  win.foot:SetPoint("BOTTOMLEFT", 12, 10)
  win.cart = T.Button(win, "Shopping list", 100, 20)
  win.cart:SetPoint("BOTTOMRIGHT", -12, 6)
  win.cart:SetScript("OnClick", function()
    if not I.Shop then return end
    I.Shop.Toggle()
    local f = I.Shop.Frame and I.Shop.Frame()
    if f and f:IsShown() then f:SetFrameStrata("DIALOG"); f:Raise() end
  end)

  function win:Paint()
    self.shown = rows(self.search:GetText())
    local list, off = self.shown, self.offset or 0
    for i, r in ipairs(self.rows) do
      local e = list[off + i]
      r.e = nil
      if not e then
        r:Hide()
      elseif e.head then
        r.head:SetText(e.head); r.head:Show()
        r.name:Hide(); r.mats:Hide(); r.add:Hide()
        r.bg:Hide()
        r:Show()
      else
        r.e = e
        r.head:Hide()
        local k = known(e.spell)
        r.name:SetText(("%s%s|r  |cff9a9a9a%d|r"):format(k and "|cff7fdc5a" or "", e.effect, e.lvl))
        local m = {}
        for _, rg in ipairs(e.re) do m[#m + 1] = rg[2] .. " " .. itemName(rg[1]) end
        r.mats:SetText(table.concat(m, ", "))
        r.name:Show(); r.mats:Show(); r.add:Show()
        r.bg:Show()
        r:Show()
      end
    end
    local n = 0
    for _, e in ipairs(list) do if not e.head then n = n + 1 end end
    self.foot:SetText(("%d enchants%s - green = you know it; hover: where it's learned; Shift + Mats: x5"):format(n,
      #list > ROWS and ("  (" .. (off + 1) .. "-" .. math.min(#list, off + ROWS) .. " of " .. #list .. ")") or ""))
  end
  win:Hide()
  return win
end
-- (reagent names the game hasn't sent yet: ask for them, repaint when they come)
local asked
local function askNames()
  if asked or not (C_Item and C_Item.RequestLoadItemDataByID) then return end
  asked = true
  for _, e in ipairs(E.List()) do
    for _, rg in ipairs(e.re) do pcall(C_Item.RequestLoadItemDataByID, rg[1]) end
  end
end
local pend
I:On("GET_ITEM_INFO_RECEIVED", function()
  if pend or not (E.win and E.win:IsShown()) then return end
  pend = true
  I.After(0.5, function() pend = nil; if E.win and E.win:IsShown() then E.win:Paint() end end)
end)
function E.Open()
  D:Load()
  askNames()
  if not E.win then build() end
  E.win.offset = 0
  E.win:Paint()
  E.win:Show()
end
function E.Toggle() if E.win and E.win:IsShown() then E.win:Hide() else E.Open() end end

I:Command("enchants", "every enchant by slot, with a button that puts its materials on the shopping list", function(rest)
  E.Open()
  if rest and rest ~= "" then E.win.search:SetText(rest) end
end)
