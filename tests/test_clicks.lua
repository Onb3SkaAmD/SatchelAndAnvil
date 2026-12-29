-- Open the book and click, hover, type and scroll everywhere. Not which page comes, only that nothing raises an error.
-- The character has professions, full bags and prices from Auctionator, so the pages have something to show.
local W = WOW
W.guild, W.roster = "Testers", {"Tester", "Alice", "Bob"}
local PROF = {{"Alchemy", 171, 150, 225}, {"Mining", 186, 300, 300}, false, {"Fishing", 356, 120, 150}, {"Cooking", 185, 75, 75}, {"First Aid", 129, 1, 75}}
rawset(_G, "GetProfessions", function() return PROF[1] and 1, PROF[2] and 2, nil, PROF[4] and 4, PROF[5] and 5, PROF[6] and 6 end)
rawset(_G, "GetProfessionInfo", function(i) local p = PROF[i]; if p then return p[1], 134400, p[3], p[4], 1, 0, p[2], 0 end end)
local function knows(spell) return type(spell) == "number" and spell % 3 ~= 0 end
rawset(_G, "IsPlayerSpell", knows)
C_SpellBook.IsSpellKnown = knows
local function have(id, bank) if type(id) ~= "number" then return 0 end local n = id % 5 == 0 and 20 or id % 11 == 0 and 3 or 0; if bank and id % 4 == 0 then n = n + 40 end return n end
rawset(_G, "GetItemCount", have)
C_Item.GetItemCount = have
C_Item.GetItemInfo = function(id)
  if type(id) ~= "number" then return nil end
  if id % 13 == 0 then return nil end -- not known to the game yet
  return "Item "..id, "|cffffffff|Hitem:"..id.."::::::::60:::::|h[Item "..id.."]|h|r", 1 + id % 4, 10 + id % 55, 1, "Type", "Sub", 20, id % 2 == 0 and "INVTYPE_CHEST" or "", 134400, 100 + id % 900, id % 3 == 0 and 2 or 4, 0
end
C_Item.GetItemNameByID = function(id) if type(id) == "number" and id % 13 ~= 0 then return "Item "..id end end
C_Item.IsItemDataCachedByID = function(id) return type(id) == "number" and id % 13 ~= 0 end
C_Item.GetItemMaxStackSizeByID = function() return 20 end
C_Spell.GetSpellName = function(id) return "Spell "..tostring(id) end
C_Spell.GetSpellCooldown = function() return {startTime = 0, duration = 0, isEnabled = true} end
C_QuestLog.IsQuestFlaggedCompleted = function(id) return type(id) == "number" and id % 2 == 0 end
local function price(_, id) if type(id) ~= "number" or id % 7 == 0 then return nil end return 50 + (id*37) % 9000 end
rawset(_G, "Auctionator", {
  API = {v1 = {GetAuctionPriceByItemID = price, GetAuctionPriceByItemLink = function() return 777 end, GetAuctionAgeByItemID = function(_, id) return id % 9 end,
    GetVendorPriceByItemID = function(_, id) return id % 17 == 0 and 25 or nil end, RegisterForDBUpdate = function(_, f) W.scanned = f end}},
  Database = {db = setmetatable({}, {__index = function() return nil end}), GetPriceHistory = function(_, key)
    local id = tonumber(key) or 1
    local out = {}
    for i = 1, 6 + id % 10 do out[i] = {minSeen = (50 + (id*37) % 9000)*(i == 1 and (id % 6 == 0 and 0.3 or 1) or 1 + (i % 3)/10), date = "d"..i, rawDay = 20000 - i} end
    return out
  end},
  SavedState = {TimeOfLastGetAllScan = 1798545600 - 7200},
})

W.login(); W.pass(30); W.clean("start")
local function try(what, f, ...)
  local a = {...}
  local good, e = xpcall(function() f(unpack(a)) end, debug.traceback)
  if not good then W.errors[#W.errors + 1] = what..": "..tostring(e) end
end
local slash = SlashCmdList.SATCHELANDANVIL
try("open", SatchelAndAnvil_Toggle)
for _, word in ipairs({"copper", "peacebloom", "minimap", "minimap", "linen", "zzzz", "elwynn", "a", "%", "[", "lockbox", "strange dust", "oily blackmouth", "anvil"}) do try("/satchel "..word, slash, word) end
W.clean("/satchel with all kinds of words")

math.randomseed(tonumber(os.getenv("SEED") or 1))
local TYPED = {"cop", "silk", "", "x", "bag", "wolf", "12", "%s", "(", "stormwind"}
local clicks = 0
for round = 1, 2500 do
  local can = {}
  for _, f in ipairs(W.frames) do
    local s = rawget(f, "__scripts")
    if s and (s.OnClick or s.OnEnter or s.OnMouseWheel or s.OnTextChanged or s.OnValueChanged) and f:IsVisible() and f:IsMouseEnabled() then can[#can + 1] = f end
  end
  local f = can[math.random(#can)]
  local s, pick = f.__scripts, math.random(10)
  if s.OnClick and pick <= 6 then clicks = clicks + 1; try("click", s.OnClick, f, math.random(5) == 1 and "RightButton" or "LeftButton", false)
  elseif s.OnEnter and pick <= 8 then try("point at", s.OnEnter, f); if s.OnLeave then try("leave", s.OnLeave, f) end
  elseif s.OnMouseWheel then try("scroll", s.OnMouseWheel, f, math.random(2) == 1 and 1 or -1)
  elseif s.OnTextChanged then f.__text = TYPED[math.random(#TYPED)]; try("type", s.OnTextChanged, f, true)
  elseif s.OnValueChanged then try("slide", s.OnValueChanged, f, math.random(100), true) end
  if round % 25 == 0 then W.pass(1, 0.5) end
  if not SatchelAndAnvilFrame:IsVisible() then try("open", SatchelAndAnvil_Toggle) end
end
W.check(clicks.." clicks on "..#W.frames.." frames", clicks > 500)
W.clean("clicking around")
