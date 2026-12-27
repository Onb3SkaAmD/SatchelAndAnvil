local _, FF = ...

-- Zone = { min level, max level, "A"/"H" for faction home zones }
FF.zones = {
  ["Dun Morogh"]={4,12,"A"}, ["Elwynn Forest"]={5,10,"A"}, ["Tirisfal Glades"]={5,12,"H"},
  ["Westfall"]={9,18,"A"}, ["Loch Modan"]={10,18,"A"}, ["Silverpine Forest"]={10,20,"H"},
  ["Redridge Mountains"]={15,25,"A"}, ["Duskwood"]={19,30}, ["Wetlands"]={20,30},
  ["Hillsbrad Foothills"]={20,31}, ["Alterac Mountains"]={27,39}, ["Arathi Highlands"]={30,40},
  ["Stranglethorn Vale"]={30,44}, ["Swamp of Sorrows"]={36,43}, ["Riverglades"]={36,44},
  ["Badlands"]={36,45}, ["The Hinterlands"]={41,49}, ["Searing Gorge"]={43,48},
  ["Blasted Lands"]={46,55}, ["Western Plaguelands"]={46,57}, ["Burning Steppes"]={50,59},
  ["Deadwind Pass"]={50,60}, ["Eastern Plaguelands"]={54,59},
  ["Durotar"]={5,10,"H"}, ["Mulgore"]={5,10,"H"}, ["Teldrassil"]={5,11,"A"},
  ["The Barrens"]={10,25,"H"}, ["Darkshore"]={11,19,"A"}, ["Stonetalon Mountains"]={15,25},
  ["Ashenvale"]={19,30}, ["Thousand Needles"]={24,35}, ["Desolace"]={30,39},
  ["Dustwallow Marsh"]={36,43}, ["Feralas"]={40,50}, ["Tanaris"]={40,50}, ["Azshara"]={42,55},
  ["Felwood"]={47,54}, ["Un'Goro Crater"]={48,55}, ["Silithus"]={55,59}, ["Winterspring"]={55,60},
  ["Zephras Isle"]={3,12}, ["Mount Hyjal"]={60,60},
  -- Places without a level range, mostly for vendors and trainers
  ["Stormwind City"]={90,90,"A",town="City"}, ["Ironforge"]={90,90,"A",town="City"}, ["Darnassus"]={90,90,"A",town="City"},
  ["Orgrimmar"]={90,90,"H",town="City"}, ["Thunder Bluff"]={90,90,"H",town="City"}, ["Undercity"]={90,90,"H",town="City"},
  ["Moonglade"]={91,91,town="Neutral area"}, ["Shen'dralas"]={91,91,town="New in Forever"},
}

