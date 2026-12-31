-- EyeKneed: click someone in the list -> a window with what he's for:
--   a trainer: everything he teaches (ForeverDB trainer / tspell), split into what you can learn now
--   (with the price), what comes later (and what it needs) and what you already know;
--   a vendor: what he sells and for how much; a flight master: where you can fly, how long, the cost.
-- Every line is a real link: its icon, the game's own tooltip on hover, click = preview window,
-- shift-click = link in chat, right-click = the item a recipe makes.
local I = EyeKneed
local T, D = I.T, I.Data
local P = I.Prof
local TE = {}
I.Teach = TE

local win, ctx
local VISIBLE, ROW_H, W, TOP = 13, 24, 400, 82
local view = { list = {}, offset = 0, cand = nil }
local QUESTION = 134400
local QUALITY = { [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000" }
local SPELL_HEX = "71d5ff"

-- ------------------------------------------------------------------ links, icons, tooltips
local function clean(v) return v ~= nil and not I.Secret(v) end
local function try(f, ...)
  if type(f) ~= "function" then return nil end
  local ok, a, b = pcall(f, ...)
  if ok and clean(a) then return a, b end
end
local function spellLink(id, name)
  local l = try(C_Spell and C_Spell.GetSpellLink, id) or try(GetSpellLink, id)
  if type(l) == "string" and l ~= "" then return l end
  return ("|cff%s|Hspell:%d|h[%s]|h|r"):format(SPELL_HEX, id, name or ("Spell " .. id))
end
local function itemLink(id)
  local row = D.db and D.db.item and D.db.item[id]
  local _, l = try(I.ItemInfo, id)
  if type(l) == "string" and l ~= "" and clean(l) then return l end
  return ("|cff%s|Hitem:%d::::::::|h[%s]|h|r"):format(QUALITY[row and row[2] or 1] or QUALITY[1], id, row and row[1] or ("Item " .. id))
end
-- the item a recipe makes: ForeverDB has no "creates" column for these, but a recipe carries the name
-- of what it makes, so a name only one item has is that item
local byName
local function madeItem(it, kind)
  if kind ~= 2 or it.step or not (D.db and D.db.item) then return nil end
  if not byName then
    byName = {}
    for id, row in pairs(D.db.item) do
      local n = row[1]
      if n then if byName[n] == nil then byName[n] = id else byName[n] = false end end
    end
  end
  return byName[it.plain] or nil
end
local function iconOf(it)
  local tex = it.id and (try(C_Spell and C_Spell.GetSpellTexture, it.id) or try(GetSpellTexture, it.id)) or it.icon
  if tex and tex ~= QUESTION then return tex end
  local row = it.item and D.db.item[it.item]
  if row and row[8] and row[8] ~= 0 then return row[8] end
  local pi = D.db and D.db.spf and D.db.spf.ProfessionIcons
  return (pi and pi[it.line]) or tex or QUESTION
end

local function toChat(link)
  local ok
  if ChatFrameUtil and ChatFrameUtil.InsertLink then ok = try(ChatFrameUtil.InsertLink, link)
  elseif ChatEdit_InsertLink then ok = try(ChatEdit_InsertLink, link) end
  if ok then return end
  -- (no chat line open: open one with the link in it)
  if ChatFrameUtil and ChatFrameUtil.OpenChat then pcall(ChatFrameUtil.OpenChat, link)
  elseif ChatFrame_OpenChat then pcall(ChatFrame_OpenChat, link)
  else I:Print(link) end
end
local function preview(link)
  local ref = link:match("|H([^|]+)|h")
  if not ref then return end
  if SetItemRef and pcall(SetItemRef, ref, link, "LeftButton", DEFAULT_CHAT_FRAME) then return end
  if ItemRefTooltip then
    pcall(function()
      if ShowUIPanel then ShowUIPanel(ItemRefTooltip) end
      if not ItemRefTooltip:IsShown() then ItemRefTooltip:SetOwner(UIParent, "ANCHOR_PRESERVE") end
      ItemRefTooltip:SetHyperlink(ref)
    end)
  end
end
local function shiftDown()
  return (IsModifiedClick and try(IsModifiedClick, "CHATLINK")) or (IsShiftKeyDown and IsShiftKeyDown()) or false
end

-- a row of the window: { icon, label, right, rcolor, dim, gray, tip = function(tt, e), link, link2 }
local function rowTip(r)
  local e = r.entry
  if not (e and e.tip) then return end
  local tt = GameTooltip
  tt:SetOwner(r, "ANCHOR_RIGHT", 6, 0)
  e.tip(tt, e)
  if e.link then
    tt:AddLine(" ")
    tt:AddLine("Click: keep this open in a preview", 0.6, 0.6, 0.6)
    tt:AddLine("Shift-click: link it in chat", 0.6, 0.6, 0.6)
    if e.link2 then tt:AddLine("Right-click: the item it makes", 0.6, 0.6, 0.6) end
  end
  tt:Show()
end
local function rowClick(r, btn)
  local e = r.entry
  if e and e.click then GameTooltip:Hide(); e.click(e, btn) return end
  if not (e and e.link) then return end
  local link = (btn == "RightButton" and e.link2) or e.link
  if shiftDown() then toChat(link) else preview(link) end
end
-- the game's own tooltip of a spell / an item, then ours underneath
local function gameTip(tt, ref, id, name)
  local set = false
  if ref == "spell" and tt.SetSpellByID then set = pcall(tt.SetSpellByID, tt, id) end
  if ref == "item" and tt.SetItemByID then set = pcall(tt.SetItemByID, tt, id) end
  if not set or (tt:NumLines() or 0) == 0 then set = pcall(tt.SetHyperlink, tt, ref .. ":" .. id) end
  if not set or (tt:NumLines() or 0) == 0 then tt:SetText(name or "", 1, 0.82, 0) end
  tt:AddLine(" ")
end
I.Teach.GameTip = gameTip
local function spellTip(tt, e)
  local it = e.it
  if it.id then gameTip(tt, "spell", it.id, it.plain) else tt:SetText(it.plain, 1, 0.82, 0); tt:AddLine(" ") end
  if e.state == "known" then
    tt:AddLine("You already know this.", 0.5, 0.86, 0.35)
  else
    tt:AddDoubleLine("Training cost", it.cost > 0 and I.Money(it.cost) or "free", 1, 0.82, 0, 1, 1, 1)
    if e.state == "now" then tt:AddLine("You can learn this now.", 0.5, 0.86, 0.35)
    else tt:AddLine("Needs: " .. (it.why or "?"), 1, 0.38, 0.32, true) end
  end
  if it.note then tt:AddLine((it.note:gsub("^%l", string.upper)), 0.72, 0.62, 0.5, true) end
  if it.item then tt:AddLine("Makes: " .. itemLink(it.item), 1, 1, 1) end
end

-- ------------------------------------------------------------------ the window
local function paint()
  local list = view.list
  local stripe = 0
  for i = 1, VISIBLE do
    local r = win.rows[i]
    local e = list[view.offset + i]
    r.entry = e
    if not e then
      r:Hide()
    elseif e.head then
      r.head:SetText(e.head); r.head:Show(); r.rule:Show()
      r.left:Hide(); r.icon:Hide(); r.iconBg:Hide(); r.stripe:Hide()
      r.right:SetText(e.right or ""); r.right:SetTextColor(T.rgba(T.c.dim)); r.right:SetAlpha(1)
      r:EnableMouse(false)
      r:Show()
      stripe = 0
    elseif e.label then
      stripe = stripe + 1
      r.head:Hide(); r.rule:Hide()
      r.icon:SetTexture(e.icon or QUESTION); r.icon:Show(); r.iconBg:Show()
      if e.coords then r.icon:SetTexCoord(unpack(e.coords)) else r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
      if r.icon.SetDesaturated then r.icon:SetDesaturated(e.gray and true or false) end
      r.icon:SetAlpha(e.dim and 0.6 or 1)
      r.left:SetText(e.label); r.left:SetAlpha(e.dim and 0.6 or 1); r.left:Show()
      r.right:SetText(e.right or ""); r.right:SetTextColor(T.rgba(e.rcolor or T.c.text))
      r.right:SetAlpha(e.ralpha or 1)
      r.stripe:SetShown(stripe % 2 == 0)
      r:EnableMouse(true)
      r:Show()
    else   -- a plain line of text
      r.head:Hide(); r.rule:Hide(); r.icon:Hide(); r.iconBg:Hide(); r.stripe:Hide()
      r.left:SetText("|cff" .. T.HEX.dim .. (e.text or "") .. "|r"); r.left:SetAlpha(1); r.left:Show()
      r.right:SetText("")
      r:EnableMouse(false)
      r:Show()
    end
  end
  -- the scroll thumb
  local n = #list
  if n > VISIBLE then
    local h = VISIBLE * ROW_H
    local th = math.max(24, h * VISIBLE / n)
    win.thumb:SetHeight(th)
    win.thumb:ClearAllPoints()
    win.thumb:SetPoint("TOPRIGHT", win, "TOPRIGHT", -5, -(TOP + (h - th) * view.offset / (n - VISIBLE)))
    win.thumb:Show(); win.track:Show()
  else
    win.thumb:Hide(); win.track:Hide()
  end
end
local function scrollBy(d)
  local max = math.max(0, #view.list - VISIBLE)
  local o = math.max(0, math.min(max, view.offset - d * 3))
  if o ~= view.offset then view.offset = o; paint(); if GameTooltip then GameTooltip:Hide() end end
end
local function build()
  win = CreateFrame("Frame", "EyeKneedTeach", UIParent)
  win:SetSize(W, TOP + VISIBLE * ROW_H + 44)
  win:SetFrameStrata("DIALOG")
  T.Front(win)
  win:SetScale((I.db.look and I.db.look.winScale) or 1)
  win:SetMovable(true)
  win:EnableMouse(true)
  win:SetClampedToScreen(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", function(s) s:StartMoving() end)
  win:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); I.db.look.winAt = T.SaveSpot(s) end)
  T.Place(win, I.db.look.winAt, "CENTER", 0, 40)
  win:EnableMouseWheel(true)
  win:SetScript("OnMouseWheel", function(_, d) scrollBy(d) end)
  T.Panel(win)
  if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedTeach") end
  -- header: the profession's icon, the trainer, where he is, the summary
  win.badgeBg = win:CreateTexture(nil, "ARTWORK")
  win.badgeBg:SetSize(40, 40)
  win.badgeBg:SetPoint("TOPLEFT", 13, -13)
  win.badgeBg:SetColorTexture(0, 0, 0, 0.85)
  win.badge = win:CreateTexture(nil, "OVERLAY")
  win.badge:SetSize(36, 36)
  win.badge:SetPoint("CENTER", win.badgeBg, "CENTER")
  win.badge:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  win.title = T.Text(win, 14, T.c.gold)
  win.title:SetPoint("RIGHT", win, "RIGHT", -34, 0)
  win.title:SetWordWrap(false)
  win.sub = T.Text(win, 11, T.c.dim)
  win.sub:SetPoint("TOPLEFT", win.title, "BOTTOMLEFT", 0, -3)
  win.sub:SetPoint("RIGHT", win, "RIGHT", -14, 0)
  win.sub:SetWordWrap(false)
  win.sum = T.Text(win, 11, T.c.text)
  win.sum:SetPoint("TOPLEFT", win.sub, "BOTTOMLEFT", 0, -5)
  win.sum:SetPoint("RIGHT", win, "RIGHT", -14, 0)
  win.sum:SetWordWrap(false)
  win.msg = T.Text(win, 11, T.c.dim)
  win.msg:SetPoint("TOPLEFT", 16, -(TOP + 8))
  win.msg:SetPoint("RIGHT", win, "RIGHT", -16, 0)
  win.msg:SetWordWrap(true)
  local close = CreateFrame("Button", nil, win)
  close:SetSize(20, 20)
  close:SetPoint("TOPRIGHT", -8, -8)
  close.x = T.Text(close, 15, T.c.dim)
  close.x:SetPoint("CENTER")
  close.x:SetText("x")
  close:SetScript("OnClick", function() win:Hide() end)
  close:SetScript("OnEnter", function(s) s.x:SetTextColor(T.rgba(T.c.text)) end)
  close:SetScript("OnLeave", function(s) s.x:SetTextColor(T.rgba(T.c.dim)) end)
  win.rows = {}
  for i = 1, VISIBLE do
    local r = CreateFrame("Button", nil, win)
    r:SetSize(W - 26, ROW_H)
    r:SetPoint("TOPLEFT", 12, -(TOP + (i - 1) * ROW_H))
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.stripe:SetColorTexture(1, 1, 1, 0.035)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.14)
    r.iconBg = r:CreateTexture(nil, "ARTWORK")
    r.iconBg:SetSize(22, 22)
    r.iconBg:SetPoint("LEFT", 4, 0)
    r.iconBg:SetColorTexture(0, 0, 0, 0.9)
    r.icon = r:CreateTexture(nil, "OVERLAY")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("CENTER", r.iconBg, "CENTER")
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.left = T.Text(r, 12, T.c.text)
    r.left:SetPoint("LEFT", r.iconBg, "RIGHT", 8, 0)
    r.left:SetPoint("RIGHT", r, "RIGHT", -128, 0)
    r.left:SetWordWrap(false)
    r.head = T.Text(r, 12, T.c.gold)
    r.head:SetPoint("BOTTOMLEFT", 4, 5)
    r.rule = r:CreateTexture(nil, "ARTWORK")
    r.rule:SetHeight(1)
    r.rule:SetPoint("BOTTOMLEFT", 2, 1)
    r.rule:SetPoint("BOTTOMRIGHT", -2, 1)
    r.rule:SetColorTexture(T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.3)
    r.right = T.Text(r, 11, T.c.dim)
    r.right:SetPoint("RIGHT", -6, 0)
    r.right:SetJustifyH("RIGHT")
    r.right:SetWidth(120)
    r.right:SetWordWrap(false)
    r:SetScript("OnEnter", rowTip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:SetScript("OnClick", rowClick)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, d) scrollBy(d) end)
    win.rows[i] = r
  end
  win.track = win:CreateTexture(nil, "ARTWORK")
  win.track:SetWidth(3)
  win.track:SetPoint("TOPRIGHT", -5, -TOP)
  win.track:SetHeight(VISIBLE * ROW_H)
  win.track:SetColorTexture(1, 1, 1, 0.06)
  win.thumb = win:CreateTexture(nil, "OVERLAY")
  win.thumb:SetWidth(3)
  win.thumb:SetColorTexture(T.c.gold[1], T.c.gold[2], T.c.gold[3], 0.7)
  win.hint = T.Text(win, 10, T.c.dim)
  win.hint:SetPoint("BOTTOMLEFT", 14, 14)
  win.hint:SetText("Click: preview   Shift-click: link in chat")
  win.guide = T.Button(win, "Guide me", 74, 20)
  win.guide:SetPoint("BOTTOMRIGHT", -12, 10)
  win.guide:SetScript("OnClick", function() local c = view.cand; win:Hide(); if c then I:Go(c, "guide") end end)
  win.way = T.Button(win, "Waypoint", 74, 20)
  win.way:SetPoint("RIGHT", win.guide, "LEFT", -6, 0)
  win.way:SetScript("OnClick", function() local c = view.cand; win:Hide(); if c then I:Go(c, "waypoint") end end)
  win:Hide()
