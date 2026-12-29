-- The add-on loads, a character logs in, and a minute goes by.
local W = WOW
W.guild, W.roster = "Testers", {"Tester", "Alice"}
W.load(); W.clean("loading")
W.fire("ADDON_LOADED", "SatchelAndAnvil"); W.fire("PLAYER_LOGIN"); W.clean("logging in")
W.fire("PLAYER_ENTERING_WORLD", true, false); W.pass(60); W.clean("the first minute")
W.check("the saved data is there", type(SatchelAndAnvilDB) == "table" and type(SatchelAndAnvilDB.icons) == "table")
local toc
for line in io.lines("SatchelAndAnvil/SatchelAndAnvil.toc") do toc = toc or line:match("^## Version:%s*(%S+)") end
W.check("the .toc and FF.release have the same version ("..tostring(toc).." and "..tostring(W.FF.release)..")", toc == W.FF.release)
