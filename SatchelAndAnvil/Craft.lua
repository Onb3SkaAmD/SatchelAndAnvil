-- Two chapters of the book: Recipes (what they need, where to learn them)
-- and My list (what you are still missing, and where to get it).
local _, FF = ...
local ui -- filled by Core.lua: shared drawing helpers and the book window
local db, me
local C = {}
FF.Craft = C

local PROFS = {
  {"Alchemy", 171, "Interface\\Icons\\Trade_Alchemy"},
  {"Blacksmithing", 164, "Interface\\Icons\\Trade_BlackSmithing"},
  {"Cooking", 185, "Interface\\Icons\\INV_Misc_Food_15"},
  {"Enchanting", 333, "Interface\\Icons\\Trade_Engraving"},
  {"Engineering", 202, "Interface\\Icons\\Trade_Engineering"},
  {"First Aid", 129, "Interface\\Icons\\Spell_Holy_SealOfSacrifice"},
  {"Leatherworking", 165, "Interface\\Icons\\Trade_LeatherWorking"},
  {"Mining", 186, "Interface\\Icons\\Trade_Mining"},
  {"Poisons", 40, "Interface\\Icons\\Trade_BrewPoison"},
  {"Tailoring", 197, "Interface\\Icons\\Trade_Tailoring"},
  {"Fishing", 356, "Interface\\Icons\\Trade_Fishing"},
  {"Herbalism", 182, "Interface\\Icons\\Spell_Nature_NatureTouchGrow"},
  {"Skinning", 393, "Interface\\Icons\\INV_Misc_Pelt_Wolf_01"},
}
-- These only have a few things for your camp, and no window to read them from.
C.Profs = PROFS
local GATHER = {Fishing=true, Herbalism=true, Skinning=true}
local BOTTOM = 478 -- where a list on the left page ends
local GREEN, RED, GREY = "ff146b1a", "ff9c1c10", "ff6e4f30"
local prof, filter, word, view = nil, "all", "", nil
local teach -- the right page shows the trainers of the open profession
local showTrainers
local from -- on Missing and Learn now: only recipes from trainers, vendors...
local counts = {} -- missing recipes per zone, see further down
local places -- where a recipe can be learned, see further down

---------------------------------------------------------------- data
local byProf, bySpell, makers
local hidden = {} -- recipes you can only get on the other side; they stay out of the book
-- One source taken apart: kind, side, words and the spot, if there is one. door = the spot is a dungeon's entrance.
local function source(n)
  local kind, side, t = FF.recipeSources[tonumber(n)]:match("^(.)(.)(.*)$")
  local text, sign, map, x, y = t:match("^(.*)([@#])(%d+):([%d.]+):([%d.]+)$")
  if not text then return kind, side, t end
  return kind, side, text, {map=tonumber(map), x=tonumber(x)/100, y=tonumber(y)/100, door=sign == "#" or nil}
