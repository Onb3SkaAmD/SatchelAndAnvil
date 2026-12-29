-- A trainer's window hides what you already know. Before the book has seen your recipes, that must not count as "doesn't teach it".
local W = WOW
W.guild, W.roster = "Testers", {"Tester", "Alice"}
GetProfessions = function() return 1 end
GetProfessionInfo = function(i) if i == 1 then return "Alchemy", 134400, 150, 225, 1, 0, 171, 0 end end
W.login()
local entry
for _, t in ipairs(W.FF.trainers.Alchemy) do if t[2] ~= "H" and not entry then entry = t end end
local offers = {}
for _, r in ipairs(W.FF.Craft.Kit.all()) do if r.prof == "Alchemy" and r.skill > 150 then offers[#offers + 1] = r.name end end
local name = UnitName
UnitName = function(u) if u == "npc" then return entry[1] end return name(u) end
IsTradeskillTrainer = function() return true end
GetNumTrainerServices = function() return #offers end
GetTrainerServiceInfo = function(i) return offers[i], "unavailable" end
C_Spell.GetSpellName = function(id) return "Spell "..id end
local function wrong()
  local n = 0
  for _, v in pairs(W.db.trainers[entry[1]] and W.db.trainers[entry[1]].spells or {}) do if v == false then n = n + 1 end end
  return n
end
W.fire("TRAINER_SHOW"); W.pass(10)
W.check("the profession window was never open: nothing is marked as not taught ("..wrong()..")", wrong() == 0)
W.fire("TRAINER_CLOSED")
for _, c in pairs(W.db.chars) do c.scanned.Alchemy = true end
W.fire("TRAINER_SHOW"); W.pass(10)
W.check("once the book knows your recipes, what is missing does count ("..wrong()..")", wrong() > 0)
W.clean("the trainer")
