-- The fishing key reels in while the line is out, and your own game settings always come back.
local W = WOW
W.cvars = {SoftTargetInteract="1", SoftTargetInteractArc="0", SoftTargetInteractRange="10", SoftTargetNameplateInteract="0", SoftTargetIconGameObject="0", SoftTargetIconInteract="0",
  Sound_EnableSFX="1", Sound_SFXVolume="0.5", Sound_MusicVolume="0.4", Sound_AmbienceVolume="0.3", Sound_DialogVolume="0.2"}
local does
SetOverrideBinding = function(_, _, _, action) does = action end
SetOverrideBindingSpell = function(_, _, _, spell) does = "cast "..tostring(spell) end
GetInventoryItemID = function(_, slot) if slot == 16 then return 6256 end end -- a fishing pole in hand
C_Item.GetItemInfoInstant = function(id) return id, "Weapon", "Fishing Poles", "INVTYPE_2HWEAPON", 134400, 2, 20 end
C_Spell.GetSpellName = function(id) return (id == 7620 or id == 7731 or id == 131474) and "Fishing" or "Spell "..tostring(id) end
W.login()
local db, L = W.db, W.FF.Live
local function soft() return W.cvars.SoftTargetInteract.."/"..W.cvars.SoftTargetInteractArc.."/"..W.cvars.SoftTargetInteractRange end
local function is(what, want) W.check(what.." ("..soft()..")", soft() == want) end
local function cast(spell) W.fire("UNIT_SPELLCAST_CHANNEL_START", "player", "c", spell or 7620); W.pass(2) end
local function stop() W.fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "c", 7620); W.pass(12) end
local function light(on) db.icons.world = on; L.Apply() end

db.icons.splash = true
L.FishKey("F"); W.pass(1)
W.check("with a pole in hand the key casts", does == "cast Fishing")
for _, spell in ipairs({7620, 7731, 131474}) do
  cast(spell)
  W.check("spell "..spell..": the key reels in", does == "INTERACTTARGET")
  W.check("spell "..spell..": music is quiet", W.cvars.Sound_MusicVolume == "0")
  stop()
  W.check("spell "..spell..": the key casts again, your sound is back", does == "cast Fishing" and W.cvars.Sound_MusicVolume == "0.4" and W.cvars.Sound_SFXVolume == "0.5")
end
light(true); is("light on, not fishing", "3/2/10")
cast(); is("line out", "3/2/30"); stop(); is("after the cast", "3/2/10")
cast(); light(false); W.pass(2); stop(); is("light switched off during a cast", "1/0/10")
cast(); light(true); W.pass(2); stop(); is("light switched on during a cast", "3/2/10")
light(false); is("light off", "1/0/10")
cast(); W.fire("PLAYER_REGEN_DISABLED"); is("a fight during a cast", "1/0/10"); W.fire("PLAYER_REGEN_ENABLED"); stop()
cast(); W.fire("PLAYER_LOGOUT"); is("a reload during a cast", "1/0/10")
W.clean("fishing")
