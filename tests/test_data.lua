-- Data from outside: Gatherer's places, vendors you visit, and materials that only the game knows.
local W = WOW
GathererDB = {nodes={}, fishing={spots={[1429]={{x=0.5, y=0.5, catches=3, items={[6303]="2", [6289]=1, odd=2}}}}}}
GetProfessions = function() return 1 end
GetProfessionInfo = function(i) if i == 1 then return "Enchanting", 134400, 100, 150, 1, 0, 333, 0 end end
C_SpellBook.IsSpellKnown = function() return true end
C_TradeSkillUI.GetRecipeSchematic = function() return {reagentSlotSchematics={{reagents={{itemID=10940}}, quantityRequired=2, required=true}}} end
W.login(); W.clean("odd data in Gatherer")
local db, C = W.db, W.FF.Craft
W.check("Gatherer's place is copied", db.nodes[1429] ~= nil and db.gathererDone == true)
local dust = C.Wants()[10940] or 0 -- the book itself has materials for only a few enchants, the game has the rest
W.check("Home counts what your enchants need ("..dust..")", dust > 10)
local id
for k in pairs(W.FF.materials) do if not W.FF.matVendors[k] then id = k break end end
local function visit(side) C.LearnShop("Some Goblin", side, 1429, 0.5, 0.5, {id}); return db.shops[id][1].side end
W.check("a vendor one side found is for that side", visit("A") == "A" and visit("A") == "A")
W.check("a vendor both sides visited is for both", visit("H") == "-" and visit("A") == "-" and #db.shops[id] == 1)
W.clean("data")