-- Rating: 3 = best, 2 = good, 1 = also found (from original Classic data).
-- To add a zone: copy a {"Zone", rating, "tip"} entry. classic=true: whole entry is Classic data.
FF.resources = {}
local function add(kind, name, skill, item, zones, note, classic)
  FF.resources[#FF.resources+1] = {kind=kind, name=name, skill=skill, item=item, zones=zones, note=note, classic=classic}
end
local function H(...) add("herb", ...) end
local function O(...) add("ore", ...) end
local function S(...) add("skin", ...) end
-- Cloth: levels = the enemies that drop it. Fish: skill comes from the zones below.
local function C(name, from, to, item, zones, note)
  add("cloth", name, from, item, zones, note)
  FF.resources[#FF.resources].levels = from.."-"..to
end
-- Fishing skill at which no fish get away, per zone.
FF.fishing = {
  ["Dun Morogh"]=25, ["Durotar"]=25, ["Elwynn Forest"]=25, ["Mulgore"]=25, ["Teldrassil"]=25, ["Tirisfal Glades"]=25,
  ["Darkshore"]=75, ["Loch Modan"]=75, ["Silverpine Forest"]=75, ["The Barrens"]=75, ["Westfall"]=75,
  ["Ashenvale"]=150, ["Duskwood"]=150, ["Hillsbrad Foothills"]=150, ["Redridge Mountains"]=150, ["Stonetalon Mountains"]=150, ["Wetlands"]=150,
  ["Alterac Mountains"]=225, ["Arathi Highlands"]=225, ["Desolace"]=225, ["Dustwallow Marsh"]=225, ["Stranglethorn Vale"]=225,
  ["Swamp of Sorrows"]=225, ["Thousand Needles"]=225, ["Riverglades"]=225,
  ["Azshara"]=300, ["Felwood"]=300, ["Feralas"]=300, ["Tanaris"]=300, ["The Hinterlands"]=300, ["Un'Goro Crater"]=300, ["Western Plaguelands"]=300,
  ["Burning Steppes"]=425, ["Deadwind Pass"]=425, ["Eastern Plaguelands"]=425, ["Silithus"]=425, ["Winterspring"]=425,
}
-- Lowest skill at which you can catch anything there.
local START = {[25]=1, [75]=1, [150]=55, [225]=130, [300]=205, [425]=330}
FF.fishStart = START
-- When a fish bites. The game goes by server time, in four parts of a day: midnight-6, 6-noon, noon-6, 6-midnight.
-- 3 = best, 2 = fewer, 1 = least, 0 = not at all. season: its best three months, from the 21st. From original Classic.
FF.fishTimes = {
  [13759]={3,2,0,2}, [13760]={0,2,3,2}, -- Nightfin Snapper, Sunscale Salmon
  [13422]={3,2,1,2}, [13890]={3,2,1,2}, [13757]={1,2,3,2}, -- Stonescale Eel, Plated Armorfish, Lightning Eel
  [13755]={1,2,3,2, season="winter"}, [13756]={1,2,3,2, season="summer"}, -- Winter Squid, Summer Bass
}
local function F(name, item, zones, note)
  local low
  for _, z in ipairs(zones) do
    local n = START[FF.fishing[z[1]]]
    if not low or n < low then low = n end
  end
  add("fish", name, low, item, zones, note)
end

-------------------------------------------------------------------- HERBS
H("Peacebloom",1,2447,{{"The Barrens",3},{"Tirisfal Glades",3},{"Teldrassil",3},{"Durotar",3},{"Mulgore",3},{"Dun Morogh",3},{"Elwynn Forest",3,"Close together"},{"Zephras Isle",2},{"Silverpine Forest",2},{"Loch Modan",2,"Close together"},{"Westfall",2,"Close together"},{"Darkshore",1}},"Open grassland.")
H("Silverleaf",1,765,{{"Tirisfal Glades",3},{"Teldrassil",3},{"Elwynn Forest",3},{"Dun Morogh",3},{"Mulgore",3},{"The Barrens",3},{"Durotar",3},{"Zephras Isle",2},{"Silverpine Forest",2},{"Loch Modan",2},{"Westfall",2},{"Darkshore",2}},"At the base of trees and bushes.")
H("Earthroot",15,2449,{{"The Barrens",3},{"Tirisfal Glades",3},{"Teldrassil",3},{"Dun Morogh",3},{"Mulgore",3},{"Redridge Mountains",3,"Close together"},{"Zephras Isle",2},{"Durotar",2},{"Elwynn Forest",2},{"Westfall",2},{"Darkshore",2},{"Silverpine Forest",2},{"Loch Modan",1}},"Hillsides and cliffs.")
H("Frilled Lichen",15,249399,{{"The Barrens",3,"From Earthroot, Mageroyal, Briarthorn, Bruiseweed"},{"Redridge Mountains",3,"From Earthroot, Briarthorn, Bruiseweed, Mageroyal"},{"Stranglethorn Vale",2,"From Stranglekelp, Kingsblood, Wild Steelbloom"},{"Wetlands",2,"From Stranglekelp, Kingsblood, Bruiseweed, Wild Steelbloom"},{"Hillsbrad Foothills",2,"From Bruiseweed, Kingsblood, Briarthorn, Stranglekelp"},{"Westfall",2,"From Briarthorn, Bruiseweed, Earthroot, Mageroyal"},{"Ashenvale",2,"From Mageroyal, Briarthorn, Stranglekelp, Kingsblood"},{"Darkshore",2,"From Mageroyal, Stranglekelp, Briarthorn, Bruiseweed"},{"Silverpine Forest",2,"From Briarthorn, Bruiseweed, Earthroot, Mageroyal"},{"Stonetalon Mountains",2,"From Bruiseweed, Wild Steelbloom, Mageroyal"},{"Loch Modan",2,"From Briarthorn, Bruiseweed, Earthroot, Mageroyal"},{"Duskwood",2,"From Briarthorn, Grave Moss, Bruiseweed"},{"Zephras Isle",1,"From Earthroot, Mageroyal"},{"Riverglades",1,"From Kingsblood, Stranglekelp, Wild Steelbloom"},{"Desolace",1,"From Grave Moss, Bruiseweed, Kingsblood, Stranglekelp"},{"Thousand Needles",1,"From Bruiseweed, Kingsblood, Wild Steelbloom"},{"Arathi Highlands",1,"From Wild Steelbloom, Grave Moss, Kingsblood"},{"Teldrassil",1,"From Earthroot, Mageroyal"},{"Durotar",1,"From Earthroot, Mageroyal"}},"New in Forever. Has no plant of its own: a scarce bonus from herbs from Earthroot up to Kingsblood. Also sold by Mister Graphed in Riverglades.")
H("Mageroyal",50,785,{{"The Barrens",3},{"Westfall",3,"Close together"},{"Silverpine Forest",2},{"Darkshore",2},{"Loch Modan",2,"Close together"},{"Redridge Mountains",2,"Close together"},{"Duskwood",2,"Close together"},{"Zephras Isle",1},{"Wetlands",1},{"Ashenvale",1},{"Teldrassil",1},{"Stonetalon Mountains",1},{"Durotar",1},{"Hillsbrad Foothills",1}},"Open ground.")
H("Briarthorn",70,2450,{{"The Barrens",3},{"Duskwood",3,"Close together"},{"Redridge Mountains",3,"Close together"},{"Westfall",2},{"Silverpine Forest",2},{"Wetlands",2},{"Hillsbrad Foothills",2},{"Ashenvale",2},{"Stonetalon Mountains",2},{"Darkshore",2},{"Loch Modan",2,"Close together"}},"Next to trees and bushes.")
H("Swiftthistle",50,2452,{{"The Barrens",3,"From Briarthorn, Mageroyal"},{"Westfall",3,"From Briarthorn, Mageroyal"},{"Darkshore",2,"From Mageroyal, Briarthorn"},{"Duskwood",2,"From Briarthorn, Mageroyal"},{"Hillsbrad Foothills",2,"From Mageroyal, Briarthorn"},{"Ashenvale",1,"From Mageroyal, Briarthorn"},{"Stonetalon Mountains",1,"From Briarthorn, Mageroyal"}},"Has no node of its own: a bonus from picking Mageroyal and Briarthorn.")
H("Stranglekelp",85,3820,{{"Stranglethorn Vale",3,"Along the coast"},{"Wetlands",3,"Along the coast"},{"Darkshore",3,"Along the coast"},{"Hillsbrad Foothills",3,"Close together. South coast"},{"Riverglades",2},{"Ashenvale",2,"Zoram Strand"},{"The Barrens",2},{"Westfall",2},{"Desolace",2,"Along the coast"},{"Swamp of Sorrows",2,"Close together"},{"The Hinterlands",1},{"Silverpine Forest",1},{"Feralas",1},{"Dustwallow Marsh",1},{"Azshara",1},{"Tanaris",1}},"Underwater.")
H("Bruiseweed",100,2453,{{"The Barrens",3},{"Stonetalon Mountains",3},{"Ashenvale",3},{"Redridge Mountains",3,"Close together"},{"Hillsbrad Foothills",2},{"Westfall",2},{"Wetlands",2},{"Duskwood",2},{"Thousand Needles",2},{"Desolace",2},{"Silverpine Forest",1},{"Darkshore",1},{"Loch Modan",1},{"Arathi Highlands",1}},"Near buildings and camps, and on hills.")
H("Wild Steelbloom",115,3355,{{"Stranglethorn Vale",3},{"Stonetalon Mountains",3},{"Arathi Highlands",3},{"Riverglades",2},{"The Barrens",2},{"Wetlands",2},{"Thousand Needles",2},{"Hillsbrad Foothills",2},{"Duskwood",2,"Close together"},{"Badlands",2,"Close together"},{"Ashenvale",1},{"Desolace",1}},"Cliffs and steep hills.")
H("Grave Moss",120,3369,{{"Desolace",3,"Kodo Graveyard"},{"Duskwood",3,"Raven Hill Cemetery"},{"Shen'dralas",2},{"Wetlands",2},{"Arathi Highlands",1},{"The Barrens",1}},"Graveyards and crypts.")
H("Kingsblood",125,3356,{{"Stranglethorn Vale",3},{"Hillsbrad Foothills",3},{"Wetlands",3},{"Ashenvale",3},{"The Barrens",3},{"Stonetalon Mountains",3},{"Alterac Mountains",3,"Close together"},{"Riverglades",2},{"Arathi Highlands",2},{"Thousand Needles",2},{"Duskwood",2},{"Dustwallow Marsh",2},{"Badlands",2},{"Desolace",2},{"Swamp of Sorrows",2,"Close together"}},"Open grassland.")
H("Liferoot",150,3357,{{"Stranglethorn Vale",3},{"Dustwallow Marsh",3},{"Wetlands",3},{"Swamp of Sorrows",3,"Close together"},{"Alterac Mountains",2},{"Ashenvale",2},{"Desolace",2},{"Riverglades",1},{"Feralas",1},{"Arathi Highlands",1},{"Hillsbrad Foothills",1},{"The Hinterlands",1}},"River banks and lake shores.")
H("Rosecap",150,249424,{{"Stranglethorn Vale",3,"From Liferoot, Goldthorn, Khadgar's Whisker, Fadeleaf"},{"Feralas",3,"From Goldthorn, Khadgar's Whisker, Purple Lotus, Liferoot"},{"Dustwallow Marsh",3,"From Liferoot, Fadeleaf, Goldthorn, Khadgar's Whisker"},{"Alterac Mountains",3,"From Wintersbite, Liferoot, Fadeleaf, Goldthorn"},{"Swamp of Sorrows",3,"From Fadeleaf, Goldthorn, Khadgar's Whisker"},{"Arathi Highlands",2,"From Fadeleaf, Goldthorn, Khadgar's Whisker, Liferoot"},{"Tanaris",2,"From Firebloom, Purple Lotus"},{"The Hinterlands",2,"From Purple Lotus, Fadeleaf, Goldthorn, Khadgar's Whisker"},{"Searing Gorge",2,"From Firebloom"},{"Badlands",2,"From Firebloom, Fadeleaf, Goldthorn, Khadgar's Whisker"},{"Riverglades",1,"From Goldthorn, Khadgar's Whisker, Liferoot"},{"Azshara",1,"From Purple Lotus, Goldthorn, Khadgar's Whisker"},{"Wetlands",1,"From Liferoot"},{"Western Plaguelands",1,"From Arthas' Tears"},{"Eastern Plaguelands",1,"From Arthas' Tears"},{"Felwood",1,"From Arthas' Tears, Purple Lotus"}},"New in Forever. Has no plant of its own: a scarce bonus from herbs from Liferoot up to Arthas' Tears. Also sold by Mister Graphed in Riverglades.")
H("Fadeleaf",160,3818,{{"Dustwallow Marsh",3},{"Stranglethorn Vale",3},{"Arathi Highlands",3},{"Swamp of Sorrows",3,"Close together"},{"Alterac Mountains",2},{"Badlands",2},{"The Hinterlands",2}},"Under trees.")
H("Goldthorn",170,3821,{{"Stranglethorn Vale",3},{"Feralas",3},{"Swamp of Sorrows",3,"Close together"},{"Riverglades",2},{"Arathi Highlands",2},{"Dustwallow Marsh",2},{"Alterac Mountains",2},{"Badlands",2,"Close together"},{"The Hinterlands",1},{"Azshara",1}},"Hilltops and cliffs.")
H("Khadgar's Whisker",185,3358,{{"Stranglethorn Vale",3},{"Feralas",3},{"Swamp of Sorrows",3,"Close together"},{"Dustwallow Marsh",2},{"Arathi Highlands",2},{"Alterac Mountains",2},{"Badlands",2,"Close together"},{"Riverglades",1},{"Azshara",1},{"The Hinterlands",1}},"Next to trees.")
H("Wintersbite",195,3819,{{"Alterac Mountains",3,"Snowy areas"}},"Only grows in Alterac Mountains.")
H("Firebloom",205,4625,{{"Tanaris",3},{"Searing Gorge",3},{"Blasted Lands",1},{"Badlands",1}},"Hot, open desert.")
H("Purple Lotus",210,8831,{{"The Hinterlands",3},{"Feralas",3},{"Azshara",3},{"Tanaris",3},{"Stranglethorn Vale",2},{"Felwood",1},{"Ashenvale",1},{"Badlands",1}},"Around ruins. Can also give Wildvine.")
H("Wildvine",210,8153,{{"The Hinterlands",3,"From Purple Lotus"},{"Feralas",3,"From Purple Lotus"},{"Azshara",3,"From Purple Lotus"},{"Tanaris",3,"From Purple Lotus"},{"Stranglethorn Vale",2,"From Purple Lotus"}},"Has no node of its own: a bonus from Purple Lotus. Classic trolls in Hinterlands and Stranglethorn also drop it.")
H("Arthas' Tears",220,8836,{{"Western Plaguelands",3},{"Eastern Plaguelands",3},{"Felwood",2}},"Open, corrupted ground.")
H("Fel Creep",220,11514,{{"Felwood",3,"From Gromsblood, Arthas' Tears, Golden Sansam, Dreamfoil"}},"Has no plant of its own: a bonus from herbs in Felwood, used for the salves there.")
H("Sungrass",230,8838,{{"Feralas",3},{"The Hinterlands",3},{"Un'Goro Crater",3,"Close together"},{"Azshara",2},{"Blasted Lands",2,"Close together"},{"Western Plaguelands",1},{"Eastern Plaguelands",1},{"Burning Steppes",1},{"Felwood",1},{"Silithus",1}},"Open grassland.")
H("Stranglevine",230,249274,{{"Eastern Plaguelands",3,"From Dreamfoil, Plaguebloom, Sungrass, Golden Sansam"},{"Winterspring",3,"From Mountain Silversage, Icecap"},{"Azshara",3,"From Sungrass, Golden Sansam, Dreamfoil, Mountain Silversage"},{"Western Plaguelands",3,"From Plaguebloom, Dreamfoil, Mountain Silversage, Sungrass"},{"Un'Goro Crater",3,"From Blindweed, Golden Sansam, Mountain Silversage, Dreamfoil"},{"Felwood",3,"From Gromsblood, Golden Sansam, Dreamfoil, Plaguebloom"},{"Swamp of Sorrows",3,"From Blindweed"},{"Mount Hyjal",2,"From Marefoil, Demonsage"},{"The Hinterlands",2,"From Sungrass, Ghost Mushroom, Golden Sansam"},{"Feralas",2,"From Sungrass, Golden Sansam"},{"Burning Steppes",2,"From Black Lotus, Mountain Silversage, Dreamfoil, Golden Sansam"},{"Silithus",2,"From Black Lotus, Golden Sansam, Dreamfoil, Mountain Silversage"},{"Blasted Lands",1,"From Gromsblood, Sungrass"},{"Desolace",1,"From Ghost Mushroom, Gromsblood"}},"New in Forever. Has no plant of its own: a scarce bonus from herbs from Sungrass up. Also sold by Mister Graphed in Riverglades.")
H("Blindweed",235,8839,{{"Swamp of Sorrows",3},{"Un'Goro Crater",1}},"Beside water.")
H("Ghost Mushroom",245,8845,{{"The Hinterlands",3,"Skulk Rock cave"},{"Desolace",2,"Maraudon"}},"Only inside caves.")
H("Gromsblood",250,8846,{{"Felwood",3},{"Blasted Lands",3},{"Desolace",2,"Mannoroc Coven"},{"Ashenvale",2,"Demon Fall Canyon"}},"Demon-corrupted ground.")
H("Golden Sansam",260,13464,{{"Azshara",3},{"Un'Goro Crater",3},{"Eastern Plaguelands",2},{"The Hinterlands",2},{"Felwood",2},{"Silithus",2},{"Burning Steppes",2},{"Feralas",1}},"Open ground.")
H("Dreamfoil",270,13463,{{"Un'Goro Crater",3},{"Azshara",3},{"Eastern Plaguelands",3},{"Felwood",3},{"Mount Hyjal",2},{"Western Plaguelands",2},{"Burning Steppes",2},{"Silithus",2}},"Open ground.")
H("Mountain Silversage",280,13465,{{"Winterspring",3},{"Un'Goro Crater",3},{"Burning Steppes",3,"Close together"},{"Mount Hyjal",2},{"Eastern Plaguelands",2},{"Azshara",2},{"Felwood",2},{"Silithus",2},{"Western Plaguelands",1}},"Cliffs and high ground.")
H("Plaguebloom",285,13466,{{"Eastern Plaguelands",3},{"Western Plaguelands",3},{"Felwood",2}},"Corrupted ground.")
H("Icecap",290,13467,{{"Winterspring",3}},"Only grows in Winterspring, on snowy cliffs.")
H("Black Lotus",300,13468,{{"Burning Steppes",3},{"Eastern Plaguelands",3},{"Silithus",3},{"Winterspring",3},{"Mount Hyjal",2}},"Very rare, with few spawns per zone. High-level herbs from Gromsblood up can also hold one, but only 1 to 3 times in 100.")
H("Marefoil",300,248823,{{"Mount Hyjal",3}},"New in Forever.")
H("Demonsage",300,248821,{{"Mount Hyjal",3}},"New in Forever.")
H("Death Lotus",300,248822,{{"Mount Hyjal",3}},"New in Forever. Needs the Lotus Claw glove enchant for a chance to get it in Mount Hyjal.")

-------------------------------------------------------------------- ORES
O("Copper Ore",1,2770,{{"Zephras Isle",3,"More veins than anywhere else"},{"The Barrens",3},{"Loch Modan",3,"Close together"},{"Durotar",2,"Hillsides"},{"Dun Morogh",2},{"Elwynn Forest",2,"Fargodeep Mine and the ridges"},{"Tirisfal Glades",2},{"Darkshore",2},{"Westfall",2},{"Mulgore",2},{"Redridge Mountains",2,"Close together"},{"Silverpine Forest",1},{"Ashenvale",1},{"Stonetalon Mountains",1},{"Duskwood",1},{"Thousand Needles",1},{"Hillsbrad Foothills",1},{"Wetlands",1}})
O("Tin Ore",65,2771,{{"The Barrens",3,"Far south, near the Razorfen dungeons"},{"Ashenvale",3,"Northwest"},{"Hillsbrad Foothills",3,"Around Tarren Mill"},{"Redridge Mountains",3,"Close together. Rethban Caverns"},{"Wetlands",2,"Thelgen Rock spider cave"},{"Silverpine Forest",2},{"Stonetalon Mountains",2},{"Thousand Needles",2},{"Darkshore",2},{"Duskwood",2},{"Desolace",2},{"Riverglades",1},{"Loch Modan",1},{"Westfall",1},{"Arathi Highlands",1},{"Stranglethorn Vale",1},{"Dustwallow Marsh",1}})
O("Silver Ore",75,2775,{{"Ashenvale",3},{"Thousand Needles",3},{"Hillsbrad Foothills",3},{"Arathi Highlands",3},{"Alterac Mountains",3},{"The Barrens",3},{"Desolace",3},{"Stranglethorn Vale",3},{"Redridge Mountains",3,"Close together"},{"Wetlands",2},{"Duskwood",2},{"Stonetalon Mountains",2},{"Silverpine Forest",2},{"Badlands",2},{"Darkshore",2},{"Dustwallow Marsh",2},{"Swamp of Sorrows",2,"Close together"},{"Riverglades",1},{"Loch Modan",1},{"Westfall",1},{"Tanaris",1},{"Feralas",1}},"Rare: appears in place of other veins, so farm the common ore there.")
O("Iron Ore",125,2772,{{"Arathi Highlands",3},{"Alterac Mountains",3},{"Stranglethorn Vale",3},{"Thousand Needles",3,"Along the outer walls"},{"Desolace",3},{"Badlands",3,"Close together. West, south and the middle peaks"},{"Riverglades",2,"Central area"},{"Hillsbrad Foothills",2,"Yeti cave"},{"Ashenvale",2},{"Swamp of Sorrows",2},{"Dustwallow Marsh",2},{"Shen'dralas",1},{"Duskwood",1},{"Tanaris",1},{"Wetlands",1},{"Feralas",1},{"Stonetalon Mountains",1}})
O("Gold Ore",155,2776,{{"Desolace",3},{"Arathi Highlands",3},{"Stranglethorn Vale",3},{"Alterac Mountains",3},{"Badlands",3},{"The Hinterlands",3},{"Thousand Needles",3},{"Tanaris",3},{"Feralas",2},{"Swamp of Sorrows",2},{"Dustwallow Marsh",2},{"Hillsbrad Foothills",2},{"Ashenvale",2},{"Searing Gorge",2},{"Riverglades",1},{"Azshara",1},{"Burning Steppes",1},{"Western Plaguelands",1},{"Felwood",1},{"Blasted Lands",1},{"Duskwood",1},{"Stonetalon Mountains",1},{"Wetlands",1},{"Un'Goro Crater",1},{"Winterspring",1},{"Silithus",1},{"Eastern Plaguelands",1}},"Rare: appears in place of other veins, so farm iron there.")
O("Mithril Ore",175,3858,{{"The Hinterlands",3,"The most mithril of any zone"},{"Desolace",3},{"Tanaris",3},{"Badlands",3,"Close together. East side and south"},{"Searing Gorge",3,"Close together"},{"Feralas",2},{"Azshara",2},{"Stranglethorn Vale",2},{"Burning Steppes",2},{"Arathi Highlands",2},{"Swamp of Sorrows",2},{"Felwood",2},{"Western Plaguelands",2},{"Blasted Lands",2},{"Alterac Mountains",2},{"Shen'dralas",1},{"Riverglades",1},{"Dustwallow Marsh",1},{"Un'Goro Crater",1},{"Winterspring",1},{"Silithus",1},{"Thousand Needles",1},{"Stonetalon Mountains",1},{"Eastern Plaguelands",1}},"Maraudon and Uldaman also have veins inside.")
O("Truesilver Ore",230,7911,{{"Silithus",3},{"The Hinterlands",3},{"Burning Steppes",3},{"Un'Goro Crater",3},{"Winterspring",3},{"Tanaris",3},{"Eastern Plaguelands",3},{"Desolace",3},{"Searing Gorge",3,"Close together"},{"Swamp of Sorrows",3,"Close together"},{"Azshara",2},{"Feralas",2},{"Felwood",2},{"Western Plaguelands",2},{"Badlands",2},{"Blasted Lands",2},{"Stranglethorn Vale",2},{"Arathi Highlands",2},{"Alterac Mountains",1},{"Dustwallow Marsh",1},{"Stonetalon Mountains",1}},"Rare: appears in place of other veins, so farm mithril there.")
O("Dark Iron Ore",230,11370,{{"Burning Steppes",3},{"Searing Gorge",3}},"Also found inside Blackrock Depths.")
O("Thorium Ore",245,10620,{{"Mount Hyjal",3,"Richest thorium zone"},{"Silithus",3},{"Un'Goro Crater",3},{"Winterspring",3,"Small and rich veins"},{"Eastern Plaguelands",3},{"Burning Steppes",3,"Small and rich veins"},{"Felwood",2},{"Western Plaguelands",2},{"Searing Gorge",2,"Close together"},{"Azshara",1,"Rich veins"},{"Blasted Lands",1,"Small veins"},{"Tanaris",1},{"Swamp of Sorrows",1,"Small veins"},{"Feralas",1},{"The Hinterlands",1}},"Small veins need 245 skill, rich veins need 275.")
O("Heavy Thorium Ore",300,248815,{{"Mount Hyjal",3,"Dae'Gun southern hills are the calmest; also Mourning's Rest"}},"New in Forever. Only in Mount Hyjal.")
O("Arcane Crystal",245,12363,{{"Winterspring",3,"From Thorium"},{"Burning Steppes",3,"From Thorium"},{"Mount Hyjal",2,"From Thorium"},{"Azshara",2,"From Thorium"}},"Rare bonus from thorium veins.")
O("Pyrite",1,249391,{{"Zephras Isle",3,"From Copper"},{"The Barrens",3,"From Tin, Copper, Silver"},{"Redridge Mountains",3,"From Tin, Copper, Silver"},{"Ashenvale",2,"From Iron, Tin, Copper, Silver"},{"Hillsbrad Foothills",2,"From Iron, Tin, Copper, Silver"},{"Thousand Needles",2,"From Iron, Copper, Silver, Tin"},{"Darkshore",2,"From Copper, Silver, Tin"},{"Durotar",2,"From Copper"},{"Westfall",2,"From Copper, Silver, Tin"},{"Loch Modan",2,"From Tin, Copper, Silver"},{"Arathi Highlands",2,"From Iron, Silver, Tin"},{"Silverpine Forest",2,"From Copper, Tin, Silver"},{"Duskwood",2,"From Copper, Iron, Tin, Silver"},{"Alterac Mountains",2,"From Silver, Iron"},{"Riverglades",1,"From Iron, Silver, Tin"},{"Stonetalon Mountains",1,"From Copper, Iron, Silver, Tin"},{"Wetlands",1,"From Tin, Silver, Copper, Iron"},{"Desolace",1,"From Iron, Silver, Tin"},{"Stranglethorn Vale",1,"From Iron, Silver, Tin"},{"Badlands",1,"From Iron, Silver"},{"Dustwallow Marsh",1,"From Iron, Silver, Tin"}},"New in Forever. Scarce bonus from Copper, Tin, Silver and Iron veins, so farm those.")
O("Bauxite",125,249425,{{"The Hinterlands",3,"From Mithril, Gold"},{"Desolace",3,"From Mithril, Gold"},{"Badlands",3,"From Mithril, Gold"},{"Searing Gorge",3,"From Mithril, Gold"},{"Feralas",2,"From Mithril, Gold"},{"Stranglethorn Vale",2,"From Gold, Mithril"},{"Burning Steppes",2,"From Mithril, Gold"},{"Arathi Highlands",2,"From Gold, Mithril"},{"Alterac Mountains",2,"From Gold, Mithril"}},"New in Forever. Scarce bonus from Gold and Mithril veins, so farm those.")
O("Pitchblende",230,249426,{{"Mount Hyjal",3,"From Thorium, Heavy Thorium"},{"Burning Steppes",3,"From Dark Iron, Thorium, Truesilver"},{"Winterspring",2,"From Thorium"},{"Eastern Plaguelands",2,"From Thorium, Truesilver"},{"Searing Gorge",2,"From Dark Iron, Truesilver"},{"Badlands",1,"From Truesilver"},{"The Hinterlands",1,"From Truesilver"},{"Alterac Mountains",1,"From Truesilver"},{"Azshara",1,"From Thorium"},{"Blasted Lands",1,"From Thorium, Truesilver"},{"Swamp of Sorrows",1,"From Thorium, Truesilver"}},"New in Forever. Has no vein of its own: a scarce bonus from Truesilver, Dark Iron and Thorium veins. Also sold by Mister Graphed in Riverglades.")
O("Fel Crystal",300,248819,{{"Mount Hyjal",3,"From Heavy Thorium"}},"New in Forever. Has no vein of its own: a scarce bonus from Heavy Thorium veins. Also sold by Mister Graphed in Riverglades.")
O("Torbernite",300,248820,{{"Mount Hyjal",3,"From Heavy Thorium"}},"New in Forever. Has no vein of its own: a scarce bonus from Heavy Thorium veins. Also sold by Mister Graphed in Riverglades.")

-------------------------------------------------------------------- SKINS
local light={{"The Barrens",3,"Hyenas from the Crossroads to Ratchet, then south to Camp Taurajo"},{"Darkshore",3,"Bears, moonstalkers and striders south of Auberdine"},{"Loch Modan",2,"Bears, boars"},{"Silverpine Forest",2,"Worgs, bears"},{"Mulgore",2,"Plainstriders, wolves, cougars"},{"Durotar",2,"Boars, raptors"},{"Dun Morogh",2,"Boars, wolves, bears"},{"Elwynn Forest",2,"Wolves, boars, bears"},{"Westfall",1,"Boars, coyotes"}}
local medium={{"Hillsbrad Foothills",3,"Turtles on the river south of Tarren Mill, bears near Southshore, yeti cave"},{"Wetlands",3,"Raptors, dragon whelps"},{"Ashenvale",2,"Wolves, bears"},{"Thousand Needles",2,"Cougars; turtles in the Shimmering Flats"},{"The Barrens",1,"Beasts in the south"},{"Duskwood",1,"Wolves"},{"Redridge Mountains",1,"Boars, dragon whelps"}}
local heavy={{"Stranglethorn Vale",3,"Tigers and crocolisks north; raptors, panthers and gorillas south"},{"Riverglades",3,"Coyotes, lions, vipers, crabs, boars, crocolisks"},{"Dustwallow Marsh",2,"Crocolisks, raptors, turtles"},{"Desolace",2,"Kodos, hyenas"},{"Badlands",2,"Coyotes, cougars"},{"Arathi Highlands",1,"Raptors"},{"Swamp of Sorrows",1,"Jaguars, crocolisks"},{"Alterac Mountains",1,"Mountain lions"}}
local thick={{"Feralas",3,"Yeti caves, or beasts near the Twin Colossals"},{"The Hinterlands",3,"Wolves across the zone, turtles on the east coast"},{"Tanaris",2,"Hyenas, basilisks, scorpids"},{"Felwood",2,"Wolves, bears"},{"Un'Goro Crater",1,"Raptors, gorillas, diemetradons"},{"Blasted Lands",1,"Boars, hyenas"},{"Badlands",1,"Older coyotes and cougars"}}
local rugged={{"Mount Hyjal",3,"Bears and stags at Tainted Foothills, fel hounds in Dae'Gun, chimaeras at the Summit of Eternity"},{"Winterspring",3,"Yetis in and around the cave south of Everlook"},{"Un'Goro Crater",2,"Gorilla cave, ravasaurs, diemetradons (silithid cannot be skinned)"},{"Azshara",2,"Hippogryphs, chimaeras"},{"Silithus",2,"Scorpids"},{"Eastern Plaguelands",2,"Plaguehounds"},{"Burning Steppes",1,"Worgs"},{"Western Plaguelands",1,"Bears"}}
local hide="Rarer than the leather, from the same beasts."
S("Ruined Leather Scraps",1,2934,{{"Mulgore",3,"Plainstriders, wolves"},{"Durotar",3,"Boars"},{"Dun Morogh",2,"Boars, wolves"},{"Elwynn Forest",2,"Wolves, boars"}},"Beasts below about level 15.")
S("Light Leather",1,2318,light,"Beasts around level 5-25.")
S("Light Hide",1,783,light,hide)
S("Medium Leather",100,2319,medium,"Beasts around level 15-38.")
S("Medium Hide",100,4232,medium,hide)
S("Heavy Leather",155,4234,heavy,"Beasts around level 26-46.")
S("Heavy Hide",155,4235,heavy,hide)
S("Thick Leather",205,4304,thick,"Beasts around level 35-58.")
S("Thick Hide",205,8169,thick,hide)
S("Rugged Leather",255,8170,rugged,"Beasts around level 45-60.")
S("Rugged Hide",255,8171,rugged,hide)
S("Turtle Scale",205,8167,{{"The Hinterlands",3,"Turtles on the east coast"},{"Tanaris",2,"Turtles along the coast"},{"Dustwallow Marsh",2,"Turtles"}})
S("Fel Leather",300,248825,{{"Mount Hyjal",3,"Fel hounds in Dae'Gun"}},"New in Forever.")
S("Fel Hide",300,248824,{{"Mount Hyjal",3,"Fel hounds in Dae'Gun"}},"New in Forever.")
S("Warbear Leather",275,15419,{{"Winterspring",3,"Bears"}})
S("Chimera Leather",275,15423,{{"Winterspring",3,"Chimaeras"}})
S("Devilsaur Leather",275,15417,{{"Un'Goro Crater",3,"Devilsaurs (elite, bring help)"}},nil,true)
S("Scorpid Scale",205,8154,{{"Tanaris",3,"Scorpids"},{"Thousand Needles",2,"Scorpids in the Shimmering Flats"}},nil,true)
S("Heavy Scorpid Scale",255,15408,{{"Silithus",3,"Stonelash scorpids"},{"Burning Steppes",2,"Scorpids"}})
S("Deviate Scale",75,6470,{{"The Barrens",3,"Deviate beasts in and around Wailing Caverns"}},nil,true)
S("Thin Kodo Leather",60,5082,{{"The Barrens",3,"Kodos"},{"Mulgore",2,"Kodos"}},nil,true)
S("Worn Dragonscale",205,8165,{{"Badlands",3,"Dragonkin in Lethlor Ravine"},{"Wetlands",2,"Dragon whelps"}},nil,true)
S("Green Dragonscale",255,15412,{{"Swamp of Sorrows",3,"Green dragonkin in and around the Sunken Temple"}},nil,true)
S("Blue Dragonscale",275,15415,{{"Winterspring",3,"Blue dragonkin at Mazthoril"},{"Azshara",2,"Blue dragonkin"}},nil,true)
S("Black Dragonscale",275,15416,{{"Burning Steppes",3,"Black dragonkin"}},nil,true)

-------------------------------------------------------------------- FISH
F("Raw Brilliant Smallfish",6291,{{"Elwynn Forest",3},{"Durotar",3},{"Mulgore",2},{"Dun Morogh",2},{"Tirisfal Glades",2},{"Teldrassil",1},{"Loch Modan",1}},"Lakes and rivers in starting zones.")
F("Raw Slitherskin Mackerel",6303,{{"Teldrassil",3,"Rut'theran Village"},{"Durotar",3,"East coast"},{"Tirisfal Glades",2,"North coast"},{"Darkshore",2,"Coast"},{"Westfall",2,"Coast"},{"The Barrens",1,"Coast near Ratchet"},{"Silverpine Forest",1,"Coast"}},"Sea fish in low level zones.")
F("Raw Longjaw Mud Snapper",6289,{{"Ashenvale",3},{"The Barrens",2,"Oases"},{"Loch Modan",2},{"Silverpine Forest",1},{"Westfall",1}},"Lakes and rivers. Also in the water of any capital city.")
F("Raw Loch Frenzy",6317,{{"Loch Modan",3,"The Loch"}},"Only in Loch Modan.")
F("Raw Rainbow Fin Albacore",6361,{{"Wetlands",3,"Coast"},{"The Barrens",3,"Coast near Ratchet"},{"Darkshore",2,"Coast"},{"Westfall",2,"Coast"},{"Hillsbrad Foothills",2,"South coast"},{"Ashenvale",1,"Zoram Strand"},{"Silverpine Forest",1,"Coast"}},"Sea fish.")
F("Oily Blackmouth",6358,{{"Darkshore",3,"Pools along the whole coast"},{"Stranglethorn Vale",3,"Pools along the coast"},{"The Barrens",2,"Pools near Ratchet"},{"Westfall",2,"Coastal pools"},{"Hillsbrad Foothills",2,"South coast pools"},{"Wetlands",2,"Coastal pools"},{"Desolace",1,"Coastal pools"},{"Arathi Highlands",1,"Faldir's Cove"},{"Tanaris",1,"Coastal pools"},{"Feralas",1,"Coastal pools"}},"Look for Oily Blackmouth Schools. Used for Blackmouth Oil.")
F("Deviate Fish",6522,{{"The Barrens",3,"Pools in the three oases, and inside Wailing Caverns"}},"Only in The Barrens.")
F("Raw Sagefish",21071,{{"Ashenvale",3,"Lakes"},{"Hillsbrad Foothills",2,"Rivers and lakes"},{"Stonetalon Mountains",2,"Mirkfallon Lake"},{"Loch Modan",2,"The Loch"},{"Silverpine Forest",2,"Lake around Fenris Isle"}},"Only from Sagefish Schools.")
F("Whimsyfin",251524,{{"Redridge Mountains",3,"Around Stonewatch Falls"}},"New in Forever. Used to cook Savory Whimsyfin Delight.")
F("Firefin Snapper",6359,{{"Stranglethorn Vale",3,"Coastal pools"},{"Wetlands",3,"Coastal pools"},{"Hillsbrad Foothills",3,"South coast pools"},{"Arathi Highlands",2,"Faldir's Cove"},{"Desolace",2,"Coastal pools"},{"Dustwallow Marsh",2,"Coastal pools"},{"Tanaris",1,"Coastal pools"},{"Feralas",1,"Coastal pools"},{"Azshara",1,"Coastal pools"}},"Look for Firefin Snapper Schools. Used for Fire Oil.")
F("Raw Bristle Whisker Catfish",6308,{{"Ashenvale",3},{"Redridge Mountains",2,"Lake Everstill"},{"Duskwood",2},{"Stonetalon Mountains",2},{"Arathi Highlands",1},{"Thousand Needles",1},{"Hillsbrad Foothills",1}},"Lakes and rivers.")
F("Raw Rockscale Cod",6362,{{"Stranglethorn Vale",3,"Coast"},{"Arathi Highlands",2,"Faldir's Cove"},{"Desolace",2,"Coast"},{"Dustwallow Marsh",2,"Coast"},{"Swamp of Sorrows",1,"Coast"}},"Sea fish.")
F("Raw Mithril Head Trout",8365,{{"Stranglethorn Vale",3,"Rivers and lakes"},{"The Hinterlands",2},{"Feralas",2},{"Felwood",2},{"Alterac Mountains",1},{"Un'Goro Crater",1},{"Western Plaguelands",1}},"Lakes and rivers.")
F("Raw Greater Sagefish",21153,{{"Stranglethorn Vale",3,"Nazferiti River and Lake Nazferiti"},{"Alterac Mountains",2,"Lordamere Lake"}},"Only from Greater Sagefish Schools.")
F("Raw Spotted Yellowtail",4603,{{"Stranglethorn Vale",3,"Coast"},{"Tanaris",2,"Coast"},{"Feralas",2,"Coast"},{"Azshara",2,"Coast"},{"The Hinterlands",1,"East coast"}},"Sea fish.")
F("Stonescale Eel",13422,{{"Stranglethorn Vale",3,"Far south coast and Jaguero Isle"},{"Azshara",3,"Bay of Storms"},{"Tanaris",2,"Coastal pools"},{"Feralas",2,"Coastal pools"},{"The Hinterlands",1,"East coast"}},"Look for Stonescale Eel Swarms.")
F("Raw Redgill",13758,{{"Felwood",3},{"Feralas",2},{"The Hinterlands",2},{"Un'Goro Crater",2},{"Western Plaguelands",1}},"Lakes and rivers.")
F("Raw Nightfin Snapper",13759,{{"Feralas",3},{"The Hinterlands",2},{"Felwood",2},{"Western Plaguelands",1},{"Un'Goro Crater",1}},"Night fish. Lakes and rivers.")
F("Raw Sunscale Salmon",13760,{{"The Hinterlands",3},{"Feralas",2},{"Felwood",2},{"Western Plaguelands",1},{"Un'Goro Crater",1}},"Day fish. Lakes and rivers.")
F("Raw Glossy Mightfish",13754,{{"Azshara",3,"Coast, not the Bay of Storms"},{"Tanaris",2,"Coast"},{"Feralas",2,"Coast"},{"The Hinterlands",2,"East coast"}},"Sea fish.")
F("Raw Winter Squid",13755,{{"Azshara",3,"Bay of Storms"},{"Tanaris",2,"Coast"},{"Feralas",2,"Coast"},{"The Hinterlands",2,"East coast"}},"Sea fish.")
F("Raw Summer Bass",13756,{{"Azshara",3,"Bay of Storms"},{"Tanaris",2,"Coast"},{"Feralas",2,"Coast"},{"The Hinterlands",2,"East coast"}},"Sea fish.")
F("Raw Spinefin Halibut",8959,{{"Azshara",3,"Bay of Storms"}},"Sea fish. The Bay of Storms needs 425 skill for no escapes.")
F("Large Raw Mightfish",13893,{{"Azshara",3,"Bay of Storms"}},"Sea fish. The Bay of Storms needs 425 skill for no escapes.")
F("Lightning Eel",13757,{{"Winterspring",3},{"Eastern Plaguelands",2},{"Azshara",1,"Inland water"},{"Felwood",1},{"Feralas",1},{"The Hinterlands",1},{"Un'Goro Crater",1},{"Western Plaguelands",1}},"Lakes and rivers.")
F("Raw Whitescale Salmon",13889,{{"Eastern Plaguelands",3},{"Winterspring",2},{"Burning Steppes",1},{"Deadwind Pass",1}},"Lakes and rivers.")
F("Raw Plated Armorfish",13890,{{"Eastern Plaguelands",3},{"Winterspring",2},{"Burning Steppes",2,"Dreadmaul Rock"},{"Deadwind Pass",1},{"Silithus",1,"Hive'Regal"}})

-------------------------------------------------------------------- CLOTH
C("Linen Cloth",5,20,2589,{{"The Barrens",3,"Agama'gor, Lushwater Oasis, the Dry Hills: centaurs, quilboars, harpies"},{"Westfall",3,"Jangolode Mine, the Dagger Hills, the Dust Plains: Defias, gnolls"},{"Loch Modan",2,"Stonesplinter Valley, Silver Stream Mine: troggs, kobolds"},{"Silverpine Forest",2,"Ambermill, Fenris Isle, Pyrewood Village"},{"Tirisfal Glades",2,"Agamand Mills, Garren's Haunt: undead, Scarlets"},{"Mulgore",2,"Venture Co. Mine, Bael'dun Digsite, Red Rocks"},{"Teldrassil",1,"Ban'ethil Hollow, Gnarlpine Hold: furbolgs"},{"Elwynn Forest",1,"Forest's Edge, Stone Cairn Lake, Fargodeep Mine"},{"Durotar",1,"Razormane Grounds, Tiragarde Keep, Skull Rock"},{"Dun Morogh",1,"Gnomeregan entrance, Shimmer Ridge: gnomes, trolls"}})
C("Wool Cloth",16,30,2592,{{"Redridge Mountains",3,"Galardell Valley, Redridge Canyons, Stonewatch: orcs, gnolls"},{"Hillsbrad Foothills",3,"Hillsbrad Fields (Horde), Durnholde Keep: farmers, Syndicate"},{"Wetlands",3,"Mosshide gnolls; Dragonmaw orcs at Angerfang"},{"The Barrens",2,"Agama'gor, Blackthorn Ridge: quilboars"},{"Ashenvale",2,"Thistlefur Village: furbolgs"},{"Stonetalon Mountains",2,"Windshear Crag, the Charred Vale: Venture Co., harpies"},{"Westfall",1,"The Dagger Hills, Moonbrook: Defias"},{"Silverpine Forest",1,"Fenris Isle, Ambermill"},{"Duskwood",1,"Raven Hill Cemetery, Vul'Gol Ogre Mound: undead, ogres"},{"Thousand Needles",1,"Darkcloud Pinnacle, Splithoof Crag: centaurs, Grimtotem"}})
C("Silk Cloth",28,40,4306,{{"Arathi Highlands",3,"Northfold Manor (Syndicate), Drywhisker Gorge (kobolds), Witherbark Village (trolls)"},{"Stranglethorn Vale",3,"Ruins of Zul'Kunda, Kurzen's Compound: trolls, Kurzen, Venture Co."},{"Alterac Mountains",2,"Ruins of Alterac, Dalaran: ogres, Syndicate"},{"Desolace",2,"Thunder Axe Fortress, Sargeron: Burning Blade, satyrs, centaurs"},{"Badlands",2,"Angor Fortress, Camp Cagg: dwarves, ogres"},{"Ashenvale",1,"Warsong Lumber Camp (Alliance)"},{"Wetlands",1,"Angerfang Encampment, Dun Modr: orcs, dwarves"},{"Thousand Needles",1,"Darkcloud Pinnacle, Splithoof Crag"},{"Dustwallow Marsh",1,"Lost Point: deserters"},{"Swamp of Sorrows",1,"Fallow Sanctuary: Lost Ones"}})
C("Mageweave Cloth",38,50,4338,{{"The Hinterlands",3,"Jintha'Alor: Vilebranch trolls"},{"Feralas",3,"Gordunni Outpost, Ruins of Isildien (ogres), Woodpaw Hills (gnolls)"},{"Tanaris",3,"Dunemaul Compound (ogres), Lost Rigger Cove (pirates)"},{"Searing Gorge",2,"The Cauldron, Firewatch Ridge: Dark Iron dwarves"},{"Swamp of Sorrows",2,"Fallow Sanctuary, Pool of Tears"},{"Stranglethorn Vale",2,"Wild Shore (pirates), Mosh'Ogg Ogre Mound"},{"Felwood",1,"Deadwood Village (furbolgs), Jadefire Glen (satyrs)"},{"Blasted Lands",1,"Dreadmaul Hold: ogres"},{"Azshara",1,"Haldarr Encampment, Shadowsong Shrine"}})
C("Runecloth",50,60,14047,{{"Eastern Plaguelands",3,"Corin's Crossing, Plaguewood (undead), Tyr's Hand (Scarlets)"},{"Western Plaguelands",3,"Ruins of Andorhal, Felstone Field (undead), Hearthglen (Scarlets)"},{"Blasted Lands",2,"Serpent's Coil: Shadowsworn"},{"Silithus",2,"Twilight camps, Southwind Village"},{"Burning Steppes",2,"Dreadmaul Rock (ogres), Blackrock Stronghold (orcs)"},{"Winterspring",1,"Winterfall Village (furbolgs), Lake Kel'Theril"},{"Felwood",1,"Felpaw Village, Jaedenar"},{"Azshara",1,"Thalassian Base Camp: blood elves"},{"Feralas",1,"Dire Maul: ogres"}})
C("Felcloth",50,61,14256,{{"Felwood",3,"Jadefire Run, Ruins of Constellas: Jadefire satyrs"},{"Blasted Lands",3,"The Tainted Scar: level 61 elite demons, bring help"},{"Azshara",2,"Legashi Encampment: satyrs"},{"Mount Hyjal",2,"Felguard Sentinels"},{"Winterspring",1,"Darkwhisper Gorge: Hederine demons"}},"A rare drop from satyrs and demons. Two Felcloth make one Mooncloth.")
