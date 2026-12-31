-- Disenchanting: does the book learn what an item gave, tell the guild, and believe only sensible messages?
local W = WOW
W.guild, W.roster = "Testers", {"Tester", "Alice"}
-- 278202 raid gear, 2300 a green, 274030 the essence, 20725 the crystal, 10940 dust
local GEAR = {[278202]={"Dreampiercer", 4, 65, 2}, [278203]={"Moonwoven Leggings", 4, 65, 4}, [2300]={"Test Vest", 2, 15, 4}, [999001]={"Odd Blade", 4, 65, 2}}
local MATS = {[274030]=true, [20725]=true, [10940]=true, [10938]=true}
local BAG = {278202, 2300, 999001}
local oldInstant, oldInfo = C_Item.GetItemInfoInstant, C_Item.GetItemInfo
C_Item.GetItemInfoInstant = function(id)
  id = tonumber(id)
  if GEAR[id] then return id, "", "", "INVTYPE_CHEST", 1, GEAR[id][4], 1 end
  if MATS[id] then return id, "", "", "", 1, 7, 12 end
  return oldInstant and oldInstant(id)
end
C_Item.GetItemInfo = function(id)
  local g = GEAR[tonumber(id)]
  if g then return g[1], "link", g[2], g[3], 60, "", "", 1, "INVTYPE_CHEST", 1, 1, g[4], 1 end
  return oldInfo and oldInfo(id)
end
C_Container = C_Container or {}
C_Container.GetContainerNumSlots = function(bag) return bag == 0 and #BAG or 0 end
C_Container.GetContainerItemID = function(bag, slot) return bag == 0 and BAG[slot] or nil end
C_Container.UseContainerItem = C_Container.UseContainerItem or function() end
C_Container.PickupContainerItem = C_Container.PickupContainerItem or function() end
W.login(); W.pass(30); W.clean("start")
local db, E = W.db, W.FF.Ench
local loot, source = {}, "Item-0-1"
W.FF.Nodes.ReadLoot = function() return loot end
GetLootSourceInfo = function() return source end
local function hear(text, channel, sender) W.fire("CHAT_MSG_ADDON", "SatchelAnvil", text, channel or "GUILD", sender or "Alice-Testrealm") end
local function breakIt(slot, name, ...)
  loot = {...}
  if slot then E.Touch(0, slot) end
  W.fire("UNIT_SPELLCAST_SENT", "player", name, "cast-1", 13262)
  W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 13262)
  W.fire("LOOT_READY"); W.fire("LOOT_OPENED")
end

W.check("raid gear tells about the essence before anybody tried", (E.Tip(278203) or ""):find("Malleable Essence of Nature") ~= nil)
W.check("a green doesn't", not (E.Tip(2300) or ""):find("Malleable"))

W.sent = {}
breakIt(1, "Dreampiercer", {id=20725, n=1}, {id=274030, n=1})
local b = db.broken[278202]
W.check("what came out is remembered, once", b and b.n == 1 and b.got[274030][1] == 1 and b.got[20725][1] == 1)
breakIt(nil, "Dreampiercer", {id=20725, n=2}, {id=274030, n=1})
W.check("found by its name when nothing was clicked", b.n == 2 and b.got[20725][2] == 1 and b.got[20725][3] == 2)
breakIt(2, "Dreampiercer", {id=20725, n=1}, {id=274030, n=1})
W.check("the game's name wins over the last click", b.n == 3 and not db.broken[2300])
W.check("the tooltip shows it", (E.Tip(278202) or ""):find("1%-2 Nexus Crystal, 1 Malleable Essence of Nature%. Seen 3 times") ~= nil, E.Tip(278202))
W.pass(20)
local told
for _, m in ipairs(W.sent) do local t = type(m) == "table" and (m.text or m[2]) or m; if tostring(t):find("^SAE1;") then told = t end end
W.check("the guild hears it", told ~= nil)

source = "Creature-0-1-1-1-1234-00"
breakIt(1, "Dreampiercer", {id=20725, n=1})
W.check("a body looted right after doesn't count", b.n == 3)
source = "Item-0-1"
breakIt(1, "Dreampiercer", {id=20725, n=1}, {id=2300, n=1})
W.check("loot with gear in it doesn't count", b.n == 3)
loot = {{id=20725, n=1}}
W.fire("UNIT_SPELLCAST_SENT", "player", "Dreampiercer", "c", 8690); W.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c", 8690); W.fire("LOOT_OPENED")
W.check("another spell doesn't count", b.n == 3)

if told then
  hear((told:gsub("^SAE1;%w+;", "SAE1;friend;")))
  W.check("a guildie's result is kept and added", db.brokenPool.friend and E.Seen(278202).n == 6)
  hear((told:gsub("^SAE1;%w+;", "SAE1;friend;")))
  W.check("the same message twice counts once", E.Seen(278202).n == 6)
end
hear("SAE1;friend;999001;4;4;65;1;10940:4:3:3")
W.check("an item that gives something else than the table says", (E.Tip(999001) or E.Of(999001, 4, 65, true)) and E.Of(999001, 4, 65, true)[1][1] == 10940)
db.brokenPool = {}
hear("SAE1;x1;278202;1;4;65;1;20725:1:1:1", "WHISPER", "Mallory-Otherrealm"); hear("SAE1;x1;278202;1;4;65;1;20725:1:1:1", "PARTY", "Mallory-Otherrealm")
for _, t in ipairs({"SAE1;x2;20725;1;4;65;1;20725:1:1:1", "SAE1;x2;278202;1;4;65;1;278203:1:1:1", "SAE1;x2;278202;1;4;65;1;20725:9:1:1", "SAE1;x2;278202;1;4;65;1;20725:1:5:2", "SAE1;x2;278202;0;4;65;1;20725:1:1:1", "SAE1;x2;278202;1;4;65;1;:"}) do hear(t) end
W.check("nothing from strangers and no nonsense", W.count(db.brokenPool) == 0)
math.randomseed(3)
for _ = 1, 3000 do local s = "SAE1;abc123;278202;3;4;65;1;20725:3:1:2,274030:3:1:1"; local at = math.random(#s); hear(s:sub(1, at)..({";", ":", "9999999999", "", ","})[math.random(5)]..s:sub(at + math.random(0, 3))) end
W.clean("disenchanting")