end

-- the window's head: badge icon, title, the line under it, the summary; then the rows
local function open(c, badge, sum, list, msg, linked)
  if not win then build() end
  view.cand, view.offset, view.teach = c, 0, nil
  win.badge:SetShown(badge ~= nil); win.badgeBg:SetShown(badge ~= nil)
  if badge then win.badge:SetTexture(badge) end
  win.title:ClearAllPoints()
  win.title:SetPoint("TOPLEFT", badge and 62 or 14, -12)
  win.title:SetPoint("RIGHT", win, "RIGHT", -34, 0)
  win.title:SetText(c.name or "")
  win.sub:SetText((c.sub and ("<" .. c.sub .. ">  ") or "") .. (D:ZoneName(c.pt) or "") .. (c.dist and ("  -  " .. I.Yards(c.dist)) or ""))
  win.sum:SetText(sum or "")
  win.msg:SetText(msg or ""); win.msg:SetShown(msg ~= nil)
  win.hint:SetText(type(linked) == "string" and linked or "Click: preview   Shift-click: link in chat")
  win.hint:SetShown(linked and true or false)
  view.list = list or {}
  win:Show()
  paint()
end
local function join(parts) return table.concat(parts, "   |cff" .. T.HEX.dim .. "-|r   ") end

-- everything trainer `c` (a candidate from the list) can teach you
function TE:Show(c, keep)
  if not (c and c.id) then return end
  local tl = P.TeachList(c.id)
  if not tl then
    open(c, nil, nil, nil, "Nobody has written down what this trainer teaches yet. Talk to the trainer once: EyeKneed reads the window and keeps the list.")
    view.teach = c.id
    return
  end
  -- the header badge: the profession's icon when the trainer teaches just one
  local line, many
  for l in pairs(tl.lines or {}) do if line then many = true end line = l end
  if many then line = nil end
  local pi = D.db and D.db.spf and D.db.spf.ProfessionIcons
  local mine = line and P.Of(line)
  local you = mine and (("Your %s: %d / %d"):format(mine.name, mine.rank, mine.max))
    or (tl.kind == 0 and ("You are level " .. (I.player.level or 1))) or nil
  local parts = {}
  if #tl.now > 0 then parts[#parts + 1] = ("|cff%s%d to learn now|r"):format(T.HEX.good, #tl.now) end
  if #tl.later > 0 then parts[#parts + 1] = #tl.later .. " later" end
  if tl.known > 0 then parts[#parts + 1] = tl.known .. " known" end
  if you then parts[#parts + 1] = "|cff" .. T.HEX.dim .. you .. "|r" end
  local list = {}
  if tl.from then list[1] = { text = "From " .. tl.from .. "'s window: same class." } end
  local function row(it, state)
    it.item = madeItem(it, tl.kind)
    local irow = it.item and D.db.item[it.item]
    -- (class spells come in ranks: the game knows which one this is)
    local rank = not it.item and (it.rank or it.id and (try(C_Spell and C_Spell.GetSpellSubtext, it.id) or try(GetSpellSubtext, it.id)))
    local e = { it = it, state = state, icon = iconOf(it), tip = spellTip,
      label = ("|cff%s[%s]|r%s"):format(irow and (QUALITY[irow[2] or 1] or QUALITY[1]) or SPELL_HEX, it.plain,
        (type(rank) == "string" and rank ~= "") and ("  |cff" .. T.HEX.dim .. rank .. "|r") or ""),
      link = it.id and spellLink(it.id, it.plain) or nil, link2 = it.item and itemLink(it.item) or nil,
      dim = state ~= "now", gray = state == "later" }
    if state == "now" then e.right = it.cost > 0 and I.Money(it.cost) or "free"
    elseif state == "later" then e.right, e.rcolor = it.short or it.why or "", T.c.bad
    else e.right, e.rcolor, e.ralpha = "known", T.c.good, 0.7 end
    list[#list + 1] = e
  end
  if #tl.now > 0 then
    list[#list + 1] = { head = "You can learn now", right = "all for " .. (tl.cost > 0 and I.Money(tl.cost) or "free") }
    for _, it in ipairs(tl.now) do row(it, "now") end
  else
    list[#list + 1] = { head = "You can learn now" }
    list[#list + 1] = { text = "Nothing new for you here right now." }
  end
  if #tl.later > 0 then
    list[#list + 1] = { head = "Later", right = "what it needs" }
    for _, it in ipairs(tl.later) do row(it, "later") end
  end
  if #tl.knownList > 0 then
    list[#list + 1] = { head = "You already know" }
    for _, it in ipairs(tl.knownList) do row(it, "known") end
  end
  local at = keep and view.offset or 0
  open(c, line and pi and pi[line] or nil, join(parts), list, nil, true)
  view.teach = c.id
  if at > 0 then view.offset = math.max(0, math.min(at, #list - VISIBLE)); paint() end
end
-- (his window was read while this one is open: the list comes at once, and moves on as you learn)
I:On("IN_TAUGHT", function(npc)
  local c = view.cand
  if win and win:IsShown() and c and c.id == npc and view.teach == npc then TE:Show(c, true) end
end)

-- ------------------------------------------------------------------ what a vendor sells
-- ForeverDB: vend (item -> its vendors), vendx[npc][item] = { p = copper, s = stack, n = how many he has,
-- u = false when you can't use it, r = { requirement lines } } as players saw it, vp[item][1] = the price
-- seen, vlim[npc][item] = { count, seconds until one more comes back }.
local function clock(sec)
  sec = math.floor((sec or 0) + 0.5)
  if sec >= 3600 then return ("%d h %02d min"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
  return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end
local function itemTip(tt, e)
  gameTip(tt, "item", e.item, e.name)
  if e.price then
    tt:AddDoubleLine(e.stack and e.stack > 1 and ("Price for " .. e.stack) or "Price", I.Money(e.price), 1, 0.82, 0, 1, 1, 1)
    if e.listPrice then tt:AddLine("The item's list price - your price can differ with reputation.", 0.72, 0.62, 0.5, true) end
  else
    tt:AddLine("Price not recorded yet - EyeKneed notes it when you open his window.", 0.72, 0.62, 0.5, true)
  end
  if e.limit then
    tt:AddLine(("Limited: he has %d at a time%s."):format(e.limit, e.back and (", one more every " .. clock(e.back)) or ""), 1, 0.82, 0.6, true)
  end
  for _, l in ipairs(e.reqs or {}) do tt:AddLine(l, 1, 0.38, 0.32, true) end
  if e.repPriced then tt:AddLine("Your price at your standing with his faction.", 0.72, 0.62, 0.5, true) end
  if e.rep then
    local R = e.rep
    local need = I.Catalog.STANDING[R.need + 1] or "?"
    if R.mine and R.mine >= R.need then
      tt:AddLine(("Needs %s with %s - you have it."):format(need, R.name), 0.4, 0.9, 0.4, true)
    else
      tt:AddLine(("Needs %s with %s%s."):format(need, R.name,
        R.mine and (" - you're " .. (I.Catalog.STANDING[R.mine + 1] or "below that")) or ""), 1, 0.38, 0.32, true)
    end
    tt:AddLine("Reputation reference: Kovarel, kovarel.com", 0.5, 0.5, 0.5, true)
  end
end
function TE:ShowStock(c)
  if not (c and c.id) then return end
  local DB = D.db
  local x, lim = DB.vendx and DB.vendx[c.id] or {}, DB.vlim and DB.vlim[c.id] or {}
  local ok, limited = {}, {}
  for _, item in ipairs(I.Catalog.StockOf(c.id) or {}) do
    local row = DB.item and DB.item[item]
    local name = (row and row[1]) or try(I.ItemInfo, item) or ("Item " .. item)
    local v, l = x[item] or {}, lim[item]
    local e = { item = item, name = name, tip = itemTip, link = itemLink(item),
      icon = try(C_Item and C_Item.GetItemIconByID, item) or (row and row[8] and row[8] ~= 0 and row[8]) or QUESTION,
      label = ("|cff%s[%s]|r"):format(QUALITY[row and row[2] or 1] or QUALITY[1], name),
      stack = v.s,
      limit = (l and l[1]) or v.n, back = l and l[2], reqs = v.r, sort = name:lower() }
    local p, st, list = I.Catalog.Price(c.id, item)
    e.price, e.stack, e.listPrice = p, st or e.stack, list
    -- your price at your standing with his faction (a reputation vendor)
    local rp = I.Catalog.RepPrice(c.id, item)
    if rp then e.price, e.listPrice, e.repPriced = rp, nil, true end
    -- a reward that needs a standing (quartermasters): said, and dimmed while you don't have it
    local fac, need = I.Catalog.RepNeed(item)
    if fac and need then
      local mine = I.Catalog.MyStanding(fac)
      e.rep = { fac = fac, need = need, mine = mine, name = I.Catalog.FactionName(fac) }
      if not (mine and mine >= need) then e.dim = true end
    end
    e.right = e.price and (I.Money(e.price) .. ((e.stack and e.stack > 1) and (" |cff" .. T.HEX.dim .. "x" .. e.stack .. "|r") or "")) or "|cff" .. T.HEX.dim .. "?|r"
    if v.u == false then e.dim = true end
    if e.rep then
      local ok = e.rep.mine and e.rep.mine >= e.rep.need
      e.label = e.label .. (" |cff%s(%s)|r"):format(ok and T.HEX.good or T.HEX.bad, I.Catalog.STANDING[e.rep.need + 1] or "?")
    end
    local t = e.limit and limited or ok
    t[#t + 1] = e
  end
  local function byName(a, b) return a.sort < b.sort end
  table.sort(ok, byName); table.sort(limited, byName)
  local n = #ok + #limited
  if n == 0 then
    return open(c, nil, nil, nil, "ForeverDB has nothing recorded for sale here yet. It's added once someone opens his window in game (or with the next ForeverDB update).")
  end
  local parts = { ("|cff%s%d for sale|r"):format(T.HEX.good, n) }
  if #limited > 0 then parts[#parts + 1] = #limited .. " in limited supply" end
  if I.Catalog.Is("repair", c.id) then parts[#parts + 1] = "repairs" end
  local list = {}
  if #ok > 0 then
    list[#list + 1] = { head = "Sells", right = "price" }
    for _, e in ipairs(ok) do list[#list + 1] = e end
  end
  if #limited > 0 then
    list[#list + 1] = { head = "Limited supply", right = "price" }
    for _, e in ipairs(limited) do list[#list + 1] = e end
  end
  open(c, nil, join(parts), list, nil, true)
end

-- ------------------------------------------------------------------ where a flight master flies
local TAXI_ICON = "Interface\\TaxiFrame\\UI-Taxi-Icon-Green"
local TAXI_GRAY = "Interface\\TaxiFrame\\UI-Taxi-Icon-Gray"
local function flightTip(tt, e)
  local f = e.flight
  tt:SetText(f.node.name, 1, 0.82, 0)
  tt:AddDoubleLine("Flight time", clock(f.secs), 1, 1, 1, 1, 1, 1)
  if f.cost then tt:AddDoubleLine("Cost", f.cost > 0 and I.Money(f.cost) or "free", 1, 1, 1, 1, 1, 1)
  else tt:AddLine("Cost: shown once you've opened this flight master's map.", 0.72, 0.62, 0.5, true) end
  if #f.via > 0 then tt:AddLine("By way of " .. table.concat(f.via, ", "), 0.72, 0.62, 0.5, true) end
  tt:AddLine(" ")
  if f.known then
    tt:AddLine("Click: plan this flight - EyeKneed guides you to this flight master, and when you right-click him you take off by yourself.", 0.6, 0.6, 0.6, true)
  else
    tt:AddLine("You haven't discovered this flight master yet.", 1, 0.38, 0.32, true)
    tt:AddLine("Click: be guided there to unlock it.", 0.6, 0.6, 0.6, true)
  end
end
-- a flight master as something to be guided to (the same shape the list's rows have)
local function flightCand(n)
  local TR = I.Travel
  local pt = TR.MasterPoint(n)
  local here = D:PlayerPos()
  local c = { key = "taxi" .. n.id, name = n.name, sub = "Flight master", pt = pt, node = n,
    dist = here and here.i == pt.i and D.Dist(here, pt) or nil, sure = true, tags = {}, lines = {} }
  c.far = c.dist == nil
  if pt.npc then c.id = pt.npc; c.npcName = pt.npcName end
  return c
end
-- a small yes / no question of EyeKneed's own
local ask
function TE:Confirm(text, yes, onYes, onClose, noText, onNo)
  if not ask then
    ask = CreateFrame("Frame", "EyeKneedAsk", UIParent)
    ask:SetSize(330, 112)
    ask:SetPoint("CENTER", 0, 160)
    ask:SetFrameStrata("FULLSCREEN_DIALOG")
    ask:EnableMouse(true)
    T.Panel(ask)
    if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedAsk") end
    ask.text = T.Text(ask, 12, T.c.text)
    ask.text:SetPoint("TOPLEFT", 16, -14)
    ask.text:SetPoint("RIGHT", ask, "RIGHT", -16, 0)
    ask.text:SetWordWrap(true)
    ask.text:SetJustifyH("CENTER")
    ask.no = T.Button(ask, "No", 90, 22)
    ask.no:SetPoint("BOTTOMLEFT", ask, "BOTTOM", 6, 12)
    ask.no:SetScript("OnClick", function() local f = ask.noFn; ask:Hide(); if f then f() end end)
    ask.yes = T.Button(ask, "Yes", 120, 22)
    ask.yes:SetPoint("BOTTOMRIGHT", ask, "BOTTOM", -6, 12)
    ask.yes:SetScript("OnClick", function() ask:Hide(); if ask.fn then ask.fn() end end)
  end
  if ask:IsShown() and ask.onClose then local f = ask.onClose; ask.onClose = nil; f() end
  ask:SetScript("OnHide", function() local f = ask.onClose; ask.onClose = nil; if f then f() end end)
  ask.text:SetText(text)
  ask.yes:SetText(yes or "Yes")
  ask.no:SetText(noText or "No")
  ask.no:SetWidth(noText and 120 or 90)
  ask.fn, ask.noFn = onYes, onNo
  ask.onClose = onClose
  ask:SetHeight(math.max(112, (ask.text:GetStringHeight() or 40) + 62))
  ask:Show()
end
function TE:ShowFlights(c)
  local n = c and c.node
  if not n then return end
  local TR = I.Travel
  local flights = TR:FlightsFrom(n.id)
  local have, miss = {}, {}
  local plan = TR:Planned()
  local function shortOf(node) return node.name:match("^(.-),") or node.name end
  -- a flight you have: plan it - be guided to this flight master; talking to him then takes off
  local function planFlight(e)
    local f = e.flight
    win:Hide()
    if I.Menu then I.Menu:Close() end
    I:Print("Flight planned: |cffe0b04a" .. shortOf(n) .. "|r to |cffe0b04a" .. shortOf(f.node) .. "|r. Right-click the flight master and you take off by yourself.")
    I:Go(c, "guide")
    TR:Plan(f.node, n)
  end
  -- one you haven't found yet: ask, then the fastest way there (hearthstone and known flights included)
  local function unlock(e)
    local f = e.flight
    TE:Confirm("You haven't discovered |cffe0b04a" .. f.node.name .. "|r yet.\n\nDo you want to be guided there to unlock it?", "Yes, guide me", function()
      win:Hide()
      if I.Menu then I.Menu:Close() end
      TR:Plan(nil)
      I:Go(flightCand(f.node), "guide")
    end)
  end
  for _, f in ipairs(flights) do
    local short = shortOf(f.node)
    local zone = f.node.name:match(",%s*(.+)$")
    local planned = plan and plan.to == f.node.id
    local e = { flight = f, tip = flightTip, icon = f.known and TAXI_ICON or TAXI_GRAY, coords = { 0, 1, 0, 1 },
      label = short .. (zone and ("  |cff" .. T.HEX.dim .. zone .. "|r") or "") .. (planned and ("  |cff" .. T.HEX.good .. "planned|r") or ""),
      dim = not f.known, click = f.known and planFlight or unlock }
    e.right = clock(f.secs) .. (f.known and ("   " .. (f.cost and (f.cost > 0 and I.Money(f.cost) or "free") or ("|cff" .. T.HEX.dim .. "?|r"))) or "")
    local t = f.known and have or miss
    t[#t + 1] = e
  end
  local here = TR:Known(n.id)
  local parts = { ("|cff%s%d flight%s|r"):format(T.HEX.good, #have, #have == 1 and "" or "s") }
  if #miss > 0 then parts[#parts + 1] = #miss .. " not discovered" end
  if not here then parts[#parts + 1] = "|cff" .. T.HEX.bad .. "you don't have this flight master yet|r" end
  local list = {}
  list[#list + 1] = { head = here and "You can fly to" or "You could fly to", right = "time   cost" }
  if #have == 0 then list[#list + 1] = { text = "No flight master you know connects to this one." } end
  for _, e in ipairs(have) do list[#list + 1] = e end
  if #miss > 0 then
    list[#list + 1] = { head = "Not discovered yet", right = "time" }
    for _, e in ipairs(miss) do list[#list + 1] = e end
  end
  open(c, nil, join(parts), list, nil, "Click a flight: plan it   Undiscovered: be guided there")
end

-- ------------------------------------------------------------------ a hunter's stable
-- The game only says what's in your stable while a stable master's window is open, so EyeKneed notes it
-- then (this character): EyeKneedChar.stable = { slots = owned, max, next = copper for the next slot,
-- pets = { { slot (0 = with you), name, level, family, icon } }, at = when }.
local SLOT_PRICE = { 500, 50000 }      -- the classic prices, until the stable master's own is seen
local function scanStable()
  if not I.char then return end
  local st = { pets = {}, at = time and time() or 0 }
  local function num(v) return type(v) == "number" and not I.Secret(v) and v or nil end
  st.slots = num(try(GetNumStableSlots))
  st.max = num(NUM_PET_STABLE_SLOTS)
  st.next = num(try(GetNextStableSlotCost))
  if GetStablePetInfo then
    for i = 0, (st.max or 4) do
      local ok, icon, name, level, family = pcall(GetStablePetInfo, i)
      if ok and type(name) == "string" and not I.Secret(name) and name ~= "" then
        st.pets[#st.pets + 1] = { slot = i, name = name, level = num(level), family = clean(family) and family or nil, icon = clean(icon) and icon or nil }
      end
    end
  elseif C_StableInfo and C_StableInfo.GetStabledPetList then
    local ok, list = pcall(C_StableInfo.GetStabledPetList)
    for _, p in ipairs(ok and type(list) == "table" and list or {}) do
      if type(p.name) == "string" and not I.Secret(p.name) then
        st.pets[#st.pets + 1] = { slot = num(p.slotID) or #st.pets, name = p.name, level = num(p.level), family = clean(p.familyName) and p.familyName or nil, icon = clean(p.icon) and p.icon or nil }
      end
    end
  end
  -- (what the next slot cost before you bought it: kept, so the list of prices fills in)
  local old = I.char.stable
  st.paid = old and old.paid or {}
  if st.next and st.slots then st.paid[st.slots + 1] = st.next end
  I.char.stable = st
end
for _, ev in ipairs({ "PET_STABLE_SHOW", "PET_STABLE_UPDATE" }) do
  I:On(ev, function() I.After(0.2, function() pcall(scanStable) end) end)
end
local function textTip(tt, e)
  tt:SetText(e.tipTitle or "", 1, 0.82, 0)
  for _, l in ipairs(e.tipLines or {}) do tt:AddLine(l, 1, 1, 1, true) end
end
function TE:ShowStable(c)
  local st = I.char and I.char.stable
  local PET = "Interface\\Icons\\Ability_Hunter_BeastCall"
  local list = {}
  local function petRow(p, right)
    list[#list + 1] = { icon = p.icon or PET, tip = textTip, tipTitle = p.name, right = right, rcolor = T.c.dim,
      label = p.name .. "  |cff" .. T.HEX.dim .. (p.level and ("level " .. p.level .. " ") or "") .. (p.family or "") .. "|r",
      tipLines = { (p.level and ("Level " .. p.level .. " ") or "") .. (p.family or "pet") } }
  end
  -- the pet with you: the game says so any time
  local live = try(UnitExists, "pet") and try(UnitName, "pet")
  local with
  for _, p in ipairs(st and st.pets or {}) do if p.slot == 0 then with = p end end
  if type(live) == "string" and not (with and with.name == live) then
    with = { slot = 0, name = live, level = try(UnitLevel, "pet"), family = try(UnitCreatureFamily, "pet") }
  end
  list[#list + 1] = { head = "With you" }
  if with then petRow(with, "") else list[#list + 1] = { text = "No pet with you." } end
  if not st then
    list[#list + 1] = { head = "In the stable" }
    list[#list + 1] = { text = "Not seen yet - open a stable master's window once" }
    list[#list + 1] = { text = "and EyeKneed remembers your pets and slots." }
  end
  local owned = st and st.slots or 0
  local max = math.max((st and st.max) or #SLOT_PRICE, owned)
  local stabled = 0
  if st then
    list[#list + 1] = { head = "In the stable", right = ("%d of %d slots yours"):format(owned, max) }
    local bySlot = {}
    for _, p in ipairs(st.pets) do if p.slot > 0 then bySlot[p.slot] = p; stabled = stabled + 1 end end
    for i = 1, math.max(owned, 0) do
      if bySlot[i] then petRow(bySlot[i], "slot " .. i)
      else list[#list + 1] = { icon = PET, gray = true, dim = true, label = "Empty slot", right = "slot " .. i, rcolor = T.c.dim } end
    end
    if owned == 0 then list[#list + 1] = { text = "You don't own a stable slot yet." } end
  end
  if max > owned then
    list[#list + 1] = { head = "Slots you can buy", right = "price" }
    for i = owned + 1, max do
      local seen = st and ((i == owned + 1 and st.next) or (st.paid and st.paid[i])) or nil
      local price = seen or SLOT_PRICE[i]
      list[#list + 1] = { icon = PET, gray = true, label = "Slot " .. i .. ((i > owned + 1) and ("  |cff" .. T.HEX.dim .. "after slot " .. (i - 1) .. "|r") or ""),
        right = price and (I.Money(price) .. (seen and "" or " |cff" .. T.HEX.dim .. "?|r")) or ("|cff" .. T.HEX.dim .. "?|r"),
        tip = textTip, tipTitle = "Stable slot " .. i,
        tipLines = { seen and ("Costs " .. I.Money(price) .. " (what the stable master asked).")
          or (price and ("About " .. I.Money(price) .. " - the classic price; EyeKneed shows the real one once you've opened a stable master's window.")
          or "Price not known yet - shown once you've opened a stable master's window.") } }
    end
  end
  local parts = {}
  if st then
    parts[#parts + 1] = ("|cff%s%d pet%s in the stable|r"):format(T.HEX.good, stabled, stabled == 1 and "" or "s")
    parts[#parts + 1] = ("%d of %d slots"):format(owned, max)
    if date and st.at and st.at > 0 then parts[#parts + 1] = "|cff" .. T.HEX.dim .. "seen " .. date("%b %d", st.at) .. "|r" end
  else
    parts[#parts + 1] = "|cff" .. T.HEX.dim .. "Your stable hasn't been seen yet|r"
  end
  open(c, PET, join(parts), list)
end

-- ------------------------------------------------------------------ which auction house
-- the goblins' (neutral: both sides, its own prices) or your side's: then the way to the nearest
function TE:AskAuction(c)
  local side = I.player.faction == "H" and "Horde" or "Alliance"
  local function go(kind)
    local here = D:PlayerPos()
    local list = I.Catalog.FindAuction(here, kind)
    -- (the quickest to get to, flights and boats counted - not the nearest as the crow flies)
    local best, bt = list[1], nil
    for i = 1, math.min(6, #list) do
      local c2 = list[i]
      local ok, secs = pcall(I.Travel.Estimate, I.Travel, here, c2.pt)
      if ok and type(secs) == "number" and (not bt or secs < bt) then best, bt = c2, secs end
    end
    if not best then I:Print("No " .. (kind == "neutral" and "neutral" or side) .. " auction house found.") return end
    if I.Menu then I.Menu:Close() end
    I:Go(best, "guide")
  end
  TE:Confirm("Which auction house?\n\n|cff" .. T.HEX.gold .. "Neutral|r: Booty Bay, Gadgetzan, Everlook - both sides trade there.\n|cff"
    .. T.HEX.gold .. side .. "|r: your own side's.", "Neutral", function() go("neutral") end, nil, side, function() go("faction") end)
end

-- ------------------------------------------------------------------ what a click on a row shows
-- "teach" (a trainer), "sell" (a vendor), "fly" (a flight master), "stable" (a hunter at a stable
-- master); nothing for anyone else
function TE.IsTrainer(c)
  if not (c and c.id) or c.node then return false end
  local db = D.db or {}
  local spf = db.spf or {}
  return (db.trainer and db.trainer[c.id] ~= nil) or (spf.ProfessionTrainers and spf.ProfessionTrainers[c.id] ~= nil)
    or (spf.ClassTrainers and spf.ClassTrainers[c.id] ~= nil) or false
end
function TE.Kinds(c)
  local k = {}
  if not c then return k end
  if c.node then k[#k + 1] = "fly" return k end
  if TE.IsTrainer(c) then k[#k + 1] = "teach" end
  if c.id and c.key and c.key:sub(1, 1) == "c" then
    if I.Catalog.Is("auction", c.id) then k[#k + 1] = "auction" end
    -- (your stable: hunters only)
    if I.player.class == "HUNTER" and I.Catalog.Is("stable", c.id) then k[#k + 1] = "stable" end
    local st = I.Catalog.StockOf(c.id)
    if st and #st > 0 then k[#k + 1] = "sell" end
  end
  return k
end
local OPEN = { teach = "Show", sell = "ShowStock", fly = "ShowFlights", stable = "ShowStable", auction = "AskAuction" }
TE.LABEL = { teach = "Show What They Can Teach Me", sell = "Show What They Sell", fly = "Show Flight Paths", stable = "Show My Stable", auction = "Neutral or faction auction house..." }
-- a left-click: the first thing he does; an innkeeper shows nothing (user's rule)
-- (unless you came for what she sells: the Food & water row, an item search)
function TE.ClickKind(c, shopping)
  if not c then return nil end
  if not c.node and c.id and not shopping and I.Catalog.Is("inn", c.id) then return nil end
  return TE.Kinds(c)[1]
end
function TE:Open(c, kind, shopping)
  kind = kind or TE.ClickKind(c, shopping)
  if not kind then return false end
  TE[OPEN[kind]](TE, c)
  return true
end

-- ------------------------------------------------------------------ the right-click menu of a row
local function buildCtx()
  ctx = CreateFrame("Frame", "EyeKneedContext", UIParent)
  ctx:SetFrameStrata("TOOLTIP")
  ctx:EnableMouse(true)
  ctx:SetClampedToScreen(true)
  T.Panel(ctx)
  if UISpecialFrames then table.insert(UISpecialFrames, "EyeKneedContext") end
  ctx.rows = {}
  for i = 1, 10 do
    local r = CreateFrame("Button", nil, ctx)
    r:SetSize(216, 20)
    r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 21)
    r.text = T.Text(r, 11, T.c.text)
    r.text:SetPoint("LEFT", 8, 0)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 1, 1, 0.1)
    r:SetScript("OnClick", function(s) ctx:Hide(); if s.fn then s.fn() end end)
    ctx.rows[i] = r
  end
  -- (gone when the mouse has left it for a moment)
  local away = 0
  ctx:SetScript("OnUpdate", function(s, el)
    if s:IsMouseOver() then away = 0 return end
    away = away + el
    if away > 1.2 then s:Hide() end
  end)
  ctx:SetScript("OnShow", function() away = 0 end)
end
function TE:Context(c, others, qr)
  if not (c or qr) then return end
  if not ctx then buildCtx() end
  local items = {}
  if c then
    for _, k in ipairs(TE.Kinds(c)) do items[#items + 1] = { TE.LABEL[k], function() TE:Open(c, k) end } end
  end
  if others then items[#items + 1] = { "Other choices nearby", others } end
  if c then
    items[#items + 1] = { "Waypoint", function() if I.Menu then I.Menu:Close() end; I:Go(c, "waypoint") end }
    items[#items + 1] = { "Guide me", function() if I.Menu then I.Menu:Close() end; I:Go(c, "guide") end }
  end
  -- favourites and the shopping list (Shop.lua)
  local S, spec = I.Shop, qr and I.Catalog.SpecOf(qr)
  if S and spec then
    local fav = S.IsFav(spec)
    items[#items + 1] = { fav and "Remove from favourites" or "Add to favourites", function() S.ToggleFav(spec) end }
  end
  local item = qr and qr.itemID
  if S and item and I.Catalog.CanAuction(item) then
    local e = S.Find(item)
    items[#items + 1] = { e and ("On your shopping list (%d) - one more"):format(e.want or 1) or "Add to shopping list",
      function() S.Add(item, 1) end }
    items[#items + 1] = { "Buy it at the auction house", function() if not S.Find(item) then S.Add(item, 1) end; S.GoToAuction(item) end }
  end
  if #items == 0 then return end
  for i, r in ipairs(ctx.rows) do
    local it = items[i]
    if it then r.text:SetText(it[1]); r.fn = it[2]; r:Show() else r:Hide() end
  end
  ctx:SetSize(228, #items * 21 + 12)
  local x, y = GetCursorPosition()
  local s = UIParent:GetEffectiveScale()
  ctx:ClearAllPoints()
  ctx:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s - 8, y / s + 8)
  ctx:Show()
end
