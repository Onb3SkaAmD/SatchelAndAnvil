-- Small helpers around the game: item tooltips, your other characters, cooldowns and the vendor button.
local _, FF = ...
local X = {}
FF.Extras = X
local ui, db, me, K
local GREEN = "ff146b1a"
local function ok(v) return v ~= nil and not ui.secret(v) end
local function call(f, ...)
  if not f then return end
  local good, a, b, c = pcall(f, ...)
  if good then return a, b, c end
end

---------------------------------------------------------------- your other characters
local function short(key) return key:match("^[^-]+") or key end
-- Only characters on your side: the others can't send you anything.
local function others()
  local out = {}
  for key, c in pairs(db.chars) do
    if c ~= me and not c.hidden and (not c.side or not me.side or c.side == me.side) then out[#out+1] = {short(key), c} end
  end
  table.sort(out, function(a, b) return a[1] < b[1] end)
  return out
end
-- "12 on Bob, 3 on Alice", or nothing
function X.Elsewhere(id)
  local t = {}
  for _, o in ipairs(others()) do
    local n = o[2].bags and o[2].bags[id]
    if n then t[#t+1] = n.." on "..o[1] end
  end
  return #t > 0 and table.concat(t, ", ") or nil
end
-- Which of your other characters could still learn a recipe, and which know it: pieces of {text, good}
function X.Learners(r)
  local out = {}
  for _, o in ipairs(others()) do
    local c = o[2]
    if c.known and c.known[r.spell] then out[#out+1] = {o[1].." knows it"}
    elseif c.scanned and c.scanned[r.prof] then out[#out+1] = {o[1].." doesn't know it yet", true} end
  end
  return out
end
-- Names of your other characters who can make this
function X.Makers(r)
  local t = {}
  for _, o in ipairs(others()) do if o[2].known and o[2].known[r.spell] then t[#t+1] = o[1] end end
  return #t > 0 and table.concat(t, " and ") or nil
end
-- Who of your characters with the right profession can make something, and who is missing the recipe:
-- pieces of {text, good}. Second value: nobody can make it yet.
function X.CanCraft(r)
  local out, none = {}, true
  local mine = K.skill(r.prof)
  local function add(name, knows, skill, you)
    if knows then none = false; out[#out+1] = {name.." can make it", true} return end
    out[#out+1] = {name..(you and " are" or " is").." missing the recipe"..(skill and skill < r.skill and " (skill "..skill.." of "..r.skill..")" or ""), false}
  end
  if K.known(r) then add("You", true)
  elseif mine and FF.Craft.Read(r.prof) then add("You", false, mine, true)
  elseif mine then none = false; out[1] = {"Open your "..r.prof.." window once, then I know if you can make it"} end
  for _, o in ipairs(others()) do
    local c = o[2]
    if c.known and c.known[r.spell] then add(o[1], true)
    elseif c.scanned and c.scanned[r.prof] then add(o[1], false, c.skills and c.skills[r.prof]) end
  end
  if #out == 0 then out[1] = {"None of your characters has "..r.prof} end
  return out, none
end
local watched
local function saveBags()
  me.skills = {} -- so your other characters know how far this one is
  for p in pairs(me.scanned or {}) do me.skills[p] = K.skill(p) or nil end
  if not watched then
    watched = {}
    for id in pairs(FF.materials) do watched[id] = true end
    for _, r in ipairs(FF.resources) do if r.item then watched[r.item] = true end end
    for id in pairs(FF.Boxes.byId) do watched[id] = true end
  end
  local bags = {}
  for id in pairs(watched) do local n = K.count(id); if n > 0 then bags[id] = n end end
  me.bags = bags
end

---------------------------------------------------------------- cooldowns
-- me.cool[spell] = the time it's ready again. Kept after it's ready, so Home can say so.
local function readCooldown(spell)
  local left
  local a = C_TradeSkillUI and call(C_TradeSkillUI.GetRecipeCooldown, spell)
  if ok(a) and type(a) == "number" and a > 0 then left = a end
  if not left then
    local i = C_Spell and call(C_Spell.GetSpellCooldown, spell)
    if type(i) == "table" and ok(i.startTime) and ok(i.duration) and i.duration > 120 then left = i.startTime + i.duration - GetTime() end
  end
  return left and left > 120 and left or nil -- short ones aren't worth a reminder
end
local function checkCooldowns()
  local new
  for _, r in ipairs(K.all()) do
    if me.known[r.spell] then
      local left = readCooldown(r.spell)
      if left then
        if (me.cool[r.spell] or 0) <= time() then new = true end
        me.cool[r.spell] = time() + math.floor(left)
      end
    end
  end
  local c = new and ui.chapter()
  if c == "home" or c == "craft" or c == "list" then ui.refresh() end -- just used: no longer something to make now
  if new and FF.Craft.QueueOn() then FF.Craft.UpdateQueue() end
end
local function span(s)
  if s >= 86400 then return math.floor(s/86400).."d "..math.floor(s/3600)%24 .."h" end
  if s >= 3600 then return math.floor(s/3600).."h "..math.floor(s/60)%60 .."m" end
  return math.max(1, math.ceil(s/60)).."m"
end
-- Seconds until you can make this again, and in words. Nothing when you can. live = ask the game itself, for when your profession is open.
function X.CoolLeft(spell, live)
  local left
  if live then left = readCooldown(spell) else left = me and me.cool and me.cool[spell] and me.cool[spell] - time() end
  if left and left > 0 then return left, span(left) end
end
-- Transmutes, Mooncloth and whatever was on a cooldown before: only one at a time
function X.OneOnly(r) return r.name:find("^Transmute") ~= nil or r.name == "Mooncloth" or me ~= nil and me.cool ~= nil and me.cool[r.spell] ~= nil end
-- {name, who, left, spell, key}: left = seconds to go, 0 = ready.
-- The Cooldowns page shows every transmute. Elsewhere the ones that are ready at the same moment (a shared timer) count as one.
-- all = for the Cooldowns page: also what has been ready for long, or was never used while the book was watching.
function X.Cooldowns(all)
  local out, now = {}, time()
  for key, c in pairs(db.chars) do
    local shared = {}
    local function add(spell, at)
      -- Ready for over a week: you clearly don't need the reminder.
      local name = (all or now - at < 7*86400) and FF.Craft.RecipeName(spell) or nil
      if name and name:find("^Transmute") and not all then
        for _, g in ipairs(shared) do if math.abs(g.at - at) < 300 or g.at <= now and at <= now then g.n = g.n + 1; g.at = math.max(g.at, at) return end end
        shared[#shared+1] = {at=at, spell=spell, name=name, n=1}
      elseif name then out[#out+1] = {name=name, who=c ~= me and short(key) or nil, left=math.max(0, at - now), spell=spell, key=key} end
    end
    if not c.hidden then
      for spell, at in pairs(c.cool or {}) do add(spell, at) end
      if all then
        for spell in pairs(c.known or {}) do
          local name = not (c.cool and c.cool[spell]) and FF.Craft.RecipeName(spell)
          if name and (name:find("^Transmute") or name == "Mooncloth") then add(spell, 0) end
        end
      end
    end
    for _, g in ipairs(shared) do
      out[#out+1] = {name=g.n == 1 and g.name or #shared == 1 and "Transmute" or g.name.." and "..(g.n - 1).." more", who=c ~= me and short(key) or nil, left=math.max(0, g.at - now), spell=g.spell, key=key}
    end
  end
  table.sort(out, function(a, b)
    if a.left ~= b.left then return a.left < b.left end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
  end)
  return out
end
-- The Cooldowns page, opened from Home
local cools, shownAs
local function leftText(s) return s == 0 and "Ready" or s < 60 and math.ceil(s).."s" or span(s) end
local function canMake(x) return not x.who and FF.Craft.CanMake(FF.Craft.Spell(x.spell)) > 0 end
-- All the page says, as one text. When it changes while you look at it, the page is drawn again.
local function asText(list)
  local t = {}
  for i, x in ipairs(list) do t[i] = x.key..x.spell..leftText(x.left)..(canMake(x) and "+" or "") end
  return table.concat(t, ";")
end
local function liveCooldowns()
  if ui.chapter() == "cool" and asText(X.Cooldowns(true)) ~= shownAs then ui.refresh() end
end
local function coolLine(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(314, 36); ui.hover(b); b.sel:Hide()
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(24, 24); b.icon:SetPoint("LEFT", 6, 0); FF.Frame(b, b.icon, 2)
  b.name = ui.write(b, "GameFontNormalSmall", 180); b.name:SetPoint("TOPLEFT", 37, -5); b.name:SetWordWrap(false)
  b.sub = ui.write(b, "GameFontNormalSmall", 204, ui.FADED); b.sub:SetPoint("TOPLEFT", 37, -19); b.sub:SetWordWrap(false)
  b.left = ui.write(b, "GameFontNormalSmall", 86); b.left:SetPoint("LEFT", 222, 0); b.left:SetJustifyH("RIGHT")
  b:SetScript("OnClick", function(self) FF.Craft.OpenSpell(self.spell) end)
  return b
end
function X.ShowCooldowns()
  local W = ui.window()
  W.heading:SetText("Cooldowns")
  checkCooldowns()
  local list, ready = X.Cooldowns(true), 0
  shownAs = asText(list)
  for _, x in ipairs(list) do if x.left == 0 then ready = ready + 1 end end
  cools = cools or FF.List(W.left, 38, 1, coolLine)
  cools:Set(#list, 50, 478, function(b, i)
    local x = list[i]
    b.spell = x.spell
    b.icon:SetTexture(FF.Craft.SpellIcon(x.spell)); b.name:SetText(x.name); 
    b.sub:SetText(short(x.key)..(x.who and "" or canMake(x) and ", |cff146b1ayou have the materials|r" or ", materials missing"))
    b.left:SetText(x.left == 0 and "|cff146b1aReady|r" or "|cff9c1c10"..leftText(x.left).."|r")
  end, FF.Start())
  W.empty:SetText(#list == 0 and "Nothing here yet.\n\nWhen one of your characters makes something with a long cooldown, such as a transmute or Mooncloth, it shows up here with the time left. Log in on each character once so the book gets to know them."
    or ready.." of "..#list.." ready.\n\nClick one to see its recipe and materials.\n\nLesser transmutes (Iron to Gold, Mithril to Truesilver) can each be done once an hour. Arcanite takes about two days. They don't hold each other up.\n\nThe times keep counting while you play another character. The book only knows what a character did while this add-on was on, so log in on each of them once.")
end
function X.CooldownText(most)
  local t = {}
  for _, x in ipairs(X.Cooldowns()) do
    if #t >= most then break end
    t[#t+1] = x.name..(x.who and " ("..x.who..")" or "")..(x.left > 0 and " in "..span(x.left) or " |cff146b1aready|r")
  end
  return #t > 0 and table.concat(t, ", ") or nil
end
local told = {}
local function announce(first)
  for _, x in ipairs(X.Cooldowns()) do
    local key = x.name..(x.who or "")
    if x.left == 0 and not told[key] and db.icons.coolSay then ui.say(x.name..(x.name:find(" and %d+ more$") and " are" or " is").." ready again"..(x.who and " on "..x.who or "")..".") end
    told[key] = x.left == 0
  end
end

---------------------------------------------------------------- item tooltips
-- The same colours as in your profession window: they tell how likely it is to raise your skill.
local TINT = {orange="ffff8040", yellow="ffffff00", green="ff40bf40", grey="ff808080"}
local FIRST = {orange=1, yellow=2, green=3, red=4, grey=5}
local function names(list, most)
  local t = {}
  for i = 1, math.min(most, #list) do
    local o = list[i]
    t[i] = o.c == "red" and o.r.name.." |cffff5555"..o.r.skill.."|r" or "|c"..TINT[o.c]..o.r.name.."|r"
  end
  return table.concat(t, ", ")..(#list > most and "..." or "")
end
-- "Used in 9 recipes: ..." names the ones of your own professions, the best for your skill first.
-- "Not learned yet: ..." names what you could still learn and get skill points from.
local function useLines(tip, uses)
  local own, learn, skill = {}, {}, {}
  for _, r in ipairs(uses) do
    if skill[r.prof] == nil then skill[r.prof] = K.skill(r.prof) or false end
    if skill[r.prof] then
      local o = {r=r, c=FF.Craft.Colour(r, skill[r.prof]) or "grey"}
      if K.known(r) or not FF.Craft.Read(r.prof) then
        if FF.Craft.Full(r.prof) then o.c = "grey" end -- no points to earn now
        own[#own+1] = o
      elseif o.c ~= "grey" and FF.Craft.CanLearn(r) then learn[#learn+1] = o end
    end
  end
  for _, list in ipairs({own, learn}) do
    table.sort(list, function(a, b)
      if a.c ~= b.c then return FIRST[a.c] < FIRST[b.c] end
      if a.r.skill ~= b.r.skill then return (a.r.skill < b.r.skill) == (a.c == "red") end
      return a.r.name < b.r.name
    end)
  end
  tip:AddLine("Used in "..#uses..(#uses == 1 and " recipe" or " recipes")..(#own > 0 and ": "..names(own, 5) or ""), 0.8, 0.8, 0.8, true)
  if #learn > 0 then tip:AddLine("Not learned yet: "..names(learn, 4), 0.8, 0.8, 0.8, true) end
end
-- A recipe scroll says itself what it teaches and whether you know it. This adds what it would do for you, and your other characters.
local function scrollLines(r)
  local out = {}
  if K.skill(r.prof) and not K.known(r) then
    local t, c = FF.Craft.ChanceText(r, K.skill(r.prof))
    if t then out[1] = {"|c"..TINT[c]..t.."|r"} end
  end
  for _, p in ipairs(X.Learners(r)) do out[#out+1] = {p[2] and "|cff4dff4d"..p[1].."|r" or p[1]} end
  return out
end
-- On a Craftsman's Writ: what it asks for and who of you can make it
local function writLines(tip, w)
  local r = FF.Craft.MadeBy(w.item)
  local have = K.count(w.item)
  tip:AddLine("Asks for "..w.n.." x "..K.name(w.item)..(r and " ("..r.prof..(r.skill > 0 and " "..r.skill or "")..")" or "")..(have > 0 and ", you have "..have or ""), 1, 1, 1, true)
  if not r then return end
  local list, none = X.CanCraft(r)
  for _, p in ipairs(list) do
    if p[2] then tip:AddLine(p[1], 0.3, 1, 0.3, true)
    elseif p[2] == false then tip:AddLine(p[1], 1, 0.55, 0.35, true)
    else tip:AddLine(p[1], 0.8, 0.8, 0.8, true) end
  end
  local from = none and FF.Craft.From(r)
  if from then tip:AddLine("Recipe: "..from:sub(1, 1):lower()..from:sub(2), 0.8, 0.8, 0.8, true) end
end
local function addLines(tip, data)
  if not (db and db.icons.tips) or tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
  local id = data and data.id
  if not ok(id) or type(id) ~= "number" then return end
  local on = db.icons
  local uses = on.tipUses and FF.Craft.UsesFor(id) or {}
  local scroll = on.tipUses and FF.Craft.Teaches(id)
  scroll = scroll and scrollLines(scroll) or {}
  local miss, need, have
  if on.tipList then miss, need, have = FF.Craft.Missing(id) end
  local away = on.tipAlts and X.Elsewhere(id)
  local res = on.tipFarm and ui.resourceByItem[id]
  local meat = on.tipFarm and not res and FF.Craft.FoodIn(id)
  local dust = on.tipFarm and FF.Ench.Short(id)
  local gives = on.tipEnch and FF.Ench.Tip(id)
  local writ = on.tipUses and FF.Boxes.writs[id]
  if #uses == 0 and #scroll == 0 and not need and not away and not res and not meat and not dust and not gives and not writ and not FF.Boxes.byId[id] then return end
  tip:AddLine("Satchel & Anvil", 1, 0.82, 0.2)
  if need then
    tip:AddLine(miss > 0 and ("Your list needs %d, you have %d"):format(need, have) or "You have all your list needs", miss > 0 and 1 or 0.3, miss > 0 and 0.45 or 1, miss > 0 and 0.35 or 0.3)
  end
  if writ then writLines(tip, writ) end
  local lock = FF.Boxes.Tip(id)
  if lock then tip:AddLine(lock, 0.8, 0.8, 0.8, true) end
  if away then tip:AddLine("Also "..away, 1, 1, 1, true) end
  for _, l in ipairs(scroll) do tip:AddLine(l[1], 0.8, 0.8, 0.8, true) end
  if #uses > 0 then useLines(tip, uses) end
  if res then tip:AddLine("Farm in "..ui.zoneNames(res, 3), 0.6, 0.85, 0.6, true) end
  if meat then tip:AddLine("Drops in "..meat, 0.6, 0.85, 0.6, true) end
  if dust then tip:AddLine(dust, 0.6, 0.85, 0.6, true) end
  if gives then tip:AddLine(gives, 0.75, 0.65, 1, true) end
end

-- Hover over an enemy: the cloth it drops, or the leather its hide gives
local CLOTH = {2589, 2592, 4306, 4338, 14047, 14256}
local LEATHER = {{2934, 1, 14}, {2318, 5, 25}, {2319, 15, 38}, {4234, 26, 46}, {4304, 35, 58}, {8170, 45, 63}}
local function named(id)
  local icon = GetItemIcon and call(GetItemIcon, id)
  return (ok(icon) and icon and "|T"..icon..":14:14|t " or "")..K.name(id)
end
function X.Mob(npc, name, level)
  local cloth, skins, other, seen = {}, {}, {}, {}
  local key = " "..npc.." "
  for _, id in ipairs(CLOTH) do
    local rate = FF.clothFrom[id]:match(" "..npc..":(%d+) ")
    if rate then cloth[#cloth+1] = {id=id, rate=tonumber(rate)} end
  end
  table.sort(cloth, function(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.id < b.id end)
  local has = {}
  for i, c in ipairs(cloth) do has[c.id] = true; cloth[i] = named(c.id).." "..c.rate.."%" end
  local function add(id)
    if seen[id] or has[id] then return end
    local r = ui.resourceByItem[id]
    seen[id] = true
    local t = not r and other or r.kind == "cloth" and cloth or skins
    if not r and #other >= 5 then return end
    t[#t+1] = named(id)
  end
  -- What you or your guild really skinned from it comes first.
  if name then
    for id in pairs(FF.Boxes.From(name) or {}) do add(id) end
    table.sort(skins)
  end
  local special
  for id, who in pairs(FF.skinExtra) do if who:find(key, 1, true) then special = id end end
  if level and level > 0 and (special or FF.skinnable:find(key, 1, true)) then
    for _, l in ipairs(LEATHER) do if level >= l[2] and level <= l[3] then add(l[1]) end end
  end
  if special then add(special) end
  return cloth[1] and table.concat(cloth, ", "), skins[1] and table.concat(skins, ", "), other[1] and table.concat(other, ", ")
end
local function mobLines(tip, data)
  if not (db and db.icons.tips and db.icons.tipMob) or tip ~= GameTooltip then return end
  local guid = data and data.guid
  if not ok(guid) or type(guid) ~= "string" then return end
  local npc = tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)") or guid:match("^Vehicle%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
  if not npc then return end
  local unit = UnitTokenFromGUID and call(UnitTokenFromGUID, guid)
  if not ok(unit) then unit = "mouseover" end
  local name, level = call(UnitName, unit), call(UnitLevel, unit)
  if not ok(name) or type(name) ~= "string" then name = nil end
  if not ok(level) or type(level) ~= "number" then level = nil end
  local cloth, skins, other = X.Mob(npc, name, level)
  if cloth then tip:AddLine("Drops: "..cloth, 0.6, 0.85, 0.6, true) end
  if skins then tip:AddLine("Skinning: "..skins, 0.6, 0.85, 0.6, true) end
  if other then tip:AddLine("Also dropped: "..other, 0.6, 0.85, 0.6, true) end
  local meat = name and K.skill("Cooking") and FF.Craft.FoodOf(name)
  if meat then tip:AddLine("Cooking: "..meat, 0.6, 0.85, 0.6, true) end
  local gear = db.icons.tipEnch and FF.Ench.EnemyTip(npc)
  if gear then tip:AddLine("Gear to disenchant: "..gear, 0.6, 0.85, 0.6, true) end
end
X.mobLines = mobLines

---------------------------------------------------------------- the vendor button
local shop
-- What this vendor sells that your list still misses: {slot, id, n, price, name}
local function basket()
  local out, sum = {}, 0
  local want = {}
  for _, x in ipairs(FF.Craft.Needs()) do if x.need > x.have then want[x.id] = x.need - x.have end end
  if not next(want) then return out, 0 end
  for i = 1, call(GetMerchantNumItems) or 0 do
    local id = call(GetMerchantItemID, i)
    local n = ok(id) and want[id]
    local info = n and C_MerchantFrame and call(C_MerchantFrame.GetItemInfo, i)
    if type(info) == "table" and ok(info.price) and info.price > 0 and not info.hasExtendedCost and info.isPurchasable ~= false then
      local pack = math.max(1, info.stackCount or 1)
      n = math.ceil(n/pack)*pack
      if info.numAvailable and info.numAvailable >= 0 then n = math.min(n, info.numAvailable*pack) end
      if n > 0 then
        want[id] = nil
        out[#out+1] = {slot=i, id=id, n=n, pack=pack, price=info.price*n/pack, name=info.name or K.name(id)}
        sum = sum + info.price*n/pack
      end
    end
  end
  return out, sum
end
-- Who sells what, for the closest vendor of a material. Not what he only has a few of, and not a robot somebody put down.
local function learnShop()
  if not (MerchantFrame and MerchantFrame:IsShown()) then return end
  local name, kind = call(UnitName, "npc"), call(UnitCreatureType, "npc")
  local map = C_Map and call(C_Map.GetBestMapForUnit, "player")
  local at = ok(map) and call(C_Map.GetPlayerMapPosition, map, "player") or nil -- never false: ok() only stops at nil
  if not ok(name) or not ok(at) or ok(kind) and kind == "Mechanical" then return end
  local x, y = at:GetXY()
  if not ok(x) or not ok(y) then return end
  local items = {}
  for i = 1, call(GetMerchantNumItems) or 0 do
    local id = call(GetMerchantItemID, i)
    local info = ok(id) and C_MerchantFrame and call(C_MerchantFrame.GetItemInfo, i)
    if type(info) == "table" and ok(info.price) and info.price > 0 and not info.hasExtendedCost
      and ((info.numAvailable or -1) < 0 or FF.Craft.Teaches(id)) then items[#items+1] = id end -- recipes are often one of a kind
  end
  FF.Craft.LearnShop(name, me.side == "Horde" and "H" or "A", map, x, y, items)
end
X.LearnShop = learnShop
-- In the empty corner at the bottom left of the vendor's window. A vendor who repairs has his own buttons there: then above the window.
local function placeShop(money)
  local junk, fix = rawget(_G, "MerchantSellAllJunkButton"), rawget(_G, "MerchantRepairAllButton")
  local above = call(rawget(_G, "CanMerchantRepair")) == true or fix and fix:IsShown()
  shop:ClearAllPoints()
  if above then
    shop:SetSize(230, 28); shop:SetPoint("BOTTOM", MerchantFrame, "TOP", 0, 4)
  else
    shop:SetSize(130, 38)
    if junk and junk:IsShown() then shop:SetPoint("RIGHT", junk, "LEFT", -8, 0) else shop:SetPoint("BOTTOMLEFT", MerchantFrame, "BOTTOMLEFT", 12, 32) end
  end
  shop:SetText(above and "Buy what my list needs: "..money or "Buy for my list\n"..money)
end
local function layoutShop()
  if not (MerchantFrame and MerchantFrame:IsShown()) then return end
  local list, sum = {}, 0
  if db.icons.vendor and MerchantFrame.selectedTab ~= 2 then list, sum = basket() end -- 2 = the page to buy things back
  if #list == 0 then if shop then shop:Hide() end return end
  if not shop then
    shop = FF.Button(MerchantFrame, "", 230, 28); shop:Main()
    shop:SetFrameLevel(MerchantFrame:GetFrameLevel() + 20)
    if hooksecurefunc and rawget(_G, "MerchantFrame_Update") then pcall(hooksecurefunc, "MerchantFrame_Update", function()
      -- Only when you switch between buying and buying back. Not after a purchase: the bags have to catch up first, or it could buy twice.
      if MerchantFrame.selectedTab == 2 then shop:Hide() elseif not shop:IsShown() and X.frame then X.frame.shopIn = 0.1 end
    end) end
    X.shop = shop
    shop:SetScript("OnClick", function()
      local now, total = basket()
      if #now == 0 then return end
      if GetMoney and ok(GetMoney()) and GetMoney() < total then ui.say("You need "..FF.Profit.Money(total).." for that.") return end
      for _, x in ipairs(now) do
        local most = call(GetMerchantItemMaxStack, x.slot) or x.pack
        most = math.max(x.pack, math.floor(most/x.pack)*x.pack)
        local left = x.n
        while left > 0 do local n = math.min(left, most); BuyMerchantItem(x.slot, n); left = left - n end
      end
      ui.say("Bought for your list: "..FF.Profit.Money(total)..".")
      shop:Disable() -- until the bags have caught up
    end)
    shop:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine("Still missing for My list")
      for _, x in ipairs(self.list) do GameTooltip:AddDoubleLine(x.n.." x "..x.name, FF.Profit.Money(x.price), 1, 1, 1, 1, 1, 1) end
      GameTooltip:Show()
    end)
    shop:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  shop.list = list
  shop:Enable(); placeShop(FF.Profit.Money(sum)); shop:Show()
end

---------------------------------------------------------------- travel: boats, zeppelins, the tram and portals
-- Where they leave, checked against the routes players mapped in WoW Forever. The game doesn't tell add-ons when the next one comes.
do
local STOPS = {}
-- place = where you are, spot = the dock when it has its own name, to = where it goes, in order
local function add(kind, side, place, zone, x, y, to, note, spot)
  STOPS[#STOPS+1] = {kind=kind, side=side, place=place, zone=zone, x=x/100, y=y/100, to=to, note=note, spot=spot, name=(spot or place).." to "..to[1]}
end
local LOOP = "It sails round in one direction, so the way back is by the other stop."
local BOTH = "Players say both sides can board."
add("Boat", "A", "Menethil Harbor", "Wetlands", 4.7, 63.8, {"Theramore Isle"})
add("Boat", "A", "Theramore Isle", "Dustwallow Marsh", 71.7, 56.7, {"Menethil Harbor"})
add("Boat", "A", "Menethil Harbor", "Wetlands", 4.5, 56.7, {"Southshore", "Auberdine"}, LOOP)
add("Boat", "A", "Southshore", "Hillsbrad Foothills", 50.7, 70.4, {"Auberdine", "Menethil Harbor"}, LOOP)
add("Boat", "A", "Auberdine", "Darkshore", 32.3, 44.1, {"Menethil Harbor", "Southshore"}, LOOP)
add("Boat", "A", "Auberdine", "Darkshore", 30.5, 40.9, {"Stormwind City"})
add("Boat", "A", "Stormwind City", "Stormwind City", 21.8, 56.9, {"Auberdine"}, nil, "Stormwind Harbor")
add("Boat", "A", "Auberdine", "Darkshore", 33.3, 39.8, {"Rut'theran Village"})
add("Boat", "A", "Rut'theran Village", "Teldrassil", 54.8, 97.2, {"Auberdine"})
add("Boat", "A", "Forgotten Coast", "Feralas", 43.1, 42.8, {"Feathermoon Stronghold"})
add("Boat", "A", "Feathermoon Stronghold", "Feralas", 31, 39.5, {"Forgotten Coast"})
add("Boat", nil, "Ratchet", "The Barrens", 63.8, 38.8, {"Booty Bay"})
add("Boat", nil, "Booty Bay", "Stranglethorn Vale", 25.7, 73.1, {"Ratchet"})
add("Boat", nil, "Steamwheedle Port", "Tanaris", 68.6, 23, {"Powderfuse Port"})
add("Boat", nil, "Powderfuse Port", "Riverglades", 80.6, 54.6, {"Steamwheedle Port"})
add("Zeppelin", "H", "Orgrimmar", "Durotar", 51, 13.9, {"Undercity"}, "The tower stands outside the city gate.")
add("Zeppelin", "H", "Undercity", "Tirisfal Glades", 60.6, 58.9, {"Orgrimmar"}, "The tower stands outside the city.")
add("Zeppelin", "H", "Orgrimmar", "Durotar", 50.5, 12.7, {"Grom'gol"}, "The tower stands outside the city gate.")
add("Zeppelin", "H", "Grom'gol", "Stranglethorn Vale", 31.2, 30.4, {"Orgrimmar"})
add("Zeppelin", "H", "Undercity", "Tirisfal Glades", 61.9, 58.9, {"Grom'gol"}, "The tower stands outside the city.")
add("Zeppelin", "H", "Grom'gol", "Stranglethorn Vale", 31.5, 29.1, {"Undercity"})
add("Airship", "A", "Dalaran", "Alterac Mountains", 12.8, 51.2, {"Valanaar"}, "It leaves from the north side of Dalaran. "..BOTH)
add("Airship", "A", "Valanaar", "Zephras Isle", 65.8, 83.8, {"Dalaran"}, "The east dock. "..BOTH)
add("Airship", "H", "Thunder Bluff", "Mulgore", 34.3, 26.1, {"Valanaar"}, "It leaves from the cliffs north-west of the city. "..BOTH, "Skywatcher Plateau")
add("Airship", "H", "Valanaar", "Zephras Isle", 57.7, 81, {"Thunder Bluff"}, "The west dock. You land on Skywatcher Plateau, close to Thunder Bluff. "..BOTH)
add("Tram", "A", "Stormwind City", "Stormwind City", 66.6, 34.7, {"Ironforge"}, "The entrance is in the Dwarven District. A tram comes about every minute.", "Deeprun Tram")
add("Tram", "A", "Ironforge", "Ironforge", 73, 50.2, {"Stormwind City"}, "The entrance is in Tinker Town. A tram comes about every minute.", "Deeprun Tram")
add("Portal", "A", "Dalaran", "Alterac Mountains", 12, 56.2, {"Stormwind City"}, "In the Violet Citadel. It only goes one way.")
add("Portal", "A", "Rut'theran Village", "Teldrassil", 55.9, 89.9, {"Darnassus"}, "Walk into the pink light.")
add("Portal", "A", "Darnassus", "Darnassus", 30.5, 41.5, {"Rut'theran Village"}, "Walk into the pink light. This is the way to the boats.")
X.Stops = STOPS
local ICON = {Boat="Spell_Frost_SummonWaterElemental", Zeppelin="Spell_Nature_Cyclone", Airship="Spell_Nature_Cyclone", Tram="INV_Misc_Gear_01", Portal="Spell_Arcane_PortalStormWind"}
local HOME = {} -- which zone a place lies in
for _, s in ipairs(STOPS) do HOME[s.place] = HOME[s.place] or s.zone end
local function where(place) local z = HOME[place]; return z and z ~= place and place.." ("..z..")" or place end

-- Your own ways to get around: {spell or item, where it brings you}
local SPELLS = {{18960,"Moonglade"}, {556}, {3561,"Stormwind City"}, {3562,"Ironforge"}, {3565,"Darnassus"}, {3567,"Orgrimmar"}, {3563,"Undercity"}, {3566,"Thunder Bluff"}}
local THINGS = {{18984,"Everlook, Winterspring"}, {18986,"Gadgetzan, Tanaris"}}
-- Seconds until you can use it again. Nothing when the game keeps it to itself, as it may in a fight.
local function wait(start, long)
  if not ok(start) or not ok(long) then return end
  return start > 0 and long > 2 and math.max(0, start + long - GetTime()) or 0 -- 1.5 seconds is only the pause after any spell
end
local function own()
  local out, bound = {}, call(rawget(_G, "GetBindLocation"))
  bound = ok(bound) and bound ~= "" and bound or nil
  local cool = C_Container and C_Container.GetItemCooldown
  local a, b = call(cool, 6948)
  out[1] = {mine=true, name="Hearthstone", icon="Interface\\Icons\\INV_Misc_Rune_01", sub=bound and "To "..bound or "No inn set yet", left=wait(a, b), dest="inn",
    about=bound and "Brings you to "..bound..". An innkeeper in another town can change that." or "Ask any innkeeper to make his inn your home."}
  for _, s in ipairs(SPELLS) do
    local good, has = pcall(function() return (C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell)(s[1]) end)
    if good and has == true then
      local i = C_Spell and call(C_Spell.GetSpellCooldown, s[1])
      local to = s[2] or bound or "your inn"
      out[#out+1] = {mine=true, name=C_Spell and call(C_Spell.GetSpellName, s[1]) or "Teleport", icon=C_Spell and call(C_Spell.GetSpellTexture, s[1]) or "Interface\\Icons\\"..ICON.Portal,
        sub="To "..to, dest=s[2] or "inn", left=type(i) == "table" and wait(i.startTime, i.duration) or nil, about="Your own spell. It brings you to "..to.."."}
    end
  end
  for _, t in ipairs(THINGS) do
    local n = C_Item and call(C_Item.GetItemCount, t[1])
    if ok(n) and n > 0 then
      local p, q = call(cool, t[1])
      out[#out+1] = {mine=true, name=FF.Craft.Name(t[1]), icon=K.itemIcon(t[1]), sub="To "..t[2], left=wait(p, q), about="It brings you to "..t[2]..". It's a gnome or goblin machine, so now and then it goes wrong."}
    end
  end
  local cities = me.side == "Horde" and "Orgrimmar, Undercity and Thunder Bluff" or "Stormwind, Ironforge and Darnassus"
  out[#out+1] = {mine=true, name="A mage in your group", icon="Interface\\Icons\\"..ICON.Portal, sub="To "..cities, about="A mage of high enough level can open a portal for your group to "..cities..".\n\nIt costs the mage a Rune of Portals, so a tip is kind."}
  return out
end
X.OwnWays = own
local function letter() return me.side == "Alliance" and "A" or me.side == "Horde" and "H" or nil end
local function spot(s)
  s.map = s.map or ui.mapOf(s.zone)
  s.far = s.map and FF.Nodes.Distance(s) or nil
  return s.far
end
-- The stops in a zone for your side
function X.StopsIn(zone)
  local out = {}
  for _, s in ipairs(STOPS) do if s.zone == zone and (not s.side or not letter() or s.side == letter()) then spot(s); out[#out+1] = s end end
  return out
end
-- What leaves from a zone, one of each kind: {kind, the first of them, where they go}
function X.WaysOut(zone)
  local out, by = {}, {}
  for _, s in ipairs(STOPS) do
    if s.zone == zone and (not s.side or not letter() or s.side == letter()) then
      local w = by[s.kind]
      if not w then w = {kind=s.kind, stop=s, to={}}; by[s.kind] = w; out[#out+1] = w end
      w.to[#w.to+1] = (s.spot or s.place).." to "..table.concat(s.to, " and ")
    end
  end
  return out
end
local function lineup()
  local out, near, far, theirs = {{head="Your own"}}, {}, {}, {}
  for _, x in ipairs(own()) do out[#out+1] = x end
  for _, s in ipairs(STOPS) do
    local d = spot(s)
    local t = s.side and letter() and s.side ~= letter() and theirs or d and near or far
    t[#t+1] = s
  end
  table.sort(near, function(a, b) if a.far ~= b.far then return a.far < b.far end return a.name < b.name end)
  local function byZone(a, b) if a.zone ~= b.zone then return a.zone < b.zone end return a.name < b.name end
  table.sort(far, byZone); table.sort(theirs, byZone)
  for _, g in ipairs({{"Closest first", near}, {#near > 0 and "Further away" or "Boats, zeppelins and portals", far}, {me.side == "Horde" and "For the Alliance" or "For the Horde", theirs}}) do
    if #g[2] > 0 then out[#out+1] = {head=g[1]}; for _, s in ipairs(g[2]) do out[#out+1] = s end end
  end
  return out
end

local list, T, picked
local function line(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(314, 36); ui.hover(b)
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(24, 24); b.icon:SetPoint("LEFT", 6, 0); b.edge = FF.Frame(b, b.icon, 2)
  b.name = ui.write(b, "GameFontNormalSmall", 200); b.name:SetPoint("TOPLEFT", 37, -5); b.name:SetWordWrap(false)
  b.sub = ui.write(b, "GameFontNormalSmall", 200, ui.FADED); b.sub:SetPoint("TOPLEFT", 37, -19); b.sub:SetWordWrap(false)
  b.head = ui.write(b, "GameFontNormalSmall", 300, ui.FADED); b.head:SetPoint("BOTTOMLEFT", 8, 6)
  b.right = ui.write(b, "GameFontNormalSmall", 72); b.right:SetPoint("LEFT", 238, 0); b.right:SetJustifyH("RIGHT")
  b:SetScript("OnClick", function(self) picked = self.x; ui.refresh() end)
  return b
end
local function tracked(s) local g = me.goal; return g and not g.route and g.name == s.name and g.map == s.map or false end
function X.OpenTravel(s)
  picked = s
  local at
  if s then for i, x in ipairs(lineup()) do if x == s then at = i end end end
  ui.open("travel", at)
end
local function build(W)
  T = CreateFrame("Frame", nil, W.right); T:SetAllPoints()
  T.body = ui.write(T, "GameFontNormalSmall", 326); T.body:SetPoint("TOPLEFT", 18, -92)
  T.on = ui.write(T, "GameFontNormal", 326); T.on:SetText("From there")
  T.next = {}
  T.track = FF.Button(T, "", 114, 24); T.track:SetPoint("BOTTOMLEFT", 113, 12)
  T.track:SetScript("OnClick", function()
    if tracked(picked) then return FF.Nodes.Untrack() end
    me.goal = {map=picked.map, x=picked.x, y=picked.y, name=picked.name, zone=picked.zone}
    FF.Nodes.Mark(picked.map, picked.x*100, picked.y*100, picked.name, true); FF.Nodes.Retarget(); ui.refresh()
  end)
  T.map = FF.Button(T, "Open map", 96, 24); T.map:SetPoint("BOTTOMLEFT", 14, 12)
  T.map:SetScript("OnClick", function() FF.Nodes.Mark(picked.map, picked.x*100, picked.y*100, picked.name) end)
end
function X.HideTravel() if T then T:Hide() end end
local function onward(i)
  local b = T.next[i]
  if not b then
    b = CreateFrame("Button", nil, T); T.next[i] = b
    b:SetSize(326, 26); ui.hover(b); b.sel:Hide()
    b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 5, 0); FF.Frame(b, b.icon, 2)
    b.name = ui.write(b, "GameFontNormalSmall", 290); b.name:SetPoint("LEFT", 30, 0); b.name:SetWordWrap(false)
    b:SetScript("OnClick", function(self) X.OpenTravel(self.x) end)
  end
  return b
end
function X.ShowTravel()
  local W = ui.window()
  if not T then build(W) end
  W.heading:SetText("Travel")
  local all = lineup()
  if not picked then for _, x in ipairs(all) do if x.kind and not picked then picked = x end end end
  -- Your own lines are made anew each time: find the same one again.
  if picked.mine then for _, x in ipairs(all) do if x.mine and x.name == picked.name then picked = x end end end
  list = list or FF.List(W.left, 38, 1, line)
  list:Set(#all, 50, 478, function(b, i)
    local x = all[i]
    b.x = x; b:EnableMouse(not x.head); b.head:SetText(x.head or ""); b.sel:SetShown(x == picked)
    b.icon:SetShown(not x.head); b.edge:SetShown(not x.head); b.name:SetText(x.name or ""); b.right:SetText("")
    if x.head then b.sub:SetText("") return end
    b.icon:SetTexture(x.icon or "Interface\\Icons\\"..ICON[x.kind])
    b.sub:SetText(x.sub or x.kind..", "..x.zone..(x.to[2] and ", then "..x.to[2] or ""))
    if x.mine then b.right:SetText(x.left == 0 and "|cff146b1aReady|r" or x.left and "|cff9c1c10"..span(x.left).."|r" or "")
    elseif x.far then b.right:SetText(FF.Far(x.far, 10)) end
  end, FF.Start())
  -- the right page
  local s = picked
  T:Show(); W.icon:SetTexture(s.icon or "Interface\\Icons\\"..ICON[s.kind]); W.icon:Show()
  W.title:SetText(s.spot or s.place or s.name)
  local n = 0
  if s.mine then
    W.info:SetText(s.left == 0 and "Ready to use" or s.left and "Ready in "..span(s.left) or "")
    T.body:SetText(s.about)
  else
    W.info:SetText(s.kind.." to "..s.to[1].."\n"..(s.zone ~= s.place and s.zone..", " or "")..(s.far and FF.Far(s.far, 10).." away" or "on another continent"))
    local t = {"You arrive in "..where(s.to[1])..(s.to[2] and ". Stay on board and the next stop is "..where(s.to[2]) or "").."."}
    if s.note then t[#t+1] = s.note end
    if s.kind ~= "Tram" and s.kind ~= "Portal" then t[#t+1] = "One comes about every 4 to 7 minutes." end
    T.body:SetText(table.concat(t, "\n\n"))
    for _, o in ipairs(STOPS) do
      if o.place == s.to[1] and o.to[1] ~= s.place and (not o.side or not letter() or o.side == letter() or o.side == s.side) and n < 5 then
        n = n + 1
        local b = onward(n)
        b.x = o; b.icon:SetTexture("Interface\\Icons\\"..ICON[o.kind]); b.name:SetText(o.kind.." to "..o.to[1])
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", T.on, "BOTTOMLEFT", -4, -6 - (n-1)*27); b:Show()
      end
    end
    T.on:ClearAllPoints(); T.on:SetPoint("TOPLEFT", T.body, "BOTTOMLEFT", 0, -16)
  end
  T.on:SetShown(n > 0)
  for i = n + 1, #T.next do T.next[i]:Hide() end
  T.map:SetShown(s.map ~= nil); T.track:SetShown(s.map ~= nil and (s.far ~= nil or tracked(s)))
  T.track:SetText(s.map and tracked(s) and "Stop tracking" or "Show arrow")
end
-- For the search box: a place it leaves from or goes to
function X.FindTravel(q, put)
  for _, s in ipairs(STOPS) do
    if (s.name:lower():find(q, 1, true) or s.kind:lower():find(q, 1, true)) and (not s.side or not letter() or s.side == letter()) then
      put("Interface\\Icons\\"..ICON[s.kind], s.name, s.kind..", "..s.zone, function() X.OpenTravel(s) end)
    end
  end
end
X.TravelIcon = function(s) return "Interface\\Icons\\"..ICON[s.kind] end
end

---------------------------------------------------------------- reputations, on a zone's page
-- Faction numbers are from AllTheThings; how to earn it is from original Classic and what players wrote down in WoW Forever.
do
local REPS = {}
-- id, name, side, zones, how, {who sells, zone, x, y}
local function rep(id, name, side, zones, how, seller) REPS[#REPS+1] = {id=id, name=name, side=side, zones=zones, how=how, seller=seller and {name=seller[1], zone=seller[2], x=seller[3]/100, y=seller[4]/100}} end
rep(92, "Gelkis Clan Centaur", nil, {"Desolace"}, "Kill Magram centaurs, do their quests and hand in Carved Centaur Totems. All of it costs you standing with the Magram, so pick one clan.", {"Molkar", "Desolace", 35.6, 92})
rep(93, "Magram Clan Centaur", nil, {"Desolace"}, "Kill Gelkis centaurs, do their quests and hand in Carved Centaur Totems. All of it costs you standing with the Gelkis, so pick one clan.", {"Gorhak", "Desolace", 66.2, 79.4})
rep(369, "Gadgetzan", nil, {"Tanaris"}, "Kill the Southsea pirates at Lost Rigger Cove, and do quests in Gadgetzan. The other goblin towns like you a bit more too.", {"Rettrick", "Tanaris", 51.6, 28.6})
rep(470, "Ratchet", nil, {"The Barrens"}, "Kill the Southsea pirates on the Merchant Coast, and do quests in Ratchet. The other goblin towns like you a bit more too.", {"Winklespark", "The Barrens", 62.4, 37.6})
rep(21, "Booty Bay", nil, {"Stranglethorn Vale"}, "Kill Bloodsail pirates, and do quests in Booty Bay. The other goblin towns like you a bit more too.", {"Gezzy Gunkgear", "Stranglethorn Vale", 28.2, 74.8})
rep(577, "Everlook", nil, {"Winterspring"}, "Quests in Everlook. No enemy gives it directly, but you get a part of what you earn with the other goblin towns.", {"Zippie Fizzbolt", "Winterspring", 61.4, 38.4})
rep(87, "Bloodsail Buccaneers", nil, {"Stranglethorn Vale"}, "Kill the guards of Booty Bay. All goblin towns will hate you for it.")
rep(576, "Timbermaw Hold", nil, {"Felwood", "Winterspring", "Azshara"}, "Kill Deadwood furbolgs in Felwood and Winterfall furbolgs in Winterspring. Hand in the feathers and spirit beads they drop. Leave the Timbermaw alone.", {"Meilosh", "Felwood", 65.4, 2.8})
rep(589, "Wintersaber Trainers", "A", {"Winterspring"}, "Quests of Rivern Frostwind that you can do again and again.", {"Rivern Frostwind", "Winterspring", 49.8, 9.8})
rep(2819, "The Watchers", nil, {"Winterspring"}, "Enemies and bosses in The Barrow Deeps, and a quest.")
rep(529, "Argent Dawn", nil, {"Western Plaguelands", "Eastern Plaguelands"}, "Kill undead in the Plaguelands, hand in Scourgestones (wear an Argent Dawn trinket to get them) and do quests.")
rep(609, "Cenarion Circle", nil, {"Silithus", "Moonglade"}, "Quests at Cenarion Hold, and Twilight cultists in Silithus.", {"Vargus", "Silithus", 51.2, 38.8})
rep(910, "Brood of Nozdormu", nil, {"Silithus", "Tanaris"}, "In original Classic: the raids of Ahn'Qiraj and what you hand in for them.", {"Anachronos", "Tanaris", 65.2, 50})
rep(749, "Hydraxian Waterlords", nil, {"Azshara"}, "In original Classic: elementals in Silithus and the Eastern Plaguelands, and Molten Core.", {"Duke Hydraxis", "Azshara", 79.2, 73.4})
rep(630, "Ravasaur Trainers", "H", {"Un'Goro Crater"}, "Meat you can hand in again and again, from level 58.")
rep(809, "Shen'dralar", nil, {"Shen'dralas", "Feralas"}, "Quests and librams in Dire Maul.")
rep(59, "Thorium Brotherhood", nil, {"Searing Gorge", "Burning Steppes"}, "Quests and materials you hand in at Thorium Point. Their best recipes are inside Blackrock Depths.")
rep(471, "Wildhammer Clan", "A", {"The Hinterlands"}, "Kill Witherbark and Vilebranch trolls, and do quests at Aerie Peak.")
rep(349, "Ravenholdt", nil, {"Hillsbrad Foothills", "Alterac Mountains", "Arathi Highlands"}, "Kill members of the Syndicate. Rogues also get quests and can hand in Heavy Junkboxes.")
rep(70, "Syndicate", nil, {"Hillsbrad Foothills", "Alterac Mountains"}, "In original Classic: kill members of Ravenholdt, who will then hate you.")
rep(270, "Zandalar Tribe", nil, {"Stranglethorn Vale"}, "In original Classic: Zul'Gurub, and the coins and bijous you find there.", {"Rin'wosho the Trader", "Stranglethorn Vale", 15, 16})
rep(2747, "Barkskin Burrow", nil, {"Mount Hyjal"}, "They start out hating you. Do Brerufa's quests, then hand in Deadwood Tribal Beads, 8 at a time.", {"Brerufa", "Mount Hyjal", 20.6, 71.7})
rep(2765, "Guardians of Hyjal", nil, {"Mount Hyjal"}, "Quests in Mount Hyjal, then the Hyjal Summit raid.", {"Rhylin Stonethorn", "Mount Hyjal", 70.6, 51.2})
rep(2827, "Powderfuse", nil, {"Riverglades"}, "Quests around Powderfuse Port.", {"Friz Frazzlespark", "Riverglades", 77, 52.8})
rep(2782, "Bolder'ok Clan", "H", {"Riverglades"}, "Quests at Bolder'ok.", {"Dorb", "Riverglades", 63.8, 17})
rep(2826, "Brotherhood of the Horse", "A", {"Riverglades"}, "Quests around Sunnyglade and Farholde Keep.")
rep(2758, "Nightclaw Druids", nil, {"Zephras Isle"}, "Quests in Shadowgale Forest, and Al'Aketh ears you can keep handing in.")
rep(2779, "High Order", "A", {"Zephras Isle", "Alterac Mountains"}, "Quests on Zephras Isle, then cloth you hand in at Dalaran.", {"Belanaa Windveil", "Alterac Mountains", 11.6, 57.4})
rep(2778, "Windshapers", "H", {"Zephras Isle", "Mulgore"}, "Quests on Zephras Isle, then cloth you hand in at Skywatcher Plateau.", {"Oura Stormspinner", "Mulgore", 34.2, 22.4})
rep(2740, "Kirin Tor", "A", {"Alterac Mountains"}, "Quests in Dalaran and in dungeons. From level 48 you can hand in motes.", {"Archmage Alvareaux", "Alterac Mountains", 14, 63.2})
rep(2787, "Earthen Ring", "H", {"Mulgore"}, "Quests in Mulgore, Orgrimmar and dungeons. From level 48 you can hand in motes.", {"Sutara Plainstalker", "Mulgore", 34.4, 22.8})
rep(2586, "Azeroth Commerce Authority", "A", {"Redridge Mountains"}, "Craftsman's Writs. Hover over one to see which of your characters can make the item.", {"Tamelyn Aldridge", "Redridge Mountains", 10.4, 71.4})
rep(2587, "Durotar Supply and Logistics", "H", {"The Barrens"}, "Craftsman's Writs. Hover over one to see which of your characters can make the item.", {"Gishah", "The Barrens", 49.4, 29.4})
rep(730, "Stormpike Guard", "A", {"Alterac Mountains"}, "The Alterac Valley battleground.")
rep(729, "Frostwolf Clan", "H", {"Alterac Mountains"}, "The Alterac Valley battleground.")
rep(509, "The League of Arathor", "A", {"Arathi Highlands"}, "The Arathi Basin battleground.")
rep(510, "The Defilers", "H", {"Arathi Highlands"}, "The Arathi Basin battleground.")
rep(890, "Silverwing Sentinels", "A", {"Ashenvale"}, "The Warsong Gulch battleground.")
rep(889, "Warsong Outriders", "H", {"Ashenvale", "The Barrens"}, "The Warsong Gulch battleground.")
rep(909, "Darkmoon Faire", nil, {"Elwynn Forest", "Mulgore"}, "Things you hand in while the faire is in town.")
rep(72, "Stormwind", "A", {"Stormwind City", "Elwynn Forest", "Westfall", "Redridge Mountains", "Duskwood"}, "Quests for Stormwind, and cloth you hand in there.")
rep(47, "Ironforge", "A", {"Ironforge", "Dun Morogh", "Loch Modan", "Wetlands"}, "Quests for Ironforge, and cloth you hand in there.")
rep(54, "Gnomeregan Exiles", "A", {"Ironforge", "Dun Morogh"}, "Quests of the gnomes, and cloth you hand in at Ironforge.")
rep(69, "Darnassus", "A", {"Darnassus", "Teldrassil", "Darkshore", "Ashenvale"}, "Quests for Darnassus, and cloth you hand in there.")
rep(76, "Orgrimmar", "H", {"Orgrimmar", "Durotar", "The Barrens"}, "Quests for Orgrimmar, and cloth you hand in there.")
rep(530, "Darkspear Trolls", "H", {"Orgrimmar", "Durotar"}, "Quests of the trolls, and cloth you hand in at Orgrimmar.")
rep(81, "Thunder Bluff", "H", {"Thunder Bluff", "Mulgore"}, "Quests for Thunder Bluff, and cloth you hand in there.")
rep(68, "Undercity", "H", {"Undercity", "Tirisfal Glades", "Silverpine Forest"}, "Quests for the Undercity, and cloth you hand in there.")
X.Reps = REPS

local LABEL = {"Hated", "Hostile", "Unfriendly", "Neutral", "Friendly", "Honored", "Revered", "Exalted"}
local INKS = {"ff9c1c10", "ff9c1c10", "ff9c1c10", "ff995c00", "ff146b1a", "ff146b1a", "ff146b1a", "ff146b1a"}
local function thousands(n) return n >= 1000 and ("%d,%03d"):format(math.floor(n/1000), n % 1000) or tostring(n) end
-- How they feel about you: {the word, how far into it, how long it is, 1 (hated) to 8 (exalted), the game's own name for them}
function X.Standing(id)
  local d = call(C_Reputation and C_Reputation.GetFactionDataByID, id)
  if not ok(d) or type(d) ~= "table" or not ok(d.reaction) or not LABEL[d.reaction] then return end
  local at, low, high = d.currentStanding, d.currentReactionThreshold, d.nextReactionThreshold
  if not (ok(at) and ok(low) and ok(high)) then at, low, high = nil, nil, nil end
  local word = rawget(_G, "FACTION_STANDING_LABEL"..d.reaction)
  return {type(word) == "string" and word or LABEL[d.reaction], at and at - low, high and d.reaction < 8 and high - low or nil, d.reaction, ok(d.name) and d.name ~= "" and d.name or nil}
end
function X.RepsIn(zone)
  local out, side = {}, me.side == "Alliance" and "A" or me.side == "Horde" and "H"
  for _, r in ipairs(REPS) do
    if not r.side or not side or r.side == side then for _, z in ipairs(r.zones) do if z == zone then out[#out+1] = r break end end end
  end
  return out
end
local rows, note, ear = {}, nil, nil
function X.HideReps() for _, b in ipairs(rows) do b:Hide() end if note then note:Hide() end end
local function row(i)
  local b = rows[i]
  if b then return b end
  b = CreateFrame("Frame", nil, ui.window().scroll.child); rows[i] = b; b:SetWidth(312)
  b.name = ui.write(b, "GameFontNormal", 144); b.name:SetPoint("TOPLEFT", 4, -4); b.name:SetWordWrap(false)
  b.back = b:CreateTexture(nil, "BORDER"); FF.Fill(b.back, FF.look.track); b.back:SetSize(304, 7); b.back:SetPoint("TOPLEFT", 4, -24)
  b.done = b:CreateTexture(nil, "ARTWORK"); FF.Fill(b.done, FF.look.bar); b.done:SetHeight(5); b.done:SetPoint("TOPLEFT", 5, -25)
  b.word = ui.write(b, "GameFontNormalSmall", 158); b.word:SetPoint("TOPLEFT", 150, -6); b.word:SetJustifyH("RIGHT"); b.word:SetWordWrap(false)
  b.how = ui.write(b, "GameFontNormalSmall", 304, ui.FADED); b.how:SetPoint("TOPLEFT", 4, -38)
  b.go = CreateFrame("Button", nil, b); b.go:SetSize(306, 20); ui.hover(b.go); b.go.sel:Hide()
  b.go.name = ui.write(b.go, "GameFontNormalSmall", 300); b.go.name:SetPoint("LEFT", 4, 0); b.go.name:SetWordWrap(false)
  b.go:SetScript("OnClick", function(self)
    local s = self.seller
    if me.goal and not me.goal.route and me.goal.name == s.name then return FF.Nodes.Untrack() end
    me.goal = {map=s.map, x=s.x, y=s.y, name=s.name, zone=s.zone}
    FF.Nodes.Mark(s.map, s.x*100, s.y*100, s.name, true); FF.Nodes.Retarget(); ui.refresh()
  end)
  return b
end
function X.ShowReps(zone, top)
  if not ear then -- while you're farming, the bars move along
    ear = CreateFrame("Frame"); ear:Hide(); pcall(ear.RegisterEvent, ear, "UPDATE_FACTION"); X.repEar, ear.left = ear, 0
    ear:SetScript("OnEvent", function(self) if rows[1] and rows[1]:IsVisible() then self.left = 0.5; self:Show() end end)
    ear:SetScript("OnUpdate", function(self, dt)
      self.left = self.left - dt
      if self.left <= 0 then self:Hide(); if rows[1] and rows[1]:IsVisible() then ui.refresh() end end
    end)
  end
  local list, y = X.RepsIn(zone), 0
  for i, r in ipairs(list) do
    local b, s = row(i), X.Standing(r.id)
    b.name:SetText(s and s[5] or r.name)
    b.word:SetText(not s and "Not met yet" or "|c"..INKS[s[4]]..s[1].."|r"..(s[2] and s[3] and "  "..thousands(s[2]).." / "..thousands(s[3]) or ""))
    local part = s and (s[3] and s[2] and s[2]/math.max(1, s[3]) or s[4] == 8 and 1) or 0
    b.done:SetWidth(math.max(1, 302*math.max(0, math.min(1, part)))); b.done:SetShown(part > 0)
    b.how:SetText(r.how)
    local h, q = 38 + b.how:GetStringHeight() + 4, r.seller
    if q then
      q.map = q.map or ui.mapOf(q.zone)
      local far = q.map and FF.Nodes.Distance(q)
      local on = me.goal and not me.goal.route and me.goal.name == q.name
      b.go.seller = q; b.go.name:SetText("|c"..GREEN..q.name.."|r"..(q.zone ~= zone and ", "..q.zone or "")..(far and ", "..FF.Far(far, 10) or "")..(on and ". Click to stop" or q.map and ". Click for the arrow" or ""))
      b.go:ClearAllPoints(); b.go:SetPoint("TOPLEFT", 0, -h); h = h + 20
    end
    b.go:SetShown(q ~= nil and q.map ~= nil)
    b:SetHeight(h); b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, -y); b:Show(); y = y + h + 12
  end
  note = note or ui.write(ui.window().scroll.child, "GameFontNormalSmall", 304, ui.FADED)
  note:SetText(#list == 0 and "I don't know a reputation you can earn here." or "How to earn it comes from original Classic and from other players, so some of it can be different now.")
  note:ClearAllPoints(); note:SetPoint("TOPLEFT", 4, -y - 2); note:Show()
  ui.fit(y + note:GetStringHeight() + 10, top)
end
end

---------------------------------------------------------------- the fastest way to a zone
-- Tries everything at once: your hearthstone and own teleports, the flight points you have, boats, portals, and your own legs.
-- Times are estimates. While you travel it's worked out again every few seconds from where you stand, so the next step is always right.
do
local WALK, DETOUR = 7, 1.3 -- yards a second on foot; roads are longer than a straight line
local SAIL = {Boat=255, Zeppelin=255, Airship=255, Tram=120, Portal=15} -- waiting, the ride and the loading screen
-- Places you can't simply walk into. The rest of a continent hangs together.
local APART = {Winterspring="winter", Moonglade="moon", ["Mount Hyjal"]="hyjal", ["Shen'dralas"]="shen", Darnassus="tree", ["Zephras Isle"]="zephras"}
local GATES = { -- from, to, what it's called, seconds
  {{"Felwood", 65, 8}, {"Winterspring", 27.7, 34.4}, "Timbermaw tunnel", 60},
  {{"Felwood", 65, 8}, {"Moonglade", 35.7, 72.4}, "Timbermaw tunnel", 60},
  {{"Moonglade", 35.7, 72.4}, {"Winterspring", 27.7, 34.4}, "Timbermaw tunnel", 45},
  {{"Winterspring", 51, 83.5}, {"Mount Hyjal", 86, 73.5}, "tunnel at the end of Darkwhisper Gorge", 30},
  {{"Desolace", 60, 90}, {"Shen'dralas", 21.2, 22.4}, "Valley of Bones", 60},
}
local INNS = {["Stormwind City"]={"Stormwind City", 60.4, 75.3}, ["Trade District"]={"Stormwind City", 60.4, 75.3}, ["Ironforge"]={"Ironforge", 18.2, 51.4}, ["The Commons"]={"Ironforge", 18.2, 51.4}, ["Darnassus"]={"Darnassus", 67.4, 15.7},
  ["Craftsmen's Terrace"]={"Darnassus", 67.4, 15.7}, ["Orgrimmar"]={"Orgrimmar", 54.1, 68.4}, ["Valley of Strength"]={"Orgrimmar", 54.1, 68.4}, ["Thunder Bluff"]={"Thunder Bluff", 45.8, 64.7}, ["Undercity"]={"Undercity", 67.7, 37.9}, ["The Trade Quarter"]={"Undercity", 67.7, 37.9}}
local PORT = {["Moonglade"]={56.2, 32.4}, ["Stormwind City"]={50, 86.9}, ["Ironforge"]={25.6, 8.6}, ["Darnassus"]={40.5, 81.7}, ["Orgrimmar"]={38.6, 85.7}, ["Undercity"]={84.7, 16.3}, ["Thunder Bluff"]={22.2, 16.9}}
local worlds, known = {}, 0
local function world(p) -- which land and where on it, in yards
  local key = p.map and p.map..":"..p.x..":"..p.y
  if not key then return end
  if worlds[key] == nil then
    known = known + 1
    if known > 1500 then wipe(worlds); known = 1 end -- your own spots pile up
    local land, v
    if C_Map.GetWorldPosFromMapPos and CreateVector2D then land, v = call(C_Map.GetWorldPosFromMapPos, p.map, CreateVector2D(p.x, p.y)) end
    worlds[key] = ok(land) and ok(v) and ok(v.x) and ok(v.y) and {land, v.x, v.y} or nil -- no answer yet: ask again next time
  end
  local w = worlds[key]
  if w then return w[1], w[2], w[3] end
end
function X.Spot(zone, x, y) local map = ui.mapOf(zone); if map then return world({map=map, x=x, y=y}) end end
function X.Land(map) return (world({map=map, x=0.5, y=0.5})) end
local function partOf(zone, name, x, y)
  if zone == "Teldrassil" then return (name and name:find("^Rut'theran") or y and y > 0.86) and "rut" or "tree" end
  if zone == "Feralas" and (name and name:find("^Feathermoon") or not name and x and x < 0.36) then return "feather" end
  return APART[zone] or "open"
end
-- A place on the way: {name=, zone=, map=, x=, y=, part=, land=, n=, w=}
local function node(name, zone, x, y, map)
  local p = {name=name, zone=zone, x=x, y=y, map=map or ui.mapOf(zone), part=partOf(zone, name, x, y)}
  p.land, p.n, p.w = world(p)
  if not p.land then return end
  return p
end
local function yards(a, b) return math.sqrt((a.n - b.n)^2 + (a.w - b.w)^2) end
local function linked(a, b) return a.land == b.land and a.part == b.part end
-- Where you walk from one zone into the next: zone, x, y, zone, x, y, by way of. Without a second spot it's the same place on both maps.
local ROADS = {
  {"Durotar", 34, 42, "The Barrens", 62.5, 19.2, "over the bridge"},
  {"The Barrens", 44, 59, "Mulgore", 69, 60.5}, {"The Barrens", 48.5, 5.5, "Ashenvale", 68.5, 86.5},
  {"The Barrens", 36, 27.5, "Stonetalon Mountains", 82, 97}, {"The Barrens", 49.8, 78.3, "Dustwallow Marsh", 28.5, 47.5},
  {"The Barrens", 44, 92, "Thousand Needles", 32, 23.5, "by the Great Lift", 40, "Horde"},
  {"Thousand Needles", 8, 14, "Feralas", 89.5, 43}, {"Thousand Needles", 75.5, 94, "Tanaris", 51, 21},
  {"Tanaris", 27, 53, "Un'Goro Crater", 70, 78}, {"Un'Goro Crater", 29, 22, "Silithus", 83, 20},
  {"Feralas", 44.5, 8, "Desolace", 43, 95}, {"Desolace", 54, 5, "Stonetalon Mountains", 30, 80},
  {"Stonetalon Mountains", 78.2, 42.8, "Ashenvale", 42.3, 71.1, "through the Talondeep Path"},
  {"Ashenvale", 29, 14, "Darkshore", 43.5, 95}, {"Ashenvale", 55.8, 29, "Felwood", 54.5, 92}, {"Ashenvale", 94.5, 47, "Azshara", 10, 76},
  {"Durotar", 45.5, 12, "Orgrimmar"}, {"Mulgore", 39, 29, "Thunder Bluff", nil, nil, "by the lift", 25},
  {"Tirisfal Glades", 54, 74, "Silverpine Forest", 67, 4}, {"Tirisfal Glades", 83.5, 70, "Western Plaguelands", 28, 57.5}, {"Tirisfal Glades", 61.9, 65, "Undercity"},
  {"Silverpine Forest", 66.5, 79, "Hillsbrad Foothills", 14, 46}, {"Hillsbrad Foothills", 55, 13, "Alterac Mountains", 53, 73},
  {"Hillsbrad Foothills", 84.5, 32, "The Hinterlands", 6, 62}, {"Hillsbrad Foothills", 80, 57, "Arathi Highlands", 20.5, 29.5, "through Thoradin's Wall"},
  {"Alterac Mountains", 81, 34, "Western Plaguelands", 43.5, 87}, {"Western Plaguelands", 69.5, 50.5, "Eastern Plaguelands", 9, 67, "over the bridge"},
  {"Arathi Highlands", 45.5, 89, "Wetlands", 51, 7, "over the Thandol Span"}, {"Wetlands", 53.8, 70.3, "Loch Modan", 25.4, 10, "through Dun Algaz"},
  {"Loch Modan", 20.5, 62.5, "Dun Morogh", 86, 51, "by the South Gate Pass"}, {"Loch Modan", 19, 17, "Dun Morogh", 84, 31, "by the North Gate Pass"},
  {"Dun Morogh", 53, 35, "Ironforge"}, {"Loch Modan", 47, 79, "Badlands", 51, 14}, {"Badlands", 6, 61, "Searing Gorge", 89, 72},
  {"Searing Gorge", 34.8, 84, "Burning Steppes", 29.4, 38.3, "through Blackrock Mountain"}, {"Burning Steppes", 78, 77, "Redridge Mountains", 46.5, 11},
  {"Redridge Mountains", 44.8, 9.8, "Riverglades", 16.3, 69, "by the right fork"}, {"Redridge Mountains", 66.4, 18.6, "Riverglades", 25.3, 72.8, "by the Redridge Pass"},
  {"Badlands", 54.8, 92.5, "Riverglades", 32, 30.2},
  {"Redridge Mountains", 8.5, 73, "Elwynn Forest", 95, 72.5}, {"Redridge Mountains", 8, 89, "Duskwood", 94, 11}, {"Elwynn Forest", 32.2, 49.7, "Stormwind City"},
  {"Elwynn Forest", 21, 80, "Westfall", 61, 18, "over the bridge"}, {"Westfall", 68, 64, "Duskwood", 8, 63.5, "over the bridge"},
  {"Duskwood", 44.5, 88, "Stranglethorn Vale", 40, 3.5}, {"Duskwood", 89, 41, "Deadwind Pass", 32, 35.5},
  {"Deadwind Pass", 59.5, 41, "Swamp of Sorrows", 6, 60}, {"Swamp of Sorrows", 33.5, 67, "Blasted Lands", 52, 10},
}
local roads, roadAt, onRoads -- resolved; onRoads[zone] = its ways out are known
local function doorList()
  if roads and roadAt == (db.doorsAt or 0) then return roads end
  local list, all = {}, true
  onRoads = {}
  local function add(za, xa, ya, zb, xb, yb, via, wait, guard, ma, mb)
    local a = node(za, za, xa, ya, ma)
    local b = xb and node(zb, zb, xb, yb, mb) or a and {name=zb, zone=zb, x=a.x, y=a.y, map=a.map, part=partOf(zb), land=a.land, n=a.n, w=a.w}
    if not a or not b or a.land ~= b.land then all = false return end
    list[#list+1] = {a=a, b=b, via=via, wait=wait or 0, guard=guard}
    onRoads[za], onRoads[zb] = true, true
  end
  local own = {}
  for _, d in ipairs(db.doors or {}) do own[#own+1] = {d=d, a=node(d[1], d[1], d[3], d[4], d[2]), b=node(d[5], d[5], d[7], d[8], d[6])} end
  for _, r in ipairs(ROADS) do
    -- A crossing you walked yourself close to it is better than the book's.
    local near_
    local p = node(r[1], r[1], r[2]/100, r[3]/100)
    for _, o in ipairs(own) do
      if p and o.a and o.b and (o.d[1] == r[1] and o.d[5] == r[4] or o.d[5] == r[1] and o.d[1] == r[4]) and yards(p, o.a) < 350 and not r[7] then near_ = true end
    end
    if not near_ then add(r[1], r[2]/100, r[3]/100, r[4], r[5] and r[5]/100, r[6] and r[6]/100, r[7], r[8], r[9]) end
  end
  for _, o in ipairs(own) do local d = o.d; add(d[1], d[3], d[4], d[5], d[7], d[8], nil, nil, nil, d[2], d[6]) end
  if all then roads, roadAt = list, db.doorsAt or 0 end
  return list
end
X.Roads = doorList
-- You walked from one zone into another: that's a way through. a, b = {zone=, map=, x=, y=, land=, n=, w=}, just before and just after
function X.LearnDoor(a, b)
  if a.zone == b.zone or a.land ~= b.land or yards(a, b) > 60 then return end
  db.doors = db.doors or {}
  local pair = 0
  for _, d in ipairs(db.doors) do
    if d[1] == a.zone and d[5] == b.zone or d[1] == b.zone and d[5] == a.zone then
      pair = pair + 1
      local p = node(d[1], d[1], d[3], d[4], d[2])
      if p and yards(p, a) < 200 then return end
    end
  end
  if pair >= 4 or #db.doors >= 300 then return end
  local function r(v) return math.floor(v*10000 + 0.5)/10000 end
  table.insert(db.doors, {a.zone, a.map, r(a.x), r(a.y), b.zone, b.map, r(b.x), r(b.y)})
  db.doorsAt = (db.doorsAt or 0) + 1
end
local before
local function watchDoors() -- once a second: only on your own feet or mount, not on a boat, a tram, in the water or in the air
  local map, x, y = FF.Nodes.Position()
  local zone = map and ui.zoneOf(map)
  local speed = call(GetUnitSpeed, "player")
  local function yes(f) local v = call(rawget(_G, f), "player"); return v ~= nil and (not ok(v) or v == true) end
  if not zone or not ok(speed) or (speed or 0) <= 0 or yes("UnitOnTaxi") or yes("IsSwimming") or yes("IsFlying") or yes("UnitIsDeadOrGhost") then before = nil return end
  local now_ = {zone=zone, map=map, x=x, y=y}
  now_.land, now_.n, now_.w = world(now_)
  if before and before.land and now_.land and before.zone ~= zone then X.LearnDoor(before, now_) end
  before = now_
end
X.WatchDoors = watchDoors
local function has(spell) return call(C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell, spell) == true end
local owns -- a mount: once found it stays
local function mounted() -- do you have a mount?
  if me.ride or owns == me then return true end
  if call(rawget(_G, "IsMounted")) == true then owns = me return true end
  local lv = UnitLevel("player")
  if not ok(lv) or lv < 40 then return false end
  for _, id in ipairs({33388, 33391, 5784, 23161, 13819, 23214}) do if has(id) then owns = me return true end end -- riding, and the mounts of warlocks and paladins
  local j = rawget(_G, "C_MountJournal")
  local ids = j and j.GetMountIDs and call(j.GetMountIDs)
  if ok(ids) and type(ids) == "table" then
    for _, id in ipairs(ids) do
      local good, got = pcall(function() return (select(11, j.GetMountInfoByID(id))) end)
      if good and ok(got) and got == true then owns = me return true end
    end
  end
  return false
end
local FEET = { -- how you get along over land: what to say, picture
  mount={"on your mount", "Interface\\Icons\\Ability_Mount_RidingHorse"}, travel={"in Travel Form", "Interface\\Icons\\Ability_Druid_TravelForm"},
  wolf={"as a Ghost Wolf", "Interface\\Icons\\Spell_Nature_SpiritWolf"}, foot={"on foot", "Interface\\Icons\\Ability_Rogue_Sprint"},
}
local flights_, me_
local function legs() -- how fast you travel over land, and how
  local now_ = call(rawget(_G, "IsMounted")) == true and call(GetUnitSpeed, "player")
  if ok(now_) and type(now_) == "number" and now_ > WALK + 1 and now_ < 20 then me.ride = math.max(me.ride or 0, now_) end
  if mounted() then return math.max(WALK*(has(33391) and 2 or 1.6), me.ride or 0), "mount" end
  if has(783) then return WALK*1.4, "travel" end
  if has(2645) then return WALK*1.4, "wolf" end
  return WALK, "foot"
end
-- Which flight points are yours. The world map doesn't always tell, the map of a flight master does: it's remembered per continent.
-- Yes, no, or nothing while you haven't talked to a flight master on that land yet.
function X.Owns(id, land)
  local all = land and me.fly and me.fly[land]
  if not all then return end
  return all[id] == true
end
-- In Nighthaven stand two flight masters for druids only. Each flies to one place: Rut'theran Village or Thunder Bluff. The normal ones are by the lake.
local function druidsOnly(p) return p.zone == "Moonglade" and p.y < 0.55 end
local function druid() local _, c = call(rawget(_G, "UnitClass"), "player"); return c == "DRUID" end
-- The flight points you have, everywhere. {name=, zone=, id=, ...} Second: the ones you don't have yet, by zone.
local points, pointsAt, lacking
function X.ForgetFlights() points = nil end
-- At a flight master: his map lists every point you can fly to. list: {{id=, yours=}, ...}
function X.LearnFlights(map, x, y, list)
  local land = world({map=map, x=x, y=y})
  if not land or #list == 0 then return end
  me.fly = me.fly or {}
  if #list < 3 and ui.zoneOf(map) == "Moonglade" then return end -- a short list of its own, for druids
  me.fly[land] = me.fly[land] or {}
  for _, n in ipairs(list) do if n.yours then me.fly[land][n.id] = true end end
  points = nil
end
-- "New flight path discovered": the one you're standing at
function X.NewFlight()
  local map = FF.Nodes.Position()
  local land = map and me_()
  points = nil; flights_()
  local best, far
  for _, list in pairs(lacking) do
    for _, p in ipairs(list) do
      local d = FF.Nodes.Distance(p)
      if p.land == land and d and d < 150 and (not far or d < far) then best, far = p, d end
    end
  end
  if best and me.fly and me.fly[land] then me.fly[land][best.id] = true end
  points = nil
end
local function flights()
  if points and GetTime() - pointsAt < 60 then return points end
  points, pointsAt, lacking = {}, GetTime(), {}
  local other = me.side == "Alliance" and 1 or me.side == "Horde" and 2
  local best = {}
  for zone in pairs(FF.zones) do
    local map = ui.mapOf(zone)
    local list = map and call(C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap, map)
    for _, n in ipairs(ok(list) and type(list) == "table" and list or {}) do
      local x, y = ok(n.position) and n.position and n.position.x, ok(n.position) and n.position and n.position.y
      if ok(n.name) and ok(x) and ok(y) and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 and n.faction ~= other then
        -- A point near a border stands on two maps: the one it's named after wins, or else where it's closest to the middle.
        local place, area = n.name:match("^([^,]+),? ?(.*)$")
        local score = zone:find(place, 1, true) == 1 and -2 or area ~= "" and zone:find(area, 1, true) and -1 or math.max(math.abs(x - 0.5), math.abs(y - 0.5))
        local id = ok(n.nodeID) and n.nodeID or n.name
        if not best[id] or score < best[id].score then local p = node(place, zone, x, y, map); if p then p.id, p.score, p.flag = id, score, ok(n.isUndiscovered) and n.isUndiscovered or false; best[id] = p end end
      end
    end
  end
  for _, p in pairs(best) do
    local yours = X.Owns(p.id, p.land)
    if yours == nil then yours = not p.flag end
    for _, f in ipairs(me.flightAt or {}) do if f.name == p.name then yours = true end end -- you talked to him before
    if druidsOnly(p) then if druid() then points[#points+1] = p end
    elseif yours then points[#points+1] = p else lacking[p.zone] = lacking[p.zone] or {}; table.insert(lacking[p.zone], p) end
  end
  for _, f in ipairs(me.flightAt or {}) do -- where you talked to the flight master yourself
    local had = false
    for _, p in ipairs(points) do if p.name == f.name then had = true end end
    local zone = not had and ui.zoneOf(f.map)
    local p = zone and node(f.name, zone, f.x, f.y, f.map)
    if p and (not druidsOnly(p) or druid()) then p.id = f.name; points[#points+1] = p end
  end
  return points
end
flights_ = flights
-- The continents on the way to a zone where you haven't opened a flight master's map yet, as "Kalimdor and the Eastern Kingdoms"
local function unread(zone, steps)
  local on, t = {}, {}
  local function mark(land) if land and not (me.fly and me.fly[land]) then on[land] = true end end
  mark((me_())); mark(X.Land(ui.mapOf(zone)))
  for _, s in ipairs(steps or {}) do mark(s.to.land) end
  for _, x in ipairs({{"Durotar", "Kalimdor"}, {"Elwynn Forest", "the Eastern Kingdoms"}}) do
    local map = ui.mapOf(x[1])
    local land = map and X.Land(map)
    if land and on[land] then t[#t+1] = x[2] end
  end
  if #t > 0 then return "|cff995c00Do this once:|r talk to a flight master in "..table.concat(t, " and one in ")..". Then I know which flight points you have. Until then, the way may use one you don't have yet." end
end
-- A flight point you don't have yet in a zone
local function lacks(zone) flights(); return lacking[zone] and lacking[zone][1] end
local function inn()
  local name = call(rawget(_G, "GetBindLocation"))
  if not ok(name) or type(name) ~= "string" or name == "" then return end
  local own_ = me.inn
  if own_ and own_.name == name and ui.zoneOf(own_.map) then return node(name, ui.zoneOf(own_.map), own_.x, own_.y, own_.map), name end
  local c = INNS[name]
  if c then return node(name, c[1], c[2]/100, c[3]/100), name end
  local short_ = name:gsub("^The ", "")
  for _, p in ipairs(flights()) do if p.name:find(short_, 1, true) or short_:find((p.name:gsub("^The ", "")), 1, true) then return node(name, p.zone, p.x, p.y, p.map), name end end
  for _, s in ipairs(X.Stops) do if s.place == name then return node(name, s.zone, s.x, s.y), name end end
  if FF.zones[name] then return node(name, name, 0.5, 0.5), name end
  return nil, name
end
-- The steps to a zone: {{kind=, to=, secs=, text=, note=}, ...}, how long it all takes, and what couldn't be counted.
function X.Way(zone, by, spot, only_) -- only_: only the way itself, not the other one. spot: {map=, x=, y=, name=} for one place in that zone. by: "fly" or "ride" when you picked the other way. Fourth value: that other way, {by=, steps=, secs=, text=}
  local map, px, py = FF.Nodes.Position()
  local here = map and ui.zoneOf(map)
  if not here then return nil, "I can't see where you are right now. Step outside, and try again." end
  if here == zone and not spot then return {}, 0 end
  local goal = spot and node(spot.name or "your spot", zone, spot.x, spot.y, spot.map) or node(zone, zone, 0.5, 0.5)
  local start = node(nil, here, px, py, map)
  if not start or not goal then return nil, "I don't know how far that is from here." end
  local all, edges, speed = {start}, {}, (legs())
  local function put(p) if p then p.at = #all + 1; all[p.at] = p end return p end
  start.at = 1
  local function edge(a, b, kind, secs, text) if a and b then edges[a] = edges[a] or {}; table.insert(edges[a], {to=b, kind=kind, secs=secs, text=text}) end end
  -- flight points: all of yours on one continent hang together
  local fly = {}
  for _, p in ipairs(flights()) do local c = {}; for k, v in pairs(p) do c[k] = v end fly[#fly+1] = put(c) end
  local quick = db.flightSpeed or 27
  for _, a in ipairs(fly) do
    for _, b in ipairs(fly) do
      if a ~= b and a.land == b.land and not druidsOnly(b) and (not druidsOnly(a) or b.name:find(me.side == "Horde" and "^Thunder Bluff" or "^Rut'theran")) then
        local timed = db.flights and db.flights[tostring(a.id)..","..tostring(b.id)]
        edge(a, b, "fly", 10 + (timed or yards(a, b)*1.15/quick), "Fly to "..b.name)
      end
    end
  end
  -- boats and portals of your side
  local letter = me.side == "Alliance" and "A" or me.side == "Horde" and "H"
  local docks = {}
  for _, s in ipairs(X.Stops) do if not s.side or not letter or s.side == letter then docks[#docks+1] = {s=s, p=put(node(s.spot or s.place, s.zone, s.x, s.y))} end end
  for _, d in ipairs(docks) do
    for i, to in ipairs(d.s.to) do
      local best -- where you step off: the dock that sails back, if there is one
      for _, o in ipairs(docks) do
        if o.s.place == to and o.s.kind == d.s.kind and o.p then
          local back = false
          for _, t in ipairs(o.s.to) do if t == d.s.place then back = true end end
          if back or not best then best = o.p end
        end
      end
      if not best and PORT[to] then best = put(node(to, to, PORT[to][1]/100, PORT[to][2]/100)) end
      edge(d.p, best, d.s.kind, SAIL[d.s.kind] + (i - 1)*150, d.s.kind.." to "..to)
    end
  end
  for _, g in ipairs(GATES) do
    local a, b = put(node(g[3], g[1][1], g[1][2]/100, g[1][3]/100)), put(node(g[3], g[2][1], g[2][2]/100, g[2][3]/100))
    edge(a, b, "gate", g[4], "Through the "..g[3].." to "..g[2][1]); edge(b, a, "gate", g[4], "Through the "..g[3].." to "..g[1][1])
  end
  -- your own: only what's ready now
  local home, homeName = inn()
  local missed
  local SAVE = 180 -- your Hearthstone is only worth using when it saves you more than this many seconds
  for _, o in ipairs(X.OwnWays()) do
    if o.dest then
      local to = o.dest == "inn" and home or PORT[o.dest] and node(o.dest, o.dest, PORT[o.dest][1]/100, PORT[o.dest][2]/100)
      if o.dest == "inn" and not home and homeName then missed = "I don't know where "..homeName.." is, so your Hearthstone isn't counted. Use it once and I'll know."
      elseif to and to.zone == here then to = nil -- you're there already
      elseif to and o.left == 0 then
        edge(start, put(to), "spell", 25, "Use "..(o.name == "Hearthstone" and "your Hearthstone" or o.name).." to "..to.name)
        if o.name == "Hearthstone" then edges[start][#edges[start]].more = SAVE end
      elseif to and o.name == "Hearthstone" and o.left and o.left > 0 then missed = "Your Hearthstone is ready in "..span(o.left).."." end
    end
  end
  -- the roads from zone to zone, on foot
  local passes = {}
  for _, d in ipairs(doorList()) do
    local a, b = {}, {}
    for k, v in pairs(d.a) do a[k] = v end
    for k, v in pairs(d.b) do b[k] = v end
    put(a); put(b)
    local secs = yards(a, b)*DETOUR/speed + d.wait + (d.guard and me.side ~= d.guard and 60 or 0)
    edge(a, b, "pass", secs); edge(b, a, "pass", secs)
    passes[a.at..":"..b.at], passes[b.at..":"..a.at] = d, d
  end
  local groups = {}
  for i, p in ipairs(all) do groups[p.zone] = groups[p.zone] or {}; table.insert(groups[p.zone], i) end
  local mw, mh = FF.Nodes.MapSize(goal.map)
  -- The shortest path through all of it. only = "ride": over land all the way; "fly": with a flight in it. loose = in a straight line, whatever the zones are
  local function solve(only, loose)
    local N = #all
    local function touch(a, b) -- can you walk from one to the other without passing through a third zone?
      if not linked(a, b) then return false end
      return loose or a.zone == b.zone or not (onRoads[a.zone] and onRoads[b.zone])
    end
    local cost, from, done = {[1]=0}, {}, {}
    local finish, last
    while true do
      local at
      for i, c in pairs(cost) do if not done[i] and (not at or c < cost[at] or c == cost[at] and i < at) then at = i end end
      if not at or finish and cost[at] >= finish then break end
      done[at] = true
      local flown = at > N
      local i_ = flown and at - N or at
      local a = all[i_]
      local rest
      if spot then rest = touch(a, goal) and math.max(1, yards(a, goal)*DETOUR/speed) or nil
      else rest = a.zone == zone and i_ ~= 1 and 0 or touch(a, goal) and math.max(20, (yards(a, goal) - 0.35*math.min(mw, mh))*DETOUR/speed) or nil end
      if rest and (only ~= "fly" or flown) and (not finish or cost[at] + rest < finish) then finish, last = cost[at] + rest, {at=at, rest=rest} end
      for _, e in ipairs(edges[a] or {}) do
        if not only or e.kind == "pass" or only == "fly" and e.kind == "fly" then
          local to = e.to.at + ((flown or only == "fly" and e.kind == "fly") and N or 0)
          local c = cost[at] + e.secs + (e.more or 0)
          if not cost[to] or c < cost[to] then cost[to], from[to] = c, {at, e} end
        end
      end
      local function walk(i)
        local b, to = all[i], i + (flown and N or 0)
        if i ~= i_ and not done[to] and touch(a, b) then
          local c = cost[at] + yards(a, b)*DETOUR/speed
          if not cost[to] or c < cost[to] then cost[to], from[to] = c, {at, {to=b, kind="walk", secs=c - cost[at]}} end
        end
      end
      if onRoads[a.zone] and not loose then
        for _, i in ipairs(groups[a.zone]) do walk(i) end
        for z, g in pairs(groups) do if not onRoads[z] then for _, i in ipairs(g) do walk(i) end end end
      else for i = 1, N do walk(i) end end
    end
    if not finish then return end
    local raw, at = {}, last.at
    while from[at] do
      local prev, e = from[at][1], from[at][2]
      table.insert(raw, 1, {from=all[prev > N and prev - N or prev], e=e}); at = prev
    end
    -- The walk to a crossing and the crossing itself are one step: "Go to The Barrens"
    local steps, held = {}, 0
    for i, r in ipairs(raw) do
      local e = r.e
      if e.kind == "pass" then
        local d = passes[r.from.at..":"..e.to.at]
        local close = i == 1 or i == 2 and yards(start, r.from) < 25 -- you're at it: on to the other side
        steps[#steps+1] = {kind="walk", to=close and e.to or r.from, secs=e.secs + held, over=e.to.zone, via=d and d.via, guard=d and d.guard ~= me.side and d.guard or nil}; held = 0
      elseif e.kind == "walk" and raw[i+1] and raw[i+1].e.kind == "pass" then held = held + e.secs
      else
        if held > 0 then e = {kind=e.kind, to=e.to, secs=e.secs + held, text=e.text, more=e.more}; held = 0 end
        steps[#steps+1] = e
      end
    end
    if last.rest > 0 then steps[#steps+1] = {kind="walk", to=goal, secs=last.rest, final=true} end
    return steps, finish
  end
  local steps, finish = solve()
  if not steps then steps, finish = solve(nil, true) end
  if not steps then return nil, "I don't know a way there with the flight points you have." end
  if steps[1] and steps[1].more then finish = finish - steps[1].more end
  if only_ and not by then return steps, finish, missed end
  -- The other way: by air when the fastest is over land, over land when it's by air
  local flies, alt = false, nil
  for _, s in ipairs(steps) do if s.kind == "fly" then flies = true end end
  if flies then
    local st, secs = solve("ride")
    if st then alt = {by="ride", secs=secs, steps=st, text=mounted() and "Or ride all the way" or "Or go all the way over land"} end
  else
    local st, secs = solve("fly")
    if st then
      local a, b
      for i, s in ipairs(st) do if s.kind == "fly" and not b then a, b = st[i-1] and st[i-1].to.name or "here", s.to.name end end
      alt = {by="fly", secs=secs, steps=st, text=#a + #b < 26 and "Or fly from "..a.." to "..b or "Or fly to "..b}
    end
  end
  if alt and alt.secs > math.max(finish*3, finish + 300) then alt = nil end -- far too slow to mention
  if alt and alt.by == by then steps, finish, alt = alt.steps, alt.secs, {steps=steps, secs=finish, text="Back to the fastest way"} end
  return steps, finish, missed, alt
end

-- The journey on the world map: a line for every step that runs over the map you're looking at, with a number where it starts.
local lay, lines, badges = nil, {}, {}
local HUE = {walk={1, 0.82, 0.2}, gate={1, 0.82, 0.2}, fly={0.45, 0.9, 1}, spell={0.8, 0.55, 1}} -- gold on the ground, light blue in the air, blue on the water
-- Cuts a line off at the edges of the map. Nothing when it runs past it altogether.
local function cut(x1, y1, x2, y2)
  local a, b, dx, dy = 0, 1, x2 - x1, y2 - y1
  for _, e in ipairs({{-dx, x1}, {dx, 1 - x1}, {-dy, y1}, {dy, 1 - y1}}) do
    local p, q = e[1], e[2]
    if p == 0 then if q < 0 then return end
    else
      local t = q/p
      if p < 0 then a = math.max(a, t) else b = math.min(b, t) end
      if a > b then return end
    end
  end
  return x1 + a*dx, y1 + a*dy, x1 + b*dx, y1 + b*dy
end
local corners = {}
function me_() -- your own spot, right now: land, yards north, yards west
  local map, x, y = FF.Nodes.Position()
  if not map then return end
  local c = corners[map]
  if not c then
    local land, n0, w0 = world({map=map, x=0, y=0})
    local land2, n1, w1 = world({map=map, x=1, y=1})
    if not land or land ~= land2 then return end
    c = {land, n0, w0, n1, w1}; corners[map] = c
  end
  return c[1], c[2] + (c[4] - c[2])*y, c[3] + (c[5] - c[3])*x
end
function X.Here() return me_() end
-- The paths along the steps you go by yourself: found by Ways, and kept until the step changes. {pts=, seg= the piece you're on, x=, y= ...}
local found, mineWay = {}, nil
local CITY = {["Stormwind City"]=true, Ironforge=true, Darnassus=true, Orgrimmar=true, ["Thunder Bluff"]=true, Undercity=true}
local function spotKey(p) return p.land..":"..math.floor(p.n/10)..":"..math.floor(p.w/10) end
local function redraw() if WorldMapFrame and WorldMapFrame:IsShown() then X.DrawWay() end end
function X.ForgetPaths() found, mineWay = {}, nil end
local function pathTo(i) -- the points of step i, and from which one on
  local steps, first = me.trip.steps, (me.trip.skip or 0) + 1
  local s = steps[i]
  if s.kind ~= "walk" or db.icons.trails == false then return end
  if i == first then return mineWay and mineWay.to == spotKey(s.to) and mineWay.pts, mineWay and mineWay.seg and mineWay.seg + 1 or 2 end
  local a = steps[i-1].to
  if a.land ~= s.to.land then return end
  local k = spotKey(a).."|"..spotKey(s.to)
  if not found[k] then
    local f = {}
    found[k] = f
    FF.Ways.Ask(a.land, a, s.to, function(pts) f.pts = pts; redraw() end, CITY[a.zone])
  end
  return found[k].pts, 2
end
local EASY = {2.1, 1.4, 1.2}
-- The arrow follows the path instead of pointing straight at the end of the step.
function X.Follow()
  local trip, goal = me.trip, me.goal
  local steps = trip and trip.steps
  local s = steps and steps[(trip.skip or 0) + 1]
  if not goal or not goal.trip or not s or s.kind ~= "walk" or goal.here or db.icons.trails == false then
    if goal and goal.trip then goal.turn, goal.left = nil, nil end
    return
  end
  local land, n, w = me_()
  if not land or land ~= s.to.land then goal.turn, goal.left = nil, nil return end
  local k, now = spotKey(s.to), GetTime()
  local m = mineWay
  if not m or m.to ~= k or not m.busy and now - m.since > 2 and (m.off and m.off > 30 or not m.pts and now - m.since > 15) then
    -- You leave the path by yourself, and again: you know a way through. So the next one goes on from there instead of back.
    local stray = m and m.to == k and (m.pts and m.off and m.off > 30 and m.stray + 1 or m.stray) or 0
    local new = {to=k, since=now, stray=stray, busy=true, pts=m and m.to == k and m.pts or nil, seg=m and m.to == k and m.seg or nil}
    mineWay = new
    local map = FF.Nodes.Position()
    FF.Ways.Ask(land, {n=n, w=w}, s.to, function(pts) new.pts, new.seg, new.off, new.busy = pts, nil, nil, nil; redraw() end, map and CITY[ui.zoneOf(map)], true, EASY[math.min(stray, #EASY)])
    m = new
  end
  local pts = m.pts
  if not pts or #pts < 2 then goal.turn, goal.left = nil, nil return end
  local seg, t, off
  for i = 1, #pts - 1 do
    local a, b = pts[i], pts[i+1]
    local dn, dw = b.n - a.n, b.w - a.w
    local long = dn*dn + dw*dw
    local f = long > 0 and math.max(0, math.min(1, ((n-a.n)*dn + (w-a.w)*dw)/long)) or 0
    local d = math.sqrt((n - a.n - dn*f)^2 + (w - a.w - dw*f)^2)
    if not off or d < off - 0.5 then seg, t, off = i, f, d end
  end
  m.seg, m.off = seg, off
  if m.stray > 0 and now - m.since > 30 and off < 30 then m.stray = 0 end -- back on a path for a while
  local function len(i) return yards(pts[i], pts[i+1]) end
  local rest = len(seg)*(1 - t)
  local left = off + rest
  for i = seg + 1, #pts - 1 do left = left + len(i) end
  -- A little ahead on the path, so the arrow turns before the corner does.
  local reach, i = 22, seg
  while rest < reach and i < #pts - 1 do reach = reach - rest; i = i + 1; rest = len(i) end
  local whole = len(i)
  local f = whole > 0 and math.min(1, 1 - (rest - reach)/whole) or 1
  local tn, tw = pts[i].n + (pts[i+1].n - pts[i].n)*f, pts[i].w + (pts[i+1].w - pts[i].w)*f
  local map = FF.Nodes.Position()
  local c = map and corners[map]
  if c then goal.turn, goal.left = {map=map, x=(c[3] - tw)/(c[3] - c[5]), y=(c[2] - tn)/(c[2] - c[4])}, left end
end
-- The same journey on the minimap. It always starts at you. yards: from the middle to the edge, half: the same in pixels.
local mini, miniLines, miniDots = nil, {}, {}
function X.MiniWay(yards, half, cos, sin)
  local trip = me and me.trip
  local steps = trip and trip.steps
  if not steps and not mini then return end
  local usedLines, usedDots = 0, 0
  local land, pn, pw = nil, nil, nil
  if steps and db.icons.routeMini and yards and yards > 0 then land, pn, pw = me_() end
  if land then
    if not mini then mini = CreateFrame("Frame", nil, Minimap); mini:SetAllPoints(Minimap); mini:SetFrameLevel(Minimap:GetFrameLevel() + 2) end
    local k, edge = half/yards, half*0.93
    local x1, y1 = 0, 0
    for i = (trip.skip or 0) + 1, #steps do
      local s = steps[i]
      local x2, y2
      if s.to.land == land then
        local e, u = pw - s.to.w, s.to.n - pn
        x2, y2 = (e*cos - u*sin)*k, (e*sin + u*cos)*k
        local pts, from_ = nil, nil
        if x1 and s.kind == "walk" then pts, from_ = pathTo(i) end
        local x0, y0 = x1, y1
        for j = pts and from_ or 1, pts and #pts or 1 do
          local p2, q2 = x2, y2
          if pts then local pe, pu = pw - pts[j].w, pts[j].n - pn; p2, q2 = (pe*cos - pu*sin)*k, (pe*sin + pu*cos)*k end
          local a, b, c, d
          if x0 and s.kind ~= "spell" then a, b, c, d = FF.Routes.Inside(x0, y0, p2, q2, edge) end
          x0, y0 = p2, q2
          if a then
            usedLines = usedLines + 1
            local l = miniLines[usedLines]
            if not l then l = mini:CreateLine(nil, "ARTWORK"); miniLines[usedLines] = l end
            local q = HUE[s.kind] or {0.25, 0.55, 1}
            l:SetColorTexture(q[1], q[2], q[3], 0.9); l:SetThickness(math.max(1, db.icons.routeWide*0.7))
            l:SetStartPoint("CENTER", mini, a, b); l:SetEndPoint("CENTER", mini, c, d); l:Show()
          end
        end
        if x2*x2 + y2*y2 < edge*edge then
          usedDots = usedDots + 1
          local o = miniDots[usedDots]
          if not o then o = mini:CreateTexture(nil, "OVERLAY"); o:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); o:SetSize(8, 8); o:SetVertexColor(0.3, 1, 0.3, 1); miniDots[usedDots] = o end
          o:ClearAllPoints(); o:SetPoint("CENTER", mini, "CENTER", x2, y2); o:Show()
        end
      end
      x1, y1 = x2, y2
    end
  end
  for i = usedLines + 1, #miniLines do miniLines[i]:Hide() end
  for i = usedDots + 1, #miniDots do miniDots[i]:Hide() end
end
-- The map with both continents on it: how wide and high it is in the yards of each land, and where that land's zero lies.
local BOTH_ = {[0]={44688.53, 29795.11, 32601.04, 9894.93}, [1]={44878.66, 29916.10, 8723.96, 14824.53}}
function X.DrawWay()
  local child = WorldMapFrame and WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child
  if not child then return end
  local map = WorldMapFrame:GetMapID()
  local steps = me and me.trip and me.trip.steps
  local usedLines, usedBadges = 0, 0
  if steps and map then
    local land, n0, w0 = world({map=map, x=0, y=0})
    local land2, n1, w1 = world({map=map, x=1, y=1})
    local both = map == (call(C_Map.GetFallbackWorldMapID) or 947)
    if both or land and land == land2 and n0 ~= n1 and w0 ~= w1 then
      if not lay then lay = CreateFrame("Frame", nil, child); lay:SetAllPoints(child); lay:SetFrameLevel(2260) end
      local w, h = child:GetSize()
      local scale = child:GetScale()
      if not scale or scale <= 0 then scale = 1 end
      local function on(p)
        if both then
          local b = p and BOTH_[p.land]
          if b then return (b[3] - p.w)/b[1], (b[4] - p.n)/b[2] end
          return
        end
        if p and p.land == land then return (w0 - p.w)/(w0 - w1), (n0 - p.n)/(n0 - n1) end
      end
      local lastX, lastY
      local skip = me.trip.skip or 0
      local mine, pn, pw = me_()
      local from = mine and {land=mine, n=pn, w=pw} or nil
      for i = skip + 1, #steps do
        local s = steps[i]
        local x1, y1 = on(from)
        local x2, y2 = on(s.to)
        local pts, from_ = nil, nil
        if x1 and x2 and s.kind == "walk" then pts, from_ = pathTo(i) end
        local x0, y0 = x1, y1
        for j = pts and from_ or 1, pts and #pts or 1 do
          local p2, q2 = x2, y2
          if pts then p2, q2 = on({land=s.to.land, n=pts[j].n, w=pts[j].w}) end
          local a, b, c, d
          if x0 and x2 and s.kind ~= "spell" then a, b, c, d = cut(x0, y0, p2, q2) end
          x0, y0 = p2, q2
          if a then
            usedLines = usedLines + 1
            local l = lines[usedLines]
            if not l then l = lay:CreateLine(nil, "ARTWORK"); lines[usedLines] = l end
            local q = HUE[s.kind] or {0.25, 0.55, 1}
            l:SetColorTexture(q[1], q[2], q[3], 0.9); l:SetThickness(db.icons.routeWide/scale)
            l:SetStartPoint("TOPLEFT", lay, a*w, -b*h); l:SetEndPoint("TOPLEFT", lay, c*w, -d*h); l:Show()
          end
        end
        if x1 and x1 >= 0 and x1 <= 1 and y1 >= 0 and y1 <= 1 or i == #steps and x2 and x2 >= 0 and x2 <= 1 and y2 >= 0 and y2 <= 1 then
          local function badge(x, y, t, always)
            -- Numbers on top of each other can't be read: on a small map only the first of them.
            if not always and lastX and math.abs(x - lastX)*w*scale < 13 and math.abs(y - lastY)*h*scale < 13 then return end
            lastX, lastY = x, y
            usedBadges = usedBadges + 1
            local b = badges[usedBadges]
            if not b then
              b = CreateFrame("Frame", nil, lay); badges[usedBadges] = b; b:SetSize(18, 18); b:SetFrameLevel(3350)
              b.disc = b:CreateTexture(nil, "BACKGROUND"); b.disc:SetAllPoints(); b.disc:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); b.disc:SetVertexColor(0.08, 0.09, 0.11, 1)
              b.num = ui.text(b, "GameFontNormalSmall", 22); b.num:SetPoint("CENTER", 0, 0); b.num:SetJustifyH("CENTER")
            end
            b.num:SetText(t); b:SetScale(1/scale); b:ClearAllPoints(); b:SetPoint("CENTER", lay, "TOPLEFT", x*w*scale, -y*h*scale); b:Show()
          end
          if x1 and x1 >= 0 and x1 <= 1 and y1 >= 0 and y1 <= 1 then badge(x1, y1, i - skip) end
          if i == #steps and x2 and x2 >= 0 and x2 <= 1 and y2 >= 0 and y2 <= 1 then badge(x2, y2, "|cff55ff55X|r", true) end
        end
        from = s.to
      end
    end
  end
  for i = usedLines + 1, #lines do lines[i]:Hide() end
  for i = usedBadges + 1, #badges do badges[i]:Hide() end
end
local function keep(steps, total) -- what's drawn and listed: the way from where you are now
  local t = me.trip
  t.steps, t.total, t.skip = {}, total, nil
  for i, s in ipairs(steps) do t.steps[i] = {kind=s.kind, text=s.text, final=s.final, secs=s.secs, over=s.over, via=s.via, guard=s.guard, to={land=s.to.land, n=s.to.n, w=s.to.w, name=s.to.name, zone=s.to.zone, id=s.to.id}} end
  if WorldMapFrame and WorldMapFrame:IsShown() then X.DrawWay() end
end

-- What the arrow says for the first step
local WORD = {fly="Flight master", gate="Tunnel"}
local NEAR = {fly="Talk to the flight master", Boat="Wait here for the boat", Zeppelin="Wait here for the zeppelin", Airship="Wait here for the airship", Tram="Take the tram here", Portal="Go through the portal", gate="Go through here"}
local function aim(trip) return trip.to and (trip.to.name or "your spot").." in "..trip.zone or trip.zone end -- where you're going, in words
local function target(steps, zone, spot)
  local s, next_ = steps[1], steps[2]
  if not s then return end
  if s.kind ~= "walk" then return {name=s.text, zone="On your way to "..zone, here=true, trip=true, map=s.to.map, x=s.to.x, y=s.to.y} end
  if s.over then
    return {name=(mounted() and "Ride" or "Go").." to "..s.over, zone=(s.via and s.via:gsub("^%l", string.upper) or s.over ~= zone and "On your way to "..zone or "The way in")..(s.guard and ", "..s.guard.." guards" or ""), trip=true, map=s.to.map, x=s.to.x, y=s.to.y, near="Keep going, into "..s.over}
  end
  if not next_ and spot then return {name=spot.name or "Your spot", zone=zone, trip=true, map=s.to.map, x=s.to.x, y=s.to.y} end
  if not next_ then return {name=zone, zone=(mounted() and "Ride" or "Go").." on to "..zone, trip=true, map=s.to.map, x=s.to.x, y=s.to.y} end
  return {name=next_.text, zone=(WORD[next_.kind] and WORD[next_.kind]..", " or "")..s.to.name, trip=true, map=s.to.map, x=s.to.x, y=s.to.y, near=NEAR[next_.kind], next_=next_}
end
local function onPage() return ui.chapter() == "zone" and X.wayPage and X.wayPage:IsVisible() end
local function lead_(t)
  local g = me.goal
  if g and t and g.name == t.name and g.zone == t.zone and g.map == t.map and g.x == t.x and g.y == t.y then return end
  me.goal = t and {name=t.name, zone=t.zone, map=t.map, x=t.x, y=t.y, here=t.here, near=t.near, trip=true} or nil
  FF.Nodes.Retarget()
  if onPage() then ui.refresh() end
end
-- On the map of a flight master: a glow around the point your journey flies to.
local glow
local function flyTo() -- the next flight of your journey
  local trip = me and me.trip
  for i = (trip and trip.skip or 0) + 1, #(trip and trip.steps or {}) do if trip.steps[i].kind == "fly" then return trip.steps[i].to end end
end
function X.MarkFlight()
  if glow then glow:Hide() end
  local to = flyTo()
  if not to then return end
  local spot
  local map = call(rawget(_G, "GetTaxiMapID"))
  local list = ok(map) and map and call(C_TaxiMap and C_TaxiMap.GetAllTaxiNodes, map)
  local slot
  for _, n in ipairs(ok(list) and type(list) == "table" and list or {}) do
    if ok(n.nodeID) and ok(n.name) and (n.nodeID == to.id or n.name:match("^[^,]+") == to.name) then slot = n.slotIndex end
  end
  if not ok(slot) or not slot then return end
  local big, old = rawget(_G, "FlightMapFrame"), rawget(_G, "TaxiFrame")
  if old and old:IsShown() then spot = rawget(_G, "TaxiButton"..slot)
  elseif big and big:IsShown() and big.EnumeratePinsByTemplate then
    for pin in big:EnumeratePinsByTemplate("FlightMap_FlightPointPinTemplate") do if pin.taxiNodeData and pin.taxiNodeData.slotIndex == slot then spot = pin end end
  end
  if not spot or not spot:IsShown() then return end
  if not glow then
    glow = CreateFrame("Frame"); X.flightGlow = glow; glow:SetSize(40, 40); glow:EnableMouse(false)
    glow.ring = glow:CreateTexture(nil, "OVERLAY"); glow.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); glow.ring:SetBlendMode("ADD"); glow.ring:SetVertexColor(0.3, 1, 0.3, 1)
    glow.ring:SetSize(56, 56); glow.ring:SetPoint("CENTER")
    glow.say = ui.text(glow, "GameFontNormal", 200); glow.say:SetPoint("BOTTOM", glow, "CENTER", 0, 14); glow.say:SetJustifyH("CENTER")
    glow:SetScript("OnUpdate", function(self) self.ring:SetAlpha(0.65 + 0.35*math.sin(GetTime()*5)) end)
  end
  glow:SetParent(spot); glow:SetFrameLevel(spot:GetFrameLevel() + 5); glow:ClearAllPoints(); glow:SetPoint("CENTER", spot, "CENTER", 0, 0)
  glow.say:SetText("|cff55ff55Fly here: "..to.name.."|r"); glow:Show()
end
function X.FlightOpen() -- his map just told which points are yours: work the way out again first
  if not me or not me.trip then if glow then glow:Hide() end return end
  C_Timer.After(0.1, function()
    X.Rethink(); X.TripTick(); X.MarkFlight()
  end)
end
function X.EndTrip(quiet)
  X.ForgetPaths()
  if glow then glow:Hide() end
  me.trip = nil
  if me.goal and me.goal.trip then me.goal = nil end
  FF.Nodes.Retarget(); X.DrawWay(); X.TripBox(); if not quiet then ui.refresh() end
end
function X.TripTo(zone) return me.trip and me.trip.zone == zone or false end
local function far(p) return FF.Nodes.Distance({map=p.map, x=p.x, y=p.y}) end
local stood -- where it was worked out last
function X.Rethink() stood = nil end
function X.TripTick()
  local trip = me.trip
  if not trip then return end
  if me.goal and me.goal.route then trip.rest = trip.rest or time(); return X.TripBox() end -- farming on the way: the journey waits until that route is over
  if trip.rest then
    local long = time() - trip.rest
    trip.rest = nil
    if not me.goal and long < 7200 and trip.steps then stood = nil; lead_(target(trip.steps, trip.zone, trip.to)) end
  end
  if not (me.goal and me.goal.trip) then me.trip = nil; X.DrawWay(); X.TripBox() return end -- you picked something else to go to
  local up = call(UnitOnTaxi, "player")
  if up == true or up ~= nil and not ok(up) then -- in the air: that step is the one you're at
    trip.by = nil
    for i, s in ipairs(trip.steps or {}) do if s.kind == "fly" then trip.skip = i - 1 break end end
    return X.TripBox()
  end
  local map = FF.Nodes.Position()
  local to = trip.to and far(trip.to)
  if to and to < 30 then
    local name = aim(trip); X.EndTrip()
    FF.Live.Shout("You're there: "..name, ".")
    return
  end
  if map and not trip.to and ui.zoneOf(map) == trip.zone then
    local z, new = trip.zone, lacks(trip.zone); X.EndTrip()
    FF.Live.Shout("You're there: "..z, new and ". Get the flight point in "..new.name.." too, then you can fly here next time." or ".")
    return
  end
  -- On the boat: don't point back at the dock. It's over when you're close to the other side, or on your mount again.
  local b = trip.board
  if b then
    local d = far(b.from)
    -- The tram leaves from deep inside: once you're through the entrance, don't point back at it.
    if b.tram and d and d < 25 then b.inside = true elseif b.inside and d and d > 250 then b.inside = nil end
    if b.inside and d then
      b.left = nil
      trip.skip = trip.steps and trip.steps[1] and trip.steps[1].kind == "walk" and trip.steps[2] and trip.steps[2].kind == "Tram" and 1 or trip.skip
      X.TripBox()
      return lead_({name="Tram to "..b.to.name, zone="Go in, and take the tram", here=true, map=b.to.map, x=b.to.x, y=b.to.y})
    elseif d and d <= 120 then b.left = nil
    else
      b.left = b.left or GetTime()
      local rode = GetTime() - b.left
      local there = far(b.to)
      if there and there < 200 or call(rawget(_G, "IsMounted")) == true or rode > 480 or rode < 0 then trip.board = nil
      else trip.skip = trip.steps and trip.steps[1] and trip.steps[1].kind == "walk" and trip.steps[2] and 1 or nil; X.TripBox() return lead_({name="Stay on board", zone="To "..b.to.name, here=true, map=b.to.map, x=b.to.x, y=b.to.y}) end
    end
  end
  -- Standing still: nothing new to work out, except now and then for your Hearthstone.
  local m, x, y = FF.Nodes.Position()
  if stood and m and stood.trip == trip and GetTime() - stood.t < 20 and GetTime() >= stood.t then
    local moved = far(stood)
    -- Close to where the step ends every bit counts, on a long ride it doesn't
    local first = trip.steps and trip.steps[1]
    local _, n_, w_ = me_()
    local ahead = first and n_ and first.kind == "walk" and yards(first.to, {n=n_, w=w_}) or 0
    if moved and moved < (ahead > 250 and 60 or 8) then return end
  end
  stood = m and {map=m, x=x, y=y, t=GetTime(), trip=trip} or nil
  local steps, total = X.Way(trip.zone, trip.by, trip.to, true)
  if not steps or #steps == 0 then return end
  keep(steps, total)
  local t = target(steps, trip.zone, trip.to)
  if t.next_ and SAIL[t.next_.kind] then
    local d = far(steps[1].to)
    if d and d < 60 then
      local p, q = steps[1].to, t.next_.to
      trip.board = {from={map=p.map, x=p.x, y=p.y}, to={map=q.map, x=q.x, y=q.y, name=t.next_.kind == "Tram" and q.zone or q.name}, tram=t.next_.kind == "Tram" or nil, inside=t.next_.kind == "Tram" and d < 25 or nil}
    end
  end
  lead_(t); X.TripBox()
end
local picked = {} -- the other way, chosen on the page
function X.StartTrip(zone, to)
  local steps, total = X.Way(zone, picked.zone == zone and picked.by or nil, to)
  if not steps then ui.say(total) return end
  if #steps == 0 then return end
  if me.goal and me.goal.route then me.trip = nil; FF.Routes.Stop() end
  me.trip = {zone=zone, by=picked.zone == zone and picked.by or nil, to=to}; stood = nil; keep(steps, total); lead_(target(steps, zone, to)); ui.refresh(); X.TripBox()
end

-- The page with the steps
local ICONS = {fly="Interface\\Icons\\Ability_Mount_Wyvern_01", spell="Interface\\Icons\\INV_Misc_Rune_01", gate="Interface\\Icons\\INV_Misc_Map_01"}
local function clock(secs) return FF.Craft.TimeText(math.max(5, math.floor(secs/5 + 0.5)*5)) end
local function words(steps, i, zone) -- a step in words, what's under it, and its picture
  local s, next_ = steps[i], steps[i+1] and steps[i+1].kind
  local _, how = legs()
  local name = s.text
  if s.over then name = (how == "mount" and "Ride to " or "Go to ")..s.over..(s.via and ", "..s.via or "") end
  if not name then
    name = (how == "mount" and "Ride to " or "Go to ")..(s.final and (s.to.name ~= zone and s.to.name.." in "..zone or zone) or "the "..(next_ == "fly" and "flight master in " or SAIL[next_ or ""] and s.to.name ~= "Deeprun Tram" and next_:lower().." in " or "")..s.to.name)
  end
  return name, "About "..clock(s.secs)..(s.kind == "walk" and " "..FEET[how][1] or "")..(s.guard and ". Watch out, "..s.guard.." guards" or "")..(s.to.zone ~= s.to.name and ", "..s.to.zone or ""),
    SAIL[s.kind] and X.TravelIcon({kind=s.kind}) or s.kind == "walk" and FEET[how][2] or ICONS[s.kind]
end
-- The steps on your screen while you travel. The first one is where you are now.
local box
local function left(trip) local n = 0; for i = (trip.skip or 0) + 1, #trip.steps do n = n + trip.steps[i].secs end return clock(n) end
function X.Journey() -- for Home: to where, how long, this step, the next
  local trip = me and me.trip
  local steps = trip and trip.steps
  if not steps or not steps[1] then return end
  local i = (trip.skip or 0) + 1
  return aim(trip), left(trip), (words(steps, i, trip.zone)), steps[i+1] and (words(steps, i + 1, trip.zone)) or nil
end
function X.TripBox()
  local trip = me and me.trip
  local steps = trip and trip.steps
  if ui.chapter() == "home" then FF.Home.Journey() end
  if not steps or not steps[1] then if box then box:Hide() end return end
  if not box then
    box = CreateFrame("Frame", "SatchelAndAnvilTrip", FF.Host, "BackdropTemplate"); X.tripBox = box
    box:SetSize(244, 100); box:SetFrameStrata("LOW"); ui.skin(box, 0.7); box:SetClampedToScreen(true)
    local p = db.trip
    if p then box:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else box:SetPoint("LEFT", UIParent, "LEFT", 30, 60) end
    box:SetMovable(true); box:EnableMouse(true); box:RegisterForDrag("LeftButton")
    box:SetScript("OnDragStart", function(f) f:StartMoving() end)
    box:SetScript("OnDragStop", function(f) f:StopMovingOrSizing(); ui.savePos(f, "trip") end)
    box.head = ui.text(box, "GameFontNormal", 224); box.head:SetPoint("TOPLEFT", 10, -9); box.head:SetWordWrap(false)
    box.time = ui.text(box, "GameFontHighlightSmall", 224); box.time:SetPoint("TOPLEFT", 10, -27)
    box.lines = {}
    box.stop = FF.Button(box, "Stop", 70, 22); box.stop:SetPoint("BOTTOMRIGHT", -9, 8); box.stop:SetScript("OnClick", function() X.EndTrip() end)
    box.map = FF.Button(box, "Map", 70, 22); box.map:SetPoint("BOTTOMLEFT", 9, 8); box.map:SetScript("OnClick", function() ui.journey() end)
    box.all = FF.Button(box, "Steps", 70, 22); box.all:SetPoint("BOTTOM", 0, 8); box.all:SetScript("OnClick", function() if me.trip then ui.showWindow(); ui.way(me.trip.zone) end end)
  end
  local skip = trip.skip or 0
  box.head:SetText("To "..aim(trip)); box.time:SetText(trip.rest and "Waits until your farm route is done" or "About "..left(trip).." left")
  local y, used = 47, 0
  for i = skip + 1, #steps do
    used = used + 1
    local t = box.lines[used]
    if not t then t = ui.text(box, "GameFontHighlightSmall", 224); box.lines[used] = t end
    t:SetText(used..". "..(words(steps, i, trip.zone)))
    if used == 1 then t:SetTextColor(0.35, 1, 0.35) else t:SetTextColor(0.85, 0.85, 0.85) end
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", 10, -y); t:Show()
    y = y + t:GetStringHeight() + 5
  end
  for i = used + 1, #box.lines do box.lines[i]:Hide() end
  box:SetHeight(y + 38); box:Show()
end
local rows, page = {}, nil
function X.HideWay() if page then page:Hide() end end
function X.ShowWay(zone, top)
  if not page then
    page = CreateFrame("Frame", nil, ui.window().scroll.child); page:SetPoint("TOPLEFT"); page:SetSize(312, 10); X.wayPage = page
    page.head = ui.write(page, "GameFontNormal", 304); page.head:SetPoint("TOPLEFT", 4, -4)
    page.note = ui.write(page, "GameFontNormalSmall", 304, ui.FADED)
  end
  page:Show()
  local by
  if X.TripTo(zone) then by = me.trip.by elseif picked.zone == zone then by = picked.by end
  local spot = X.TripTo(zone) and me.trip.to or nil
  local steps, total, missed, alt = X.Way(zone, by, spot)
  local y = 30
  page.first = page.first or ui.write(page, "GameFontNormalSmall", 304)
  local first = unread(zone, steps)
  page.first:SetText(first or ""); page.first:SetShown(first ~= nil); page.first:ClearAllPoints(); page.first:SetPoint("TOPLEFT", 4, -y + 2)
  if first then y = y + page.first:GetStringHeight() + 10 end
  page.head:SetText(not steps and "No way found" or #steps == 0 and "You're already here" or (spot and "To "..aim(me.trip)..": about " or "About ")..clock(total))
  for i, s in ipairs(steps or {}) do
    local b = rows[i]
    if not b then
      b = CreateFrame("Frame", nil, page); rows[i] = b; b:SetSize(312, 34)
      b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(22, 22); b.icon:SetPoint("LEFT", 5, 0); FF.Frame(b, b.icon, 2)
      b.name = ui.write(b, "GameFontNormalSmall", 270); b.name:SetPoint("TOPLEFT", 36, -4); b.name:SetWordWrap(false)
      b.sub = ui.write(b, "GameFontNormalSmall", 270, ui.FADED); b.sub:SetPoint("TOPLEFT", 36, -18); b.sub:SetWordWrap(false)
    end
    local name, sub, icon = words(steps, i, zone)
    b.icon:SetTexture(icon); b.name:SetText(i..". "..name); b.sub:SetText(sub)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 0, -y); b:Show(); y = y + 38
  end
  for i = #(steps or {}) + 1, #rows do rows[i]:Hide() end
  if not page.alt then
    page.alt = FF.Button(page, "", 304, 24)
    page.alt:SetScript("OnClick", function(self)
      picked.zone, picked.by = self.zone, self.by
      if X.TripTo(self.zone) then stood = nil; X.StartTrip(self.zone, me.trip.to) else ui.refresh() end
    end)
  end
  page.alt:SetShown(alt ~= nil)
  if alt then
    page.alt.zone, page.alt.by = zone, alt.by
    page.alt:SetText(alt.text..", about "..clock(alt.secs)); page.alt:ClearAllPoints(); page.alt:SetPoint("TOPLEFT", 4, -y - 2); y = y + 32
  end
  local new = steps and #steps > 0 and steps[#steps].kind ~= "fly" and lacks(zone)
  page.note:SetText(not steps and total or (missed and missed.."\n\n" or "")..(new and "|cff146b1aTip:|r get the flight point in "..new.name.." while you're there. Next time you can fly straight in.\n\n" or "").."Uses the flight points you have unlocked. Times are estimates. Map shows the way as a line."
    ..(X.TripTo(zone) and "\n\nThe arrow leads you from step to step. Right-click it to stop." or ""))
  page.note:ClearAllPoints(); page.note:SetPoint("TOPLEFT", 4, -y - 6)
  page:SetHeight(y + page.note:GetStringHeight() + 16)
  ui.fit(y + page.note:GetStringHeight() + 16, top)
end
-- A place on the map you're looking at: {zone, {map=, x=, y=, name=}}. Also from the map of a continent, or in a corner that belongs to the next zone.
function X.SpotAt(map, x, y)
  local zone, spot = ui.zoneOf(map), {map=map, x=x, y=y}
  local under = call(C_Map.GetMapInfoAtPosition, map, x, y)
  local m = type(under) == "table" and ok(under.mapID) and under.mapID or nil
  local z = m and ui.zoneOf(m)
  if z and m ~= map then
    local land, n, w = world(spot)
    local a, n0, w0 = world({map=m, x=0, y=0})
    local b, n1, w1 = world({map=m, x=1, y=1})
    if land and a == land and b == land and n0 ~= n1 and w0 ~= w1 then
      local x_, y_ = (w0 - w)/(w0 - w1), (n0 - n)/(n0 - n1)
      if x_ >= 0 and x_ <= 1 and y_ >= 0 and y_ <= 1 then zone, spot = z, {map=m, x=x_, y=y_} end
    end
  end
  if not zone or not world(spot) then return end
  -- Right at the door of a dungeon: go to the door itself
  local EJ = rawget(_G, "C_EncounterJournal")
  local doors = EJ and call(EJ.GetDungeonEntrancesForMap, spot.map)
  for _, d in ipairs(ok(doors) and type(doors) == "table" and doors or {}) do
    local p = d.position
    if type(p) == "table" and ok(p.x) and ok(p.y) and ok(d.name) and math.abs(p.x - spot.x) < 0.015 and math.abs(p.y - spot.y) < 0.02 then
      spot.x, spot.y, spot.name = p.x, p.y, d.name; break
    end
  end
  return zone, spot
end
-- The button on the map, and Alt + click. While you pick, a clear sheet of our own lies over the map, so its own clicks stay as they are.
function X.MapButton(beside)
  local sc, picking = WorldMapFrame.ScrollContainer, false
  local b, sheet = FF.Button(WorldMapFrame, "Go to a spot", 100, 24), CreateFrame("Button", "SatchelAndAnvilSpotSheet", sc.Child)
  X.spotButton, X.spotSheet = b, sheet
  b:SetFrameLevel(4000)
  local function onZone() local m = WorldMapFrame:GetMapID(); return m ~= nil and ui.zoneOf(m) ~= nil end -- not on the map of a continent or the world
  local look
  function b.place(both)
    if not onZone() then picking = false end
    look(); b:SetShown(onZone()); b:ClearAllPoints(); b:SetPoint("LEFT", beside, both and "RIGHT" or "LEFT", both and 4 or 0, 0) -- in its place when that one isn't there
  end
  sheet:SetAllPoints(sc.Child); sheet:SetFrameLevel(3610); sheet:RegisterForClicks("LeftButtonUp", "RightButtonUp"); sheet:Hide()
  function look()
    sheet:SetShown(onZone() and (picking or call(rawget(_G, "IsAltKeyDown")) == true and sc:IsMouseOver()))
    b:SetText(picking and "Click the map" or "Go to a spot"); b:Choose(picking)
  end
  b.place(true)
  b:SetScript("OnClick", function() picking = not picking; look() end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine("Go to a spot")
    GameTooltip:AddLine("Click this, then click the map where you want to go. The arrow and the line lead you there, with flights and boats when that's faster.", 1, 1, 1, true)
    GameTooltip:AddLine("Faster: Alt + click on the map.", 0.7, 0.7, 0.7, true); GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  sheet:SetScript("OnClick", function(_, button)
    local x, y = sc:GetNormalizedCursorPosition()
    picking = false; look()
    if button == "RightButton" or not x or x < 0 or x > 1 or y < 0 or y > 1 then return end
    local zone, spot = X.SpotAt(WorldMapFrame:GetMapID(), x, y)
    if not zone then ui.say("I can't lead you there. Try it on the map of the zone itself.") return end
    picked.zone, picked.by = nil, nil
    X.StartTrip(zone, spot)
  end)
  local keys = CreateFrame("Frame", nil, WorldMapFrame)
  pcall(keys.RegisterEvent, keys, "MODIFIER_STATE_CHANGED")
  keys:SetScript("OnEvent", function() if WorldMapFrame:IsShown() then look() end end)
  keys:SetScript("OnHide", function() picking = false; look() end)
end
function X.TripStart()
  local f = CreateFrame("Frame"); X.tripFrame = f
  for _, e in ipairs({"HEARTHSTONE_BOUND", "UNIT_SPELLCAST_SUCCEEDED", "UI_INFO_MESSAGE"}) do pcall(f.RegisterEvent, f, e) end
  local function learn() -- you stand at your inn now
    local name, map, x, y = call(rawget(_G, "GetBindLocation")), FF.Nodes.Position()
    if ok(name) and name ~= "" and map then me.inn = {name=name, map=map, x=x, y=y} end
  end
  f:SetScript("OnEvent", function(self, e, unit, _, spell)
    if e == "UI_INFO_MESSAGE" then local new = rawget(_G, "ERR_NEWTAXIPATH"); if new and ok(_) and _ == new then pcall(X.NewFlight) end
    elseif e == "HEARTHSTONE_BOUND" then C_Timer.After(1, function() pcall(learn) end)
    elseif ok(unit) and unit == "player" and ok(spell) and spell == 8690 then self.home = GetTime() end
  end)
  local wait_, draw, tick = 2, 0, 0
  f:SetScript("OnUpdate", function(self, dt)
    wait_, draw, tick = wait_ + dt, draw + dt, tick + dt
    if tick > 1 then tick = 0; pcall(watchDoors) end
    if me.trip and draw > 0.15 then X.Follow() end
    if draw > 0.15 then draw = 0; if me.trip and WorldMapFrame and WorldMapFrame:IsShown() then X.DrawWay() end end -- the line starts at you
    if wait_ < 2.5 then return end
    wait_ = 0
    if self.home and GetTime() - self.home > 5 then self.home = nil; pcall(learn) end
    if me.trip then X.TripTick() end
  end)
end
end

---------------------------------------------------------------- start
function X.Login(shared, saved, mine)
  ui, db, me, K = shared, saved, mine, FF.Craft.Kit
  me.cool = me.cool or {}
  me.side = UnitFactionGroup and UnitFactionGroup("player") or me.side
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data) pcall(addLines, tip, data) end)
    if Enum.TooltipDataType.Unit then TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tip, data) pcall(mobLines, tip, data) end) end
  end
  local f = CreateFrame("Frame")
  for _, e in ipairs({"BAG_UPDATE_DELAYED", "BANKFRAME_CLOSED", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_SHOW", "UNIT_SPELLCAST_SUCCEEDED", "MERCHANT_SHOW", "MERCHANT_UPDATE"}) do pcall(f.RegisterEvent, f, e) end
  local bagsIn, coolIn, minute, second = 5, 6, 0, 0
  f:SetScript("OnEvent", function(_, e, unit, _, spell)
    if e == "BAG_UPDATE_DELAYED" then
      bagsIn = 1.5
      if MerchantFrame and MerchantFrame:IsShown() then f.shopIn = 0.4 end
    elseif e == "BANKFRAME_CLOSED" then bagsIn = 1
    elseif e == "MERCHANT_SHOW" or e == "MERCHANT_UPDATE" then f.shopIn = 0.2
    elseif e == "UNIT_SPELLCAST_SUCCEEDED" then if ok(unit) and unit == "player" and ok(spell) and me.known[spell] then coolIn, f.coolMore = 0.4, true end -- and once more, in case the game is slow
    else coolIn = math.min(coolIn or 1, 1) end
  end)
  local wait = 0
  f:SetScript("OnUpdate", function(_, dt)
    wait = wait + dt
    if wait < 0.2 then return end
    local d = wait; wait = 0
    if bagsIn then bagsIn = bagsIn - d; if bagsIn <= 0 then bagsIn = nil; saveBags() end end
    if f.shopIn then f.shopIn = f.shopIn - d; if f.shopIn <= 0 then f.shopIn = nil; layoutShop(); learnShop() end end
    if coolIn then
      coolIn = coolIn - d
      if coolIn <= 0 then coolIn = nil; if not (InCombatLockdown and InCombatLockdown()) then checkCooldowns() end; if f.coolMore then f.coolMore, coolIn = nil, 2 end end
    end
    second = second + d
    if second >= 1 then second = 0; liveCooldowns() end
    minute = minute + d
    if minute > 20 then minute = 0; announce() end
  end)
  FF.Ways.Login(saved); X.TripStart()
  X.frame, X.addLines, X.saveBags, X.checkCooldowns, X.announce, X.layoutShop = f, addLines, saveBags, checkCooldowns, announce, layoutShop
end
