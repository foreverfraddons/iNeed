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
  if type(t) ~= "table" or type(t.s) ~= "table" then return nil end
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
  local function byNeed(a, b)
    if (a.step and 1 or 0) ~= (b.step and 1 or 0) then return a.step ~= nil end
    local ka, kb = a.skill * 1000 + a.level, b.skill * 1000 + b.level
    if ka ~= kb then return ka < kb end
    return a.name < b.name
  end
  table.sort(res.now, byNeed); table.sort(res.later, byNeed); table.sort(res.knownList, byNeed)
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
