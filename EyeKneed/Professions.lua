-- EyeKneed professions: what this character has, how far each one is, what's trained and what isn't -
-- and from that the trainer that suits you now:
--   ready for the next rank (skill and level)  -> the nearest trainer who teaches that rank,
--   not yet                                    -> the nearest trainer with recipes you can learn now.
-- P.TeachList(npc): everything a trainer teaches, split into what you can learn now, what comes
-- later (and why) and what you already know. Data: ForeverDB trainer / tspell / ptrn / prank.
local I = EyeKneed
local D, C = I.Data, I.Catalog
local P = {}
I.Prof = P

-- ------------------------------------------------------------------ what you have
-- { { line, name, rank, max, step (1-4 = the rank you've trained), icon }, ... }
local mineAt, mineList = -10, nil
function P.Mine()
  local now = GetTime and GetTime() or 0
  if mineList and now - mineAt < 2 then return mineList end
  local out, seen = {}, {}
  local byName = {}
  for line, name in pairs(C.SKILLS) do byName[name] = line end
  local function add(line, name, rank, max, icon)
    if not line or seen[line] or type(rank) ~= "number" or I.Secret(rank) then return end
    seen[line] = true
    max = type(max) == "number" and max or 75
    out[#out + 1] = { line = line, name = C.SKILLS[line] or name, rank = rank, max = max,
      step = math.max(1, math.min(4, math.floor((max + 74) / 75))), icon = icon }
  end
  if GetProfessions and GetProfessionInfo then
    local r = { pcall(GetProfessions) }
    if r[1] then
      for k = 2, 7 do
        local idx = r[k]
        if idx then
          local ok, name, icon, rank, max, _, _, sl = pcall(GetProfessionInfo, idx)
          if ok and name then add(C.SKILLS[sl] and sl or byName[name], name, rank, max, icon) end
        end
      end
    end
  end
  if GetNumSkillLines and GetSkillLineInfo then
    local okN, n = pcall(GetNumSkillLines)
    for i = 1, (okN and n or 0) do
      local ok, name, header, _, rank, _, _, max = pcall(GetSkillLineInfo, i)
      if ok and not header and byName[name] then add(byName[name], name, rank, max) end
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  mineList, mineAt = out, now
  return out
end
function P.Of(line)
  for _, p in ipairs(P.Mine()) do if p.line == line then return p end end
end
for _, ev in ipairs({ "SKILL_LINES_CHANGED", "TRADE_SKILL_UPDATE", "CHAT_MSG_SKILL", "LEARNED_SPELL_IN_TAB" }) do
  I:On(ev, function() mineList = nil end)
end

-- ------------------------------------------------------------------ what you know
-- The game tells an addon a recipe is known in two ways: the spell itself (IsPlayerSpell), and its name
-- in your profession window - noted every time that window is open (this character).
local PROF_NAME = {}
for _, n in pairs(C.SKILLS) do PROF_NAME[n] = true end
local function scanWindow()
  local rec = I.char and I.char.recipes
  if not rec then return end
  -- (kept with the profession they belong to: dropped with it. Poisons, or a name in another language: just known, as ever)
  local function lineOf(f) local ok, n = pcall(f or function() end); return ok and type(n) == "string" and not I.Secret(n) and PROF_NAME[n] and n or true end
  local of, ofCraft = lineOf(GetTradeSkillLine), lineOf(GetCraftDisplaySkillLine)
  if GetNumTradeSkills and GetTradeSkillInfo then
    local ok, n = pcall(GetNumTradeSkills)
    for i = 1, (ok and n or 0) do
      local ok2, name, kind = pcall(GetTradeSkillInfo, i)
      if ok2 and type(name) == "string" and kind ~= "header" and not I.Secret(name) then rec[name:lower()] = of end
    end
  end
  if GetNumCrafts and GetCraftInfo then
    local ok, n = pcall(GetNumCrafts)
    for i = 1, (ok and n or 0) do
      local ok2, name, _, kind = pcall(GetCraftInfo, i)
      if ok2 and type(name) == "string" and kind ~= "header" and not I.Secret(name) then rec[name:lower()] = ofCraft end
    end
  end
end
for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE" }) do
  I:On(ev, function() I.Throttle("recipes", 0.5, function() pcall(scanWindow) end) end)
end
local function knows(spell, name)
  if spell then
    for _, f in ipairs({ IsPlayerSpell, IsSpellKnown }) do
      if f then
        local ok, k = pcall(f, spell)
        if ok and k then return true end
      end
    end
  end
  local r = name and I.char and I.char.recipes[name:lower()]
  if type(r) == "string" and PROF_NAME[r] then
    for _, p in ipairs(P.Mine()) do if p.name == r then return true end end
    return false
  end
  return r and true or false
end
-- your value in a skill that is no profession (Poisons): nil when the game doesn't say
local OTHER = { [40] = "Poisons", [633] = "Lockpicking" }
local function otherSkill(line)
  if not (OTHER[line] and GetNumSkillLines and GetSkillLineInfo) then return nil end
  local okN, n = pcall(GetNumSkillLines)
  for i = 1, (okN and type(n) == "number" and n or 0) do
    local ok, name, header, _, rank = pcall(GetSkillLineInfo, i)
    if ok and not header and name == OTHER[line] and type(rank) == "number" and not I.Secret(rank) then return rank end
  end
end
P.Knows = knows

-- ------------------------------------------------------------------ what a trainer teaches you
-- ForeverDB trainer[npc] = { t = 0 class / 1 mounts / 2 professions / 3 pets, s = { [spell] = { copper,
-- skill line, skill value, level } } }; tspell[spell] = { n = name, learn = the spell you get, skill,
-- step = 1-4 for the rank spells }.
-- -> { now = {...}, later = {...}, knownList = {...}, known = n, cost = copper for everything in "now",
--      kind, lines = { [skill line] = true } }
function P.TeachList(npc)
  local t = D.db and D.db.trainer and D.db.trainer[npc]
  if type(t) ~= "table" or type(t.s) ~= "table" then t = nil end
  -- (a class trainer: what his own window showed goes first - ForeverDB's class lists are older than Forever)
  if (not t or t.t == 0) and P.WasRead(npc) then return P.ReadList(npc) end
  if not t then
    local other = P.SameClass(npc)
    return other and P.ReadList(other, npc) or nil
  end
  local ts = D.db.tspell or {}
  local lv = I.player.level or 1
  local res = { now = {}, later = {}, knownList = {}, known = 0, cost = 0, kind = t.t, lines = {} }
  for spell, e in pairs(t.s) do
    local info = ts[spell] or {}
    local cost, line, need, needLv = e[1] or 0, e[2] or 0, e[3] or 0, e[4] or 0
    local name = info.n or ("Spell " .. spell)
    local step = info.step
    -- (the rank spells carry their profession in tspell; the first one needs no skill, so no line in `s`)
    if step and line == 0 and info.skill then line = info.skill end
    local mine = line ~= 0 and P.Of(line) or nil
    -- id = the spell you end up with (its icon, tooltip and link), plain = the name without extras
    local it = { name = name, plain = name, cost = cost, skill = need, level = needLv, line = line, step = step,
      id = info.learn or spell, teach = spell }
    if step and C.RANKS[step] then
      it.name = C.RANKS[step].name .. " " .. (C.SKILLS[line] or name)
      it.plain = it.name
      it.note = "raises your cap to " .. C.RANKS[step].cap
    elseif line == 0 and needLv > 0 then
      it.name = name .. "  |cff999999(level " .. needLv .. ")|r"
    end
    if line ~= 0 and C.SKILLS[line] then res.lines[line] = true end
    local known
    if step then known = mine ~= nil and mine.step >= step
    else known = knows(info.learn, info.n) or knows(spell) end
    if known then
      res.known = res.known + 1
      res.knownList[#res.knownList + 1] = it
    else
      local why
      -- (a skill the game doesn't tell: not held against it)
      local have = mine and mine.rank or nil
      if line ~= 0 and not C.SKILLS[line] then have = otherSkill(line) end
      if line ~= 0 and C.SKILLS[line] and not mine and not (step == 1) then
        why = "learn " .. C.SKILLS[line] .. " first"
      elseif step and mine and step > mine.step + 1 then
        why = "after " .. C.RANKS[step - 1].name
      elseif line ~= 0 and need > 0 and have and have < need then
        why = (C.SKILLS[line] or OTHER[line] or "skill") .. " " .. need .. " (you: " .. have .. ")"
        it.short = (C.SKILLS[line] or OTHER[line] or "Skill") .. " " .. need
      elseif needLv > lv then
        why = "level " .. needLv
      end
      if why then it.why = why; res.later[#res.later + 1] = it
      else res.now[#res.now + 1] = it; res.cost = res.cost + cost end
    end
  end
  P.SortTeach(res)
  return res
end
function P.SortTeach(res)
  local function byNeed(a, b)
    if (a.step and 1 or 0) ~= (b.step and 1 or 0) then return a.step ~= nil end
    local ka, kb = a.skill * 1000 + a.level, b.skill * 1000 + b.level
    if ka ~= kb then return ka < kb end
    return a.name < b.name
  end
  table.sort(res.now, byNeed); table.sort(res.later, byNeed); table.sort(res.knownList, byNeed)
end

-- ------------------------------------------------------------------ a trainer's own window, read when you open it
-- (user 2026-12-31, at Shari Stilwell, a paladin trainer of the Horde: ForeverDB had no list for her, her window stood open beside it.)
-- For all your characters: I.db.taught[npc] = { t = when, s = { [key] = { n = name, r = rank, id = spell, c = copper, l = level, k = skill,
--   v = skill value, q = { the spells it asks for }, i = icon } } }; key = the spell, or name and level when the game doesn't say which.
-- For this one: I.char.taught[key] = it has the spell; I.char.asked[key] = { l = its level then, no = refused, u = { [spell asked for] =
--   missing } }, as the window said it.
local STATE = { available = true, unavailable = true, used = true }
local function got(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  for k = 2, 4 do if I.Secret(r[k]) then r[k] = nil end end
  return r[2], r[3], r[4]
end
local function int(v) return type(v) == "number" and v or nil end
local function word(v) return type(v) == "string" and v ~= "" and v or nil end
local function trainerHere()
  local key = I.UnitKey("npc")
  return key and tonumber(key:match("^c(%d+)$"))
end
local function size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local here, offered, last           -- whose window is open, what could be learned there at the last look, that look in one line
-- whole = show everything for the moment of reading (the window's filters are put back at once); else only what is on show is brought up
-- to date: other addons read here too, and each one's filters would set off the next
local function readWindow(whole)
  local npc = trainerHere()
  if not (here and npc == here and I.db and I.char and GetNumTrainerServices and GetTrainerServiceInfo) then return end
  I.db.taught = I.db.taught or {}
  I.char.taught, I.char.asked = I.char.taught or {}, I.char.asked or {}
  local old, mine, asked = I.db.taught[npc], I.char.taught, I.char.asked
  if not whole and not old then return end                  -- (the first look is a whole one)
  local lv = I.player.level or 1
  local back = {}
  if whole and GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
    for k in pairs(STATE) do
      local ok, v = pcall(GetTrainerServiceTypeFilter, k)
      if ok and not v and pcall(SetTrainerServiceTypeFilter, k, true) then back[#back + 1] = k end
    end
  end
  local list, state, line, count, total = {}, {}, {}, 0, nil
  local ok, err = pcall(function()
    total = int(got(GetNumTrainerServices))
    for i = 1, total or 0 do
      local name, a, b = got(GetTrainerServiceInfo, i)
      -- (this client: name, state, icon; others: name, rank, state)
      local st, rank = a, nil
      if not STATE[a] then st, rank = b, word(a) end
      if word(name) and STATE[st] then
        local e = { n = name, r = rank, c = int(got(GetTrainerServiceCost, i)) or 0, l = int(got(GetTrainerServiceLevelReq, i)) or 0,
          i = int(got(GetTrainerServiceIcon, i)) or STATE[a] and int(b) or nil }
        local tip = got(C_TooltipInfo and C_TooltipInfo.GetTrainerService, i)
        local id = type(tip) == "table" and not I.Secret(tip.type) and tip.type == 1 and not I.Secret(tip.id) and int(tip.id)
        -- (only when the game calls that spell by the same name)
        if id and (got(C_Spell and C_Spell.GetSpellName, id) or got(GetSpellInfo, id)) == name then
          e.id = id
          e.r = e.r or word(got(C_Spell and C_Spell.GetSpellSubtext, id)) or word(got(GetSpellSubtext, id))
        end
        local skill, need = got(GetTrainerServiceSkillReq, i)
        if word(skill) then e.k, e.v = skill, int(need) or 0 end
        local u
        for n = 1, int(got(GetTrainerServiceNumAbilityReq, i)) or 0 do
          local ability, has = got(GetTrainerServiceAbilityReq, i, n)
          if word(ability) then
            e.q = e.q or {}; e.q[#e.q + 1] = ability
            if not has then u = u or {}; u[ability] = true end
          end
        end
        local key = e.id
        if not whole and not (key and old.s[key]) then       -- (which spell it is didn't come this time, or only now)
          for k, o in pairs(old.s) do
            if o.n == name and o.l == e.l and o.c == e.c and not list[k] and not (key and o.id) then
              if key then
                old.s[k], mine[key], asked[key], mine[k], asked[k] = nil, mine[k], asked[k], nil, nil
                if offered then offered[key], offered[k] = offered[k], nil end
              else key, e = k, o end
              break
            end
          end
        end
        if not key then
          key = name .. "/" .. (e.r or e.l)
          while list[key] do key = key .. "+" end
        end
        list[key], state[key] = e, st
        mine[key] = st == "used" or nil
        asked[key] = st == "unavailable" and { l = lv, no = true, u = u } or st == "available" and { l = lv } or nil
        count = count + 1
        line[count] = key .. st .. (e.r or "") .. e.c
      end
    end
  end)
  local open = true
  if not whole and GetTrainerServiceTypeFilter then open = got(GetTrainerServiceTypeFilter, "available") and true or false end
  for _, k in ipairs(back) do pcall(SetTrainerServiceTypeFilter, k, false) end
  if not ok then I:Debug(err) return end
  if whole then
    if count == 0 then return end
    I.db.taught[npc] = { t = time and time() or 0, s = list }
    offered = {}
  else
    -- (it could be learned a moment ago and isn't on show any more: that was you learning it, with "used" hidden in the window)
    -- (only after a look that was complete, and an empty window only when that was the last thing on offer)
    if open and offered and total == count and (total > 0 or size(offered) == 1) then
      for k in pairs(offered) do
        if not state[k] and old.s[k] then mine[k], asked[k] = true, nil; count = count + 1; line[count] = k .. "learned" end
      end
    end
    for k, e in pairs(list) do old.s[k] = e end
    if open then offered = {} end
  end
  if offered then for k, st in pairs(state) do offered[k] = st == "available" or nil end end
  local now = npc .. table.concat(line, ";")
  if now ~= last then last = now; I:Fire("IN_TAUGHT", npc) end
end
I:On("TRAINER_SHOW", function()
  here, offered, last = trainerHere(), nil, nil
  I.After(0.5, function() readWindow(true) end)
  I.After(1.8, function() readWindow(true) end)             -- (names of ranks can come from the server a moment later)
end)
I:On("TRAINER_CLOSED", function() here, offered = nil, nil end)
I:On("TRAINER_UPDATE", function() I.Throttle("taught", 0.4, function() readWindow(false) end) end)

function P.WasRead(npc)
  local t = I.db and I.db.taught and I.db.taught[npc]
  return t and next(t.s) and t or nil
end
local function capOf(npc) return D.db and D.db.spf and D.db.spf.ClassTrainerCaps and D.db.spf.ClassTrainerCaps[npc] end
local CLASS, longest = {}, nil
for w in ("Warrior Paladin Hunter Rogue Priest Shaman Mage Warlock Druid"):gmatch("%a+") do CLASS[w .. " Trainer"] = true end
-- a trainer of that class whose window you've opened, on your side: every full trainer of a class teaches the same (all of ForeverDB's
-- do). One with a short list, as in the starting areas, says nothing about the others
function P.BestRead(title)
  if not (CLASS[title] and D.db and D.db.trainer) then return nil end
  if not longest then
    longest = {}
    for id, t in pairs(D.db.trainer) do
      local npc = D:NPC(id)
      if npc and CLASS[npc[2] or ""] and type(t) == "table" and type(t.s) == "table" then longest[npc[2]] = math.max(longest[npc[2]] or 0, size(t.s)) end
    end
  end
  local best, most = nil, math.max(20, (longest[title] or 0) * 0.6)
  for id in pairs(I.db and I.db.taught or {}) do
    local npc = D:NPC(id)
    local side = npc and D:Faction(id)
    if npc and npc[2] == title and P.WasRead(id) and (not side or side:find(I.player.faction, 1, true)) then
      local n = size(I.db.taught[id].s)
      if n > most or (n == most and (not best or id < best)) then best, most = id, n end
    end
  end
  return best
end
function P.SameClass(npc)
  local e = D:NPC(npc)
  return e and P.BestRead(e[2] or "") or nil
end
-- your value in a skill by the name the window calls it (Poisons, or a profession in another language); nil when the game doesn't say
local function skillNamed(name)
  for _, p in ipairs(P.Mine()) do if p.name == name then return p.rank end end
  for i = 1, int(got(GetNumSkillLines)) or 0 do
    local ok, n, header, _, rank = pcall(GetSkillLineInfo, i)
    if ok and not header and not I.Secret(n) and n == name and not I.Secret(rank) and type(rank) == "number" then return rank end
  end
end
-- a spell the window asks for: the talent itself is on no list, the game knows it by its plain name
local function hasBase(q)
  local base, rank = q:match("^(.-)%s*%((.-)%)$")
  if rank and not rank:find("^%D*1$") then return false end
  local id = got(C_Spell and C_Spell.GetSpellIDForSpellIdentifier, base or q)
  return int(id) and knows(id) or false
end
local stepOf            -- the rank spells by name ("Journeyman Blacksmith"): { step, skill line }
-- as TeachList, from what the window showed. forNpc: somebody else of the same class (out.from = whose window it was)
function P.ReadList(npc, forNpc)
  local t = P.WasRead(npc)
  if not t then return nil end
  local res = { now = {}, later = {}, knownList = {}, known = 0, cost = 0, kind = 1, lines = {} }
  local who = D:NPC(npc) or {}
  if CLASS[who[2] or ""] then res.kind = 0 end
  if forNpc then res.from = who[1] end
  local cap = forNpc and capOf(forNpc)
  local lv, mine, asked, have = I.player.level or 1, I.char.taught or {}, I.char.asked or {}, {}
  local ts = D.db and D.db.tspell or {}
  local lineOf = {}
  for line, name in pairs(C.SKILLS) do lineOf[name] = line end
  if not stepOf then
    stepOf = {}
    for _, v in pairs(ts) do if v.n and v.step and C.SKILLS[v.skill or 0] and C.RANKS[v.step] then stepOf[v.n] = { v.step, v.skill } end end
    for line, name in pairs(C.SKILLS) do for step, r in pairs(C.RANKS) do stepOf[r.name .. " " .. name] = { step, line } end end
  end
  local rows = {}
  for key, e in pairs(t.s) do
    if not (cap and e.l > cap) then
      local info = e.id and ts[e.id] or {}
      local line, step = e.k and lineOf[e.k] or 0, nil
      if info.step and C.RANKS[info.step] and C.SKILLS[info.skill or 0] then step, line = info.step, info.skill
      elseif stepOf[e.n] then step, line = stepOf[e.n][1], stepOf[e.n][2] end
      local p = line ~= 0 and P.Of(line) or nil
      local known
      if step then known = p ~= nil and p.step >= step
      elseif line ~= 0 and not p then known = false          -- (a profession you dropped)
      else known = mine[key] or knows(e.id, e.k and e.n) or (info.learn and knows(info.learn)) or false end
      rows[#rows + 1] = { key = key, e = e, known = known, line = line, step = step, p = p, id = info.learn or e.id }
      if known then have[e.r and (e.n .. " (" .. e.r .. ")") or e.n] = true end
      if e.k then res.kind = res.kind == 0 and 0 or 2 end
    end
  end
  for _, r in ipairs(rows) do
    local e, line, step, p, saw = r.e, r.line, r.step, r.p, asked[r.key]
    local it = { name = e.n, plain = e.n, rank = e.r, cost = e.c, skill = e.v or 0, level = e.l, line = line, step = step, id = r.id, teach = e.id, icon = e.i }
    if step then it.note = "raises your cap to " .. C.RANKS[step].cap
    elseif not e.k and e.l > 0 then it.name = e.n .. "  |cff999999(level " .. e.l .. ")|r" end
    if line ~= 0 then res.lines[line] = true end
    if r.known then
      res.known = res.known + 1
      res.knownList[#res.knownList + 1] = it
    else
      local why
      if line ~= 0 and not p and step ~= 1 then why = "learn " .. C.SKILLS[line] .. " first"
      elseif step and p and step > p.step + 1 then why = "after " .. C.RANKS[step - 1].name
      elseif e.k and it.skill > 0 then
        local rank = p and p.rank or line == 0 and skillNamed(e.k) or nil
        -- (the game doesn't tell your skill: what the window said to you counts)
        if rank and rank < it.skill or not rank and not (saw and not saw.no) then
          why = e.k .. " " .. it.skill .. (rank and " (you: " .. rank .. ")" or "")
          it.short = e.k .. " " .. it.skill
        end
      end
      if not why and e.l > lv then why = "level " .. e.l end
      if not why then
        for _, q in ipairs(e.q or {}) do
          if not have[q] and not (saw and not (saw.u and saw.u[q])) and not hasBase(q) then why = "after " .. q break end
        end
      end
      -- (refused for a reason the game didn't name, and nothing changed since)
      if not why and saw and saw.no and not saw.u and not e.k and e.l <= saw.l and saw.l == lv then why = "not yet, the trainer says" end
      if why then it.why = why; res.later[#res.later + 1] = it
      else res.now[#res.now + 1] = it; res.cost = res.cost + it.cost end
    end
  end
  P.SortTeach(res)
  return res
end

-- ------------------------------------------------------------------ the row for one of your professions
-- where you stand with it: the rank you've trained, the next one and what it needs
local function standing(p)
  local nextStep = p.step < 4 and p.step + 1 or nil
  local s = { nextStep = nextStep }
  if nextStep then
    local R = C.RANKS[nextStep]
    local info = C.RankInfo(p.line, nextStep)
    s.skill = (info and info.skill) or R.skill
    s.level = (info and info.level) or (C.IsGather(p.line) and R.glevel or R.level)
    s.cost = (I.db.rankCost[p.line] and I.db.rankCost[p.line][nextStep]) or (info and info.cost) or nil
    s.ready = p.rank >= s.skill and (I.player.level or 1) >= s.level
  end
  return s
end
P.Standing = standing

local function lines(p)
  local s = standing(p)
  local out = {}
  out[#out + 1] = ("%s: %d / %d - trained to %s."):format(p.name, p.rank, p.max, C.RANKS[p.step].name)
  if s.nextStep then
    local R = C.RANKS[s.nextStep]
    if s.ready then
      out[#out + 1] = "|cff7fdc5aReady for " .. R.name .. "|r" .. (s.cost and (" - " .. I.Money(s.cost)) or "") .. ": the nearest trainer who teaches it is shown."
    else
      local need = {}
      if p.rank < s.skill then need[#need + 1] = (s.skill - p.rank) .. " more skill points (at " .. s.skill .. ")" end
      if (I.player.level or 1) < s.level then need[#need + 1] = "level " .. s.level end
      out[#out + 1] = "Next: " .. R.name .. " - needs " .. table.concat(need, " and ") .. (s.cost and (", costs " .. I.Money(s.cost)) or "") .. "."
      out[#out + 1] = "Until then: the nearest trainer with something new for you - or simply the nearest, when nobody has."
    end
  else
    out[#out + 1] = "Every rank trained. Shown: the nearest trainer with recipes you can still learn."
  end
  out[#out + 1] = "|cffb79f80Right-click a trainer: Show What They Can Teach Me.|r"
  return out
end

local function find(p)
  return function(here)
    local s = standing(p)
    local list = C.NpcCands(C.ProfTrainers(p.line), here, function(c, _, id)
      local tl = P.TeachList(id)
      local n = tl and #tl.now or nil
      -- (a trainer above you won't talk to you yet - WoW Forever, 2026-12-19)
      local talks, why = C.TalksTo(id, p.line)
      if not talks then
        c.rankAdd = (c.rankAdd or 0) + 3e6
        c.tags[#c.tags + 1] = "won't talk to you before " .. why
      end
      if s.ready then
        -- the next rank is the thing: who teaches it first
        local t = C.Teaches(id, p.line, s.nextStep)
        if t == true then
          c.tags[#c.tags + 1] = "teaches " .. C.RANKS[s.nextStep].name
          local e = D.db.ptrn and D.db.ptrn[id] and D.db.ptrn[id][s.nextStep]
          if e and (e[1] or 0) > 0 then c.tags[#c.tags + 1] = I.Money(e[1]) end
        elseif t == "maybe" then
          c.sure = false; c.rankAdd = (c.rankAdd or 0) + 15000
          c.tags[#c.tags + 1] = "may not teach " .. C.RANKS[s.nextStep].name
        else
          c.rankAdd = (c.rankAdd or 0) + 30000
          c.tags[#c.tags + 1] = "no " .. C.RANKS[s.nextStep].name .. " here"
        end
      else
        -- recipes you can learn now (nil = ForeverDB has no list for him)
        c.newCount = n
        if n and n > 0 then c.tags[#c.tags + 1] = n .. " new for you, " .. I.Money(tl.cost)
        elseif n then c.tags[#c.tags + 1] = "nothing new for you" end
      end
      if tl then c.note = (#tl.now) .. " to learn now  -  " .. (#tl.later) .. " later  -  " .. tl.known .. " known" end
    end)
    -- the ones with something new for you first - but only when somebody has something: with nothing
    -- new anywhere (or no lists at all) it is simply the nearest trainer
    if not s.ready then
      local any
      for _, c in ipairs(list) do if c.newCount and c.newCount > 0 then any = true break end end
      if any then
        for _, c in ipairs(list) do
          if c.newCount == 0 then c.rankAdd = (c.rankAdd or 0) + 30000
          elseif c.newCount == nil then c.rankAdd = (c.rankAdd or 0) + 15000; c.tags[#c.tags + 1] = "list not known" end
        end
      end
    end
    return C.SortCands(list, here)
  end
end

-- a row for each profession this character has
function P.Queries()
  local out = {}
  local icons = (D.db and D.db.spf and D.db.spf.ProfessionIcons) or {}
  for _, p in ipairs(P.Mine()) do
    if #C.ProfTrainers(p.line) > 0 then
      local s = standing(p)
      local label = p.name .. "  " .. p.rank .. " / " .. p.max
      if s.ready then label = label .. "  |cff7fdc5a" .. C.RANKS[s.nextStep].name .. " ready|r" end
      out[#out + 1] = { id = "my" .. p.line .. ":" .. p.rank .. ":" .. p.max, label = label, low = label:lower(),
        icon = p.icon or icons[p.line] or C.ICONS.trainer, find = find(p), info = function() return lines(p) end,
        prof = p.line, mine = true }
    end
  end
  return out
end
