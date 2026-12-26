-- EyeKneed: testers change a farming route (user 2026-12-26: "if a user is running the sync tool WITH tester role, allow them to modify the
-- route" / "I need to approve it and when they lock in and exit the editor it takes a picture of the route for me to see in the sync app").
-- * Only for somebody ForeverDB Sync says is a tester (E.May). Gathering loops only: camps and dungeons follow the creatures.
-- * Every change is on the route at once. "Lock in" keeps it for this account (EyeKneedCollect.redits, read by Routes.lua), closes the editor and
--   takes a picture: the route's part of the zone map, old way and new, on a screen of its own - nothing else of the game is on it.
-- * EyeKneedCollect.redits[key] = { id, i, n = { x, y, kind, ... } (as froute), was = { ... }, item, items, zone, area, ui, len, waslen, t,
--   shot = when the picture was taken (unix time) } or { id, gone = true, t } (taken back by the tester). ForeverDB Sync reads it from the saved
--   file and shows it to the developer. Whatever is approved reaches everyone with ForeverDB's data (froute), never from here.
-- * The answer: DBCollectorRoutes[id] = { ok = true | false, x = "why" }, written by ForeverDB Sync.
local I = EyeKneed
local D, T, R, U = I.Data, I.T, I.Routes, I.Run
local E = {}
I.Editor = E
local ED                                  -- { route, list = { { x, y, via } }, undo = {}, before = snapshot, was = the stops before, dirty }
local panel, layer, open
local pins, lines = {}, {}
local drag

local function say(m) I:Print(m) end
local function now() return time and time() or 0 end
local FIELDS = { "stops", "len", "walk", "spots", "weight", "score", "meshed", "round", "hand", "handKey" }
local WHY = "Changing routes is for testers: sign in as a tester in ForeverDB Sync, then /reload."

-- a tester? ForeverDB Sync says so in the files it writes for the game
function E.May()
  if I.noEditor then return false end
  local role = rawget(_G, "DBCollectorRole")
  if role ~= nil then return role == "tester" or role == "owner" end
  for _, n in ipairs({ "GuineaPigResults", "CCTesterResults" }) do
    local r = rawget(_G, n)
    if type(r) == "table" and type(r.me) == "table" and r.me.ok == true then return true end
  end
  return false
end
local function mine() -- (the account's own changed routes)
  EyeKneedCollect = type(EyeKneedCollect) == "table" and EyeKneedCollect or {}
  EyeKneedCollect.redits = type(EyeKneedCollect.redits) == "table" and EyeKneedCollect.redits or {}
  return EyeKneedCollect.redits
end

local function copyList(l)
  local o = {}
  for k, s in ipairs(l) do o[k] = { x = s.x, y = s.y, via = s.via and true or nil } end
  return o
end
-- (the one on the map comes before the one you're running)
local function target() return (R.Shown and R.Shown()) or (U.Route and U.Route()) or nil end
-- the bends EyeKneed put in itself (every turn round a rock: hundreds) down to the ones that matter: a turn that is less than `tol` yards
-- off the straight way goes, more and more of them until the route is short enough to change and hand over
local MAX_POINTS, KEEP_POINTS = 150, 110
local function thin(l)
  if #l <= KEEP_POINTS then return l end
  local tol = 6
  while true do
    local out = {}
    -- (from a stop to the next one: Douglas-Peucker on the turns between them)
    local n, first = #l, nil
    for i, s in ipairs(l) do if not s.via then first = i break end end
    if not first then return l end
    local seq = {}
    for i = 0, n do seq[i + 1] = l[(first - 1 + i) % n + 1] end
    local keep = {}
    local function cut(a, b)
      local A, Z, far, fd = seq[a], seq[b], nil, tol
      local dx, dy = Z.x - A.x, Z.y - A.y
      local len2 = dx * dx + dy * dy
      for i = a + 1, b - 1 do
        local p = seq[i]
        local t = len2 > 0 and math.max(0, math.min(1, ((p.x - A.x) * dx + (p.y - A.y) * dy) / len2)) or 0
        local d = math.sqrt((A.x + t * dx - p.x) ^ 2 + (A.y + t * dy - p.y) ^ 2)
        if d > fd then far, fd = i, d end
      end
      if far then keep[far] = true; cut(a, far); cut(far, b) end
    end
    local last = 1
    for i = 2, #seq do if not seq[i].via then cut(last, i); last = i end end
    for i = 1, n do if not seq[i].via or keep[i] then out[#out + 1] = seq[i] end end
    if #out <= KEEP_POINTS or tol > 400 then return out end
    tol = tol * 1.5
  end
end
E.Thin = thin
local function real(l) local n = 0; for _, s in ipairs(l) do if not s.via then n = n + 1 end end return n end
local function nameOf(r) return I.Catalog.ItemName(r.item) .. ", " .. r.zone end
function E.Can(r) return r ~= nil and not r.camp and not r.dungeon and not r.mobs and #(r.stops or {}) > 1 end

-- ------------------------------------------------------------------ the edit
function E.Start(quiet)
  if not E.May() then say(WHY) return false end
  local r = target()
  if not r then say("No route: start one, or press Map on one in the routes list, then change it."); return false end
  if not E.Can(r) then say("That route follows the creatures themselves - there's no loop to change."); return false end
  if ED and ED.route == r then return true end
  if not r.round or (R.Finishing and R.Finishing(r)) or (R.Refining and R.Refining(r)) then
    if R.Finish then R.Finish(r) end
    say("The route is still being worked out - try again in a few seconds.")
    return false
  end
  if ED and ED.dirty then say("Your changes on " .. nameOf(ED.route) .. " aren't locked in: Lock in or Cancel those first."); return false end
  if ED then E.Cancel() end
  local snap = {}
  for _, f in ipairs(FIELDS) do snap[f] = r[f] end
  local l = thin(copyList(r.stops))
  ED = { route = r, list = l, was = copyList(l), waslen = r.len, undo = {}, before = snap }
  E.Panel(); E.Draw()
  if not quiet then say(("Changing %s: %d stops, %d bends."):format(nameOf(r), real(ED.list), #ED.list - real(ED.list))) end
  return true
end
local function same(a, b)
  if #a ~= #b then return false end
  for k, s in ipairs(a) do local t = b[k]; if math.abs(s.x - t.x) > 0.01 or math.abs(s.y - t.y) > 0.01 or (s.via or false) ~= (t.via or false) then return false end end
  return true
end
-- the change is on the route straight away: the arrow follows it
-- (cur: the point a run on it was heading for, see curOf - it goes on to that one)
local function apply(cur, instead)
  if not ED then return end
  local at
  if cur then for k, s in ipairs(ED.list) do if s == cur then at = k end end end
  if not at and instead then at = (instead - 1) % #ED.list + 1 end
  R.SetStops(ED.route, copyList(ED.list), at)
  ED.dirty = not same(ED.list, ED.was)
  E.Panel(); E.Draw()
end
-- which point the arrow is leading to: the run's own, or - still on the way to the route - the one it's sent to first
local function leadIdx()
  local c = ED and U.Current and U.Current()
  if not (c and c.route == ED.route) then return end
  if c.phase == "run" then
    -- (by the point itself: turns left out here are still on the route until something is changed - then the next one that is there)
    local st, i = ED.route.stops, U.Index()
    for off = 0, #st - 1 do
      local s = st[(i - 1 + off) % #st + 1]
      for k, p in ipairs(ED.list) do if s and math.abs(s.x - p.x) < 0.05 and math.abs(s.y - p.y) < 0.05 then return k end end
    end
    return
  end
  for k, s in ipairs(ED.list) do if c.to and math.abs(s.x - c.to.x) < 0.5 and math.abs(s.y - c.to.y) < 0.5 then return k end end
end
local function curOf() local k = leadIdx(); return k and ED.list[k] or nil end
local function mark(l) ED.undo[#ED.undo + 1] = l or copyList(ED.list); if #ED.undo > 60 then table.remove(ED.undo, 1) end end
function E.Undo()
  if not ED or #ED.undo == 0 then return end
  ED.list = table.remove(ED.undo)
  apply()
end
function E.Remove(k)
  if not (ED and ED.list[k]) then return end
  if not ED.list[k].via and real(ED.list) <= 2 then say("A route needs 2 stops."); return end
  local cur = curOf()
  mark(); table.remove(ED.list, k); apply(cur, k)
end
function E.Swap(k)
  local s = ED and ED.list[k]
  if not s then return end
  if not s.via and real(ED.list) <= 2 then say("A route needs 2 stops."); return end
  mark(); s.via = not s.via or nil; apply(curOf())
end
local function dst(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- into the leg it lengthens least; after `after` when given
function E.Add(x, y, via, after)
  if not ED then return end
  if #ED.list >= MAX_POINTS then say("That's as many points as a route can have."); return end
  local l, p = ED.list, { x = x, y = y, via = via and true or nil }
  local best, add = after and after + 1, nil
  if not best then
    for k = 1, #l do
      local a, b = l[k], l[k % #l + 1]
      local d = dst(a, p) + dst(p, b) - dst(a, b)
      if not add or d < add then best, add = k + 1, d end
    end
  end
  local cur = curOf()
  mark(); table.insert(l, best or #l + 1, p); apply(cur)
end
function E.Cancel(quiet)
  if not ED then return end
  local r, was = ED.route, ED.route.stops
  if ED.dirty or r.stops ~= ED.before.stops then
    for _, f in ipairs(FIELDS) do r[f] = ED.before[f] end
    if U.Remapped then pcall(U.Remapped, r, was) end
    if ED.dirty and quiet ~= true then say("Cancelled - the route is as it was.") end
  end
  ED, drag = nil, nil
  E.Panel(); E.Draw()
  if R.Redraw then R.Redraw() end
end
local function pack(l)
  local n = {}
  for _, s in ipairs(l) do
    n[#n + 1] = math.floor(s.x * 10 + 0.5) / 10
    n[#n + 1] = math.floor(s.y * 10 + 0.5) / 10
    n[#n + 1] = s.via and 1 or 0
  end
  return n
end
local function rid()
  local abc, s = "0123456789abcdefghijklmnopqrstuvwxyz", ""
  for _ = 1, 12 do local i = math.random(1, 36); s = s .. abc:sub(i, i) end
  return s
end
-- "Lock in": kept, handed over, the editor closes, the picture is taken
function E.Lock()
  if not ED then return end
  if not ED.dirty then say("Nothing changed yet.") return end
  if #ED.list > MAX_POINTS then say(("A route can have 150 points at most, this one has %d: remove some bends first."):format(#ED.list)) return end
  local r = ED.route
  local key = R.NewHandKey(r)
  local all, old = mine(), mine()[key]
  local items = {}
  for k, it in ipairs(r.items or { r.item }) do items[k] = it end
  local e = { id = rid(), i = r.inst, n = pack(ED.list), was = pack(ED.was), item = r.item, items = items, name = I.Catalog.ItemName(r.item), zone = r.zone, area = r.area, ui = r.ui,
    len = math.floor(r.len or 0), waslen = math.floor(ED.waslen or 0), t = now(), v = I.REV }
  -- (changed again: still compared with the route everyone has - the one from before his first change, or that change once it's approved)
  if old then
    e.old = type(old.old) == "table" and old.old or {}
    table.insert(e.old, 1, old.id)                -- (the ones this replaces, for ForeverDB Sync)
    for k = #e.old, 11, -1 do e.old[k] = nil end
    local a = E.Answer(old.id)
    if not old.gone and type(old.was) == "table" then
      if a and a.ok or not a and old.told then e.was, e.waslen = old.n, old.len else e.was, e.waslen = old.was, old.waslen end
    end
  end
  all[key] = e
  r.handKey = key
  ED, drag, open = nil, nil, false
  R.Forget()
  E.Panel(); E.Draw()
  say("Locked in: " .. nameOf(r) .. ". You run it like this from now on; everyone else gets it once the developer has approved it. "
    .. "A picture of it goes along - it's sent after your next /reload or log out.")
  E.Picture(e)
end
local function unpackList(n)
  local l = {}
  for j = 1, #(n or {}) - 2, 3 do l[#l + 1] = { x = n[j], y = n[j + 1], via = n[j + 2] == 1 or nil } end
  return l
end
-- a route that is under way (or on the map) as he had changed it: as it was before, right away
local function revert(key, was)
  R.Forget()
  if type(was) ~= "table" or #was < 6 then return end
  if ED and (ED.route.handKey or R.HandKey(ED.route)) == key then E.Cancel(true) end
  local seen, list = {}, { (U.Route and U.Route()) or false, (R.Shown and R.Shown()) or false }
  for _, leg in ipairs(I.Farm and I.Farm.plan and I.Farm.plan.legs or {}) do list[#list + 1] = leg.route or false end      -- (the farm list's next ones)
  for _, r in ipairs(list) do
    if r and not seen[r] and E.Can(r) and (r.handKey or (R.HandKey(r))) == key then
      seen[r] = true
      R.SetStops(r, unpackList(was))
      local theirs = R.Everyone()[key]
      local hand = type(theirs) == "table" and not theirs.del
      r.hand, r.handKey = hand or nil, hand and key or nil
    end
  end
end
-- back to the route everyone has
function E.Usual()
  local r = (ED and ED.route) or target()
  if not r then return end
  local key = r.handKey
  local e = key and mine()[key]
  if not e or e.gone then say("This is the usual route already" .. (ED and ED.dirty and " (Cancel drops your changes)." or ".")); return end
  if ED then E.Cancel() end
  mine()[key] = { id = e.id, old = e.old, gone = true, t = now() }
  revert(key, e.was)
  say("Your changes to " .. nameOf(r) .. " are taken back: it's the usual route again.")
  E.Panel()
end

-- ------------------------------------------------------------------ the developer's answer
function E.Answer(id)
  local a = rawget(_G, "DBCollectorRoutes")
  a = type(a) == "table" and a[id] or nil
  return type(a) == "table" and type(a.ok) == "boolean" and a or nil
end
local function alike(a, b)
  if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
  for k = 1, #a do if math.abs((tonumber(a[k]) or 0) - (tonumber(b[k]) or 0)) > 0.06 then return false end end
  return true
end
function E.Answers()
  local everyone = R.Everyone()
  for key, e in pairs(mine()) do
    local a = type(e) == "table" and e.id and E.Answer(e.id)
    local theirs = type(everyone[key]) == "table" and everyone[key] or nil
    if type(e) ~= "table" then mine()[key] = nil
    elseif e.gone then
      if now() - (tonumber(e.t) or 0) > 30 * 86400 then mine()[key] = nil end
    elseif a and a.ok and not e.told then
      e.told = now()                             -- (kept: ForeverDB Sync's answers go after 60 days)
      say("Your change to the " .. tostring(e.name) .. " route in " .. tostring(e.zone) .. " was approved - everyone gets it with ForeverDB's next data.")
    elseif a and not a.ok then
      mine()[key] = nil
      revert(key, e.was)
      -- (ForeverDB Sync writes a | in it as || already)
      local why = type(a.x) == "string" and a.x ~= "" and (': "' .. a.x:gsub("||", "|"):sub(1, 160):gsub("|", "||") .. '".') or "."
      say("Your change to the " .. tostring(e.name) .. " route in " .. tostring(e.zone) .. " wasn't approved" .. why .. " You have the usual route again.")
    elseif (a and a.ok or e.told) and theirs and (alike(theirs.n, e.n) or (tonumber(theirs.t) or 0) > (tonumber(e.t) or 0) and now() - (tonumber(e.told) or 0) > 7 * 86400) then
      mine()[key] = nil                          -- (it came back with the data: that copy counts from now on)
      R.Forget()
    end
  end
end

-- ------------------------------------------------------------------ the picture
local PIC, taking
local queue = {}                          -- the ones still to be taken
local OLD, NEW, GONE, ADDED = { 0.95, 0.3, 0.25 }, { 1, 0.8, 0.32 }, { 1, 0.35, 0.3 }, { 0.35, 1, 0.5 }
local DOT = "Interface\\COMMON\\Indicator-Gray"
local function buildPic()
  PIC = CreateFrame("Frame", "EyeKneedRoutePicture", UIParent)
  PIC:SetFrameStrata("TOOLTIP")
  PIC:SetFrameLevel(9000)
  PIC:SetAllPoints(UIParent)
  local bg = PIC:CreateTexture(nil, "BACKGROUND")
  bg:SetPoint("TOPLEFT", -400, 400)                -- (all of the screen, wherever the edges of the interface are)
  bg:SetPoint("BOTTOMRIGHT", 400, -400)
  bg:SetColorTexture(0.05, 0.05, 0.06, 1)
  PIC.title = T.Text(PIC, 20, T.c.gold)
  PIC.title:SetPoint("TOP", 0, -12)
  PIC.sub = T.Text(PIC, 13, T.c.text)
  PIC.sub:SetPoint("TOP", PIC.title, "BOTTOM", 0, -4)
  PIC.view = CreateFrame("Frame", nil, PIC)
  PIC.view:SetPoint("TOP", 0, -64)
  if PIC.view.SetClipsChildren then PIC.view:SetClipsChildren(true) end
  PIC.map = CreateFrame("Frame", nil, PIC.view)
  PIC.over = CreateFrame("Frame", nil, PIC.map)
  PIC.over:SetAllPoints(PIC.map)
  PIC.over:SetFrameLevel(PIC.map:GetFrameLevel() + 5)
  PIC.tiles, PIC.lines, PIC.dots, PIC.nums = {}, {}, {}, {}
  PIC:Hide()
end
-- the zone's map art and what of it is explored, in map widths
local function art(ui, S, h)
  local n = 0
  local function put(tex, x, y, w, hh, u, v, sub)
    n = n + 1
    local t = PIC.tiles[n]
    if not t then t = PIC.map:CreateTexture(nil, "BACKGROUND"); PIC.tiles[n] = t end
    t:SetDrawLayer("BACKGROUND", sub)
    t:SetTexture(tex)
    t:SetTexCoord(0, u, 0, v)
    t:SetSize(w * S, hh * S)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", PIC.map, "TOPLEFT", x * S, -y * S)
    t:Show()
  end
  local L = C_Map.GetMapArtLayers(ui)[1]
  local W, tw, th = L.layerWidth, L.tileWidth, L.tileHeight
  local cols, rows = math.ceil(W / tw), math.ceil(L.layerHeight / th)
  local ids = C_Map.GetMapArtLayerTextures(ui, 1)
  for r = 1, rows do for c = 1, cols do
    local id = ids[(r - 1) * cols + c]
    if id then put(id, (c - 1) * tw / W, (r - 1) * th / W, tw / W, th / W, 1, 1, 0) end
  end end
  local ex = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures and C_MapExplorationInfo.GetExploredMapTextures(ui)
  local function part(size, tile, k, count)
    if k < count then return tile, tile end
    local px = size % tile
    if px == 0 then px = tile end
    local file = 16
    while file < px do file = file * 2 end
    return px, file
  end
  for _, o in ipairs(ex or {}) do
    local nw, nh = math.ceil(o.textureWidth / tw), math.ceil(o.textureHeight / th)
    for r = 1, o.isShownByMouseOver and 0 or nh do
      local ph, fh = part(o.textureHeight, th, r, nh)
      for c = 1, nw do
        local pw, fw = part(o.textureWidth, tw, c, nw)
        local id = o.fileDataIDs[(r - 1) * nw + c]
        if id then put(id, (o.offsetX + tw * (c - 1)) / W, (o.offsetY + th * (r - 1)) / W, pw / W, ph / W, pw / fw, ph / fh, 1) end
      end
    end
  end
end
local function ratio(ui)
  local ok, l = pcall(function() local L = C_Map.GetMapArtLayers(ui)[1]; return L.layerHeight / L.layerWidth end)
  return ok and type(l) == "number" and l > 0.2 and l < 3 and l or nil
end
function E.DrawPicture(e)
  if not PIC then buildPic() end
  for _, k in ipairs({ "tiles", "lines", "dots", "nums" }) do for _, t in ipairs(PIC[k]) do t:Hide() end end
  local new, was = unpackList(e.n), unpackList(e.was)
  -- where a point is, in map widths: on the zone's map, else plain north-up yards
  local h = e.ui and ratio(e.ui)
  local function at(p)
    if h then
      local x, y = D:OnMap({ i = e.i, x = p.x, y = p.y }, e.ui, true)
      if x then return x, y * h end
      return nil
    end
    return -p.y / 5000, -p.x / 5000
  end
  for _, l in ipairs({ new, was }) do for _, p in ipairs(l) do if h and not at(p) then h = nil end end end
  local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
  for _, l in ipairs({ new, was }) do for _, p in ipairs(l) do
    p.u, p.v = at(p)
    x0, y0, x1, y1 = math.min(x0, p.u), math.min(y0, p.v), math.max(x1, p.u), math.max(y1, p.v)
  end end
  local VW, VH = UIParent:GetWidth() - 40, UIParent:GetHeight() - 78
  local S = math.min(VW / math.max((x1 - x0) * 1.25, 1e-4), VH / math.max((y1 - y0) * 1.25, 1e-4))
  local L, R2, T1, B = 0, 1, 0, h or 1             -- (the zone, and past its edge where the route goes)
  if h then
    if x0 < 0 then L = x0 - 0.03 end
    if x1 > 1 then R2 = x1 + 0.03 end
    if y0 < 0 then T1 = y0 - 0.03 end
    if y1 > h then B = y1 + 0.03 end
    local whole = math.min(VW / (R2 - L), VH / (B - T1))
    S = math.max(math.min(S, 5 * whole), whole)    -- (never smaller than the whole zone)
    VW, VH = math.min(VW, S * (R2 - L)), math.min(VH, S * (B - T1))
  end
  PIC.view:SetSize(VW, VH)
  PIC.map:SetSize(h and S or VW, h and S * h or VH)
  local ox, oy = VW / 2 - (x0 + x1) / 2 * S, VH / 2 - (y0 + y1) / 2 * S
  if h then ox, oy = math.min(-L * S, math.max(VW - S * R2, ox)), math.min(-T1 * S, math.max(VH - S * B, oy)) end
  PIC.map:ClearAllPoints()
  PIC.map:SetPoint("TOPLEFT", PIC.view, "TOPLEFT", ox, -oy)
  if h then pcall(art, e.ui, S, h) end
  local nl, nd, nn = 0, 0, 0
  local function loop(l, c, w, a, sub)
    for k, p in ipairs(l) do
      local q = l[k % #l + 1]
      for _, s in ipairs({ { { 0, 0, 0 }, w + 3, a * 0.8, sub }, { c, w, a, sub + 1 } }) do
        nl = nl + 1
        local t = PIC.lines[nl]
        if not t then t = PIC.over:CreateLine(nil, "ARTWORK"); PIC.lines[nl] = t end
        t:SetDrawLayer("ARTWORK", s[4])
        t:SetColorTexture(s[1][1], s[1][2], s[1][3], s[3])
        t:SetThickness(s[2])
        t:SetStartPoint("TOPLEFT", PIC.map, p.u * S, -p.v * S)
        t:SetEndPoint("TOPLEFT", PIC.map, q.u * S, -q.v * S)
        t:Show()
      end
    end
  end
  local function dot(p, c, d)
    nd = nd + 1
    local t = PIC.dots[nd]
    if not t then t = PIC.over:CreateTexture(nil, "OVERLAY"); PIC.dots[nd] = t end
    t:SetTexture(DOT); t:SetVertexColor(c[1], c[2], c[3], 1); t:SetSize(d, d)
    t:ClearAllPoints(); t:SetPoint("CENTER", PIC.map, "TOPLEFT", p.u * S, -p.v * S)
    t:Show()
  end
  local function has(l, p) for _, q in ipairs(l) do if math.abs(q.x - p.x) < 1 and math.abs(q.y - p.y) < 1 and (q.via or false) == (p.via or false) then return true end end return false end
  loop(was, OLD, 2, 0.75, 1)
  loop(new, NEW, 3, 1, 3)
  local gone, added, stop = 0, 0, 0
  for _, p in ipairs(was) do if not has(new, p) then gone = gone + 1; dot(p, GONE, p.via and 10 or 15) end end
  for _, p in ipairs(new) do
    local fresh = not has(was, p)
    if fresh then added = added + 1 end
    dot(p, fresh and ADDED or NEW, p.via and 10 or 15)
    if not p.via then
      stop, nn = stop + 1, nn + 1
      local f = PIC.nums[nn]
      if not f then f = T.Text(PIC.over, 11, T.c.text, "OUTLINE"); PIC.nums[nn] = f end
      f:SetText(tostring(stop))
      f:ClearAllPoints(); f:SetPoint("BOTTOM", PIC.map, "TOPLEFT", p.u * S, -p.v * S + 7)
      f:Show()
    end
  end
  PIC.title:SetText(tostring(e.name) .. " - " .. tostring(e.zone))
  PIC.sub:SetText(("%d stops, %s yd (before: %d stops, %s yd)   |cffffcc52the new way|r   |cfff24d40the old way|r   |cff59ff80%d new|r   |cffff594d%d gone|r"):format(
    real(new), tostring(e.len or "?"), real(was), tostring(e.waslen or "?"), added, gone))
  return h ~= nil, S
end
local function busy() return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false end
local function hidden() return UIParent.IsVisible and UIParent:IsVisible() == false end      -- (Alt-Z, a cutscene: the picture wouldn't be on the screen)
local function setFormat(v) pcall((C_CVar and C_CVar.SetCVar) or SetCVar, "screenshotFormat", v) end
local function down()                       -- the picture off the screen, the game's setting back
  local p = taking
  taking = nil
  if PIC then PIC:Hide() end
  if p and p.format then setFormat(p.format) end
  return p
end
local function later(e)
  for k = #queue, 1, -1 do if queue[k] == e then table.remove(queue, k) end end
  queue[#queue + 1] = e
end
local function failed(e)
  e.pic = nil
  say("The picture of your route didn't work - the route itself is locked in and goes along without it.")
end
local function done(ok)
  local p = down()
  if not p then return end
  if ok then p.e.shot, p.e.pic = now(), nil else failed(p.e) end
end
-- (the screen shows the route for about a second: never in a fight or while the interface is hidden - then right after it)
function E.Picture(e)
  if type(Screenshot) ~= "function" then return end
  e.pic = "wait"                             -- (still to be taken after a /reload)
  if taking or busy() or hidden() then later(e) return end
  local ok, err = pcall(E.DrawPicture, e)
  if not ok then I:Debug("route picture: " .. tostring(err)); if PIC then PIC:Hide() end; failed(e) return end
  local get, set = (C_CVar and C_CVar.GetCVar) or GetCVar, (C_CVar and C_CVar.SetCVar) or SetCVar
  local f = get and get("screenshotFormat")
  taking = { e = e }
  if set and f and f ~= "jpg" and f ~= "jpeg" and pcall(set, "screenshotFormat", "jpg") then taking.format = f end
  PIC:Show()
  local this = taking
  -- (the map's pictures need a moment to load)
  I.After(0.7, function()
    if taking ~= this then return end
    if busy() or hidden() then down(); later(e) return end
    this.shooting = true
    pcall(Screenshot)
  end)
  I.After(4, function() if taking == this then done(false) end end)
end
local waited = 0
local function pump(el)                      -- (the next one, a second after nothing stands in the way)
  if #queue == 0 then return end
  if taking or busy() or hidden() then waited = 0 return end
  waited = waited + el
  if waited < 1 then return end
  waited = 0
  local e = table.remove(queue, 1)
  for _, x in pairs(mine()) do if x == e then E.Picture(e) return end end      -- (changed again or taken back since: not needed)
end
I:On("SCREENSHOT_SUCCEEDED", function() if taking and taking.shooting then done(true) end end)
I:On("SCREENSHOT_FAILED", function() if taking and taking.shooting then done(false) end end)
I:On("PLAYER_REGEN_DISABLED", function()
  if not taking then return end
  if taking.shooting then I.After(0.2, function() if taking then PIC:Hide() end end) return end
  later(down().e)
end)
I:On("PLAYER_LOGOUT", function() down() end)
-- (before the run is kept for after a /reload: what isn't locked in doesn't stay on the route)
function E.Suspend() if ED then E.Cancel(true) end end

-- ------------------------------------------------------------------ from where you stand
local function here()
  local p = D:PlayerPos()
  local r = ED and ED.route
  if not (p and r and p.i == r.inst) then say("You're not on this route's continent."); return end
  return p
end
local function currentStop()
  if not (ED and U.Route and U.Route() == ED.route) then say("Start the route first: this is for the stop you're being led to."); return end
  local k = leadIdx()
  if not k then say("Can't tell which stop you're being led to right now.") end
  return k and ED.list[k] and k or nil
end
function E.DropCurrent() if E.Start(true) then local k = currentStop(); if k then E.Remove(k) end end end
function E.MoveCurrentHere()
  if not E.Start(true) then return end
  local k, p = currentStop(), here()
  if k and p then mark(); ED.list[k].x, ED.list[k].y = p.x, p.y; apply(ED.list[k]) end
end
-- (before the stop you're being led to: you walk to it from here)
function E.AddHere(via)
  if not E.Start(true) then return end
  local p = here()
  if not p then return end
  local running = U.Route and U.Route() == ED.route and U.Current() and U.Current().phase == "run"
  local k = running and U.Index() or nil
  E.Add(p.x, p.y, via, k and k - 1 or nil)
end

-- ------------------------------------------------------------------ on the world map
local function canvas()
  local sc = WorldMapFrame and WorldMapFrame.ScrollContainer
  return sc and sc.Child, sc
end
local function scaleOf(c) local k = c and c.GetScale and c:GetScale(); return type(k) == "number" and k > 0 and k or 1 end
local function toCanvas(x, y) return D:OnMap({ i = ED.route.inst, x = x, y = y }, WorldMapFrame:GetMapID(), true) end
local function cursorWorld()
  local c = canvas()
  if not (ED and c and c:GetLeft()) then return end
  local cx, cy = GetCursorPosition()
  local s = c:GetEffectiveScale()
  local nx, ny = (cx / s - c:GetLeft()) / c:GetWidth(), (c:GetTop() - cy / s) / c:GetHeight()
  local bx, by, bd
  for _, p in ipairs(ED.list) do
    local x, y = toCanvas(p.x, p.y)
    if x then
      local d = (x - nx) ^ 2 + (y - ny) ^ 2
      if not bd or d < bd then bx, by, bd = p.x, p.y, d end
    end
  end
  if not bx then return end
  -- (placing is straight lines locally: solved from the nearest point, twice to be exact)
  for _ = 1, 2 do
    local x0, y0 = toCanvas(bx, by)
    local xa, ya = toCanvas(bx + 50, by)
    local xb, yb = toCanvas(bx, by + 50)
    if not (x0 and xa and xb) then return end
    local a, b, c2, d = (xa - x0) / 50, (xb - x0) / 50, (ya - y0) / 50, (yb - y0) / 50
    local det = a * d - b * c2
    if math.abs(det) < 1e-14 then return end
    local dx, dy = nx - x0, ny - y0
    bx, by = bx + (d * dx - b * dy) / det, by + (a * dy - c2 * dx) / det
  end
  return bx, by
end
E.CursorWorld = cursorWorld

local function ensureLayer()
  local c = canvas()
  if not c then return end
  if not layer then layer = CreateFrame("Frame", nil, c) end
  if layer:GetParent() ~= c then layer:SetParent(c) end
  layer:SetAllPoints(c)
  layer:SetFrameLevel(math.min(9200, (c:GetFrameLevel() or 1) + 2600))
  layer:Show()
  return layer, c
end
local function pin(n)
  local b = pins[n]
  if b then return b end
  b = CreateFrame("Button", nil, layer)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.tex = b:CreateTexture(nil, "OVERLAY")
  b.tex:SetAllPoints()
  b.num = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.num:SetPoint("BOTTOM", b, "TOP", 0, -2)
  b:SetScript("OnMouseDown", function(s, btn)
    if btn == "LeftButton" and ED and not IsControlKeyDown() then drag = { k = s.idx, from = copyList(ED.list) } end
  end)
  b:SetScript("OnMouseUp", function(s, btn)
    if not ED then return end
    if btn == "RightButton" then E.Remove(s.idx)
    elseif btn == "LeftButton" and IsControlKeyDown() and not drag then E.Swap(s.idx) end
  end)
  b:SetScript("OnEnter", function(s)
    local p = ED and ED.list[s.idx]
    if not p then return end
    GameTooltip:SetOwner(s, "ANCHOR_RIGHT")
    GameTooltip:AddLine(p.via and "Bend (nothing to gather, just the way)" or "Stop", 0.88, 0.69, 0.29)
    GameTooltip:AddLine("Drag: move   Right-click: remove", 1, 1, 1)
    GameTooltip:AddLine("Ctrl-click: turn it into a " .. (p.via and "stop" or "bend"), 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  pins[n] = b
  return b
end
function E.Draw()
  for _, b in ipairs(pins) do b:Hide() end
  for _, l in ipairs(lines) do l.bg:Hide(); l.fg:Hide() end
  if not (ED and WorldMapFrame and WorldMapFrame:IsShown()) then return end
  local _, c = ensureLayer()
  if not c then return end
  local cw, ch, cs = c:GetWidth(), c:GetHeight(), scaleOf(c)
  local pts = {}
  for k, p in ipairs(ED.list) do local x, y = toCanvas(p.x, p.y); pts[k] = x and { x, y } or false end
  local cur = leadIdx()
  local nl, stop = 0, 0
  for k, p in ipairs(ED.list) do
    if not p.via then stop = stop + 1 end
    local a, z = pts[k], pts[k % #pts + 1]
    if a then
      local b = pin(k)
      b.idx = k
      b:SetScale(1 / cs)
      b:SetSize(p.via and 11 or 17, p.via and 11 or 17)
      b:ClearAllPoints()
      b:SetPoint("CENTER", c, "TOPLEFT", a[1] * cw * cs, -a[2] * ch * cs)
      b.tex:SetTexture(p.via and "Interface\\COMMON\\Indicator-Gray" or "Interface\\COMMON\\Indicator-Yellow")
      if k == cur then b.tex:SetVertexColor(0.3, 1, 0.9) else b.tex:SetVertexColor(1, 1, 1) end
      b.num:SetText(p.via and "" or stop)
      b:Show()
    end
    if a and z and #pts > 1 then
      nl = nl + 1
      local l = lines[nl]
      if not l then
        l = { bg = layer:CreateLine(nil, "ARTWORK", nil, 1), fg = layer:CreateLine(nil, "ARTWORK", nil, 2) }
        l.bg:SetColorTexture(0, 0, 0, 0.8); l.fg:SetColorTexture(1, 0.8, 0.32, 1)
        lines[nl] = l
      end
      for _, ln in ipairs({ l.bg, l.fg }) do
        ln:SetStartPoint("TOPLEFT", c, a[1] * cw, -a[2] * ch)
        ln:SetEndPoint("TOPLEFT", c, z[1] * cw, -z[2] * ch)
        ln:Show()
      end
      l.bg:SetThickness(6 / cs); l.fg:SetThickness(3 / cs)
    end
  end
end

-- ------------------------------------------------------------------ the panel
local function build()
  panel = CreateFrame("Frame", "EyeKneedRouteEditor", UIParent)
  panel:SetSize(330, 212)
  T.Panel(panel, true)
  panel:SetFrameStrata("DIALOG")
  T.Front(panel)
  T.Place(panel, I.db.editAt, "TOP", 0, -120)
  panel:SetMovable(true); panel:EnableMouse(true); panel:SetClampedToScreen(true)
  panel:RegisterForDrag("LeftButton")
  panel:SetScript("OnDragStart", panel.StartMoving)
  panel:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); I.db.editAt = T.SaveSpot(s) end)
  panel.title = T.Text(panel, 13, T.c.gold)
  panel.title:SetPoint("TOPLEFT", 12, -10)
  panel.title:SetPoint("RIGHT", panel, "RIGHT", -34, 0)
  panel.title:SetJustifyH("LEFT")
  panel.title:SetWordWrap(false)
  panel.sub = T.Text(panel, 10, T.c.dim)
  panel.sub:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -3)
  local x = T.Button(panel, "x", 20, 20)
  x:SetPoint("TOPRIGHT", -8, -8)
  x:SetScript("OnClick", function() E.Open(false) end)
  local function btn(text, w, tip, fn, px, py)
    local b = T.Button(panel, text, w, 22)
    b.tip = tip
    b:SetPoint("TOPLEFT", px, py)
    b:SetScript("OnClick", fn)
    return b
  end
  local h = T.Text(panel, 10, T.c.text)
  h:SetPoint("TOPLEFT", 12, -46)
  h:SetText("Where you stand (while you run the route):")
  btn("Remove this stop", 150, "The stop you're being led to now goes; on to the next one", E.DropCurrent, 12, -62)
  btn("Move it to me", 150, "The stop you're being led to moves to where you stand", E.MoveCurrentHere, 168, -62)
  btn("Stop here", 150, "A new stop where you stand, before the next one", function() E.AddHere(false) end, 12, -88)
  btn("Bend here", 150, "A bend where you stand: the route goes by here, nothing to gather", function() E.AddHere(true) end, 168, -88)
  local m = T.Text(panel, 10, T.c.text)
  m:SetPoint("TOPLEFT", 12, -116)
  m:SetText("On the map: drag, right-click removes, Ctrl-click stop / bend,\nAlt-click adds a bend, Alt+Shift-click adds a stop.")
  m:SetJustifyH("LEFT")
  panel.edit = btn("Edit on map", 98, "Open the map with this route's points", function()
    if E.Start(true) then R.ShowOnMap(ED.route); I.After(0.2, E.Draw) end end, 12, -146)
  panel.undo = btn("Undo", 98, "Take back the last change", E.Undo, 114, -146)
  panel.cancel = btn("Cancel", 98, "Drop every change you haven't locked in", function() E.Cancel() end, 216, -146)
  panel.lock = T.Button(panel, "Lock in", 150, 24, true)
  panel.lock.tip = "Keep the route like this and close. A picture of it goes to the developer; once approved, everyone gets it."
  panel.lock:SetPoint("TOPLEFT", 12, -176)
  panel.lock:SetScript("OnClick", E.Lock)
  panel.usual = btn("Usual route", 150, "Take your own changes back: the route everyone has (Shift-click)", function()
    if IsShiftKeyDown() then E.Usual() else say("Shift-click it to take your own changes to this route back.") end end, 168, -177)
  panel:Hide()
end
function E.Panel()
  if not open then if panel then panel:Hide() end return end
  if not panel then build() end
  local r = (ED and ED.route) or target()
  if r then
    panel.title:SetText(nameOf(r))
    local l = ED and ED.list or r.stops
    local own = r.handKey and mine()[r.handKey]
    panel.sub:SetText(("%d stops, %d bends%s"):format(real(l), #l - real(l),
      ED and ED.dirty and "  -  |cffffcc52not locked in|r" or own and not own.gone and "  -  your own version" .. ((own.told or E.Answer(own.id)) and ", approved" or ", waiting for approval") or ""))
  else
    panel.title:SetText("Change a farming route")
    panel.sub:SetText("Start a gathering route, or press Map on one.")
  end
  if not panel:IsShown() then panel:Show() end
end
function E.Open(on)
  if on == nil then on = not open end
  if on and not E.May() then say(WHY) return end
  if not on and ED and ED.dirty then say("There are changes that aren't locked in: Lock in or Cancel first."); return end
  open = on and true or false
  if on then E.Start(true) elseif ED then E.Cancel() end
  E.Panel()
end
function E.IsOpen() return open or false end
function E.State() return ED end
I:Command("edit", "testers: change the farming route you run or look at", function() E.Open() end)

-- ------------------------------------------------------------------ hooks
local hooked
local function hook()
  if hooked or not (WorldMapFrame and WorldMapFrame.ScrollContainer) then return end
  hooked = true
  local sc = WorldMapFrame.ScrollContainer
  -- (where the click went down, on the map it went down on: the map's own click may open another zone before the
  -- button is up - then it goes back to this one)
  local down
  sc:HookScript("OnMouseDown", function(_, btn)
    down = nil
    if ED and btn == "LeftButton" and IsAltKeyDown() and not drag then
      local x, y = cursorWorld()
      down = { x = x, y = y, map = WorldMapFrame:GetMapID(), cx = GetCursorPosition() }
    end
  end)
  sc:HookScript("OnMouseUp", function(_, btn)
    local d = down
    down = nil
    if not (ED and d and btn == "LeftButton") then return end
    if math.abs((GetCursorPosition()) - d.cx) > 8 then return end       -- (the map was dragged)
    if d.x then E.Add(d.x, d.y, not IsShiftKeyDown()) else say("Zoom so a point of this route shows, then try again.") end
    I.After(0, function() if ED and not busy() and WorldMapFrame:IsShown() and WorldMapFrame:GetMapID() ~= d.map then pcall(WorldMapFrame.SetMapID, WorldMapFrame, d.map) end end)
  end)
  WorldMapFrame:HookScript("OnShow", function() if ED then I.After(0.1, E.Draw) end end)
end
-- the small button in the running route's window: testers only, on routes that can be changed
local function runButton()
  local P = _G.EyeKneedRun
  if not (P and P.map) then return end
  local r = U.Route and U.Route()
  local may = P:IsShown() and E.Can(r) and E.May()
  if not P.edit then
    if not may then return end
    P.edit = T.Button(P, "Edit", 26, 20)
    P.edit:SetPoint("BOTTOMLEFT", 10, 8)
    P.edit.tip = "Testers: change this route"
    P.edit:SetScript("OnClick", function() E.Open() end)
  end
  P.edit:SetShown(may and true or false)
end
E.RunButton = runButton
local tick = CreateFrame("Frame")
local acc, slow = 0, 0
tick:SetScript("OnUpdate", function(_, el)
  slow = slow + el
  if slow > 0.5 then pump(slow); slow = 0; runButton(); if panel and panel:IsShown() then E.Panel() end end
  if not ED then return end
  -- (the run went over to another route: an edit without changes ends there)
  if U.Route and U.Route() and U.Route() ~= ED.route and not ED.dirty then E.Cancel() return end
  if not (WorldMapFrame and WorldMapFrame:IsShown()) then
    if drag then ED.list = drag.from; drag = nil end       -- (map closed while dragging: the point goes back)
    return
  end
  if drag then
    local p = ED.list[drag.k]
    if not p then drag = nil
    elseif IsMouseButtonDown("LeftButton") then
      local x, y = cursorWorld()
      if x and (drag.moved or dst(p, { x = x, y = y }) > 3) then p.x, p.y, drag.moved = x, y, true end
    else
      local d = drag
      drag = nil
      if d.moved then mark(d.from); apply(curOf()) end
    end
  end
  acc = acc + el
  if acc < 0.05 and not drag then return end
  acc = 0
  local ok, err = pcall(E.Draw)
  if not ok then I:Debug("route editor: " .. tostring(err)); say("The editor ran into a problem and closed; your changes weren't kept."); pcall(E.Cancel); ED, drag, open = nil, nil, false; E.Panel() end
end)
I:On("PLAYER_LOGIN", function()
  local function answers(tries)
    if U.waiting and tries > 0 then I.After(3, function() answers(tries - 1) end) return end      -- (a route is still being taken up again)
    if not next(mine()) then return end
    local ok, err = pcall(E.Answers)
    if not ok then I:Debug("route answers: " .. tostring(err)) end
    local n = 0
    for key, e in pairs(mine()) do
      if not E.May() then if not e.gone and not I.noEditor then revert(key, e.was) end      -- (no tester any more: a run taken up again too)
      elseif e.pic and not e.gone and not e.shot then later(e); n = n + 1 end
    end
    if n > 0 then say("The picture of the route you changed is taken in a moment: it's on the screen for about a second.") end
  end
  I.After(6, function() answers(10) end)
  hook()
  I.After(3, hook)
end)
I:On("ADDON_LOADED", function(n) if n == "Blizzard_WorldMap" then hook() end end)
