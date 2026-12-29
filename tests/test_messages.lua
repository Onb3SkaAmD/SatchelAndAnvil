-- What other players send: does it arrive, is a stranger kept out, and can rubbish break anything?
local W = WOW
W.guild, W.roster = "Testers", {"Tester", "Alice", "Bob"}
W.login(); W.pass(30); W.clean("start")
local db = W.db
local GEAR = "SAD1;abc123;1234;1429;500;500;10;3;2300:1:2:12:0;Defias Thug"
local MOB = "SAM1;abc123;1429;1234;10;500500;Defias Thug"
local TRAIN = "SAT1;abc123;1429;500;500;A;Some Trainer;-11447"
local SKIN = "SAK1;abc123;2318;1429;500;500;10;1;Forest Wolf"
local BOX = "SAB1;abc123;4632;2;2589:3"
local ROUTE = "SAR1;1429;Loop;0a0a0b0b0c0c"
local function hear(text, channel, sender) W.fire("CHAT_MSG_ADDON", "SatchelAnvil", text, channel, sender) end
local function empty() db.gearPool, db.mobPool, db.trainerPool, db.skinPool, db.pool = {}, {}, {}, {}, {} end
local function kept() return W.count(db.gearPool) + W.count(db.mobPool) + W.count(db.trainerPool) + W.count(db.skinPool) + W.count(db.pool) end

for name, text in pairs({gear=GEAR, enemy=MOB, trainer=TRAIN, leather=SKIN, lockbox=BOX}) do
  empty(); hear(text, "GUILD", "Alice-Testrealm")
  W.check("a guildie's "..name.." find is kept", kept() == 1)
end
W.clean("finds from a guildie")

for _ = 1, 8 do hear(MOB, "GUILD", "Alice-Testrealm") end
hear(ROUTE, "GUILD", "Alice-Testrealm")
W.check("a route still arrives after eight finds from the same guildie", db.shared[1429] and #db.shared[1429] == 1)

empty()
for _, channel in ipairs({"WHISPER", "PARTY", "RAID", "YELL", "SAY", "INSTANCE_CHAT"}) do
  for _, text in ipairs({GEAR, MOB, TRAIN, SKIN, BOX}) do hear(text, channel, "Mallory-Otherrealm") end
end
W.check("nothing is kept from a stranger", kept() == 0)
empty(); hear(BOX, "WHISPER", "Bob-Testrealm")
W.check("a guildie's whispered answer is kept", kept() == 1)

empty()
for i = 1, 250 do hear("SAT1;junk"..i..";1429;500;500;A;Some Trainer;=11447", "GUILD", "Bob-Testrealm") end
hear(TRAIN, "GUILD", "Alice-Testrealm")
W.check("senders with nothing to keep don't use up the room", db.trainerPool.abc123 ~= nil)
W.errors = {}

-- Cut, doubled and scrambled messages
math.randomseed(7)
local seeds = {GEAR, MOB, TRAIN, SKIN, BOX, ROUTE, "SABQ;abc123", "SAV1;0.0.1", "SAV1;9.9.9", "SAGQ;1;ROGUE;60;300;171:300:abc,164:1:-", "SAGC;1;MAGE;60;0;", "SAGW;171",
  "SAGR;171;abc;1;2;1.2.3", "SAGR;171;abc;2;2;4.5", "SAGX", "got"}
local junk = {";", ":", ",", "|", "-", "+", "=", "0", "9", "99999999999999999999", "a", " ", "%", ".", "\0", "\255", "1e309", "nan", "-1", ""}
for round = 1, 20000 do
  local s = seeds[math.random(#seeds)]
  for _ = 1, math.random(3) do
    local kind, at = math.random(5), math.random(#s + 1)
    if kind == 1 then s = s:sub(1, at - 1)
    elseif kind == 2 then s = s:sub(1, at - 1)..junk[math.random(#junk)]..s:sub(at)
    elseif kind == 3 then s = s:sub(1, at - 1)..s:sub(at + math.random(4))
    elseif kind == 4 then s = s..s:sub(at)
    else s = s:gsub("%d+", function(d) return math.random(4) == 1 and tostring(math.random(0, 2147483646)) or d end) end
  end
  hear(s:sub(1, 255), ({"GUILD", "WHISPER", "PARTY", "YELL"})[math.random(4)], ({"Alice-Testrealm", "Mallory-Otherrealm", "Tester-Testrealm"})[math.random(3)])
  if round % 500 == 0 then W.pass(2, 1) end
end
W.clean("20000 scrambled messages")