end
-- "Name, Zone, note" in its parts. A comma inside a name is stored as ~.
local function parts(text)
  local out = {}
  for p in (text..", "):gmatch("(.-), ") do out[#out+1] = (p:gsub("~", ",")) end
  return out
end
local function bySkill(a, b) if a.skill ~= b.skill then return a.skill < b.skill end return a.name < b.name end
local function load()
  if byProf then return end
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  local other = faction == "Alliance" and "H" or faction == "Horde" and "A"
  byProf, bySpell, makers = {}, {}, {}
  for p, block in pairs(FF.recipeData) do
    local list = {}
    byProf[p] = list
    for skill, name, spell, item, src, mats in block:gmatch("(%d+);([^;\n]+);(%d+);(%d+);([%d,]*);([%dx,]*)") do
      local r = {prof=p, skill=tonumber(skill), name=name, spell=tonumber(spell), item=tonumber(item), src=src, mats={}}
      if r.item == 0 then r.item = nil end
      -- What only the other side can learn stays out of the book, unless you know it anyway.
      local theirs = other and FF.recipeSide[r.spell] == other
      if other and not theirs and src ~= "" then
        theirs = true
        for n in src:gmatch("%d+") do if FF.recipeSources[tonumber(n)]:sub(2, 2) ~= other then theirs = false break end end
      end
      for id, n in mats:gmatch("(%d+)x(%d+)") do r.mats[#r.mats+1] = {tonumber(id), tonumber(n)} end
      if theirs and not me.known[r.spell] then hidden[r.spell] = r
      else
      list[#list+1] = r
      bySpell[r.spell] = r
      -- Prefer smelting over a transmute when both make the same bar.
      if r.item and (not makers[r.item] or p == "Mining") then makers[r.item] = r end
      end
    end
    table.sort(list, bySkill)
  end
end

local function call(f, ...)
  if not f then return end
  local ok, a, b, c, d = pcall(f, ...)
  if ok then return a, b, c, d end
end
-- bags: only what you carry. Crafting can't take anything from the bank.
local function count(id, bags)
  local n = call((C_Item and C_Item.GetItemCount) or GetItemCount, id, not bags)
  if not n or ui.secret(n) then return 0 end
  return n
end
-- Enchants make no item, so their materials come from the game itself.
local function materials(r)
  if #r.mats > 0 then return r.mats end
  local saved = db.reagents[r.spell]
  if not saved then
    local plan = C_TradeSkillUI and call(C_TradeSkillUI.GetRecipeSchematic, r.spell, false)
    local got = {}
    for _, slot in ipairs(plan and plan.reagentSlotSchematics or {}) do
      local x = slot.reagents and slot.reagents[1]
      if x and x.itemID and slot.required ~= false then got[#got+1] = {x.itemID, slot.quantityRequired or 1} end
    end
    if #got == 0 then return r.mats end
    db.reagents[r.spell] = got
    saved = got
  end
  r.mats = saved
  return saved
end
---------------------------------------------------------------- items the game still has to look up
-- The game only knows items it has met since you logged in. Names on the page you're looking at are asked for first,
-- and again until they arrive. Everything else stands in line, a few at a time: ask for thousands at once,
-- and the game quietly drops most of them.
-- page: names to get, with when we last asked. line: the rest, out: asked and not yet answered.
local L = {page={}, asked={}, tries={}, line={}, at=1, out={}, queued={}, frame=nil}
local function gameName(id)
  local name = call(C_Item and C_Item.GetItemNameByID, id)
  if name and name ~= "" and not ui.secret(name) then return name end
end
local function loaded(id)
  if C_Item and C_Item.IsItemDataCachedByID then return call(C_Item.IsItemDataCachedByID, id) == true end
  return gameName(id) ~= nil
end
local function ask(id) call(C_Item and C_Item.RequestLoadItemDataByID, id) end
-- How many still stand in line
function C.Waiting() return #L.line - L.at + 1 end
local function look()
  local now = GetTime()
  for id, at in pairs(L.page) do
    if gameName(id) then L.page[id] = nil; L.news = now
    elseif now - at >= 2 then
      L.tries[id] = (L.tries[id] or 0) + 1
      if L.tries[id] > 15 then L.page[id] = nil else L.page[id], L.asked[id] = now, now; ask(id); call(C_Item and C_Item.GetItemInfo, id) end -- both ways, to be sure
    end
  end
  -- Draw again when all names are in, or when the rest takes a while.
  if L.news and (not next(L.page) or now - L.news >= 0.5) then L.news = nil; ui.refresh() end
  if C.Waiting() + (next(L.out) and 1 or 0) == 0 then
    if not next(L.page) and not L.news then L.frame:Hide() end
    return
  end
  if InCombatLockdown() then return end
  local open = 0
  for id, at in pairs(L.out) do
    if loaded(id) then L.out[id] = nil
    elseif now - at > 5 then -- no answer: once more, at the end of the line
      L.out[id] = nil
      if L.queued[id] == 1 then L.queued[id] = 2; L.line[#L.line+1] = id end
    else open = open + 1 end
  end
  for _ = 1, 12 do
    local id = L.line[L.at]
    if not id or open >= 40 then break end
    L.at = L.at + 1
    if not loaded(id) then L.out[id] = now; open = open + 1; ask(id) end
  end
  if C.Waiting() == 0 and open == 0 then L.line, L.at = {}, 1; FF.Profit.Looked() else FF.Profit.Progress(C.Waiting()) end
end
local function wake()
  if not L.frame then
    L.frame = CreateFrame("Frame")
    local wait = 0
    L.frame:SetScript("OnUpdate", function(_, dt) wait = wait + dt; if wait >= 0.1 then wait = 0; look() end end)
    C.lookUp = L.frame
  end
  L.frame:Show()
end
-- One detail of an item, numbered as in GetItemInfo. When the game doesn't know the item yet it goes in line, and there is nothing for now.
function C.Info(id, which)
  if loaded(id) then
    local good, v = pcall(function() return (select(which, C_Item.GetItemInfo(id))) end)
    return good and v ~= nil and not ui.secret(v) and v or nil
  end
  if not L.queued[id] then L.queued[id] = 1; L.line[#L.line+1] = id; wake() end
end
local function matName(id)
  local m = FF.materials[id]
  local name = m and m:match("^[^|]*") or gameName(id) or FF.Boxes.NameOf(id)
  if name then return name end
  if not L.page[id] and (L.tries[id] or 0) <= 15 then L.page[id] = L.asked[id] or -10; wake() end
  -- Until it arrives: what the book itself knows.
  local r = ui.resourceByItem[id] or C.MadeBy(id)
  if r then return r.name end
  local t = C.Teaches(id)
  return t and "Recipe: "..t.name or "Item "..id
end
local function itemIcon(id)
  return call((C_Item and C_Item.GetItemIconByID) or GetItemIcon, id) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function profIcon(p) for _, x in ipairs(PROFS) do if x[1] == p then return x[3] end end end
local function recipeIcon(r)
  if r.item then return itemIcon(r.item) end
  return call((C_Spell and C_Spell.GetSpellTexture) or GetSpellTexture, r.spell) or profIcon(r.prof)
end
local cap = {} -- how high your skill can go right now, per profession, when the game tells
local function mySkill(p)
  local line
  for _, x in ipairs(PROFS) do if x[1] == p then line = x[2] end end
  if GetProfessions and GetProfessionInfo then
    for n = 1, 6 do
      local i = select(n, GetProfessions())
      if i then
        local name, _, level, max, _, _, l = GetProfessionInfo(i)
        if l == line or name == p then cap[p] = max; return level end
      end
    end
  end
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local name, _, _, level = GetSkillLineInfo(i)
      if name == p then return level end
    end
  end
end
local function has(spell) return call(C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell, spell) == true end
local function known(r) return me.known[r.spell] or has(r.spell) end

---------------------------------------------------------------- specialists
local SPEC = {a={"armorsmiths", 9788}, b={"weaponsmiths", 9787}, d={"elemental leatherworkers", 10658}, e={"dragonscale leatherworkers", 10656}, i={"tribal leatherworkers", 10660},
  f={"goblin engineers", 20222}, h={"gnomish engineers", 20219}, j={"master axesmiths", 17041}, k={"master hammersmiths", 17040}, l={"master swordsmiths", 17039}}
local onlyFor
-- Who a recipe is for when not everybody can learn it, and whether that's you.
function C.Specialist(r)
  if not onlyFor then
    onlyFor = {}
    for k, list in pairs(FF.recipeNeeds) do for id in list:gmatch("%d+") do onlyFor[tonumber(id)] = k end end
  end
  local k = onlyFor[r.spell]
  if not k then return end
  if has(SPEC[k][2]) then return SPEC[k][1], true end
  for id in FF.recipeNeeds[k]:gmatch("%d+") do if me.known[tonumber(id)] then return SPEC[k][1], true end end
  return SPEC[k][1], false
end
local function canLearn(r)
  local who, you = C.Specialist(r)
  return not who or you
end
---------------------------------------------------------------- how likely a skill point is
local ups
-- The skill at which a recipe turns yellow, green and grey
function C.Ups(spell)
  if not ups then
    ups = {}
    for s, a, b in FF.skillUps:gmatch("(%d+):(%d+):(%d+)") do ups[tonumber(s)] = {tonumber(a), (tonumber(a) + tonumber(b))/2, tonumber(b)} end
  end
  local u = ups[spell]
  if u then return u[1], u[2], u[3] end
end
-- The game's own colours: orange = a sure point, yellow = a good chance, green = a small one, grey = none, red = your skill is too low.
-- Nothing when it isn't your profession. skill: leave out to look it up.
function C.Colour(r, skill)
  skill = skill or mySkill(r.prof)
  if not skill or r.skill == 0 then return end
  if r.skill > skill then return "red" end
  local yellow, green, grey = C.Ups(r.spell)
  if not yellow then return end
  return skill < yellow and "orange" or skill < green and "yellow" or skill < grey and "green" or "grey"
end
-- At 225 of 225 nothing gives a point, whatever its colour: the next rank first. At 300 nothing ever does.
-- Says how far you can get when you're there, or nothing.
function C.Full(p)
  local mine = mySkill(p)
  local top = mine and math.min(300, cap[p] or 300)
  return mine and mine >= top and top or nil
end
-- "Good chance of a skill point until 225"
local function chanceText(r, skill)
  local c = skill and skill < 300 and canLearn(r) and C.Colour(r, skill)
  if not c or c == "red" then return end
  local full = c ~= "grey" and C.Full(r.prof)
  if full and skill >= full then return "No skill points: you're at "..full.." of "..full..". Learn the next rank first.", "grey" end
  local yellow, green, grey = C.Ups(r.spell)
  local t = {orange="Every one you make gives a skill point until "..math.ceil(yellow), yellow="Good chance of a skill point until "..math.ceil(green),
    green="Small chance of a skill point until "..grey, grey=grey > r.skill and "Gives no more skill points" or "Gives no skill points"}
  return t[c], c
end
C.ChanceText = chanceText
-- On paper: a darker ink, and what it means in a few words
local CHANCE = {orange={"ffa84300", "sure skill point"}, yellow={"ff806000", "likely skill point"}, green={GREEN, "maybe a skill point"}, grey={GREY}}

---------------------------------------------------------------- recipe scrolls
local teaches, scrolls
local function readScrolls()
  if teaches then return end
  teaches, scrolls = {}, {}
  for id, spell in FF.recipeItems:gmatch("(%d+):(%d+)") do
    id, spell = tonumber(id), tonumber(spell)
    teaches[id] = spell
    scrolls[spell] = scrolls[spell] or {}
    table.insert(scrolls[spell], id)
  end
end
function C.ScrollsOf(spell) readScrolls(); return scrolls[spell] or {} end
-- What a scroll teaches. Second value: true when you can only get it on the other side. It can still turn up at an auction house.
function C.Teaches(id)
  readScrolls()
  local spell = teaches[id]
  if not spell then return end
  load()
  if bySpell[spell] then return bySpell[spell] end
  return hidden[spell], true
end
-- Scrolls you could still learn from, for every profession the book has read.
-- all: for any profession, so also what your other characters or friends could use.
function C.WantedScrolls(all)
  readScrolls(); load()
  local out, mine = {}, {}
  for id, spell in pairs(teaches) do
    local r = bySpell[spell] or hidden[spell]
    if r and mine[r.prof] == nil then mine[r.prof] = C.Read(r.prof) and mySkill(r.prof) ~= nil end
    if r and (all or mine[r.prof] and canLearn(r)) and not known(r) then out[#out+1] = id end
  end
  return out
end
-- The recipe that makes an item, also one that normally only the other side has
function C.MadeBy(item)
  load()
  if makers[item] then return makers[item] end
  for _, r in pairs(hidden) do if r.item == item then return r end end
end
-- What your own recipes ask for that still raise your skill: {item = how many recipes}. A bolt or a bar counts for what it's made of.
do
local wants, wantsAt
function C.Wants()
  load()
  if wants and GetTime() - wantsAt < 10 then return wants end
  wants, wantsAt = {}, GetTime()
  for p, list in pairs(byProf) do
    local mine = not GATHER[p] and mySkill(p)
    for _, r in ipairs(mine and mine < 300 and list or {}) do
      local c = known(r) and C.Colour(r, mine)
      if c == "orange" or c == "yellow" or c == "green" then
        local had = {}
        for _, m in ipairs(materials(r)) do
          had[m[1]] = true
          local from = makers[m[1]]
          if from and from.prof == p and #from.mats == 1 then had[from.mats[1][1]] = true end
        end
        for id in pairs(had) do wants[id] = (wants[id] or 0) + 1 end
      end
    end
  end
  return wants
end
end
-- Does the book know for sure which recipes of a profession you have?
function C.Read(p) return me.scanned[p] or GATHER[p] or false end
function C.Scrolls(r) readScrolls() return scrolls[r.spell] or {} end

-- Smelting, bolts and cured hides are simple steps, so the list goes on to their raw materials.
local YIELD = {[2841]=2} -- Smelt Bronze makes two bars
local function basic(id)
  load()
  local m = makers[id]
  if not m or #m.mats == 0 then return end
  local n = matName(id)
  if m.prof == "Mining" or n:find("^Bolt of") or n:find("^Cured") or n:find("Grinding Stone$") or n:find("Blasting Powder$") then return m end
end
local function depth(id, guard)
  guard = guard or 0
  local m = guard < 6 and basic(id)
  if not m then return 0 end
  local d = 0
  for _, x in ipairs(m.mats) do d = math.max(d, depth(x[1], guard + 1)) end
  return d + 1
end

local function resource(id) return ui.resourceByItem[id] end
-- "Sold by A (Alliance); B (Horde)": leaves out the other side's vendors.
local function mySide(s)
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  if faction ~= "Alliance" and faction ~= "Horde" then return s end
  local other = faction == "Alliance" and "(Horde)" or "(Alliance)"
  local out = {}
  s = s:gsub("%.%s*$", ""):gsub("%. (%u%l+ %l+ )", function(w) return (w == "Drops in " or w == "Sold by " or w == "Drops from ") and "\n"..w end)
  for part in (s.."\n"):gmatch("(.-)\n") do
    local head, list = part:match("^(Sold by )(.+)$")
    if head then
      local keep = {}
      for x in (list.."; "):gmatch("(.-); ") do
        if not x:find(other, 1, true) then keep[#keep+1] = (x:gsub(" %("..faction.."%)", "")) end
      end
      part = #keep > 0 and head..table.concat(keep, "; ") or nil
    end
    out[#out+1] = part
  end
  return #out > 0 and table.concat(out, ". ") or nil
end
-- Enemies that drop a material: the likely ones for your level first.
function C.Enemies(id, drops)
  local out, level = {}, UnitLevel("player") or 1
  for name, lo, hi, elite, map, x, y, rate in (drops or FF.matDrops[id] or ""):gmatch("([^;|]+);(%d+);(%d+)(%+?);(%d+);([%d.]+);([%d.]+);([%d.]+)") do
    map, lo, hi, elite = tonumber(map), tonumber(lo), tonumber(hi), elite == "+"
    local zone = ui.zoneOf(map)
    if zone then
      out[#out+1] = {name=name, theirs=ui.theirZone(zone), level=(lo == hi and lo or lo.."-"..hi)..(elite and " elite" or ""), zone=zone, rate=tonumber(rate), i=#out,
        hard=lo > level + (elite and -8 or 3), -- an elite is a job for a group until you're well above it
        at={map=map, x=tonumber(x)/100, y=tonumber(y)/100, name=name, zone=zone, foe=true}}
    end
  end
  if not drops then -- and what you and your guild found out
    local seen = {}
    for _, x in ipairs(out) do seen[x.name] = true end
    local got = FF.Boxes.HasDrops(id) and FF.Boxes.Skinned(id) or {}
    for _, x in ipairs(FF.Ench.GearFrom(id)) do got[#got+1] = x end
    for _, x in ipairs(got) do
      if not seen[x.name] then
        seen[x.name] = true
        out[#out+1] = {name=x.name, theirs=ui.theirZone(x.zone), level=x.level or "?", zone=x.zone, rate=x.rate or 0, found=x.n, i=#out, hard=(x.level or 0) > level + 3, at=x.at}
      end
    end
  end
  table.sort(out, function(a, b)
    if a.hard ~= b.hard then return b.hard end
    if a.theirs ~= b.theirs then return b.theirs end
    return a.i < b.i
  end)
  return out
end
-- What Cooking needs from enemies, by zone: {{id=, rate= best chance, rating= 1 to 3, who= names}, ...}, the best chance first.
do
local food, foodFrom, foodZones, foodAt
local function readFood()
  -- Too early after logging in the game has no maps yet: nothing found, so look again a bit later.
  if food and (next(food) or GetTime() - foodAt < 5) then return end
  load(); foodAt = GetTime()
  food, foodFrom, foodZones = {}, {}, {}
  local had = {}
  for _, r in ipairs(byProf.Cooking or {}) do
    for _, m in ipairs(r.mats) do
      local id = m[1]
      if not had[id] and (FF.matDrops[id] or FF.Boxes.HasDrops(id)) and not resource(id) then
        had[id] = true
        for _, x in ipairs(C.Enemies(id)) do
          if x.rate >= 10 or x.found and x.found >= 2 and x.rate == 0 then -- less is luck, not farming
            local z = food[x.zone]
            if not z then z = {}; food[x.zone] = z end
            local f = z[id]
            if not f then f = {id=id, rate=0, who={}}; z[id] = f; z[#z+1] = f; foodZones[id] = foodZones[id] or {}; table.insert(foodZones[id], {zone=x.zone, f=f}) end
            f.rate = math.max(f.rate, x.rate); f.who[#f.who+1] = x.name
            foodFrom[x.name] = foodFrom[x.name] or {}
            if not foodFrom[x.name][id] then foodFrom[x.name][id] = x.rate end
          end
        end
      end
    end
  end
  for _, z in pairs(food) do
    for _, f in ipairs(z) do f.rating = f.rate >= 35 and 3 or f.rate >= 20 and 2 or 1 end
    table.sort(z, function(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.id < b.id end)
  end
end
function C.DropsChanged() food = nil; C.ForgetPlaces() end -- something new was found
function C.Food(zone) readFood() return food[zone] or {} end
-- For the tooltip of an enemy: "Boar Ribs 40%"
function C.FoodOf(name)
  readFood()
  local t = {}
  for id, rate in pairs(foodFrom[name] or {}) do t[#t+1] = {id, rate} end
  table.sort(t, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  for i, x in ipairs(t) do t[i] = matName(x[1])..(x[2] > 0 and " "..x[2].."%" or "") end
  return t[1] and table.concat(t, ", ") or nil
end
-- For the tooltip of an ingredient: the zones with the best chance
function C.FoodIn(id)
  readFood()
  local list = foodZones[id]
  if not list then return end
  table.sort(list, function(a, b) if a.f.rate ~= b.f.rate then return a.f.rate > b.f.rate end return a.zone < b.zone end)
  local t = {}
  for i = 1, math.min(3, #list) do t[i] = list[i].zone end
  return table.concat(t, ", ")
end
end
-- Vendors of your side that sell a material, nearest first.
local function sellers(id)
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  local other = faction == "Alliance" and "H" or faction == "Horde" and "A"
  local left, out = {}, {}
  for name, side, map, x, y in (FF.matVendors[id] or ""):gmatch("([^;|]+);([AH-]);(%d+);([%d.]+);([%d.]+)") do
    map = tonumber(map)
    local zone = ui.zoneOf(map)
    if side ~= other and zone then left[#left+1] = {map=map, x=tonumber(x)/100, y=tonumber(y)/100, name=name, zone=zone} end
  end
  for _, v in ipairs(db.shops and db.shops[id] or {}) do -- the ones you found yourself
    local zone = ui.zoneOf(v.map)
    if v.side ~= other and zone then left[#left+1] = {map=v.map, x=v.x, y=v.y, name=v.name, zone=zone} end
  end
  while #left > 0 and #out < 4 do
    local best = FF.Nodes.Nearest(left) or left[1]
    out[#out+1] = best
    for i, v in ipairs(left) do if v == best then table.remove(left, i) break end end
  end
  return out
end
C.Sellers = sellers
-- At a vendor: remember him for the materials he sells, when the book doesn't know that yet.
function C.LearnShop(name, side, map, x, y, items)
  if not ui.zoneOf(map) then return end
  for _, id in ipairs(items) do
    local r = not FF.materials[id] and C.Teaches(id)
    if FF.materials[id] and not (";"..(FF.matVendors[id] or "")):gsub("|", ";"):find(";"..name..";", 1, true) or type(r) == "table" and not C.SourceHas(r, name) then
      db.shops = db.shops or {}
      local list = db.shops[id] or {}; db.shops[id] = list
      local had
      for _, v in ipairs(list) do if v.name == name and v.map == map then had = v end end
      if had then
        had.x, had.y = x, y
        if had.side ~= side then had.side = "-" end -- characters of both sides bought here: he sells to everybody
      elseif #list < 40 then list[#list+1] = {name=name, side=side, map=map, x=x, y=y}; if r then C.DropsChanged() end end
    end
  end
end
-- Short text on where to get a material.
local function where(id)
  local r = resource(id)
  if r then return "Farm in "..ui.zoneNames(r, 3) end
  if FF.Ench.Short(id) then return FF.Ench.Short(id) end
  local m = basic(id)
  if m then
    local t = {}
    for i, x in ipairs(m.mats) do t[i] = matName(x[1]) end
    return (m.prof == "Mining" and "Smelt from " or "Make from ")..table.concat(t, " and ")
  end
  local s = FF.materials[id] and FF.materials[id]:match("|(.+)$")
  s = s and mySide(s)
  if makers[id] then
    -- A vendor is worth knowing too; the odd lucky drop is not.
    local sold = s and s:match("^(Sold by [^.]+)")
    local c = "Craft with "..makers[id].prof..(makers[id].skill > 0 and " "..makers[id].skill or "")
    return sold and c..", or: "..sold or c
  end
  local e = (not s or s:find("^Drops in")) and C.Enemies(id)
  if e and #e > 0 then
    local t, seen = {}, {}
    for _, x in ipairs(e) do if #t < 3 and not seen[x.zone] then seen[x.zone] = true; t[#t+1] = x.zone.." ("..x.name..")" end end
    return "Drops in "..table.concat(t, ", ")
  end
  return s or "No source known yet"
end

-- How many you could make from your bags and bank. bags: right now, with what you carry.
function C.CanMake(r, bags)
  local m, best = materials(r), nil
  for _, x in ipairs(m) do
    local n = math.floor(count(x[1], bags) / x[2])
    if not best or n < best then best = n end
    if best == 0 then return 0 end
  end
  return best or 0
end
function C.Name(id) return matName(id) end
function C.Find(q, add)
  load()
  local n = 0
  for _, p in ipairs(PROFS) do
    for _, r in ipairs(byProf[p[1]] or {}) do
      if n < 80 and r.name:lower():find(q, 1, true) then
        n = n + 1
        add(recipeIcon(r), r.name, "Recipe: "..r.prof..(r.skill > 0 and " "..r.skill or ""), function() C.OpenRecipe(r) end)
      end
    end
  end
end
function C.Snap() return {prof, filter, word, view, from, C.Material()} end
function C.Restore(s)
  prof, filter, word, view, from = s[1], s[2], s[3], s[4], s[5]
  C.Material(s[6])
  local w = ui.window()
  if w and w.craft then w.craft.box:SetText(word) end
end

---------------------------------------------------------------- my list
-- Two kinds of things: recipes to make (me.list, by spell) and items you just want to have (me.want, by item).
-- An item stands in the book as a line of its own: {want=item, item=item, name=}.
local itemLines = {}
local function itemLine(id)
  local r = itemLines[id]
  if not r then r = {want=id, item=id, mats={}, skill=0}; itemLines[id] = r end
  r.name = matName(id)
  return r
end
local function amount(r) if r.want then return me.want[r.want] end return me.list[r.spell] end
function C.OnList(spell) return me ~= nil and me.list[spell] or nil end
function C.Listed() return me ~= nil and (next(me.list) or next(me.want)) ~= nil end
-- Every material for the list: {id, need, have, for}, missing ones first.
function C.Needs()
  local need, out = {}, {}
  if not C.Listed() then return out end
  load()
  for id, qty in pairs(me.want) do need[id] = qty end
  for spell, qty in pairs(me.list) do
    local r = bySpell[spell]
    for _, x in ipairs(r and materials(r) or {}) do need[x[1]] = (need[x[1]] or 0) + x[2]*qty end
  end
  local done, have = {}, {}
  while true do
    local pick, deep
    for id in pairs(need) do
      if not done[id] then
        local d = depth(id)
        if d > 0 and (not deep or d > deep or (d == deep and id < pick)) then pick, deep = id, d end
      end
    end
    if not pick then break end
    done[pick] = true
    have[pick] = count(pick)
    local miss = need[pick] - have[pick]
    if miss > 0 then
      local crafts = math.ceil(miss / (YIELD[pick] or 1))
      for _, x in ipairs(basic(pick).mats) do need[x[1]] = (need[x[1]] or 0) + x[2]*crafts end
    end
  end
  for id, n in pairs(need) do out[#out+1] = {id=id, need=n, have=have[id] or count(id), step=done[id]} end
  table.sort(out, function(a, b)
    local x, y = a.have < a.need, b.have < b.need
    if x ~= y then return x end
    if (a.step or false) ~= (b.step or false) then return not a.step end
    return matName(a.id) < matName(b.id)
  end)
  return out
end
local cache, cachedAt
local function needs()
  if not cache or cachedAt ~= GetTime() then cache, cachedAt = C.Needs(), GetTime() end
  return cache
end
-- Item id -> how many are still missing. Used by the map and by item tooltips.
function C.Missing(id)
  for _, x in ipairs(needs()) do if x.id == id then return x.need - x.have, x.need, x.have end end
end
-- Zones that cover the most of what is still missing.
function C.BestZones()
  local z, out = {}, {}
  for _, x in ipairs(needs()) do
    local r = x.have < x.need and resource(x.id)
    for _, p in ipairs(r and r.zones or {}) do
      local t = z[p[1]]
      if not t then t = {zone=p[1], s=0, names={}}; z[p[1]] = t; out[#out+1] = t end
      t.s = t.s + (10 + p[2])*(ui.theirZone(p[1]) and 0.7 or 1); t.names[#t.names+1] = r.name
    end
  end
  table.sort(out, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.zone < b.zone end)
  return out
end
local function setQty(spell, n, item)
  if item then me.want[item] = n and n > 0 and math.min(n, 9999) or nil
  else me.list[spell] = n and n > 0 and math.min(n, 999) or nil end
  cache = nil
  ui.refresh(); C.UpdateTracker(); C.UpdateQueue(); ui.updateMap()
end
local function setAmount(r, n) setQty(r.spell, n, r.want) end
-- The button on herb, ore and material pages: puts one stack on your list, or takes it off again.
function C.Wanted(id) return me.want[id] ~= nil end
function C.WantButton(b, id)
  b.id = id
  b:SetText(me.want[id] and "Remove from list" or "Add to my list"); b:Choose(me.want[id] ~= nil); b:Show()
end
function C.WantClick(self)
  local id = self.id
  local stack = C_Item and call(C_Item.GetItemMaxStackSizeByID, id)
  stack = stack and not ui.secret(stack) and type(stack) == "number" and stack or 20
  setQty(nil, not me.want[id] and math.min(20, stack) or nil, id)
end

---------------------------------------------------------------- frames
local W
local profCells, rows, heads = {}, {}, {}
local recipeList, myList -- the lists on the left page
local usedRows, usedHeads, y = 0, 0, 0
local matLines, matHeads = {}, {} -- left side of a material's page

-- An item's tooltip opens beside the book, never on top of it. It waits a moment, and stays away while you scroll.
local tipRow, tipOpen, scrolled, since = nil, false, 0, 0
local tipDriver
local function hideTip()
  if tipOpen then GameTooltip:Hide() end
  tipRow, tipOpen = nil, false
  if tipDriver then tipDriver:Hide() end
end
local function openTip(b)
  local book = ui.window()
  GameTooltip:SetOwner(b, "ANCHOR_NONE")
  local bs, ts, us = book:GetEffectiveScale(), GameTooltip:GetEffectiveScale(), UIParent:GetEffectiveScale()
  local leftRoom = (book:GetLeft() or 0)*bs
  local rightRoom = (UIParent:GetRight() or 0)*us - (book:GetRight() or 0)*bs
  local down = ((b:GetTop() or 0) - (book:GetTop() or 0))*bs/ts
  GameTooltip:ClearAllPoints()
  if rightRoom >= leftRoom then GameTooltip:SetPoint("TOPLEFT", book, "TOPRIGHT", 6, down)
  else GameTooltip:SetPoint("TOPRIGHT", book, "TOPLEFT", -6, down) end
  local id, spell = b.id or b.recipe and b.recipe.item, b.recipe and b.recipe.spell
  if id then GameTooltip:SetItemByID(id) else GameTooltip:SetSpellByID(spell) end
  GameTooltip:Show()
  tipOpen = true
end
-- The "Equipped" comparison would land on the book, so it only shows while you hold Shift.
local function compare(on)
  if on then
    if GameTooltip_ShowCompareItem then pcall(GameTooltip_ShowCompareItem, GameTooltip) end
    return
  end
  for _, t in ipairs({ShoppingTooltip1 or false, ShoppingTooltip2 or false}) do if t and t:IsShown() then t:Hide() end end
end
local function tip(self)
  hideTip()
  if not self.id and not self.recipe then return end
  if not tipDriver then
    tipDriver = CreateFrame("Frame")
    local shift
    tipDriver:SetScript("OnUpdate", function(f)
      if not (tipRow and tipRow:IsVisible()) then return hideTip() end
      local now = GetTime()
      if not tipOpen then
        if now - since < 0.2 or now - scrolled < 0.4 then return end
        openTip(tipRow); shift = false
      end
      local held = IsShiftKeyDown() and true or false
      if held and not shift then compare(true) elseif not held then compare(false) end
      shift = held
    end)
  end
  tipRow, since = self, GetTime()
  tipDriver:Show()
end
local function onScroll()
  scrolled = GetTime()
  if tipOpen then GameTooltip:Hide(); tipOpen = false end
end
C.Scrolled = onScroll

C.Tip, C.HideTip = tip, hideTip

-- What an item does, in the game's own words. Text can arrive a moment later; the page is then drawn again.
local function ok(v) return v ~= nil and not ui.secret(v) end
local asked, watcher = {}, nil
local waitItem, waitSpell, waitData
local function plain(t)
  return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end
local function again(key)
  asked[key] = (asked[key] or 0) + 1
  return asked[key] <= 4 -- never redraw forever
end
local function watch()
  if watcher then return end
  watcher = CreateFrame("Frame")
  for _, e in ipairs({"GET_ITEM_INFO_RECEIVED", "SPELL_DATA_LOAD_RESULT", "TOOLTIP_DATA_UPDATE"}) do pcall(watcher.RegisterEvent, watcher, e) end
  watcher:SetScript("OnEvent", function(_, e, a)
    if not ok(a) or not W or not W:IsVisible() or not W.what or not W.what.on then return end
    if e == "GET_ITEM_INFO_RECEIVED" and a == waitItem and again("i"..a)
      or e == "SPELL_DATA_LOAD_RESULT" and a == waitSpell and again("s"..a)
      or e == "TOOLTIP_DATA_UPDATE" and waitData and a == waitData and again("t"..(waitItem or 0)) then ui.refresh() end
  end)
end
local function describe(id, spell)
  watch()
  waitItem, waitSpell, waitData = id, not id and spell or nil, nil
  if not id then
    local t = spell and call(C_Spell and C_Spell.GetSpellDescription or GetSpellDescription, spell)
    if ok(t) and t ~= "" then return "|c"..GREEN..plain(t).."|r" end
    if spell and C_Spell and C_Spell.RequestLoadSpellData then call(C_Spell.RequestLoadSpellData, spell) end
    return
  end
  local data = call(C_TooltipInfo and C_TooltipInfo.GetItemByID, id)
  if not ok(data) or type(data) ~= "table" or type(data.lines) ~= "table" then return end
  if ok(data.dataInstanceID) then waitData = data.dataInstanceID end
  local does, rest = {}, {}
  for i, l in ipairs(data.lines) do
    local t = ok(l.leftText) and type(l.leftText) == "string" and plain(l.leftText) or ""
    if t ~= "" and t == RETRIEVING_ITEM_INFO then return end
    if i > 1 and t ~= "" and t ~= TRANSMOGRIFY_TOOLTIP_APPEARANCE_UNKNOWN and not (SELL_PRICE and t:find(SELL_PRICE, 1, true) == 1) and #does + #rest < 16 then
      local c, effect = l.leftColor, false
      for _, p in ipairs({ITEM_SPELL_TRIGGER_ONUSE or "Use:", ITEM_SPELL_TRIGGER_ONEQUIP or "Equip:", ITEM_SPELL_TRIGGER_ONPROC or "Chance on hit:"}) do
        if t:find(p, 1, true) == 1 then effect = true end
      end
      if not effect and ok(c) and type(c) == "table" and ok(c.r) and ok(c.g) and ok(c.b) then effect = c.g > 0.9 and c.r < 0.2 and c.b < 0.2 end
      if effect then does[#does+1] = "|c"..GREEN..t.."|r"
      else
        local right = ok(l.rightText) and type(l.rightText) == "string" and plain(l.rightText) or ""
        rest[#rest+1] = t:gsub("\n+", ", ")..(right ~= "" and ", "..right or "")
      end
    end
  end
  if #rest > 0 then does[#does+1] = table.concat(rest, ", ") end
  return #does > 0 and table.concat(does, "\n") or nil
end

-- Seconds to make one, from the game itself. Nothing when it doesn't tell.
function C.TimeFor(r)
  local i = r.spell and C_Spell and call(C_Spell.GetSpellInfo, r.spell)
  local ms = ok(i) and type(i) == "table" and i.castTime
  return ok(ms) and type(ms) == "number" and ms > 0 and ms/1000 or nil
end
-- 25 = "25 seconds", 100 = "1 min 40 s", 1500 = "25 min", 3900 = "1 h 5 min"
function C.TimeText(s)
  s = math.floor(s + 0.5)
  if s < 60 then return s == 1 and "1 second" or s.." seconds" end
  if s < 600 then return math.floor(s/60).." min"..(s % 60 > 0 and " "..(s % 60).." s" or "") end
  local m = math.floor(s/60 + 0.5)
  return m < 60 and m.." min" or math.floor(m/60).." h"..(m % 60 > 0 and " "..(m % 60).." min" or "")
end
-- What an enchant gives, in a few words: "Permanently enchant gloves to increase Agility by 5." becomes "+5 Agility".
do
  local short, waits, ear = {}, {}, nil
  local function brief(t)
    t = plain(t):gsub("\194\160", " "):gsub("%s+", " ") -- also the spaces that don't break
    t = t:match("^(.-)%. ") or t:gsub("%.$", "") -- the first sentence; the others say which items it fits
    local does = t:match("[Ee]nchants? .- to (.+)$") or t:match("[Ee]nchants? .- (so .+)$") or t
    does = does:gsub("^permanently ", ""):gsub("^provide ", ""):gsub("^give the wearer ", ""):gsub("^give ", ""):gsub("^do ", ""):gsub("^grant ", ""):gsub("^add ", "")
    local what, n = does:match("^increase (.-) by (%d+%%?)$")
    if what then does = "+"..n.." "..what:gsub("^the wearer's ", ""):gsub("^the ", ""):gsub(" of the wearer$", "") end
    does = does:gsub("^%s+", ""):gsub("^a (%+%d)", "%1"):gsub("^(%d+) additional points? of ", "+%1 "):gsub("^(%d+) additional ", "+%1 "):gsub("^(%d+%%? %u)", "+%1") -- "5 Spirit", "2 additional points of damage"
    return (does:gsub("^%l", string.upper))
  end
  -- An oil, trinket and so on: "Use: While applied to target weapon it increases spell damage by up to 8. Lasts for 30 minutes." becomes "Up to +8 spell damage".
  local function briefItem(t)
    t = plain(t):gsub("\194\160", " "):gsub("%s+", " "):gsub("^%a+: ", ""):gsub("^Chance on hit: ", "")
    t = t:match("^(.-)%. ") or t:gsub("%.$", "")
    t = t:gsub("^While applied to target weapon,? it ", ""):gsub("^[Ii]ncreases ([%a ]-) by up to (%d+%%?)", "up to +%2 %1"):gsub("^[Ii]ncreases ([%a ]-) by (%d+%%?)", "+%2 %1")
      :gsub(" and increases ([%a ]-) by up to (%d+%%?)", " and up to +%2 %1"):gsub(" and increases ([%a ]-) by (%d+%%?)", " and +%2 %1")
      :gsub("^[Rr]estores (%d+ mana) to the caster every", "%1 every"):gsub(" and restores (%d+ mana) to the caster every", " and %1 every"):gsub("%+(%d+%%?) your ", "+%1 "):gsub("the effect of healing spells", "healing")
    return (t:gsub("^%l", string.upper))
  end
  local function itemGives(id)
    local data = call(C_TooltipInfo and C_TooltipInfo.GetItemByID, id)
    if not ok(data) or type(data) ~= "table" or type(data.lines) ~= "table" then return end
    for _, l in ipairs(data.lines) do
      local t = ok(l.leftText) and type(l.leftText) == "string" and plain(l.leftText) or ""
      if t ~= "" and t == RETRIEVING_ITEM_INFO then return end -- on its way
      for _, p in ipairs({ITEM_SPELL_TRIGGER_ONUSE or "Use:", ITEM_SPELL_TRIGGER_ONEQUIP or "Equip:", ITEM_SPELL_TRIGGER_ONPROC or "Chance on hit:"}) do
        if t:find(p, 1, true) == 1 then return briefItem(t) end
      end
    end
    return #data.lines > 1 and "" or nil -- it does nothing special
  end
  local function listen(e, a)
    if e == "GET_ITEM_INFO_RECEIVED" then a = ok(a) and type(a) == "number" and -a or nil end -- items below zero, spells above
    if ok(a) and waits[a] == true then waits[a] = 1; ear.left = 0.2; ear:Show() end
  end
  function C.Gives(r)
    if r.prof ~= "Enchanting" then return end
    local id = (r.item or 0) ~= 0 and r.item or nil
    if short[r.spell] then return short[r.spell] ~= "" and short[r.spell] or nil end
    if id then short[r.spell] = itemGives(id)
    else
      local t = call(C_Spell and C_Spell.GetSpellDescription or GetSpellDescription, r.spell)
      if ok(t) and type(t) == "string" and t ~= "" then short[r.spell] = brief(t) end
    end
    if short[r.spell] then return short[r.spell] ~= "" and short[r.spell] or nil end
    local key, fetch = id and -id or r.spell, id and C_Item and C_Item.RequestLoadItemDataByID or not id and C_Spell and C_Spell.RequestLoadSpellData
    -- The game still has to fetch it. All that come in close together are drawn at once.
    if waits[key] or not fetch then return end
    if not ear then
      ear = CreateFrame("Frame"); ear:Hide(); ear.left, C.ear = 0, ear
      for _, e in ipairs({"SPELL_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED"}) do pcall(ear.RegisterEvent, ear, e) end
      ear:SetScript("OnEvent", function(_, e, a) listen(e, a) end)
      ear:SetScript("OnUpdate", function(self, dt)
        self.left = self.left - dt
        if self.left <= 0 then self:Hide(); if prof == "Enchanting" and ui.chapter() == "craft" then ui.refresh() end end
      end)
    end
    waits[key] = true; call(fetch, id or r.spell)
  end
  C.Brief, C.BriefItem = brief, briefItem
end
local function profCell(i)
  local b = profCells[i]
  if b then return b end
  b = CreateFrame("Button", nil, W.left)
  b:SetSize(108, 82); b:SetPoint("TOPLEFT", 14 + ((i-1)%3)*112, -48 - math.floor((i-1)/3)*86)
  ui.hover(b); b.sel:Hide()
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(38,38); b.icon:SetPoint("TOP", 0, -6); FF.Frame(b, b.icon)
  b.name = ui.write(b, "GameFontNormalSmall", 104); b.name:SetPoint("TOP", 0, -50); b.name:SetJustifyH("CENTER")
  b.info = ui.write(b, "GameFontNormalSmall", 104, ui.FADED); b.info:SetPoint("TOP", 0, -65); b.info:SetJustifyH("CENTER")
  b:SetScript("OnClick", function(self) C.OpenProf(self.prof) end)
  profCells[i] = b
  return b
end
-- Left page line: a recipe, or a heading above a group. On My list it also gets - and + buttons.
local function line(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(314, 28)
  ui.hover(b)
  b.head = ui.write(b, "GameFontNormal", 304); b.head:SetPoint("LEFT", 4, -2)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(22,22); b.icon:SetPoint("LEFT", 5, 0); b.frame = FF.Frame(b, b.icon, 2)
  b.name = ui.write(b, "GameFontNormalSmall", 196); b.name:SetPoint("LEFT", 34, 0); b.name:SetWordWrap(false)
  b.gives = ui.write(b, "GameFontNormalSmall", 222, ui.FADED); b.gives:SetPoint("LEFT", 34, -7); b.gives:SetWordWrap(false)
  b.tick = b:CreateTexture(nil, "ARTWORK"); b.tick:SetSize(18,18); b.tick:SetPoint("LEFT", 238, 0)
  b.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
  b.right = ui.write(b, "GameFontNormalSmall", 32); b.right:SetPoint("LEFT", 262, 0); b.right:SetJustifyH("CENTER")
  -- How many: click the number to type one. num.r = what you're typing for; the line itself can move on to something else.
  local num = CreateFrame("EditBox", nil, b)
  b.num = num
  num:SetSize(38, 20); num:SetPoint("LEFT", 251, 0); num:SetAutoFocus(false); num:SetNumeric(true); num:SetMaxLetters(4); num:SetJustifyH("CENTER")
  num:SetFontObject(rawget(_G, "GameFontNormalSmall") or "GameFontNormalSmall"); num:SetTextColor(unpack(ui.INK)); num:SetShadowOffset(0, 0)
  num.paper = num:CreateTexture(nil, "BACKGROUND"); num.paper:SetAllPoints(); num.paper:SetColorTexture(0.45, 0.25, 0.05, 0.16)
  num:SetScript("OnEditFocusGained", function(self) self.r = b.recipe; self:HighlightText() end)
  num:SetScript("OnTextChanged", function(self, typed)
    local v = typed and self.r and tonumber(self:GetText())
    if v and v > 0 and v ~= amount(self.r) then setAmount(self.r, v) end
  end)
  num:SetScript("OnEditFocusLost", function(self)
    local r, v = self.r, tonumber(self:GetText())
    self.r = nil
    self:HighlightText(0, 0)
    if r and v == 0 then return setAmount(r, nil) end -- 0 takes it off
    self:SetText(b.recipe and amount(b.recipe) or "")
  end)
  num:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  num:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local function add(step)
    if num.r then num:ClearFocus() end
    local r = b.recipe
    if not r then return end
    local new = not amount(r)
    setAmount(r, (amount(r) or 0) + step*(IsShiftKeyDown() and 10 or 1))
    if new and b.recipe == r and num:IsShown() then num:SetFocus() end -- so you can type how many right away
  end
  local function small(label, x, step, about)
    local s = FF.Button(b, label, 24, 22)
    s:SetPoint("LEFT", x, 0)
    s:SetScript("OnClick", function() add(step) end)
    s:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(about); GameTooltip:AddLine("Shift-click: 10 at a time. Or click the number and type.", 1, 1, 1); GameTooltip:Show()
    end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return s
  end
  b.minus, b.plus = small("-", 226, -1, "One less"), small("+", 290, 1, "One more")
  b.stop = FF.Button(b, "Stop", 50, 22); b.stop:SetPoint("LEFT", 264, 0)
  b.stop:SetScript("OnClick", function() C.Track(b.recipe, false) end)
  b:SetScript("OnClick", function(self)
    local r = self.recipe
    if ui.chapter() ~= "list" then view, teach = r, nil; return ui.refresh() end
    if self.adds then return add(1) end
    if r.want then return C.OpenMaterial(r.want) end
    C.OpenRecipe(r)
  end)
  b:SetScript("OnEnter", tip); b:SetScript("OnLeave", hideTip)
  return b
end
---------------------------------------------------------------- portraits
-- Shows the face of an enemy, vendor or trainer. The add-on only knows their creature number; the game
-- tells which picture goes with it, sometimes a moment later. Until then the plain icon stays.
local creature
local queue, face = {}, nil -- creature number -> tries so far
local shownFaces = setmetatable({}, {__mode="k"}) -- icon -> creature number
local function paint(icon, id)
  local pic = db.faces[id]
  if not pic or not SetPortraitTextureFromCreatureDisplayID then return end
  icon:SetTexCoord(0, 1, 0, 1)
  SetPortraitTextureFromCreatureDisplayID(icon, pic)
  if icon.under then icon.under:Show() end
  return true
end
local function lookUp()
  local busy
  for id, tries in pairs(queue) do if tries then
    -- An empty model first, so an old answer can't be mistaken for this one.
    call(face.SetDisplayInfo, face, 0)
    call(face.SetCreature, face, id)
    local pic = call(face.GetDisplayInfo, face)
    if ok(pic) and type(pic) == "number" and pic > 0 then
      db.faces[id], queue[id] = pic, nil
      for icon, who in pairs(shownFaces) do if who == id then paint(icon, id) end end
    elseif tries >= 8 then queue[id] = false -- not this session
    else queue[id] = tries + 1; busy = true end
  end end
  if not busy then face:Hide() end
end
-- name: who to show, or nothing for a plain icon
-- The number of an enemy the book knows
function C.Npc(name)
  if not creature then
    creature = {}
    for _, t in ipairs(FF.creatures) do for n, id in t:gmatch("([^=|]+)=(%d+)|") do creature[n] = tonumber(id) end end
  end
  return creature[name]
end
local function setIcon(b, pic, name)
  local icon = b.icon
  if not icon.under then
    icon.under = b:CreateTexture(nil, "BORDER"); icon.under:SetPoint("TOPLEFT", icon, "TOPLEFT"); icon.under:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT"); icon.under:SetColorTexture(0.13, 0.08, 0.04, 1)
  end
  icon.under:Hide(); shownFaces[icon] = nil
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93); icon:SetTexture(pic)
  if not name or not db.icons.portraits then return end
  local id = C.Npc(name)
  if not id then return end
  shownFaces[icon], icon.fresh = id, true
  if paint(icon, id) or queue[id] ~= nil then return end
  if not face then
    face = CreateFrame("PlayerModel", nil, UIParent)
    face:SetSize(1, 1); face:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", 0, 0); face:SetAlpha(0)
    local wait = 0
    face:SetScript("OnUpdate", function(_, dt) wait = wait + dt; if wait > 0.25 then wait = 0; lookUp() end end)
    pcall(face.RegisterEvent, face, "PORTRAITS_UPDATED")
    face:SetScript("OnEvent", function() for i, who in pairs(shownFaces) do if i.fresh then i.fresh = false; paint(i, who) end end end)
  end
  queue[id] = 0
  lookUp()
  if queue[id] then face:Show() end
end

C.Face = setIcon -- also for the pins on the map
-- Right page: a heading, or a line with an icon
local function heading(t)
  usedHeads = usedHeads + 1
  local h = heads[usedHeads]
  if not h then h = ui.write(W.scroll.child, "GameFontNormal", 300); heads[usedHeads] = h end
  h:SetText(t); h:ClearAllPoints(); h:SetPoint("TOPLEFT", 4, -y-4); h:Show()
  y = y + h:GetStringHeight() + 10
end
-- who: the enemy, vendor or trainer whose face to show
local function row(id, name, note, click, pic, who)
  usedRows = usedRows + 1
  local b = rows[usedRows]
  if not b then
    b = CreateFrame("Button", nil, W.scroll.child)
    b:SetWidth(312); ui.hover(b); b.sel:Hide()
    b.shade:ClearAllPoints(); b.shade:SetPoint("TOPLEFT"); b.shade:SetPoint("BOTTOMLEFT")
    if not W.scroll.tipHook then W.scroll.tipHook = true; W.scroll:HookScript("OnVerticalScroll", onScroll) end
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(24,24); b.icon:SetPoint("TOPLEFT", 6, -5); FF.Frame(b, b.icon, 2)
    b.name = ui.write(b, "GameFontNormalSmall", 270); b.name:SetPoint("TOPLEFT", 36, -4)
    b.note = ui.write(b, "GameFontNormalSmall", 270, ui.FADED); b.note:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
    b:SetScript("OnClick", function(self) hideTip(); if self.click then self.click() end end)
    b:SetScript("OnEnter", tip); b:SetScript("OnLeave", hideTip)
    rows[usedRows] = b
  end
  b.id, b.click = id, click
  setIcon(b, id and itemIcon(id) or pic or "Interface\\Icons\\INV_Misc_Book_09", who)
  b.name:SetText(name); b.note:SetText(note or "")
  local h = math.max(32, 8 + b.name:GetStringHeight() + (note and b.note:GetStringHeight() + 2 or 0))
  b:SetHeight(h); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, -y); b:Show()
  -- Only the icon and the words react to the mouse, not the empty paper beside them.
  local words = math.min(270, math.max(b.name:GetStringWidth(), note and b.note:GetStringWidth() or 0))
  b:SetHitRectInsets(0, math.max(0, 312 - 44 - words), 0, 0)
  b.shade:SetWidth(44 + words)
  y = y + h + 2
end
local INK = "ff3b2412"
-- have: with the bank. The number is what you carry, the bank comes behind it.
local function matRow(id, need, have)
  local bags = math.min(have, count(id, true))
  local ok = have >= need
  local away = not ok and FF.Extras.Elsewhere(id)
  local price = FF.Profit.Each(id, need - have)
  row(id, ("%s  |c%s%d / %d|r%s"):format(matName(id), bags >= need and GREEN or RED, bags, need, have > bags and "  |c"..GREY..(have - bags).." in your bank|r" or ""), (price and "|c"..INK..price.."|r\n" or "")..(away and "|c"..GREEN..away..".|r " or "")..where(id),
    function() C.OpenMaterial(id) end)
end

-- keep: the recipe page is being redrawn, so its search box must stay up. Hiding it would drop the keyboard.
function C.Hide(keep)
  L.page = {} -- the next page asks for its own names
  for _, set in ipairs({profCells, rows, heads}) do for _, b in ipairs(set) do b:Hide() end end
  usedRows, usedHeads, y = 0, 0, 0
  if W and W.what then W.what:Hide(); W.what.on = false end
  for _, set in ipairs({matLines, matHeads}) do for _, b in ipairs(set) do b:Hide() end end
  if W and W.craft then
    if not keep then W.craft:Hide() end
    W.add:Hide(); W.show:Hide(); W.track:Hide(); W.queue:Hide(); C.HideMake()
    if W.kinds then W.kinds:Hide() end
    if ui.chapter() ~= "list" then C.StopAdding() end
  end
end

-- Ways to get a recipe, easiest first: key, heading, button, its width
local GROUPS = {
  {"T", "From trainers", "Trainer", 60}, {"V", "From vendors", "Vendor", 58}, {"Q", "From quests and events", "Quest", 50},
  {"D", "From enemies", "Enemy", 54}, {"B", "From dungeons and bosses", "Dungeon", 66}, {"W", "World drops", "World", 50}, {"x", "No source known yet"},
}
local TINTS = {{"red", "Red: too hard for now"}, {"orange", "Orange: a sure skill point"}, {"yellow", "Yellow: a likely skill point"}, {"green", "Green: now and then a skill point"}, {"grey", "Grey: no more skill points"}, {"none", "Others"}}
-- The tabs, and what's inside them. filter is always one of the inner ones, or "all".
local FILTERS = {{"all","All",50},{"missing","Missing",76},{"craft","Craft",66}}
local INNER = {missing={{"missing","All missing",92},{"now","Learn now",84}}, craft={{"known","My recipes",92},{"up","Skill up",74},{"plan","Plan to 300",92}}}
local TABOF = {all="all", missing="missing", now="missing", known="craft", up="craft", plan="craft"}
local lastIn = {missing="missing", craft="known"} -- where you were in each tab
local function build()
  W = ui.window()
  if W.craft then return end
  local c = CreateFrame("Frame", nil, W.left); c:SetAllPoints(); W.craft = c
  c.teach = FF.Button(c, "Trainers", 80, 22); c.teach:SetPoint("BOTTOMLEFT", 14, 12)
  c.teach:SetScript("OnClick", function() teach = not teach or nil; ui.refresh() end)
  c.f = {}
  local x = 14
  for _, f in ipairs(FILTERS) do
    local b = FF.Button(c, f[2], f[3])
    b:SetPoint("TOPLEFT", x, -46); x = x + f[3] + 3
    b:SetScript("OnClick", function() filter, view, from = lastIn[f[1]] or f[1], nil, nil; ui.open("craft", 1, nil, nil, true) end)
    c.f[f[1]] = b
  end
  c.sub = {}
  for tab, list in pairs(INNER) do
    x = 14
    for _, f in ipairs(list) do
      local b = FF.Button(c, f[2], f[3])
      b:SetPoint("TOPLEFT", x, -72); x = x + f[3] + 3
      b:SetScript("OnClick", function() filter, view, from = f[1], nil, nil; lastIn[tab] = f[1]; ui.open("craft", 1, nil, nil, true) end)
      c.sub[f[1]] = b
    end
  end
  c.from = {}
  x = 13
  for _, g in ipairs(GROUPS) do
    if g[3] then
      local b = FF.Button(c, g[3], g[4])
      b:SetPoint("TOPLEFT", x, -98); x = x + g[4] + 1
      b:SetScript("OnClick", function() from, view = from ~= g[1] and g[1] or nil, nil; ui.open("craft", 1, nil, nil, true) end)
      c.from[g[1]] = b
    end
  end
  c.box = CreateFrame("EditBox", "SatchelAndAnvilRecipeBox", c, "SearchBoxTemplate")
  c.box:SetSize(140, 22); c.box:SetPoint("TOPRIGHT", -18, -15); c.box:SetAutoFocus(false)
  c.box:HookScript("OnTextChanged", function(self)
    local t = strtrim(self:GetText() or ""):lower()
    if t ~= word then word, view = t, nil; ui.open("craft", 1, nil, nil, true) end
  end)
  W.add = FF.Button(W.right, "", 134, 24)
  W.add:SetPoint("BOTTOMLEFT", 14, 12)
  W.add:SetScript("OnClick", function() if view then setQty(view.spell, not me.list[view.spell] and 1 or nil) end end)
  W.track = FF.Button(W.right, "", 110, 24)
  W.track:SetPoint("BOTTOMLEFT", 152, 12)
  W.track:SetScript("OnClick", function() if view then C.Track(view, not me.track[view.spell]) end end)
  C.BuildMake()
  W.show = FF.Button(W.right, "", 134, 24)
  W.show:SetPoint("BOTTOMLEFT", 14, 12)
  W.show:SetScript("OnClick", function() db.showList = not db.showList; ui.refresh(); C.UpdateTracker() end)
  W.queue = FF.Button(W.right, "", 196, 24); W.queue:SetPoint("BOTTOMLEFT", 152, 12); W.queue:Main()
  W.queue:SetScript("OnClick", function() C.QueueShow(not C.QueueOn()); ui.refresh() end)
  W.more = FF.Button(W.left, "", 110, 24); W.more:SetPoint("BOTTOMLEFT", 14, 12)
  W.more:SetScript("OnClick", function() C.Adding(not W.finder:IsShown()) end)
  W.finder = CreateFrame("EditBox", "SatchelAndAnvilAddBox", W.left, "SearchBoxTemplate")
  W.finder:SetSize(322, 22); W.finder:SetPoint("TOPLEFT", 22, -46); W.finder:SetAutoFocus(false); W.finder:Hide()
  if W.finder.Instructions then W.finder.Instructions:SetText("Potion, herb, ore, leather, cloth, bar...") end
  W.finder:HookScript("OnTextChanged", function(self)
    local t = strtrim(self:GetText() or ""):lower()
    if C.adding and t ~= C.adding then C.adding = t; FF.at = "top"; ui.refresh() end
  end)
  C.Hide()
end

---------------------------------------------------------------- chapter: recipes
local function recipes()
  load()
  local out, mine = {}, mySkill(prof)
  for _, r in ipairs(byProf[prof]) do
    local ok = true
    if filter ~= "all" then
      local k = known(r)
      if filter == "known" then ok = k
      elseif filter == "missing" then ok = not k
      elseif filter == "up" then local c = k and mine and C.Colour(r, mine); ok = not C.Full(prof) and (c == "orange" or c == "yellow" or c == "green")
      else ok = not k and mine and r.skill > 0 and r.skill <= mine and canLearn(r) end
    end
    if ok and word ~= "" then
      ok = r.name:lower():find(word, 1, true)
      if not ok then for _, m in ipairs(materials(r)) do if matName(m[1]):lower():find(word, 1, true) then ok = true break end end end
    end
    if ok and C.slot and prof == "Enchanting" then ok = C.SlotOf(r) == C.slot end
    if ok then out[#out+1] = r end
  end
  return out
end
-- The easiest way to get a recipe, for your side.
local function sourceOf(r)
  if r.from then return r.from end
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  local other = faction == "Alliance" and "H" or faction == "Horde" and "A"
  local best, rank = "x", 99
  for n in r.src:gmatch("%d+") do
    local kind, side, t, at = source(n)
    if side ~= other then
      if kind == "w" then kind = "W" end
      if kind == "D" and t:find("Winter Veil", 1, true) then kind = "Q"
      elseif kind == "D" and (not at or at.door) then -- open world enemies have a spot or a zone; the rest live in dungeons and raids
        local zone = t:match("^Drops in (.+)$") or t:match(", ([^,]+)$")
        if not (zone and FF.zones[zone]) then kind = "B" end
      end
      for i, g in ipairs(GROUPS) do if g[1] == kind and i < rank then best, rank = kind, i end end
    end
  end
  if best == "x" then local x = C.FoundRecipe(r)[1]; if x then return x.kind end end
  if best ~= "x" then r.from = best end
  return best
end
-- In words, such as "Trainers" or "World drops"
function C.From(r)
  load()
  local k = sourceOf(r)
  for _, g in ipairs(GROUPS) do if g[1] == k and k ~= "x" then return g[2] end end
end
-- How easy it is to get: 1 = a trainer, higher is harder. Nothing when no way is known.
function C.Ease(r) load(); local k = sourceOf(r); for i, g in ipairs(GROUPS) do if g[1] == k and k ~= "x" then return i end end end
-- Enchants by what they go on. The second name is how the recipe calls it.
do
  -- heading, how the recipe calls it, on the button, how wide
  local SLOTS = {{"Weapons", "Weapon", "Weapon", 58}, {"Two-handed weapons", "2H Weapon", "Two-hand", 68}, {"Shields", "Shield", "Shield", 56}, {"Necklaces", "Necklace", "Neck", 48}, {"Cloaks", "Cloak", "Cloak", 54},
    {"Chest", "Chest", "Chest", 54}, {"Bracers", "Bracer", "Bracers", 66}, {"Gloves", "Gloves", "Gloves", 62}, {"Boots", "Boots", "Boots", 56}, {"Rods, wands, oils and more", nil, "Oils, rods", 80}}
  local function slotOf(r)
    local on = r.name:match("^Enchant (.-) %- ")
    for i, x in ipairs(SLOTS) do if on and x[2] == on then return i end end
    return (r.item or 0) == 0 and 1 or #SLOTS -- a few weapon enchants have a name of their own, such as Winter's Might
  end
  C.SlotOf = slotOf
  -- first(r): what comes first inside a group, a lower number is higher up
  function C.BySlot(list, first)
    local by, out, rank = {}, {}, {}
    for _, r in ipairs(list) do local i = slotOf(r); by[i] = by[i] or {}; table.insert(by[i], r); rank[r] = first and first(r) or 0 end
    for i, x in ipairs(SLOTS) do
      if by[i] and (not C.slot or C.slot == i) then
        table.sort(by[i], function(a, b)
          if rank[a] ~= rank[b] then return rank[a] < rank[b] end
          if a.skill ~= b.skill then return (a.skill > b.skill) == (first ~= nil) end -- your own: the best first
          return a.name < b.name
        end)
        out[#out+1] = {head=x[1].." ("..#by[i]..")"}
        for _, r in ipairs(by[i]) do out[#out+1] = r end
      end
    end
    return out
  end
  -- The buttons to see one kind only: two lines of them, from y down. Says how much room they take.
  local bar
  function C.SlotBar(c, y)
    if not y then if bar then for _, b in pairs(bar) do b:Hide() end end return 0 end
    if not bar then
      bar = {[0]=FF.Button(c, "All", 30)}
      for i, x in ipairs(SLOTS) do bar[i] = FF.Button(c, x[3], x[4]) end
      for i, b in pairs(bar) do b:SetScript("OnClick", function() C.slot = i > 0 and C.slot ~= i and i or nil; view = nil; ui.open("craft", 1, nil, nil, true) end) end
    end
    local x, row = 14, 0
    for i = 0, #SLOTS do
      local w = i == 0 and 30 or SLOTS[i][4]
      if i == 6 then x, row = 14, 1 end
      bar[i]:ClearAllPoints(); bar[i]:SetPoint("TOPLEFT", x, -y - row*25); x = x + w + 2
      bar[i]:Choose((C.slot or 0) == i); bar[i]:Show()
    end
    return 52
  end
  -- Under "Gloves" it needn't say "Enchant Gloves" on every line
  function C.LineName(r) return prof == "Enchanting" and r.prof == prof and (C.slot or filter == "all" or filter == "known") and r.name:match("^Enchant .- %- (.+)$") or r.name end
end
-- What stands on the left page, line by line. Missing and Learn now are grouped by where a recipe comes from.
local function lineup()
  local list = recipes()
  -- What you know: by what still gives skill points, grey last
  local skill = mySkill(prof)
  if (filter == "known" or filter == "up") and skill and not GATHER[prof] then
    if prof == "Enchanting" and filter == "known" then
      return C.BySlot(list, function(r) return C.CanMake(r, true) > 0 and 1 or C.CanMake(r) > 0 and 2 or 3 end), false
    end
    local out, by, full = {}, {}, C.Full(prof)
    -- Bolts, cured hides, grinding stones and the like go into other things, so they stand on top: what you can make now first.
    if filter == "known" then
      local base, rest = {}, {}
      for _, r in ipairs(list) do table.insert(r.item and basic(r.item) == r and base or rest, r) end
      if #base > 0 and #rest > 0 then
        local rank = {}
        for _, r in ipairs(base) do rank[r] = C.CanMake(r, true) > 0 and 1 or C.CanMake(r) > 0 and 2 or 3 end
        table.sort(base, function(a, b) if rank[a] ~= rank[b] then return rank[a] < rank[b] end if a.skill ~= b.skill then return a.skill > b.skill end return a.name < b.name end)
        out[1] = {head=(prof == "Tailoring" and "Bolts" or "To make other things with").." ("..#base..")"}
        for _, r in ipairs(base) do out[#out+1] = r end
        list = rest
      end
    end
    if full then -- no points to earn, so the colours mean nothing: what you can make right now comes first
      for _, r in ipairs(list) do local k = FF.Extras.CoolLeft(r.spell) and 3 or C.CanMake(r, true) > 0 and 1 or C.CanMake(r) > 0 and 2 or 4; by[k] = by[k] or {}; table.insert(by[k], r) end
      for k, head in ipairs({"You have the materials", "With what's in your bank", "On cooldown", "Materials missing"}) do
        if by[k] then
          out[#out+1] = {head=head.." ("..#by[k]..")"}
          for i = #by[k], 1, -1 do out[#out+1] = by[k][i] end -- the highest skill first
        end
      end
      return out, false
    end
    for _, r in ipairs(list) do local k = C.Colour(r, skill) or "none"; by[k] = by[k] or {}; table.insert(by[k], r) end
    for _, g in ipairs(TINTS) do
      if by[g[1]] then
        out[#out+1] = {head=g[2].." ("..#by[g[1]]..")"}
        for _, r in ipairs(by[g[1]]) do out[#out+1] = r end
      end
    end
    return out, false
  end
  if prof == "Enchanting" and (filter == "all" or filter == "known") then return C.BySlot(list), false end
  if filter ~= "missing" and filter ~= "now" then return list, false end
  local out, by = {}, {}
  for _, r in ipairs(list) do
    local k = sourceOf(r)
    by[k] = by[k] or {}
    table.insert(by[k], r)
  end
  for _, g in ipairs(GROUPS) do
    local set = by[g[1]]
    if set and (not from or from == g[1]) then
      out[#out+1] = {head=g[2].." ("..#set..")"}
      for _, r in ipairs(set) do out[#out+1] = r end
    end
  end
  return out, true
end
local function tracked()
  load()
  local out = {}
  for spell in pairs(me.list) do if bySpell[spell] then out[#out+1] = bySpell[spell] end end
  for id in pairs(me.want) do out[#out+1] = itemLine(id) end
  table.sort(out, function(a, b) return a.name < b.name end)
  local learn = {}
  for spell in pairs(me.track) do if bySpell[spell] and not me.list[spell] then learn[#learn+1] = bySpell[spell] end end
  table.sort(learn, function(a, b) return a.name < b.name end)
  for _, x in ipairs(learn) do out[#out+1] = x end
  return out
end
function C.OpenProf(p)
  prof, view, filter, word, from, teach = p, nil, "all", "", nil, nil; C.slot = nil
  build(); W.craft.box:SetText("")
  -- Start at the recipes for your own skill.
  local mine, at = mySkill(p) or 0, 1
  if p ~= "Enchanting" then for i, r in ipairs(recipes()) do if r.skill <= mine then at = i end end end
  ui.open("craft", at)
end
-- Your skill now, at the bottom of a profession's page
function C.UpdateSkill()
  local c = W and W.craft
  if not c then return end
  local s, now_ = c.skill, prof and mySkill(prof)
  if not now_ or not c.skillAt then if s then s:Hide() end return end
  if not s then
    s = CreateFrame("Frame", nil, c); s:SetHeight(24); c.skill = s
    s.text = ui.write(s, "GameFontNormalSmall"); s.text:SetPoint("TOPLEFT", 0, -1)
    s.back = s:CreateTexture(nil, "BACKGROUND"); s.back:SetHeight(6); s.back:SetPoint("BOTTOMLEFT", 0, 2); s.back:SetPoint("BOTTOMRIGHT", 0, 2); FF.Fill(s.back, FF.look.track)
    s.done = s:CreateTexture(nil, "ARTWORK"); s.done:SetHeight(6); s.done:SetPoint("BOTTOMLEFT", 0, 2); FF.Fill(s.done, FF.look.bar)
  end
  local top, wide = cap[prof] or 300, 344 - c.skillAt
  s:ClearAllPoints(); s:SetPoint("BOTTOMLEFT", W.left, "BOTTOMLEFT", c.skillAt, 11); s:SetWidth(wide)
  s.text:SetText("Skill "..now_.." / "..top..(now_ >= 300 and "  |c"..GREEN.."Max|r" or now_ >= top and "  |c"..RED.."full|r" or ""))
  s.done:SetWidth(math.max(1, wide*math.min(1, now_/math.max(1, top)))); s:Show()
end
-- What you can make with a profession
function C.OpenCraft(p) C.OpenProf(p); filter, view = "known", nil; ui.open("craft", 1, nil, nil, true) end
-- From Home: straight to Craft. When I don't know any recipe of yours yet, that tab would be empty, so then to All.
function C.OpenMine(p)
  load()
  for _, r in ipairs(byProf[p] or {}) do if known(r) then return C.OpenCraft(p) end end
  C.OpenProf(p)
end
-- The cheapest way to 300. Without a crafting profession: the page with all of them.
function C.OpenPlan(p)
  if not p then prof = nil; return ui.open("craft") end
  C.OpenProf(p); filter, view = "plan", nil; ui.open("craft", 1, nil, nil, true)
end
function C.OpenRecipe(r)
  load()
  if hidden[r.spell] then -- normally only for the other side, but you came across it, so it joins the book
    hidden[r.spell], bySpell[r.spell] = nil, r
    table.insert(byProf[r.prof], r); table.sort(byProf[r.prof], bySkill)
  end
  prof, filter, word, from, teach = r.prof, "all", "", nil, nil; C.slot = nil
  build(); W.craft.box:SetText("")
  for i, o in ipairs((lineup())) do
    if o == r then view = r; return ui.open("craft", i) end
  end
end
-- The trainers of a profession, and for Fishing, Cooking and First Aid the books and quests
function C.OpenTrainers(p) C.OpenProf(p); if FF.trainers[p] then teach = true; ui.refresh() end end
-- Turning a page or picking a tab forgets the open recipe; the Recipes tab goes back to all professions.
function C.Leave(chapter) view, teach = nil, nil; if chapter == "craft" then prof = nil end end

local TYPE = {T="Trainer: ", V="Vendor: ", Q="", D="Drop: ", W="", w=""}
local PIC = {T="Interface\\Icons\\INV_Misc_Book_09", V="Interface\\Icons\\INV_Misc_Coin_01", Q="Interface\\Icons\\INV_Misc_Note_01",
  D="Interface\\Icons\\INV_Misc_Bone_HumanSkull_01", W="Interface\\Icons\\INV_Misc_Map_01", w="Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"}
local function myLetter()
  local mine = UnitFactionGroup and UnitFactionGroup("player")
  return mine == "Alliance" and "A" or mine == "Horde" and "H" or nil
end
-- Every trainer teaches certain ranks only: 1 = up to 75, 2 = 150, 3 = 225, 4 = 300, letters = specialists.
local ranks
local function rankOf(r)
  if not ranks then
    ranks = {}
    for k, list in pairs(FF.recipeRanks) do for id in list:gmatch("%d+") do ranks[tonumber(id)] = k end end
  end
  return ranks[r.spell] or (r.skill <= 75 and "1" or r.skill <= 150 and "2" or r.skill <= 225 and "3" or "4")
end
local RANK = {["1"]="Apprentice (up to 75)", ["2"]="Journeyman (75 to 150)", ["3"]="Expert (150 to 225)", ["4"]="Artisan (225 to 300)"}
-- What trainers really teach, seen by you or your guild. Only where it differs from the book:
-- db.trainers[name] = {map, x, y, side, spells={[spell]=true: teaches it, false: doesn't}}, db.trainerPool[who][name] = the same
local T = {}
C.Teach = T
local says, said -- [name] = the same, all put together / [spell] = {yes=, no=, who=the one who doesn't}
local function gatherSays()
  if says then return end
  says, said = {}, {}
  local function add(set)
    for name, t in pairs(set) do
      local s = says[name] or {spells={}}
      says[name] = s
      s.map, s.x, s.y, s.side = t.map, t.x, t.y, t.side
      for spell, yes in pairs(t.spells) do s.spells[spell] = yes end
    end
  end
  for _, p in pairs(db.trainerPool) do add(p) end
  add(db.trainers) -- what you saw yourself counts most
  for name, s in pairs(says) do
    for spell, yes in pairs(s.spells) do
      local d = said[spell] or {}
      said[spell] = d
      if yes then d.yes = true else d.no = true; d.who = d.who or name end
    end
  end
end
function T.Says(name, spell) gatherSays(); return says[name] and says[name].spells[spell] end
-- One trainer turned out not to have it, and nobody saw it at another one
local function doubt(r) gatherSays(); local d = said[r.spell]; return d and d.no and not d.yes and d.who or nil end
-- Trainers of your side who teach this recipe. seen: only those somebody saw teaching it
local function trainersFor(r, seen)
  local out, letter = {}, myLetter()
  gatherSays()
  if said[r.spell] and said[r.spell].yes then
    for name, s in pairs(says) do
      if s.spells[r.spell] and (s.side == "-" or not letter or s.side == letter) then
        out[#out+1] = {map=s.map, x=s.x, y=s.y, name=name, zone=ui.zoneOf(s.map) or "", spell=r.spell}
      end
    end
  end
  for _, t in ipairs(not seen and FF.trainers[r.prof] or {}) do
    local side = t[2]
    if t[3]:find(rankOf(r), 1, true) and (side == "-" or not letter or side == letter) and T.Says(t[1], r.spell) == nil then
      out[#out+1] = {map=t[5], x=t[6]/100, y=t[7]/100, name=t[1], zone=t[4], spell=r.spell}
    end
  end
  return out
end
-- Who gives a quest: "Quest: Wild Eyes, Silverpine Forest, from Quinn Yorick"
local function giver(p) for i = 2, #p do local who = p[i]:match("^from (.+)$"); if who then return who end end end
-- Is that enemy or vendor among the sources of this recipe?
function C.SourceHas(r, name)
  for n in r.src:gmatch("%d+") do if (FF.recipeSources[tonumber(n)] or ""):gsub("~", ","):sub(3):find(name, 1, true) == 1 then return true end end
  return false
end
-- Recipe scrolls that enemies dropped or vendors sell, as you or your guild found out: {[scroll]=true}
function C.FoundScrolls()
  local t = {}
  local function add(set) for id in pairs(set) do if type(id) == "number" and not t[id] and not FF.materials[id] and C.Teaches(id) then t[id] = true end end end
  add(db.skins or {}); add(db.shops or {})
  for _, p in pairs(db.skinPool or {}) do add(p) end
  return t
end
-- {name, kind = D or V, level, zone, at, side}
function C.FoundRecipe(r)
  local out = {}
  for _, id in ipairs(C.ScrollsOf(r.spell)) do
    if FF.Boxes.HasDrops(id) then for _, x in ipairs(FF.Boxes.Skinned(id)) do out[#out+1] = {name=x.name, kind="D", level=x.level, zone=x.zone, at=x.at} end end
    for _, v in ipairs(db.shops and db.shops[id] or {}) do
      local zone = ui.zoneOf(v.map)
      if zone then out[#out+1] = {name=v.name, kind="V", zone=zone, side=v.side, at={map=v.map, x=v.x, y=v.y, name=v.name, zone=zone}} end
    end
  end
  return out
end
local function learnLines(r)
  local letter = myLetter()
  local own, other = {}, {}
  local ask
  for n in r.src:gmatch("%d+") do
    local kind, side, t, at = source(n)
    if kind == "T" then ask = true end
    local p = parts(t)
    local who = kind == "Q" and giver(p) or (p[1]:gsub("%s*%(level.-%)", ""))
    local nearest
    if at then
      at.name, at.zone, at.spell = who, p[2] or "", r.spell
      if at.door then at.name, at.zone = "Entrance of "..at.zone, ui.zoneOf(at.map) or "" end
    elseif kind == "T" then
      at = FF.Nodes.Nearest(trainersFor(r))
      nearest = true
      if t:find("^Any") then local k = RANK[rankOf(r)]; t = r.prof..(k and ", "..k or " specialist") end
      local no = doubt(r)
      if no then t = t.." |c"..GREY.."("..no.." doesn't teach it, so maybe others don't either)|r" end
    end
    if not at and kind == "D" then -- no place in the book, but maybe you met it
      at = FF.Nodes.MobFound(who)
      if at then at.spell = r.spell end
    end
    local place = kind == "D" and (t:find("^Drops ") or t:find("^Lies ") or t:find("^Found "))
    local line = {(place and "" or TYPE[kind])..t:gsub("~", ","), PIC[kind], at, src=tonumber(n), trainer=nearest, who=nearest and at and at.name or not place and kind ~= "W" and who or nil}
    local zone = not at and (p[2] or t:match("^Drops in (.+)$"))
    if zone and FF.zones[zone] then line.zone = zone end -- no exact spot known, but the zone has a page
    if side ~= "-" and letter and side ~= letter then
      line[1] = line[1]..(side == "A" and " (Alliance only)" or " (Horde only)")
      other[#other+1] = line
    else own[#own+1] = line end
  end
  -- What you or your guild found that the book didn't have
  for _, x in ipairs(C.FoundRecipe(r)) do
    x.at.spell = r.spell
    own[#own+1] = {TYPE[x.kind]..x.name..(x.level and " (level "..x.level..")" or "")..", "..x.zone..(x.kind == "D" and ", found by you or your guild" or ""), PIC[x.kind], x.at, who=x.name}
  end
  if not ask then
    local at = FF.Nodes.Nearest(trainersFor(r, true))
    if at then table.insert(own, 1, {TYPE.T..at.name..", "..at.zone, PIC.T, at, trainer=true, who=at.name}) end
  end
  if #own == 0 then return other end
  -- Places in the other side's own zones come last.
  local near, far = {}, {}
  for _, l in ipairs(own) do
    local zone = l[3] and not l.trainer and not l[3].door and l[3].zone
    local set = zone and ui.theirZone(zone) and far or near
    set[#set+1] = l
  end
  for _, l in ipairs(far) do near[#near+1] = l end
  return near
end
C.LearnLines, C.Where, C.CanLearn = learnLines, where, canLearn
function places(r)
  local out = {}
  for _, l in ipairs(learnLines(r)) do if l[3] then out[#out+1] = l[3] end end
  return out
end

---------------------------------------------------------------- tracking recipes you want to learn
function C.Track(r, on)
  me.track[r.spell] = on and true or nil
  if me.goal and me.goal.spell == r.spell then me.goal = nil end
  FF.Nodes.Retarget(); ui.refresh()
end
-- Every place where a tracked recipe can be learned. Used by the arrow.
function C.Targets()
  if not next(me.track) then return {} end
  load()
  local out = {}
  for spell in pairs(me.track) do
    local r = bySpell[spell]
    for _, t in ipairs(r and places(r) or {}) do out[#out+1] = t end
  end
  return out
end
function C.RecipeName(spell) load() return bySpell[spell] and bySpell[spell].name end
function C.Spell(spell) load() return bySpell[spell] end
function C.SpellIcon(spell) load() return recipeIcon(bySpell[spell]) end
function C.OpenSpell(spell) load(); if bySpell[spell] then ui.showBook("craft"); C.OpenRecipe(bySpell[spell]) end end
-- Learned it? Then stop tracking it.
function C.CheckLearned()
  counts = {}
  load()
  for spell in pairs(me.track) do
    local r = bySpell[spell]
    if r and known(r) then
      me.track[spell] = nil
      if me.goal and me.goal.spell == spell then me.goal = nil end
      ui.say("You learned "..r.name..". Well done!")
      FF.Nodes.Retarget()
    end
  end
end

-- The quests before the one that gives a recipe, in order, the one with the recipe last. Nothing when there are none I know of.
-- {{id=, level=, name=, who=, at= place, done=}, ...}, and the first one you still have to do
local function questLine(r, src)
  local ids = src and FF.questLines[src]
  if not ids then return end
  local list, next_ = {}, nil
  for id in ids:gmatch("%d+") do
    id = tonumber(id)
    local level, _, place, who, name = FF.quests[id]:match("^(%d+);(.);([^;]*);([^;]*);(.*)$")
    local map, x, y = place:match("^(%d+):([%d.]+):([%d.]+)$")
    local q = {id=id, level=tonumber(level), name=name, who=who ~= "" and who or nil}
    if map then
      map = tonumber(map)
      q.at = {map=map, x=tonumber(x)/100, y=tonumber(y)/100, name=who ~= "" and who or name, zone=ui.zoneOf(map) or "", spell=r.spell}
    end
    if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
      local good, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
      q.done = good and not ui.secret(done) and done and true or false
    end
    list[#list+1] = q
  end
  -- Whatever comes before one you did is behind you too.
  local past
  for i = #list, 1, -1 do past = past or list[i].done; if past then list[i].done = true end end
  for _, q in ipairs(list) do if not q.done then next_ = q break end end
  return list, next_
end
-- How it stands with a quest that gives a recipe: "Not done yet", and what else to know: the level, the event, what comes first.
function C.QuestState(r, src)
  local id, level, again = (FF.questIds[src] or ""):match("^(%d+):(%d+)(r?)")
  if not id then return end
  id, level = tonumber(id), tonumber(level)
  local function ask(f) local good, v = pcall(f, id); return good and not ui.secret(v) and v or nil end
  local q = C_QuestLog
  if again == "" and q and q.IsQuestFlaggedCompleted and ask(q.IsQuestFlaggedCompleted) then return "|c"..GREEN.."You've done this quest|r", nil, true end
  local more = {}
  local event = FF.recipeSources[src]:match("during t?h?e? ?([%a' ]+)")
  if event then
    local on, last = FF.Live.Event(event)
    more[1] = "|c"..(on and GREEN or "ffa84300").."Only during "..(event == "Lunar Festival" and "the " or "")..event..(on and ", which is on now"..(last and " until "..last or "") or on == false and ", not now" or "").."|r"
  end
  if q and q.IsOnQuest and ask(q.IsOnQuest) then return "|c"..GREEN.."In your quest log"..(q.ReadyForTurnIn and ask(q.ReadyForTurnIn) and ", ready to hand in" or "").."|r", more[1] end
  local mine = UnitLevel and UnitLevel("player")
  if level > 1 and mine and not ui.secret(mine) and mine < level then more[#more+1] = "|c"..RED.."From level "..level.."|r" end
  local _, first = questLine(r, src)
  if first and first.id ~= id then more[#more+1] = "First: "..first.name end
  return again == "" and "Not done yet" or "Can be done more than once", #more > 0 and table.concat(more, ". ") or nil
end
local function goTo(r, at)
  if not at then return end
  me.track[r.spell] = true; me.goal = at
  FF.Nodes.Mark(at.map, at.x*100, at.y*100, at.name); FF.Nodes.Retarget()
end
local lineOpen -- which questline is unfolded: "spell:source"
local function showLine(r, list, next_)
  for i, q in ipairs(list) do
    local note = (q.who and "From "..q.who or "")..(q.at and (q.who and ", " or "In ")..q.at.zone or "")..(q.level > 0 and (q.who or q.at) and ", level "..q.level or q.level > 0 and "Level "..q.level or "")
    note = note..(q.done and "\n|c"..GREEN.."Done|r" or q == next_ and "\n|c"..RED.."Do this one next|r" or "")
    row(nil, i..". "..q.name..(i == #list and "  |c"..GREY.."gives the recipe|r" or ""), note ~= "" and note or nil,
      q.at and function() goTo(r, q.at); ui.refresh() end or nil, q.done and "Interface\\RaidFrame\\ReadyCheck-Ready" or PIC.Q, not q.done and q.who or nil)
  end
end

---------------------------------------------------------------- crafting from the book
-- The game only crafts while that profession is open. So the first click opens it, with the game's own window out of sight,
-- and from then on the buttons craft. Every craft starts with a click of yours.
local make = {n=1}
local function lineOf(p) for _, x in ipairs(PROFS) do if x[1] == p then return x[2] end end end
local function isOpen(p)
  local api = C_TradeSkillUI
  if not (api and api.CraftRecipe and api.GetBaseProfessionInfo) then return false end
  if call(api.IsTradeSkillLinked) or call(api.IsTradeSkillGuild) or call(api.IsNPCCrafting) or call(api.IsDataSourceChanging) then return false end
  local i = call(api.GetBaseProfessionInfo)
  return type(i) == "table" and i.professionID == lineOf(p)
end
-- The game's window: away while the book uses it, and back as it was when the profession closes.
local function putAway()
  local p = rawget(_G, "ProfessionsFrame")
  if not (p and make.quiet) then return end
  if not make.was then make.was = {alpha=p:GetAlpha(), at={p:GetPoint(1)}} end
  p:SetAlpha(0); p:ClearAllPoints(); p:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -100, -100)
end
local function putBack()
  local p, was = rawget(_G, "ProfessionsFrame"), make.was
  make.quiet, make.was = nil, nil
  if p and was then
    p:SetAlpha(was.alpha or 1)
    if was.at[1] then p:ClearAllPoints(); p:SetPoint(unpack(was.at)) end
  end
end
local function openProf(p)
  local api, own = C_TradeSkillUI, rawget(_G, "ProfessionsFrame")
  if not (api and api.OpenTradeSkill and lineOf(p)) then return end
  -- When you have the game's window open yourself, it stays.
  if not (own and own:IsShown() and not make.quiet) then make.quiet, make.asked = true, GetTime() end
  putAway()
  if call(api.OpenTradeSkill, lineOf(p)) == false then putBack(); ui.say("The game didn't open "..p..". Try its own button once.") end
end
function C.CloseMake() -- the book closes
  if C.QueueOn() then return end -- the crafting list still needs it
  if make.quiet and C_TradeSkillUI and C_TradeSkillUI.CloseTradeSkill then call(C_TradeSkillUI.CloseTradeSkill) end
end
local function canCraft(r)
  local n = call(C_TradeSkillUI.GetCraftableCount, r.spell)
  return ok(n) and type(n) == "number" and n or C.CanMake(r, true)
end
function C.HideMake() if W and W.make then for _, b in pairs(W.make) do b:Hide() end end end
function C.CanShowMake(r) return known(r) and mySkill(r.prof) and lineOf(r.prof) and C_TradeSkillUI and C_TradeSkillUI.CraftRecipe and C_TradeSkillUI.OpenTradeSkill and true or false end
function C.ShowMake(r)
  C.HideMake()
  if not C.CanShowMake(r) then return end
  local m = W.make
  if not isOpen(r.prof) then m.open:SetText("Open "..r.prof.." to craft"); m.open:Show() return end
  local _, wait = FF.Extras.CoolLeft(r.spell, true)
  local can = wait and 0 or canCraft(r)
  if FF.Extras.OneOnly(r) then can = math.min(can, 1) end
  if make.r ~= r then make.r, make.n = r, 1 end
  make.n = math.max(1, math.min(make.n, math.max(1, can)))
  local many = r.item ~= nil -- an enchantment goes on one thing at a time
  m.num:SetText(make.n)
  local each = C.TimeFor(r); m.go:SetText(wait and "On cooldown" or many and "Create" or "Enchant"); m.time:SetText(wait and "Ready in "..wait or each and can > 0 and "Takes "..C.TimeText(each*(many and make.n or 1)) or ""); m.time:Show(); m.go:SetEnabled(can > 0); m.go:Show()
  if many then
    m.all:SetText("All "..can); m.all:SetEnabled(can > 0)
    m.minus:SetEnabled(make.n > 1); m.plus:SetEnabled(make.n < can)
    for _, k in ipairs({"minus", "num", "plus", "all"}) do m[k]:Show() end
  end
end
local function craft(n)
  local r = view
  if not r or not isOpen(r.prof) then return end
  if n < 1 then return end
  C.CastStart(r.spell, r.item and n or 1)
  pcall(C_TradeSkillUI.CraftRecipe, r.spell, r.item and n or 1, {})
end
-- How far your craft is: a bar at the top of the book, on every page, and one in the box of the crafting list.
do
  local run -- run = {spell=, left= how many of this press are still to come}
  function C.CastStart(spell, n) run = {spell=spell, left=n} end
  function C.CastMade(spell)
    if not run or run.spell ~= spell then return end
    run.left = run.left - 1
    if run.left < 1 then run = nil end
  end
  function C.CastStopped() run = nil end
  -- What you're crafting right now: name, picture, from and to in seconds, how many are left with this one
  function C.Casting()
    if not UnitCastingInfo then return end
    local good, name, shown, pic, from, to, trade, _, _, spell = pcall(UnitCastingInfo, "player")
    if not (good and ok(name) and ok(from) and ok(to)) or type(from) ~= "number" or type(to) ~= "number" or to <= from then return end
    spell = ok(spell) and spell or nil
    load()
    local r = spell and bySpell[spell]
    if not r and not (ok(trade) and trade == true) then return end -- a spell, your hearthstone and so on
    return r and r.name or ok(shown) and shown or name, ok(pic) and pic or nil, from/1000, to/1000, run and (not spell or run.spell == spell) and run.left or 1, r
  end
  -- The game's own colours for the chance of a skill point: this bar is dark in both looks
  local LIGHT = {orange="ffff8040", yellow="ffffff00", green="ff40e040", grey="ffa0a0a0"}
  local function bar(parent, w, h)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(w, h)
    FF.Panel(b, FF.look.box, FF.look.boxEdge)
    b.full = w - 2
    b.done = b:CreateTexture(nil, "ARTWORK"); b.done:SetPoint("TOPLEFT", 1, -1); b.done:SetPoint("BOTTOMLEFT", 1, 1); b.done:SetWidth(1); FF.Fill(b.done, FF.look.bar, 0.65)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.name:SetPoint("LEFT", 8, 0); b.name:SetWidth(w - 62); b.name:SetJustifyH("LEFT"); b.name:SetWordWrap(false)
    b.time = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); b.time:SetPoint("RIGHT", -8, 0); b.time:SetWidth(52); b.time:SetJustifyH("RIGHT")
    b:Hide()
    return b
  end
  -- place: bar at the top of the book. A frame of its own watches, because a hidden bar can't.
  function C.CastBar(parent, w, h, ...)
    local b, watch, wait, now = bar(parent, w, h), CreateFrame("Frame", nil, parent), 1, nil
    b:SetPoint(...); b.watch = watch
    watch:SetScript("OnUpdate", function(_, dt)
      wait = wait + dt
      if wait > 0.1 then
        wait = 0
        local name, pic, from, to, left, r = C.Casting()
        now = name and {from=from, to=to} or nil
        -- All that is left of this press: the rest of this one and the others. The small bar has no room for it.
        local c = r and select(2, chanceText(r, mySkill(r.prof))) -- looked up every time: it changes while you make a lot of them
        local all = name and left > 1 and w > 300 and ", "..C.TimeText(math.max(1, to - GetTime() + (left - 1)*(to - from))) or ""
        if name then b.name:SetText((pic and "|T"..pic..":14:14|t " or "")..(c and "|c"..LIGHT[c]..name.."|r" or name)..(left > 1 and "  "..left.." to go"..all or "")) end
        if b:IsShown() ~= (now ~= nil) then b:SetShown(now ~= nil) end
      end
      if now then
        local t = GetTime()
        b.done:SetWidth(math.max(1, b.full*math.max(0, math.min(1, (t - now.from)/(now.to - now.from)))))
        b.time:SetText(("%.1f s"):format(math.max(0, now.to - t)))
      end
    end)
    return b
  end
end
function C.BuildMake()
  local m = {}
  local book = ui.window()
  book.cast = C.CastBar(book, 380, 20, "TOP", book, "TOP", 0, -10); book.cast:SetFrameLevel(W.right:GetFrameLevel() + 60)
  -- A row of its own above the other buttons: how many, all of them, and one big button to do it.
  local function b(key, label, w, x, f) m[key] = FF.Button(W.right, label, w, 28); m[key]:SetPoint("BOTTOMLEFT", x, 42); m[key]:SetScript("OnClick", f) end
  b("open", "", 334, 14, function() if view then openProf(view.prof) end end)
  b("minus", "-", 28, 14, function() make.n = make.n - 1; C.ShowMake(view) end)
  b("plus", "+", 28, 76, function() make.n = make.n + 1; C.ShowMake(view) end)
  b("all", "", 66, 110, function() craft(FF.Extras.OneOnly(view) and 1 or canCraft(view)) end)
  b("go", "", 166, 182, function() craft(make.n) end)
  m.open:Main(); m.go:Main()
  m.num = ui.write(W.right, "GameFontNormal", 32); m.num:SetPoint("BOTTOMLEFT", 43, 50); m.num:SetJustifyH("CENTER")
  m.time = ui.write(W.right, "GameFontNormalSmall", 166, ui.FADED); m.time:SetPoint("BOTTOMLEFT", 182, 18); m.time:SetJustifyH("CENTER") -- under the big button, beside "Add to my list"
  W.make = m
end
-- A profession opened, closed, or your bags changed
function C.MakeEvent(e)
  if e == "TRADE_SKILL_CLOSE" then putBack()
  elseif e == "TRADE_SKILL_SHOW" then
    if make.quiet and make.asked and GetTime() - make.asked < 5 then
      make.asked = nil
      putAway(); C_Timer.After(0, putAway); C_Timer.After(0.1, putAway)
    elseif make.quiet then putBack() end -- you opened it yourself
  end
end
function C.MakeState() return make end
local function showRecipe(r)
  W.icon:SetTexture(recipeIcon(r)); W.icon:Show(); W.icon.recipe = r
  W.title:SetText(r.name)
  local mine = mySkill(r.prof)
  local t = r.prof
  if r.skill > 0 then t = t.." |c"..(not mine and GREY or mine >= r.skill and GREEN or RED)..r.skill.."|r" end
  local k = known(r)
  local special, you = C.Specialist(r)
  if special then t = t.."\n|c"..(you and GREEN or RED).."Only for "..special.."|r" end
  local chance, c = chanceText(r, mine)
  if chance then t = t.."\n|c"..CHANCE[c][1]..chance.."|r" end
  if k then t = t.."\n|c"..GREEN.."You know this recipe|r"
  elseif mine and not me.scanned[r.prof] and not GATHER[r.prof] then t = t.."\nOpen your "..r.prof.." window once, so the book knows which recipes you have."
  elseif mine then t = t.."\n|c"..RED.."You don't know this one yet|r" end
  local alt = not k and FF.Extras.Makers(r)
  if alt then t = t.."\n|c"..GREEN..alt.." can make this|r" end
  local can, all = C.CanMake(r, true), C.CanMake(r)
  if can > 0 then t = t.."\n|c"..GREEN.."You have the materials for "..can.."|r" end
  local _, wait = FF.Extras.CoolLeft(r.spell)
  if k and wait then t = t.."\n|c"..RED.."On cooldown, ready in "..wait.."|r" end
  if all > can then t = t.."\n"..(can > 0 and "With what's in your bank for "..all or "You have the materials for "..all..", but part is in your bank") end
  local each = C.TimeFor(r)
  if each then t = t.."\nTakes "..C.TimeText(each)..(can > 1 and " each, "..C.TimeText(each*can).." for all "..can or "") end
  W.info:SetText(t)
  if not W.what then W.what = ui.write(W.scroll.child, "GameFontNormalSmall", 300) end
  W.what.on = true
  local about = describe(r.item, r.spell)
  if about then
    heading("What it does")
    W.what:SetText(about); W.what:ClearAllPoints(); W.what:SetPoint("TOPLEFT", 6, -y); W.what:Show()
    y = y + W.what:GetStringHeight() + 8
  end
  if not k then
    heading("Where to learn it")
    local L = learnLines(r)
    if #L == 0 then L[1] = {"No source known yet"} end
    for _, s in ipairs(L) do
      local at = s[3]
      local note = at and (s.trainer and "Nearest I know: "..at.name..", "..at.zone..". Click to track it on screen."
        or "Click to track "..(at.door and "the entrance" or "it").." on screen and mark it on your map") or s.zone and "Click to open this zone" or nil
      if at and not at.door and FF.Nodes.MobSpots(at.name, at.map) then note = "Click to see all its places on your map and track it on screen" end
      local quests, next_ = questLine(r, s.src)
      local state, extra
      if s.src then state, extra = C.QuestState(r, s.src) end
      if state then note = state..(extra and ". "..extra or "")..(at and "\n"..note or "") end
      local key = quests and r.spell..":"..s.src
      if quests then
        local n = #quests - 1
        row(nil, s[1], (state and state..". " or "")..("|c%s%d %s before it.|r %s"):format(GREY, n, n == 1 and "quest comes" or "quests come",
          lineOpen == key and "Click to fold it up" or "Click to see the whole line and track the next one"), function()
          if lineOpen == key then lineOpen = nil else lineOpen = key; goTo(r, next_ and next_.at or at) end
          ui.refresh()
        end, s[2], s.who)
        if lineOpen == key then showLine(r, quests, next_) end
      else row(nil, s[1], note, at and function() me.track[r.spell] = true; me.goal = at; FF.Nodes.Mark(at.map, at.x*100, at.y*100, at.name) FF.Nodes.Retarget() ui.refresh() end
        or s.zone and function() ui.openZonePage(s.zone) end or nil, s[2], s.who) end
    end
    for _, id in ipairs(C.Scrolls(r)) do
      local price = FF.Profit.PriceText(id)
      if price then row(id, "Auction house: "..price, "The scroll that teaches it") end
    end
  end
  local guild = FF.Guild.Makers(r)
  local yours = known(r) -- you count too
  if #guild > 0 then
    heading("Who in your guild can make it")
    if yours then row(nil, "You", nil, nil, FF.Guild.Icon(FF.Guild.Me())) end
    for i, m in ipairs(guild) do
      if i <= 5 then row(nil, m.who, FF.Guild.Where(m), function() FF.Guild.Open(m.who) end, FF.Guild.Icon(m.who)) end
    end
    if #guild > 5 then row(nil, "And "..(#guild - 5).." more", "Search for it on the Guild page to see them all.") end
  else
    local none, why = FF.Guild.Nobody(r)
    if none then
      heading("Who in your guild can make it")
      if yours then row(nil, "You", "Nobody else that I know of. "..(why or ""), nil, FF.Guild.Icon(FF.Guild.Me()))
      else row(nil, none, why, nil, "Interface\\Icons\\INV_Misc_GroupLooking") end
    end
  end
  heading("What you need: |c"..GREY.."click one to see where to get it|r")
  local m = materials(r)
  for _, x in ipairs(m) do matRow(x[1], x[2], count(x[1])) end
  if #m == 0 then row(nil, GATHER[r.prof] and "I don't know what this needs yet" or "Open your "..r.prof.." window once and the materials appear here.") end
  local top, note = FF.Profit.Sum(r)
  if top then heading("Cost and profit"); row(nil, top, note, nil, "Interface\\Icons\\INV_Misc_Coin_01") end
  ui.fit(y, math.max(76, 37 + W.title:GetStringHeight() + W.info:GetStringHeight()), C.CanShowMake(r) and 36 or 0)
  W.add:SetText(me.list[r.spell] and "Remove from my list" or "Add to my list"); W.add:Show(); C.ShowMake(r)
  if not k and #places(r) > 0 then
    W.track:SetText(me.track[r.spell] and "Stop tracking" or "Track recipe"); W.track:Choose(me.track[r.spell] or false); W.track:Show()
  end
end

-- how: nothing = the Recipes page, "list" = My list, "add" = looking for something to put on it
local function putLine(b, r, how, note)
  local head = r.head
  b.recipe = not head and r or nil
  b.adds = how == "add" and not head
  b.head:SetText(head or ""); b.icon:SetShown(not head); b.frame:SetShown(not head)
  local name = head and "" or how and r.name or C.LineName(r)
  b.name:SetText(note and not head and name.."  |c"..GREY..note.."|r" or name); b.name:SetWidth(how and 188 or 196)
  local gives = not head and not how and C.Gives(r) or nil
  b.gives:SetText(gives or ""); b.name:ClearAllPoints(); b.name:SetPoint("LEFT", 34, gives and 6 or 0)
  b:EnableMouse(not head)
  local n = not head and how and amount(r)
  if b.num.r and b.num.r ~= r then b.num.r = nil; b.num:ClearFocus() end -- the line you were typing on has moved on
  b.num:SetShown(n and true or false); b.minus:SetShown(n and true or false); b.plus:SetShown(n or b.adds or false)
  if n and not b.num.r then b.num:SetText(n) end
  b.stop:SetShown(how == "list" and not head and not n)
  b.right:SetText(""); b.tick:SetShown(not head and not how and known(r) or false); b.sel:SetShown(not head and r == view and not (teach and not how))
  if head then return end
  b.icon:SetTexture(recipeIcon(r))
  if not how then
    local mine = mySkill(r.prof)
    local c = mine and mine >= r.skill and known(r) and (C.Full(r.prof) and "grey" or C.Colour(r, mine)) -- yours: how likely it is to raise your skill
    b.right:SetText("|c"..(c and CHANCE[c] and CHANCE[c][1] or not mine and GREY or mine >= r.skill and GREEN or RED)..(r.skill > 0 and r.skill or "?").."|r")
    -- In Craft the number is how many you can make now, and the name has the colour.
    if TABOF[filter] == "craft" then
      local can, all = C.CanMake(r, true), C.CanMake(r)
      b.right:SetText(can > 0 and can or all > 0 and "|c"..GREY..all.."|r" or ""); b.tick:Hide()
      if c and CHANCE[c] and not C.Full(r.prof) then b.name:SetText("|c"..CHANCE[c][1]..name.."|r") end
    end
  end
end

local HINT = {["Annora, inside Uldaman"]="The pin is the back entrance of the dungeon. She only appears once you kill all the scorpids there."}
-- Three professions go past 150 with a book and past 225 with a quest, not with a trainer.
-- {skill you need, up to, side, what, who, map, x, y, more, the book}
local STEPS = {
  Fishing={
    {125, 225, "-", "Book: Expert Fishing - The Bass and You", "Old Man Heming", 1434, 27.4, 77.1, "Level 20, about 1 gold. In the fishing shop in Booty Bay.", 16083},
    {225, 300, "-", "Quest: Nat Pagle, Angler Extreme", "Nat Pagle", 1445, 58.6, 60.0, "Level 35. He asks for four special fish from four zones."}},
  Cooking={
    {125, 225, "A", "Book: Expert Cookbook", "Shandrina", 1440, 49.5, 67.1, "At Mystral Lake.", 16072},
    {125, 225, "H", "Book: Expert Cookbook", "Wulan", 1443, 26.2, 69.7, "In Shadowprey Village.", 16072},
    {225, 300, "-", "Quest: Clamlette Surprise", "Dirge Quikcleave", 1446, 52.6, 28.1, "Level 35. Bring 12 Giant Eggs, 10 Zesty Clam Meat and 20 Alterac Swiss."}},
  ["First Aid"]={
    {125, 225, "A", "Book: Expert First Aid - Under Wraps", "Deneb Walker", 1417, 27.0, 58.8, "About 1 gold. In Stromgarde Keep.", 16084},
    {125, 225, "H", "Book: Expert First Aid - Under Wraps", "Balai Lok'Wein", 1445, 36.4, 30.4, "About 1 gold. In Brackenwall Village.", 16084},
    {225, 300, "A", "Quest: Triage", "Doctor Gustaf VanHowzen", 1445, 67.7, 48.9, "Level 35. On Theramore Isle."},
    {225, 300, "H", "Quest: Triage", "Doctor Gregory Victor", 1417, 73.4, 36.8, "Level 35. In Hammerfall."}},
}
-- All trainers of the open profession on your side, the nearest first. Those who teach what fits your skill come first.
function showTrainers()
  local mine, letter = mySkill(prof), myLetter()
  local want = tostring(not mine and 1 or mine <= 75 and 1 or mine <= 150 and 2 or mine <= 225 and 3 or 4)
  for _, p in ipairs(PROFS) do if p[1] == prof then W.icon:SetTexture(p[3]) end end
  W.icon:Show(); W.title:SetText(prof.." trainers")
  W.info:SetText((mine and "|c"..GREEN.."Your skill: "..mine.."|r" or "You haven't learned this").."\nClick one to see it on the map")
  -- The next rank can be learned a little before you need it: at 50, 125 and 200.
  local soon = mine and tostring(mine < 50 and 1 or mine < 125 and 2 or mine < 200 and 3 or 4) or "1"
  local fit, rest = {}, {}
  for _, t in ipairs(FF.trainers[prof]) do
    if t[2] == "-" or not letter or t[2] == letter then
      local at = {map=t[5], x=t[6]/100, y=t[7]/100, name=t[1], zone=t[4]}
      local top = 0
      for d in t[3]:gmatch("%d") do top = math.max(top, tonumber(d)) end
      local set = (t[3]:find(want, 1, true) or t[3]:find(soon, 1, true)) and fit or rest
      set[#set+1] = {at=at, top=top, far=FF.Nodes.Distance(at) or math.huge}
    end
  end
  local steps = STEPS[prof]
  local function showSteps()
    heading("Past 150 and 225: no trainer")
    for _, s in ipairs(steps) do
      if s[3] == "-" or not letter or s[3] == letter then
        local at = {map=s[6], x=s[7]/100, y=s[8]/100, name=s[5], zone=ui.zoneOf(s[6]) or ""}
        local done = mine and (mine > s[1] and mine > s[2] - 75 or (cap[prof] or 0) >= s[2])
        local now = not done and mine and mine >= s[1]
        local price = s[10] and FF.Profit.PriceText(s[10])
        local ah = s[10] and FF.Profit.Ready() and "\n|c"..INK.."Auction house: "..(price and price:gsub(" each", "", 1) or "not seen there yet").."|r" or ""
        row(s[10], s[4], ("Up to %d, needs skill %d. %s, %s. %s%s%s"):format(s[2], s[1], s[5], at.zone, s[9], ah,
          done and "\n|c"..GREEN.."Done|r" or now and "\n|c"..RED.."Do this one now|r" or ""),
          function() me.goal = at; FF.Nodes.Mark(at.map, at.x*100, at.y*100, at.name); FF.Nodes.Retarget() end,
          done and "Interface\\RaidFrame\\ReadyCheck-Ready" or s[4]:find("^Book") and PIC.T or PIC.Q, not done and s[5] or nil)
      end
    end
  end
  local function show(set)
    table.sort(set, function(a, b)
      if a.far ~= b.far then return a.far < b.far end
      if a.at.zone ~= b.at.zone then return a.at.zone < b.at.zone end
      return a.at.name < b.at.name
    end)
    for i, x in ipairs(set) do
      local at = x.at
      row(nil, at.name, at.zone..(x.top == 0 and ", for specialists" or steps and ", teaches up to "..math.min(150, x.top*75)..(x.top > 2 and ", and later recipes" or "") or ", teaches up to "..x.top*75)
        ..(x.far < math.huge and "\n"..(i == 1 and set == fit and "|c"..GREEN.."Nearest to you: |r" or "")..FF.Far(x.far, 10).." away" or "")
        ..(HINT[at.name] and "\n"..HINT[at.name] or ""),
        function() me.goal = at; FF.Nodes.Mark(at.map, at.x*100, at.y*100, at.name); FF.Nodes.Retarget() end, PIC.T, at.name:match("^[^,]+"))
    end
  end
  if steps and mine and mine >= 100 then showSteps() end
  if steps and #fit == 0 then for i, x in ipairs(rest) do fit[i] = x end; rest = {} end
  heading(steps and mine and mine >= 125 and "Trainers" or mine and "For your skill" or "Where to start")
  if #fit > 0 then show(fit) else row(nil, "No trainer I know teaches this rank", "It may come from a book or a quest.") end
  if #rest > 0 then heading("Other trainers"); show(rest) end
  if steps and not (mine and mine >= 100) then showSteps() end
  ui.fit(y, math.max(76, 37 + W.title:GetStringHeight() + W.info:GetStringHeight()))
end

function C.ShowRecipes()
  build()
  if not prof then
    W.craft:Hide()
    W.heading:SetText("Recipes")
    -- Yours first, then what you haven't learned. In both: main professions, the ones everybody can have, and Poisons.
    local mineFirst, later = {}, {Cooking=2, ["First Aid"]=2, Fishing=2, Poisons=3}
    for _, p in ipairs(PROFS) do mineFirst[#mineFirst+1] = {p=p, s=mySkill(p[1]), k=later[p[1]] or 1} end
    table.sort(mineFirst, function(a, b)
      if (a.s ~= nil) ~= (b.s ~= nil) then return a.s ~= nil end
      if a.k ~= b.k then return a.k < b.k end
      return a.p[1] < b.p[1]
    end)
    for i, x in ipairs(mineFirst) do
      local b = profCell(i)
      b.prof = x.p[1]; b.icon:SetTexture(x.p[3]); b.name:SetText(x.p[1])
      b.info:SetText(x.s and "|c"..GREEN.."Your skill: "..x.s.."|r" or "Not learned"); b:Show()
    end
    W.title:SetText(""); W.empty:SetText("Pick a profession to see its recipes, what they need and where to learn them.\n\nAdd recipes to your list, and the book works out everything you still have to gather or buy.\n\nTip: open each of your profession windows once. The book then ticks off the recipes you already know.")
    return
  end
  W.craft:Show()
  W.heading:SetText(prof)
  -- Craft is only there for a profession you have and something you can make with it. Fishing has a few such recipes too.
  local crafts = false
  if mySkill(prof) then
    crafts = not me.scanned[prof] and not GATHER[prof] -- the book hasn't seen your recipes yet: Craft says how to fix that
    if not crafts then for _, r in ipairs(byProf[prof]) do if known(r) then crafts = true break end end end
  end
  local plan = FF.Plan.For(prof)
  if filter == "plan" and not plan then filter = "known" end
  if filter == "plan" then crafts = true elseif not crafts and TABOF[filter] == "craft" then filter = "all" end
  local full = C.Full(prof)
  if full == 300 and (filter == "up" or filter == "plan") then filter = "known" end -- nothing left to raise: Craft is one list
  W.craft.f.craft:SetShown(crafts)
  for k, b in pairs(W.craft.f) do b:Choose(k == TABOF[filter]) end
  for k, b in pairs(W.craft.sub) do b:SetShown(TABOF[k] == TABOF[filter] and not (full == 300 and TABOF[k] == "craft") and (k ~= "plan" or plan or false)); b:Choose(k == filter) end
  W.craft.box:SetShown(filter ~= "plan")
  local flat = filter == "all" or full == 300 and TABOF[filter] == "craft" -- no second line of tabs
  local slots = C.SlotBar(W.craft, prof == "Enchanting" and filter ~= "plan" and (flat and 72 or TABOF[filter] == "missing" and 123 or 98) or nil)
  local barAt = FF.trainers[prof] and 100 or 14 -- not "from": that is the source you picked, a few lines down
  W.craft.skillAt = FF.Live.AbilityBar(W.left, barAt, 125, {[lineOf(prof) or 0]=true}, true) or barAt
  C.UpdateSkill()
  if filter == "plan" and not teach then
    for _, b in pairs(W.craft.from) do b:Hide() end
    W.craft.teach:SetShown(FF.trainers[prof] ~= nil); W.craft.teach:Choose(false)
    return FF.Plan.Show(prof)
  end
  local list, grouped = lineup()
  for k, b in pairs(W.craft.from) do b:SetShown(grouped); b:Choose(k == from) end
  if not view then for _, r in ipairs(list) do if not r.head then view = r break end end end
  recipeList = recipeList or FF.List(W.left, 30, 1, line)
  recipeList:Set(#list, (grouped and 126 or flat and 74 or 100) + slots, BOTTOM, function(b, i) putLine(b, list[i]) end, FF.Start())
  local some = FF.trainers[prof] ~= nil
  W.craft.teach:SetShown(some); W.craft.teach:Choose(teach and some or false)
  if teach and some then showTrainers()
  elseif view then showRecipe(view)
  elseif filter ~= "all" and not me.scanned[prof] and not GATHER[prof] then W.empty:SetText("Open your "..prof.." window once, so the book knows which recipes you have.")
  elseif filter == "up" and full then W.empty:SetText("You're at "..full.." of "..full..", so nothing gives a skill point now.\n\nLearn the next rank first. Trainers, at the bottom left, shows who teaches it.")
  elseif filter == "up" then W.empty:SetText("Nothing you know gives a skill point any more. Missing, Learn now shows what you can learn next.")
  else W.empty:SetText("No recipes here. Try another tab.") end
end

---------------------------------------------------------------- chapter: my list
-- Everything that can go on the list: things to make, and every material the book knows.
-- A bar or a bolt goes in as an item, so the ones you already have count.
local addable
local KINDNAME = {herb="herb", ore="ore", skin="leather", fish="fish", cloth="cloth", ench="enchanting"}
local function toAdd(q)
  load()
  if not addable then
    addable = {}
    local seen = {}
    local function item(id, note)
      if seen[id] then return end
      seen[id] = true
      local m = makers[id]
      if m and basic(id) ~= m then return end -- the recipe is in the list already
      local r = itemLine(id)
      addable[#addable+1] = {r=r, name=r.name:lower(), note=m and m.prof or note}
    end
    for _, r in ipairs(C.Kit.all()) do
      if not (r.item and basic(r.item) == r) then addable[#addable+1] = {r=r, name=r.name:lower(), note=r.prof..(r.skill > 0 and " "..r.skill or "")} end
    end
    for _, r in ipairs(FF.resources) do if r.item then item(r.item, KINDNAME[r.kind]) end end
    for id in pairs(FF.materials) do item(id, "material") end
  end
  local out = {}
  for _, x in ipairs(addable) do
    local at = x.name:find(q, 1, true)
    -- names that begin with it first, then names with a word that begins with it
    if at then x.at = at == 1 and 1 or x.name:find(" "..q, 1, true) and 2 or 3; out[#out+1] = x end
  end
  table.sort(out, function(a, b)
    if a.at ~= b.at then return a.at < b.at end
    if a.name ~= b.name then return a.name < b.name end
    return (a.r.spell or 0) < (b.r.spell or 0)
  end)
  return out
end
function C.Adding(on)
  C.adding = on and "" or nil
  W.finder:SetText("")
  W.finder:SetShown(on)
  FF.at = "top"; ui.refresh()
  if on then W.finder:SetFocus() end
end
function C.StopAdding()
  W.more:Hide()
  if W.finder:IsShown() then C.adding = nil; W.finder:SetText(""); W.finder:Hide() end
end
function C.ShowList()
  build()
  local all, q = tracked(), C.adding
  W.heading:SetText(q and "Add an item" or "My list")
  W.more:SetText(q and "Done" or "Add an item"); W.more:Choose(q ~= nil); W.more:Show()
  myList = myList or FF.List(W.left, 30, 1, line)
  if q and q ~= "" then
    local found = toAdd(q)
    if #found == 0 then found[1] = {r={head="Nothing found. Try a shorter word."}} end
    myList:Set(#found, 76, BOTTOM, function(b, i) putLine(b, found[i].r, "add", found[i].note) end, FF.Start())
  else
    myList:Set(#all, q and 76 or 48, BOTTOM, function(b, i) putLine(b, all[i], "list") end, FF.Start())
  end
  if #all == 0 then
    W.empty:SetText(q and "Type part of a name on the left and click what you need. This page then shows everything you still have to get, and where."
      or "Your list is empty.\n\nClick \"Add an item\" and look up what you need: something to make, or a material like Dreamfoil. On the Recipes page, \"Add to my list\" does the same.\n\nThis page then shows everything you still need and where to get it.\n\nWant a recipe you don't have yet? Click \"Track recipe\" on its page and an arrow takes you there.")
    return
  end
  local need, ready = needs(), 0
  for _, x in ipairs(need) do if x.have >= x.need then ready = ready + 1 end end
  W.icon:SetTexture(ui.listIcon); W.icon:Show()
  local crafts = C.Listed()
  W.title:SetText(crafts and "What you need" or "Recipes to learn")
  W.info:SetText(crafts and ("%d of %d materials ready. Counts your bags and bank.\nClick a material to see where to get it."):format(ready, #need) or "The arrow on your screen points to the nearest one.")
  local best = C.BestZones()[1]
  if best then row(nil, "Best zone: "..best.zone, "For "..table.concat(best.names, ", "), function() ui.openZonePage(best.zone) end, "Interface\\Icons\\INV_Misc_Map_01") end
  local long, times, gap = C.QueueTime()
  if long > 0 then row(nil, "Crafting time: about "..C.TimeText(long), times..(times == 1 and " craft" or " crafts")..", bolts and other parts included"..(gap and ". For a few I don't know the time" or ""), nil, "Interface\\Icons\\INV_Misc_PocketWatch_01") end
  for _, x in ipairs(need) do matRow(x.id, x.need, x.have) end
  if next(me.track) then
    if crafts then heading("Recipes to learn") end
    for _, r in ipairs(all) do
      if r.spell and me.track[r.spell] then
        local at = FF.Nodes.Nearest(places(r))
        row(nil, r.name, at and at.name..", "..at.zone..". Click to track it on screen." or "No exact place known", at and function() me.goal = at; FF.Nodes.Retarget() end, recipeIcon(r))
      end
    end
  end
  for _, r in ipairs(all) do
    if r.spell and me.list[r.spell] and #materials(r) == 0 then row(nil, r.name..": open your "..r.prof.." window once to load its materials.") end
  end
  ui.fit(y, 76)
  if crafts then W.show:SetText(db.showList and "Hide from screen" or "Show on screen"); W.show:Show() end
  local can = false
  for _, r in ipairs(all) do if r.spell and me.list[r.spell] and r.item and known(r) then can = true end end
  if can then W.queue:SetText(C.QueueOn() and "Close the crafting list" or "Craft this list"); W.queue:Show() end
end

---------------------------------------------------------------- recipes per zone
local people -- zone -> list of {name, kind, at, side, note, recipes}
local LABEL = {V="Vendor", T="Trainer", D="Enemy", w="World drop", Q="Quest", W="World drop"}
local function indexZones()
  load()
  people = {}
  local byKey = {}
  -- note: about the person, own: about this recipe there, such as what else it costs
  local function put(zone, name, kind, side, at, note, r, own, src)
    local key = zone.."|"..name
    local g = byKey[key]
    if not g then
      g = {name=name, kind=kind, side=side, at=at, note=note, src=src, recipes={}, own={}}
      byKey[key] = g
      people[zone] = people[zone] or {}
      table.insert(people[zone], g)
    end
    if not g[r] then g[r] = true; g.recipes[#g.recipes+1] = r; g.own[r] = own end
  end
  for p, list in pairs(byProf) do
    for _, r in ipairs(list) do
      for n in r.src:gmatch("%d+") do
        local kind, side, t, at = source(n)
        if kind == "T" and not at then
          for _, x in ipairs(FF.trainers[p] or {}) do
            if x[3]:find(rankOf(r), 1, true) and T.Says(x[1], r.spell) ~= false then
              put(x[4], x[1], "T", (x[2] == "A" or x[2] == "H") and x[2] or "-", {map=x[5], x=x[6]/100, y=x[7]/100, name=x[1], zone=x[4]}, p.." trainer", r)
            end
          end
        elseif not (at and at.door) then
          local w, zone = parts(t), nil
          for i = 2, #w do if FF.zones[w[i]] then zone = w[i] break end end
          local name = w[1]
          if not zone then zone = t:match("^Drops in (.+)$"); name = "Enemies in this zone" end
          if zone and FF.zones[zone] then
            local who = kind == "Q" and giver(w)
            if at then at.name, at.zone = who or name:gsub("^Quest: ", ""):gsub("%s*%(level.-%)", ""), zone end
            put(zone, name, kind, side, at, who and "From "..who or nil, r, kind == "V" and #w > 2 and table.concat(w, ", ", 3) or nil, kind == "Q" and tonumber(n) or nil)
          end
        end
      end
    end
  end
  for id in pairs(C.FoundScrolls()) do
    local r = C.Teaches(id)
    for _, x in ipairs(type(r) == "table" and C.FoundRecipe(r) or {}) do if FF.zones[x.zone] then put(x.zone, x.name, x.kind, x.side or "-", x.at, nil, r) end end
  end
  gatherSays()
  for name, t in pairs(says) do
    local zone = ui.zoneOf(t.map)
    for spell, yes in pairs(t.spells) do
      local r = bySpell[spell]
      if yes and r and zone and FF.zones[zone] then put(zone, name, "T", t.side, {map=t.map, x=t.x, y=t.y, name=name, zone=zone}, r.prof.." trainer", r) end
    end
  end
end

---------------------------------------------------------------- the trainer check: is what the book says true?
local function changedTrainers() says, people = nil, nil; if ui.chapter() then ui.refresh() end end
local function anyTrainer(r) for n in r.src:gmatch("%d+") do if FF.recipeSources[tonumber(n)]:find("^T.Any ") then return true end end end
-- SAT1;who;map;x;y;side;name;-spell,+spell,=spell   - doesn't teach it, + does, = the book was right after all
local function trainerTexts(name, t, spells)
  local out, list = {}, {}
  for spell, v in pairs(spells) do list[#list+1] = (v == "=" and "=" or v and "+" or "-")..spell end
  table.sort(list)
  for i = 1, math.min(#list, 48), 12 do
    out[#out+1] = ("SAT1;%s;%d;%d;%d;%s;%s;%s"):format(db.uid, t.map, math.floor(t.x*1000), math.floor(t.y*1000), t.side, name, table.concat(list, ",", i, math.min(i+11, #list)))
  end
  return out
end
function T.Texts()
  local out = {}
  for name, t in pairs(db.trainers) do for _, m in ipairs(trainerTexts(name, t, t.spells)) do if #out < 25 then out[#out+1] = m end end end
  return out
end
function T.Receive(text)
  local who, map, x, y, side, name, list = text:match("^SAT1;(%w+);(%d+);(%d+);(%d+);([AH%-]);([^;|]+);([%d,=+%-]+)$")
  map, x, y = tonumber(map), tonumber(x), tonumber(y)
  if not who or who == db.uid or #who > 12 or #name > 60 or not ui.zoneOf(map) or x > 1000 or y > 1000 then return end
  load()
  local p, many = db.trainerPool[who], 0
  if not p then
    for _ in pairs(db.trainerPool) do many = many + 1 end
    if many >= 200 then return end
    p = {}; db.trainerPool[who] = p
  end
  many = 0
  for _ in pairs(p) do many = many + 1 end
  if not p[name] and many >= 40 then return end
  local t = p[name] or {spells={}}
  t.map, t.x, t.y, t.side = map, x/1000, y/1000, side
  for sign, spell in list:gmatch("([=+%-])(%d+)") do
    spell = tonumber(spell)
    if bySpell[spell] then if sign == "=" then t.spells[spell] = nil else t.spells[spell] = sign == "+" end end
  end
  p[name] = next(t.spells) and t or nil
  if not next(p) then db.trainerPool[who] = nil end -- nothing to keep: it must not use up one of the 200 places
  changedTrainers()
end
local function filterOn(which) local v = call(GetTrainerServiceTypeFilter, which); return v and v ~= 0 and true or false end
-- Read what the open trainer window offers. True when done, false when it isn't filled in yet.
local function readTrainer(last)
  if IsTradeskillTrainer and not call(IsTradeskillTrainer) then return true end
  local name, n = call(UnitName, "npc"), call(GetNumTrainerServices)
  if not ok(name) or type(name) ~= "string" or name:find("[;|]") or not ok(n) then return true end
  if n == 0 and not last then return false end
  local offers = {}
  for i = 1, n do
    local service, kind = call(GetTrainerServiceInfo, i)
    if not ok(service) or type(service) ~= "string" or service == "" then return false end
    if kind ~= "header" then offers[#offers+1] = service end
  end
  load()
  -- Which profession: the book knows, or else the one most of the offers belong to.
  local prof, entry
  for p, list in pairs(FF.trainers) do for _, t in ipairs(list) do if t[1] == name then prof, entry = p, t end end end
  if not prof then
    local best = 0
    for p, list in pairs(byProf) do
      local has, hits = {}, 0
      for _, r in ipairs(list) do has[r.name] = true end
      for _, o in ipairs(offers) do if has[o] then hits = hits + 1 end end
      if hits > best then prof, best = p, hits end
    end
  end
  if not prof then return true end
  local exact = {}
  for _, o in ipairs(offers) do exact[o] = true end
  -- The book's name or the game's own one, which can differ a little. Nothing when the game doesn't say: better no answer than a wrong one.
  local function offered(r)
    if exact[r.name] then return true end
    local real = call(C_Spell and C_Spell.GetSpellName, r.spell)
    if ok(real) and type(real) == "string" and real ~= "" then return exact[real] == true end
  end
  local everything = filterOn("available") and filterOn("unavailable") -- else the window hides some
  local skill = mySkill(prof)
  local map, x, y = FF.Nodes.Position()
  local old = db.trainers[name]
  local t = {map=entry and entry[5] or map, x=entry and entry[6]/100 or x, y=entry and entry[7]/100 or y, side=entry and (entry[2] == "A" or entry[2] == "H") and entry[2] or entry and "-" or myLetter() or "-", spells={}}
  if not t.map or not t.x then return true end
  for spell, v in pairs(old and old.spells or {}) do t.spells[spell] = v end
  local news, no, yes = {}, {}, {}
  for _, r in ipairs(byProf[prof] or {}) do
    if r.spell then
      local expected = entry and anyTrainer(r) and entry[3]:find(rankOf(r), 1, true) and canLearn(r) and true or false
      local was, now = t.spells[r.spell], nil
      local has = offered(r)
      if has then if not expected then now = true end
      elseif not expected then now = was
      -- "Not offered" only means "not taught" when the book has seen your recipes: until then, one you already have looks the same.
      elseif has == false and everything and me.scanned[prof] and not known(r) and skill and skill >= r.skill then now = false
      else now = was end
      if now ~= was then
        t.spells[r.spell] = now
        if now == nil then news[r.spell] = "=" else news[r.spell] = now end
        if now == false then no[#no+1] = r.name elseif now then yes[#yes+1] = r.name end
      end
    end
  end
  if not next(news) then return true end
  db.trainers[name] = next(t.spells) and t or nil
  if FF.Boxes.Sharing() then for _, m in ipairs(trainerTexts(name, t, news)) do FF.Boxes.Push(m, "GUILD") end end
  local function some(l) return table.concat(l, ", ", 1, math.min(3, #l))..(#l > 3 and " and "..(#l - 3).." more" or "") end
  if #no > 0 then ui.say(name.." doesn't teach "..some(no)..". The book is corrected.") end
  if #yes > 0 then ui.say(name.." teaches "..some(yes)..", which the book didn't know. Added.") end
  changedTrainers()
  return true
end
function T.Start()
  db.trainers, db.trainerPool = db.trainers or {}, db.trainerPool or {}
  local f = CreateFrame("Frame")
  for _, e in ipairs({"TRAINER_SHOW", "TRAINER_UPDATE", "TRAINER_CLOSED"}) do pcall(f.RegisterEvent, f, e) end
  local at, tries
  f:SetScript("OnEvent", function(_, e)
    if e == "TRAINER_CLOSED" then at, f.open = nil, nil return end
    if e == "TRAINER_SHOW" then f.open = true end
    if f.open then at, tries = 1.5, 0 end -- the list needs a moment to fill
  end)
  f:SetScript("OnUpdate", function(_, dt)
    if not at then return end
    at = at - dt
    if at > 0 then return end
    at, tries = nil, tries + 1
    if not readTrainer(tries >= 3) and tries < 6 then at = 1 end
  end)
  T.frame = f
end
-- What you could still get here: only your professions and your side. Trainers only when your skill is high enough.
local function wanted(g, r, missing)
  local letter = myLetter()
  if g.side ~= "-" and letter and g.side ~= letter then return false end
  if not missing then return true end
  local mine = mySkill(r.prof)
  if not mine or known(r) or not canLearn(r) then return false end
  return g.kind ~= "T" or r.skill <= mine
end
function C.ZonePeople(zone, missing)
  if not people then indexZones() end
  local out = {}
  -- Who's who in the other side's cities, for a character of yours over there.
  local city = not missing and FF.zones[zone].town == "City" and ui.theirZone(zone)
  for _, g in ipairs(people[zone] or {}) do
    local list = {}
    for _, r in ipairs(g.recipes) do if city or wanted(g, r, missing) then list[#list+1] = r end end
    if #list > 0 then
      table.sort(list, function(a, b)
        if a.prof ~= b.prof then return a.prof < b.prof end
        if a.skill ~= b.skill then return a.skill < b.skill end
        return a.name < b.name
      end)
      out[#out+1] = {g=g, list=list}
    end
  end
  local order = {T=1, V=2, Q=3, D=4, w=5, W=6}
  table.sort(out, function(a, b)
    local x, y = order[a.g.kind], order[b.g.kind]
    if x ~= y then return x < y end
    return a.g.name < b.g.name
  end)
  return out
end
-- How many different recipes you miss here, and from whom. Remembered for a few seconds.
function C.ZoneCount(zone)
  local c = counts[zone]
  if c and GetTime() - c.t < 10 then return c.n, c.who end
  local seen, n, who = {}, 0, {}
  for _, x in ipairs(C.ZonePeople(zone, true)) do
    for _, r in ipairs(x.list) do if not seen[r] then seen[r] = true; n = n + 1 end end
    if #who < 4 then who[#who+1] = (x.g.name:gsub("%s*%(level.-%)", "")) end
  end
  counts[zone] = {t=GetTime(), n=n, who=table.concat(who, ", ")}
  return n, counts[zone].who
end
-- Turns the recipes around: material -> every recipe that needs it.
-- The game only tells what an enchant needs while playing, so unknown ones are asked again later.
local uses, usesAt, usesOpen
local function usedIn(id)
  load()
  if not uses or (usesOpen and GetTime() - usesAt > 60) then
    uses, usesAt, usesOpen = {}, GetTime(), false
    for _, list in pairs(byProf) do
      for _, r in ipairs(list) do
        local mats = materials(r)
        if #mats == 0 then usesOpen = true end
        for _, m in ipairs(mats) do
          uses[m[1]] = uses[m[1]] or {}
          table.insert(uses[m[1]], {r=r, n=m[2]})
        end
      end
    end
  end
  return uses[id] or {}
end
-- Bars whose smelting recipe isn't in the recipe list: Heavy Thorium Ore and Pitchblende.
local SMELT = {[248815]=251291, [249426]=249726}

---------------------------------------------------------------- a page for every material
local material
-- Herbs, ores and so on have their own page in Gather. Everything else gets one here.
function C.OpenMaterial(id)
  load()
  local r = resource(id)
  if r then return ui.openResource(r) end
  if FF.Boxes.byId[id] then return FF.Boxes.Open(id) end
  local t = C.Teaches(id) -- a recipe scroll: the recipe's own page says it all
  if t then return C.OpenRecipe(t) end
  material = id
  ui.open("mat")
end
-- An enemy stands in many places: the one closest to you. Anything else stays where it is.
local function closeTo(at)
  local spots = {at}
  for _, p in ipairs(FF.Nodes.MobSpots(at.name, at.map) or {}) do spots[#spots+1] = {map=at.map, x=p.x, y=p.y, name=at.name, zone=at.zone} end
  return #spots > 1 and FF.Nodes.Nearest(spots) or at
end
local function goTo(at, quiet)
  return function()
    local to = closeTo(at)
    me.goal = to; FF.Nodes.Mark(to.map, to.x*100, to.y*100, to.name, quiet); FF.Nodes.Retarget()
    if not quiet then ui.refresh() end
  end
end
C.GoTo = goTo
-- The page of a material says which of its places the arrow points to right now.
local function tracked(at) return at and me.goal and not me.goal.route and me.goal.name == at.name and me.goal.map == at.map end
function C.TrackedIn(item, zone) return item and me.goal and me.goal.item == item and me.goal.zone == zone end
function C.TrackedText()
  local far = me.goal and FF.Nodes.Distance(me.goal)
  return "|c"..GREEN.."Tracked now"..(far and ", "..FF.Far(far, 10).." away" or "").."|r"
end
local function mark(at, note) return tracked(at) and C.TrackedText().."\n"..note or note end
-- The closest place to get a material: where a herb or ore grows, a vendor, or an enemy that drops it.
-- Closest wins, not the richest place. Zones of the other side and enemies too strong for you only count when there's nothing else.
-- Second value: "spot", "vendor" or "enemy". Nothing when the book knows no exact place.
local near = {}
local function closest(id)
  local r = resource(id)
  local level = UnitLevel("player") or 1
  if r and r.kind ~= "cloth" and r.kind ~= "ench" and (ui.skillOf(r.kind) or -1) < r.skill then return end -- you can't gather it yet
  if r and (r.kind == "herb" or r.kind == "ore" or r.kind == "fish") then
    local key = r.kind == "fish" and FF.schoolOf[r.item] or r.item
    for pass = 1, key and 3 or 0 do
      local list = {}
      for _, z in ipairs(r.zones) do
        local zone, map = z[1], ui.mapOf(z[1])
        local fits = not ui.theirZone(zone) and (FF.zones[zone] and FF.zones[zone][1] or 0) <= level + 5
        if map and (pass == 3 or fits or pass == 2 and not ui.theirZone(zone)) then
          for _, p in ipairs(FF.Nodes.Places(zone, map, key)) do list[#list+1] = {map=map, x=p.x, y=p.y, name=r.name, zone=zone, item=r.item} end
        end
      end
      local best = FF.Nodes.Nearest(list)
      if best then return best, "spot" end
    end
    return
  end
  local shop = (not r or r.kind == "ench") and sellers(id)[1]
  if shop then return shop, "vendor" end
  local foes = {}
  if r and r.kind == "skin" then
    for _, x in ipairs(FF.Boxes.Skinned(id)) do foes[#foes+1] = {at=x.at, rate=100, hard=(x.level or 0) > level + 3, theirs=ui.theirZone(x.zone)} end
  end
  local m = makers[id]
  local all = C.Enemies(id, r and (FF.farmDrops[id] or "") or nil)
  if not (m and all[1] and all[1].rate < 5) then for _, x in ipairs(all) do foes[#foes+1] = x end end
  local most = 0
  for _, x in ipairs(foes) do most = math.max(most, x.rate) end
  for pass = 1, 3 do
    local list = {}
    for _, x in ipairs(foes) do
      if x.at and x.rate >= most/4 and (pass == 3 or not x.hard and (pass == 2 or not x.theirs)) then list[#list+1] = closeTo(x.at) end -- a rare drop isn't worth being close to
    end
    local best = FF.Nodes.Nearest(list)
    if best then return best, "enemy" end
  end
end
function C.ForgetPlaces() near, people = {}, nil end
-- Home asks for several at once and often: an answer holds for a few seconds.
function C.Closest(id)
  local n = near[id]
  if not n or GetTime() - n.t > 3 then n = {t=GetTime()}; n.at, n.kind = closest(id); near[id] = n end
  return n.at, n.kind
end
-- Opens the page of a material with the arrow already on the closest place.
function C.Follow(id)
  near[id] = nil
  local at = C.Closest(id)
  if at then goTo(at, true)() end
  local r = resource(id)
  if r then ui.openResource(r, (r.kind == "cloth" or r.kind == "skin") and "foes" or nil) else C.OpenMaterial(id) end
end
function C.Material(id) if id then material = id end return material end
local sheet
-- Every way to get a material. head(text) and item(picture, name, note, click, who, id) put it on the page.
function C.Ways(id, head, item)
  local some = FF.Ench.How(id, head, item)
  local m = makers[id]
  if m then
    some = true
    local t = {}
    for _, x in ipairs(materials(m)) do t[#t+1] = x[2].." "..matName(x[1]) end
    local mine = mySkill(m.prof)
    head("Make it")
    item(recipeIcon(m), m.prof..(m.skill > 0 and " "..m.skill or "")..": "..m.name,
      "From "..table.concat(t, ", ")..". "..(known(m) and "|c"..GREEN.."You can make this.|r" or mine and "|c"..RED.."You haven't learned it.|r" or FF.Extras.Makers(m) and "|c"..GREEN..FF.Extras.Makers(m).." can make this.|r" or "|c"..GREY.."Not your profession, so buy it or ask a friend.|r"),
      function() C.OpenRecipe(m) end)
  end
  local price, v = FF.Profit.PriceText(id), sellers(id)
  if price or #v > 0 then
    some = true
    head("Buy it"..(#v > 0 and ": |c"..GREY.."click a vendor to track it on screen|r" or ""))
    if price then item(PIC.V, "Auction house: "..price) end
    for _, x in ipairs(v) do item(PIC.V, "Vendor: "..x.name, mark(x, x.zone), C.GoTo(x), x.name) end
  end
  local e = C.Enemies(id)
  if #e > 0 and not (m and e[1].rate < 5) then
    some = true; head("Farm it: |c"..GREY.."click an enemy to track it on screen|r")
    for _, x in ipairs(e) do
      item(PIC.D, ("%s  |c%slevel %s|r"):format(x.name, x.hard and RED or GREEN, x.level), mark(x.at, x.zone..(x.rate > 0 and ", drops about "..x.rate.."% of the time" or ", dropped it "..(x.found or 1)..((x.found or 1) == 1 and " time" or " times").." for you or your guild")), C.GoTo(x.at), x.name)
    end
  end
  if not some or (#e == 0 and #v == 0 and not m and not FF.Ench.Short(id)) then
    local t = where(id)
    if t ~= "No source known yet" or not some then head(some and "Also" or "Where"); item(PIC.W, t) end
  end
  return #e > 0
end
function C.ShowMaterial()
  build(); load()
  local id = material
  W.heading:SetText("How to get it")
  sheet = sheet or FF.Sheet(W.left)
  -- left page: every way to get one
  local ly, nl, nh = 0, 0, 0
  local function head(t)
    nh = nh + 1
    local h = matHeads[nh]
    if not h then h = ui.write(sheet.child, "GameFontNormal", 304); matHeads[nh] = h end
    h:ClearAllPoints(); h:SetPoint("TOPLEFT", 4, -ly-4); h:SetText(t); h:Show(); ly = ly + h:GetStringHeight() + 12
  end
  local function item(icon, name, note, go, who, tipId)
    nl = nl + 1
    local b = matLines[nl]
    if not b then
      b = CreateFrame("Button", nil, sheet.child)
      b:SetWidth(312); ui.hover(b); b.sel:Hide()
      b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(24, 24); b.icon:SetPoint("TOPLEFT", 6, -5); FF.Frame(b, b.icon, 2)
      b.name = ui.write(b, "GameFontNormalSmall", 268); b.name:SetPoint("TOPLEFT", 38, -4)
      b.note = ui.write(b, "GameFontNormalSmall", 268, ui.FADED); b.note:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
      b:SetScript("OnClick", function(self) if self.go then self.go() end end)
      b:SetScript("OnEnter", tip); b:SetScript("OnLeave", hideTip)
      matLines[nl] = b
    end
    b.go, b.id = go, tipId
    setIcon(b, tipId and itemIcon(tipId) or icon, who); b.name:SetText(name); b.note:SetText(note or "")
    local h = math.max(34, 8 + b.name:GetStringHeight() + (note and b.note:GetStringHeight() + 2 or 0))
    b:SetHeight(h); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, -ly); b:Show(); ly = ly + h + 2
  end
  local drops = C.Ways(id, head, item)
  sheet:Set(ly, 46, BOTTOM, FF.Start())
  -- right page: what it's for
  W.icon:SetTexture(itemIcon(id)); W.icon:Show(); W.icon.id = id; W.title:SetText(matName(id))
  local have = count(id)
  local away = FF.Extras.Elsewhere(id)
  local short = FF.Ench.Short(id)
  local bags = math.min(have, count(id, true))
  W.info:SetText("You have "..bags.." with you"..(have > bags and " and "..(have - bags).." in your bank" or "")..(away and "\n|c"..GREEN..away.."|r" or "")..(short and "\n"..short or "")..(drops and "\n|c"..GREY.."Drop chances are from original Classic|r" or ""))
  local to = C.ShowUses(id, 0)
  ui.fit(to, math.max(76, 37 + W.title:GetStringHeight() + W.info:GetStringHeight()))
  W.want:ClearAllPoints(); W.want:SetPoint("BOTTOMLEFT", 14, 12); C.WantButton(W.want, id)
end
-- What a material is used in: the recipes that take it, and one step further, so an ore shows what its bar is for.
-- Out come groups: {name of the bar or bolt, or nothing for the material itself, list}
local function usesOf(id)
  load()
  local out, seen, done = {}, {}, {[id]=true}
  local function group(name, from)
    local list = {}
    for _, u in ipairs(usedIn(from)) do if not seen[u.r] then seen[u.r] = true; list[#list+1] = u end end
    if #list > 0 or not name then out[#out+1] = {name=name, list=list} end
  end
  group(nil, id)
  local first = {unpack(out[1].list)}
  if SMELT[id] then first[#first+1] = {r={item=SMELT[id]}} end
  for _, u in ipairs(first) do
    local made = u.r.item
    -- Only plain steps such as cloth to bolts and ore to bars, not every item that happens to be used again.
    if made and not done[made] and (made == SMELT[id] or basic(made) == u.r) then done[made] = true; group(matName(made), made) end
  end
  return out
end
-- Who to fight for leather or cloth. The ones you can handle first, then your own side's zones.
function C.ShowEnemies(id, skin)
  build(); y = 0
  y = y + ui.lead(skin and "Beasts to skin for it, by their kind and level. Click one to track it on screen." or "Click one to track it on screen. Chances are from original Classic.")
  local found, seen = FF.Boxes.Skinned(id), {}
  if #found > 0 then heading("Found by you and your guild") end
  for i = 1, math.min(12, #found) do
    local x = found[i]
    seen[x.name] = true
    row(nil, x.name..(x.level and "  |c"..GREEN.."level "..x.level.."|r" or ""), mark(x.at, x.zone..(skin and ", skinned " or ", dropped it ")..x.n..(x.n == 1 and " time" or " times")..(x.mine and "" or " by your guild")), C.GoTo(x.at), PIC.D, x.name)
  end
  local list = {}
  for _, x in ipairs(C.Enemies(id, FF.farmDrops[id] or "")) do if not seen[x.name] then list[#list+1] = x end end
  if #found > 0 and #list > 0 then heading("Others to try") end
  if #found + #list == 0 then row(nil, "Nobody has found one yet", "The first time you or someone in your guild skins it, that enemy shows up here by itself.") end
  for _, x in ipairs(list) do
    row(nil, ("%s  |c%slevel %s|r"):format(x.name, x.hard and RED or GREEN, x.level), mark(x.at, x.zone..(x.rate > 0 and ", drops it about "..x.rate.."% of the time" or "")), C.GoTo(x.at), PIC.D, x.name)
  end
  return y
end
-- How many recipes take it directly, and how many are on its page
function C.UseCount(id)
  local n = 0
  local groups = usesOf(id)
  for _, g in ipairs(groups) do n = n + #g.list end
  return #groups[1].list, n
end
-- On the page: your own professions first.
function C.ShowUses(id, from)
  build()
  y = from + 6
  local skill = {}
  local function mine(p)
    if skill[p] == nil then skill[p] = mySkill(p) or false end
    return skill[p]
  end
  local shown, left = 0, 0
  for _, g in ipairs(usesOf(id)) do
    if #g.list == 0 then
      if not SMELT[id] then heading("Not used in any recipe I know of") end
    else
      table.sort(g.list, function(a, b)
        local x, z = mine(a.r.prof) and 1 or 0, mine(b.r.prof) and 1 or 0
        if x ~= z then return x > z end
        if a.r.prof ~= b.r.prof then return a.r.prof < b.r.prof end
        if a.r.skill ~= b.r.skill then return a.r.skill < b.r.skill end
        return a.r.name < b.r.name
      end)
      heading((g.name and g.name.." is used in " or "Used in ")..#g.list..(#g.list == 1 and " recipe" or " recipes")..(shown == 0 and ": |c"..GREY.."click one to open it|r" or ""))
    end
    for _, u in ipairs(g.list) do
      if shown >= 120 then left = left + 1
      else
        shown = shown + 1
        local r, m = u.r, mine(u.r.prof)
        local c = m and not C.Full(r.prof) and CHANCE[C.Colour(r, m)]
        row(r.item, r.name, ("%s |c%s%s|r   uses %d%s%s"):format(r.prof, not m and GREY or m >= r.skill and GREEN or RED, r.skill > 0 and r.skill or "?", u.n,
          known(r) and "   |c"..GREEN.."known|r" or "", c and c[2] and "   |c"..c[1]..c[2].."|r" or ""), function() C.OpenRecipe(r) end, recipeIcon(r))
      end
    end
  end
  if left > 0 then row(nil, "And "..left.." more", "Search for them on the Recipes page.") end
  local crates = FF.Boxes.CratesFor(id)
  if #crates > 0 then
    heading("Fits in a Waylaid Crate")
    for _, x in ipairs(crates) do row(x.id, FF.Craft.Name(x.id), "Takes "..x.n.." of these, earns "..x.favor.." Merchant's Favor") end
  end
  return y
end
-- The small buttons on a zone's recipe pages: only from trainers, only from vendors...
local KINDS = {{"all", "All", 36}, {"T", "Trainer", 60}, {"V", "Vendor", 58}, {"Q", "Quest", 50}, {"D", "Enemy", 54}, {"w", "World", 50}}
local zoneKind = "all"
function C.ZoneKind() return zoneKind end
local function kindRow(has, top)
  if not W.kinds then
    W.kinds = CreateFrame("Frame", nil, W.right); W.kinds:SetSize(330, 24); W.kinds.b = {}
    for _, k in ipairs(KINDS) do
      local b = FF.Button(W.kinds, k[2], k[3])
      b:SetScript("OnClick", function() zoneKind = k[1]; ui.refresh() end)
      W.kinds.b[k[1]] = b
    end
  end
  local x, n = 0, 0
  for _, k in ipairs(KINDS) do
    local b = W.kinds.b[k[1]]
    b:SetShown(has[k[1]] or false)
    if has[k[1]] then b:ClearAllPoints(); b:SetPoint("LEFT", x, 0); x = x + k[3] + 2; n = n + 1 end
  end
  if n < 3 then return top end -- everything comes from the same sort of place
  W.kinds:ClearAllPoints(); W.kinds:SetPoint("TOPLEFT", 14, -top); W.kinds:Show()
  return top + 26
end
function C.ShowZone(zone, missing, top)
  build()
  local groups, shown, left = C.ZonePeople(zone, missing), 0, 0
  local has = {all=true}
  for _, x in ipairs(groups) do has[x.g.kind == "W" and "w" or x.g.kind] = true end
  local only = has[zoneKind] and zoneKind or "all"
  if W.kinds then W.kinds:Hide() end
  top = kindRow(has, top)
  for key, b in pairs(W.kinds.b) do b:Choose(key == only) end
  if #groups > 0 then y = y + ui.lead(not missing and FF.zones[zone].town == "City" and ui.theirZone(zone) and "These only deal with the other side, so not with this character." or (missing and "For your own professions. " or "").."Click a recipe to open it.") end
  if #groups == 0 then
    row(nil, missing and "Nothing you're missing here" or "No recipes here for your side that I know of", missing and "For your professions, going by the sources I know." or nil)
  end
  for _, x in ipairs(groups) do
    local g = x.g
    if only ~= "all" and (g.kind == "W" and "w" or g.kind) ~= only then -- another button
    elseif shown >= 150 then left = left + #x.list
    else
      local go = g.at and function() me.goal = g.at; FF.Nodes.Mark(g.at.map, g.at.x*100, g.at.y*100, g.at.name); FF.Nodes.Retarget() end
      heading(LABEL[g.kind]..": "..(g.name:gsub("^Quest: ", "")))
      local state, extra
      if g.src then state, extra = C.QuestState(x.list[1], g.src) end
      if state then
        row(nil, state, (g.note and g.note..". " or "")..(extra and extra..(go and ". " or "") or "")..(go and "Click to track it on screen" or ""), go, PIC.Q, g.note and g.note:sub(6) or g.name)
      elseif go or g.note then row(nil, go and "Click to track it on screen" or g.note, go and g.note or nil, go, PIC[g.kind],
        g.kind == "Q" and g.note and g.note:sub(6) or strtrim(g.name:match("^[^(]+") or "")) end
      for _, r in ipairs(x.list) do
        shown = shown + 1
        local mine = mySkill(r.prof)
        local k = known(r)
        local alt = not k and FF.Extras.Makers(r) -- your other characters who have it
        row(r.item, r.name, ("%s |c%s%s|r%s%s%s"):format(r.prof, not mine and GREY or mine >= r.skill and GREEN or RED, r.skill > 0 and r.skill or "?",
          k and "  |c"..GREEN.."known|r" or "", alt and "   |c"..GREEN..alt..(alt:find(" and ", 1, true) and " know it|r" or " knows it|r") or "", g.own[r] and "  "..g.own[r] or ""), function() C.OpenRecipe(r) end, recipeIcon(r))
      end
    end
  end
  if left > 0 then row(nil, "And "..left.." more", "Use the buttons above for a shorter list.") end
  ui.fit(y, top)
end

---------------------------------------------------------------- small list on screen
local tracker
function C.UpdateTracker()
  if not me then return end
  local lines_ = {}
  if db.showList then -- off until you ask for it in My list
    for _, x in ipairs(needs()) do
      if x.have < x.need and not x.step then
        if #lines_ == 12 then lines_[13] = "|cffaaaaaamore in the book|r" break end
        lines_[#lines_+1] = ("|T%s:14:14|t %s |cffffd100%d/%d|r"):format(tostring(itemIcon(x.id)), matName(x.id), x.have, x.need)
      end
    end
    if #lines_ == 0 and C.Listed() then lines_[1] = "|cff55ff55You have everything!|r" end
  end
  if #lines_ == 0 then if tracker then tracker:Hide() end return end
  if not tracker then
    tracker = CreateFrame("Button", "SatchelAndAnvilTracker", FF.Host, "BackdropTemplate")
    tracker:SetWidth(210); tracker:SetFrameStrata("LOW"); ui.skin(tracker, 0.55)
    local p = db.tracker
    if p then tracker:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else tracker:SetPoint("LEFT", UIParent, "LEFT", 20, 60) end
    tracker:SetMovable(true); tracker:SetClampedToScreen(true); tracker:EnableMouse(true); tracker:RegisterForDrag("LeftButton")
    FF.Drag(tracker, "tracker")
    tracker:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function close() db.showList = false; GameTooltip:Hide(); C.UpdateTracker(); ui.refresh() end
    tracker:SetScript("OnClick", function(_, button) if button == "RightButton" then close() else ui.showBook("list") end end)
    tracker:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine("Still to get")
      GameTooltip:AddLine("Click: open My list", 1, 1, 1); GameTooltip:AddLine("Right-click: hide", 1, 1, 1); GameTooltip:AddLine("Drag to move", 1, 1, 1)
      GameTooltip:Show()
    end)
    tracker:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tracker.close = CreateFrame("Button", nil, tracker, "UIPanelCloseButton")
    tracker.close:SetSize(22, 22); tracker.close:SetPoint("TOPRIGHT", -3, -3); tracker.close:SetScript("OnClick", close)
    tracker.head = ui.text(tracker, "GameFontNormal", 160); tracker.head:SetPoint("TOPLEFT", 10, -9); tracker.head:SetText("Still to get")
    tracker.body = ui.text(tracker, "GameFontHighlightSmall", 192); tracker.body:SetPoint("TOPLEFT", 10, -28)
  end
  tracker.body:SetText(table.concat(lines_, "\n"))
  FF.Hang(tracker); tracker:SetHeight(tracker.body:GetStringHeight() + 40); FF.Layer(tracker)
  tracker:Show()
end

---------------------------------------------------------------- crafting your list, one click for each batch
-- The game only starts a craft on a click or key of yours. So every press makes the whole batch of one recipe,
-- and in between this works out what comes next: parts such as bars and bolts first, then what is made from them.
do
  local box, batch -- batch = what's being made: {r=, left=, each= seconds for one}
  -- Everything still to craft: {r=, want=, can= how many now, step= true for a part}. The next one is on top.
  function C.Queue()
    load()
    local out, seen = {}, {}
    local function add(r, want, step, deep)
      if want > 0 and r.item and not seen[r] and known(r) and lineOf(r.prof) and not GATHER[r.prof] and #materials(r) > 0 then
        local _, wait = FF.Extras.CoolLeft(r.spell)
        seen[r] = true; out[#out+1] = {r=r, wait=wait, want=want, can=wait and 0 or math.min(FF.Extras.OneOnly(r) and 1 or want, C.CanMake(r, true)), bank=not wait and C.CanMake(r) > 0, step=step, deep=deep, open=isOpen(r.prof)}
      end
    end
    for _, x in ipairs(needs()) do
      if x.step and x.have < x.need then add(basic(x.id), math.ceil((x.need - x.have)/(YIELD[x.id] or 1)), true, depth(x.id)) end
    end
    for spell, n in pairs(me.list) do if bySpell[spell] then add(bySpell[spell], n, false, 0) end end
    table.sort(out, function(a, b)
      if (a.can > 0) ~= (b.can > 0) then return a.can > 0 end
      if a.open ~= b.open then return a.open end -- stay with the open profession, so you don't go back and forth
      if a.step ~= b.step then return a.step end
      if a.deep ~= b.deep then return a.deep < b.deep end
      if a.r.prof ~= b.r.prof then return a.r.prof < b.r.prof end
      return a.r.name < b.r.name
    end)
    return out
  end
  local function clock(s) s = math.max(0, math.floor(s + 0.5)); return ("%d:%02d"):format(math.floor(s/60), s % 60) end
  -- Seconds until the batch is done. Nothing when the game doesn't tell.
  local function timeLeft()
    if not batch or not UnitCastingInfo then return end
    local good, name, _, _, from, to = pcall(UnitCastingInfo, "player")
    if good and name and ok(from) and ok(to) then batch.each = (to - from)/1000; return to/1000 - GetTime() + (batch.left - 1)*batch.each end
    return batch.each and batch.left*batch.each
  end
  local function casting()
    if not UnitCastingInfo then return false end
    local good, name = pcall(UnitCastingInfo, "player")
    return good and name ~= nil
  end
  -- Everything on your list that you can make yourself, with its parts: seconds, how many crafts, and if a time is missing
  function C.QueueTime(list)
    local sum, n, gap = 0, 0, false
    for _, x in ipairs(list or C.Queue()) do
      local t = C.TimeFor(x.r)
      if t then sum = sum + t*x.want else gap = true end
      n = n + x.want
    end
    return sum, n, gap
  end
  function C.CraftNext()
    if InCombatLockdown and InCombatLockdown() then ui.say("You can't craft in a fight.") return end
    if casting() then return end -- still busy with the last press
    batch = nil
    local x = C.Queue()[1]
    if not x then ui.say("Nothing on your list that you can craft.") return C.UpdateQueue() end
    if x.can == 0 then ui.say("You can't make anything on your list right now: materials missing, or on cooldown.") return C.UpdateQueue() end
    if not x.open then openProf(x.r.prof)
    else
      local n = math.min(x.want, math.max(1, canCraft(x.r)))
      batch = {r=x.r, left=n, all=n}; C.CastStart(x.r.spell, n)
      pcall(C_TradeSkillUI.CraftRecipe, x.r.spell, n, {})
    end
    C.UpdateQueue()
  end
  -- One was made
  function C.QueueMade(spell)
    if not batch or batch.r.spell ~= spell then return end
    batch.left = batch.left - 1
    if batch.left > 0 then return end
    local r, n = batch.r, batch.all
    batch = nil
    C_Timer.After(0.6, function() -- your bags know about it by then
      cache = nil
      local x = C.Queue()[1]
      FF.Live.Shout("Done: "..n.." "..r.name, x and x.can > 0 and ". Next: "..x.can.." "..x.r.name.."." or x and ". For the rest of your list you still need materials." or ". That was the last one on your list.")
      if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then PlaySound(SOUNDKIT.READY_CHECK) end
      C.UpdateQueue()
    end)
  end
  -- You moved or stopped: what's left stays on the list
  function C.QueueStopped()
    C_Timer.After(0.3, function() if not casting() then C.CastStopped() end end)
    if batch then C_Timer.After(0.3, function() if batch and not casting() then batch = nil; C.UpdateQueue() end end) end
  end
  function C.QueueOn() return db.showQueue and true or false end
  function C.QueueShow(on) db.showQueue = on or nil; if not on then C.CloseMake() end C.UpdateQueue() end
  local function build_()
    box = CreateFrame("Frame", "SatchelAndAnvilCrafting", FF.Host, "BackdropTemplate")
    box:SetWidth(236); box:SetFrameStrata("LOW"); ui.skin(box, 0.85); box:SetClampedToScreen(true)
    local p = db.queue
    if p then box:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else box:SetPoint("RIGHT", UIParent, "RIGHT", -240, 60) end
    box:SetMovable(true); box:EnableMouse(true); box:RegisterForDrag("LeftButton"); FF.Drag(box, "queue")
    box.head = ui.text(box, "GameFontNormal", 180); box.head:SetPoint("TOPLEFT", 10, -9)
    box.body = ui.text(box, "GameFontHighlightSmall", 216); box.body:SetPoint("TOPLEFT", 10, -30)
    box.now = ui.text(box, "GameFontNormalSmall", 216); box.now:SetPoint("BOTTOMLEFT", 10, 64); box.cast = C.CastBar(box, 218, 18, "BOTTOMLEFT", box, "BOTTOMLEFT", 9, 43)
    box.x = CreateFrame("Button", nil, box, "UIPanelCloseButton"); box.x:SetSize(22, 22); box.x:SetPoint("TOPRIGHT", -3, -3)
    box.x:SetScript("OnClick", function() C.QueueShow(false); ui.refresh() end)
    box.go = FF.Button(box, "", 218, 30); box.go:SetPoint("BOTTOMLEFT", 9, 9); box.go:Main()
    box.go:SetScript("OnClick", function() C.CraftNext() end)
    local wait = 0
    box:SetScript("OnUpdate", function(_, dt)
      wait = wait + dt
      if wait < 0.5 then return end
      wait = 0
      if batch then local t = timeLeft(); box.now:SetText("Making "..batch.r.name..": "..batch.left.." to go"..(t and ", "..clock(t) or "")) end
    end)
    C.queueBox = box
  end
  function C.UpdateQueue()
    if not me then return end
    if not db.showQueue then if box then box:Hide() end return end
    if not box then build_() end
    local list, lines_ = C.Queue(), {}
    for i, x in ipairs(list) do
      if i > 8 then lines_[i] = "|cffaaaaaa"..(#list - 8).." more in the book|r" break end
      lines_[i] = ("|T%s:14:14|t %s |cffffd100x%d|r%s"):format(tostring(recipeIcon(x.r)), x.r.name, x.want, x.can == 0 and (x.wait and "  |cffaaaaaaready in "..x.wait.."|r" or x.bank and "  |cffaaaaaain your bank|r" or "  |cffff8a7amaterials missing|r") or x.can < x.want and "  |cffaaaaaacan make "..x.can.."|r" or "")
    end
    local x = list[1]
    local all = C.QueueTime(list); box.head:SetText("Crafting list"..(all > 0 and "  |cffaaaaaa"..C.TimeText(all).."|r" or ""))
    box.body:SetText(x and table.concat(lines_, "\n") or "Nothing to craft. Put something you can make on My list.")
    box.now:SetText(batch and "Making "..batch.r.name..": "..batch.left.." to go" or "")
    box.now:SetShown(batch ~= nil)
    box.go:SetText(batch and "Making it..." or not x and "Nothing to craft" or x.can == 0 and (x.wait and "On cooldown" or x.bank and "Get the materials from your bank" or "Materials missing") or not x.open and "Open "..x.r.prof or "Craft next: "..x.can.." "..x.r.name)
    box.go:SetEnabled(not batch and x ~= nil and x.can > 0)
    FF.Hang(box); box:SetHeight(box.body:GetStringHeight() + 82 + (batch and 38 or 0)); FF.Layer(box); box:Show()
  end
end

---------------------------------------------------------------- reading your professions
local function scan()
  local api = C_TradeSkillUI
  if not (api and api.GetAllRecipeIDs and api.GetRecipeInfo) then return end
  if call(api.IsTradeSkillLinked) or call(api.IsTradeSkillGuild) or call(api.IsNPCCrafting) then return end
  load()
  local new
  for _, id in ipairs(call(api.GetAllRecipeIDs) or {}) do
    local r, info = bySpell[id], call(api.GetRecipeInfo, id)
    if hidden[id] and info and info.learned == true then me.known[id] = true end -- shows up after the next login
    if r and info and info.learned ~= nil then
      local k = info.learned and true or nil
      if me.known[id] ~= k then me.known[id] = k; new = true end
      if not me.scanned[r.prof] then me.scanned[r.prof] = true; new = true end
      if #r.mats == 0 then materials(r) end
    end
  end
  if new then ui.refresh() end
  C.CheckLearned()
end
-- Says so once when you have enough of something on your list.
local short = {}
local function announce()
  local now = {}
  for _, x in ipairs(needs()) do
    if x.have < x.need then now[x.id] = true
    elseif short[x.id] then ui.say("You have enough "..matName(x.id).." for your list.") end
  end
  short = now
end
-- Making something on your list ticks it off.
local function crafted(spell)
  C.QueueMade(spell); C.CastMade(spell)
  local n = me.list[spell]
  if not n then return end
  load()
  if n == 1 and bySpell[spell] then ui.say(bySpell[spell].name.." is done, so I took it off your list.") end
  setQty(spell, n - 1)
end
local waiting = {}
local function soon(key, delay, f)
  if waiting[key] then return end
  waiting[key] = true
  C_Timer.After(delay, function() waiting[key] = nil; f() end)
end

-- Click a material in the game's own profession window, and the book opens on it.
-- This only watches the mouse, so the game's window itself is left alone.
local function clickedMaterial()
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  local form = page and page.SchematicForm
  if not (form and form.reagentSlotPool and form:IsVisible()) then return end
  -- The book, your bags or anything else can lie on top of that window. Only a click on the window itself counts.
  local book = ui.window()
  if book and book:IsVisible() and book:IsMouseOver() then return end
  local under = GetMouseFoci and call(GetMouseFoci)
  under = type(under) == "table" and under[1] or nil
  while under and under ~= ProfessionsFrame do under = under.GetParent and call(under.GetParent, under) or nil end
  if not under then return end
  for slot in form.reagentSlotPool:EnumerateActive() do
    if slot:IsVisible() and slot:IsMouseOver() then
      local r = slot.Button and slot.Button.GetReagent and call(slot.Button.GetReagent, slot.Button)
      if not (r and r.itemID) and slot.GetReagentSlotSchematic then
        local plan = call(slot.GetReagentSlotSchematic, slot)
        r = plan and plan.reagents and plan.reagents[1]
      end
      local id = r and r.itemID
      return ok(id) and id or nil
    end
  end
end
-- Alt+click an item in your bags, the bank, the chat and so on: its page in the book.
local function altClick(link)
  if not db.icons.altClick or not call(IsAltKeyDown) or call(IsShiftKeyDown) or call(IsControlKeyDown) then return end
  if call(rawget(_G, "GetMouseButtonClicked")) == "RightButton" then return end
  local ah = rawget(_G, "AuctionHouseFrame")
  if ah and ah:IsShown() then return end -- there it can mean "sell this"
  local id = ok(link) and type(link) == "string" and tonumber(link:match("item:(%d+)"))
  if id then ui.showWindow(); C.OpenMaterial(id) end
end
local function watchProfessions()
  if hooksecurefunc and rawget(_G, "HandleModifiedItemClick") then pcall(hooksecurefunc, "HandleModifiedItemClick", function(link) pcall(altClick, link) end) end
  C.altClick = altClick
  local f = CreateFrame("Frame")
  pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_UP")
  f:SetScript("OnEvent", function(_, _, b)
    if b ~= "LeftButton" or not db.icons.mats or IsModifierKeyDown and IsModifierKeyDown() then return end
    local id = call(clickedMaterial)
    if id then ui.showWindow(); C.OpenMaterial(id) end
  end)
  C.professionClick = f
end
function C.Start(shared, saved)
  ui, db = shared, saved
  db.reagents, db.chars, db.faces = db.reagents or {}, db.chars or {}, db.faces or {}
  local who = (UnitName("player") or "?").."-"..(GetRealmName and GetRealmName() or "?")
  me = db.chars[who] or {}
  db.chars[who] = me
  me.known, me.scanned, me.list = me.known or {}, me.scanned or {}, me.list or {}
  me.want = me.want or {}
  me.track = me.track or {}
  local f = CreateFrame("Frame")
  for _, e in ipairs({"TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE", "NEW_RECIPE_LEARNED", "BAG_UPDATE_DELAYED", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED"}) do
    pcall(f.RegisterEvent, f, e)
  end
  C.events = f
  pcall(f.RegisterEvent, f, "SKILL_LINES_CHANGED")
  f:SetScript("OnEvent", function(_, e, unit, _, spell)
    if e == "SKILL_LINES_CHANGED" then if ui.chapter() == "craft" then C.UpdateSkill() end return end
    if e:find("^TRADE_SKILL") then C.MakeEvent(e) end
    if e:find("^TRADE_SKILL") or e == "BAG_UPDATE_DELAYED" then
      if C.QueueOn() then soon("queue", 0.2, function() cache = nil; C.UpdateQueue() end) end
      -- The recipe you're looking at: buttons, and how many you have
      soon("make", 0.2, function() if W and W.right:IsVisible() and ui.chapter() == "craft" and prof and view and known(view) then ui.refresh() end end)
    end
    if e == "TRADE_SKILL_CLOSE" then return end
    if e == "NEW_RECIPE_LEARNED" and unit and not ui.secret(unit) then me.known[unit] = true; C.CheckLearned() end
    if e == "UNIT_SPELLCAST_INTERRUPTED" or e == "UNIT_SPELLCAST_FAILED" then if not ui.secret(unit) and unit == "player" then C.QueueStopped() end return end
    if e == "UNIT_SPELLCAST_SUCCEEDED" then
      if spell and not ui.secret(unit) and unit == "player" and not ui.secret(spell) then crafted(spell) end
      return
    end
    if e == "BAG_UPDATE_DELAYED" then
      if C.Listed() then
        soon("bags", 0.3, function() cache = nil; announce(); C.UpdateTracker(); if ui.chapter() == "list" then ui.refresh() end end)
      end
    else soon("scan", 0.5, scan) end
  end)
  watchProfessions()
  FF.Extras.Login(ui, db, me); FF.Boxes.Login(ui, db, me); FF.Guild.Login(ui, db, me); C.Teach.Start()
  C.UpdateTracker(); C.UpdateQueue(); announce()
end

-- Shared with the Profit chapter.
local everything
-- Every recipe that uses an item directly
function C.UsesFor(id)
  load()
  local out, seen = {}, {}
  for _, u in ipairs(usedIn(id)) do if not seen[u.r] then seen[u.r] = true; out[#out+1] = u.r end end
  return out
end
local names
local function recipeByName(name)
  load()
  if not names then names = {}; for _, r in ipairs(C.Kit.all()) do names[r.name] = names[r.name] or r end end
  return names[name]
end
C.Kit = {
  byName=recipeByName,
  itemIcon=itemIcon, profIcon=profIcon, count=count, matRow=function(...) matRow(...) end, want=function(r, n) setQty(r.spell, n) end,
  -- Can an ordinary trainer of your side teach it? Specialists don't count.
  taught=function(r)
    if not rankOf(r):find("^%d") or not canLearn(r) or doubt(r) then return false end
    for n in r.src:gmatch("%d+") do if FF.recipeSources[tonumber(n)]:find("^T.Any ") then return true end end
    return false
  end,
  yield=YIELD, basic=basic, known=known, skill=mySkill, materials=materials, name=matName, icon=recipeIcon, usedIn=usedIn,
  row=row, heading=heading, start=function() build(); y = 0 end, y=function() return y end,
  listed=function(r) return me.list[r.spell] ~= nil end, toggle=function(r) setQty(r.spell, not me.list[r.spell] and 1 or nil) end,
  all=function()
    load()
    if not everything then
      everything = {}
      for _, list in pairs(byProf) do for _, r in ipairs(list) do everything[#everything+1] = r end end
    end
    return everything
  end,
}
