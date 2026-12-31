-- The Settings tab: a few pages, every setting with one plain line about what it does.
local _, FF = ...
local S = {}
FF.Settings = S
local ui, db, set
local W
local TABS = {{"maps", "Maps", 50}, {"screen", "On screen", 70}, {"farm", "Farming", 62}, {"book", "Book", 48}, {"guild", "Guild", 50}, {"me", "More", 46}}
local pages, now = {}, "maps"
local navs = {}
local checks, steps, styles, preview = {}, {}, {}, {}
local finders = {}
local looks, sure -- the buttons for the look, and the one you clicked once
local legend -- what the border colours of the example mean

-- What has to happen after a setting changed
local AFTER = {
  world = function() FF.Live.Apply() end,
  zoneMap = function() FF.ClearPins() end,
  zoneWorld = function() FF.SetZoneWorld(set.zoneWorld) end,
  onTop = function() FF.Restack() end,
  boxMine = function() FF.ZoneBox(true) end,
  flightNear = function() FF.ZoneBox() end,
  hideFight = function() FF.Veil() end,
  hideInst = function() FF.Veil() end,
  guildShare = function() FF.Guild.Switch() end,
  minibutton = function() FF.ShowMinimapButton(set.minibutton) end,
  arrow = function() FF.Nodes.Retarget() end,
  splash = function() FF.Live.Splash() end,
  splashVol = function() FF.Live.Splash() end,
  vendor = function() FF.Extras.layoutShop() end,
}
local function changed(key)
  if AFTER[key] then AFTER[key]() end
  ui.updateMap(); FF.Nodes.Look()
end

---------------------------------------------------------------- building blocks: each adds itself under the last one
local function group(p, label)
  p.y = p.y + (p.y > 24 and 10 or 0)
  local t = ui.write(p, "GameFontNormal", 300); t:SetPoint("TOPLEFT", 18, -p.y); t:SetText(label)
  p.y = p.y + 22
end
-- What you read when you point at a setting: what it does, and what you'd see. {words, example, example...}
local HELP = {
  herb={"Shows places where herbs grow, on your maps and routes."},
  ore={"Shows places where ore veins appear, on your maps and routes."},
  fish={"Shows places where schools of fish appear, on your maps and routes."},
  mineOnly={"One tick for all your characters, and each sees its own: a miner sees ore, a herbalist herbs. So you can leave Herbs, Ores and Fishing ticked. A character without Herbalism and Mining sees everything."},
  live={"An icon shines when Find Herbs or Find Minerals sees something close to it. The other icons stay dim."},
  map={"Your own finds on the world map. The book writes down each place where you gather."},
  spots={"Places from the open Classic lists. Something can appear there, but it isn't always up."},
  routeLine={"The line between the stops of your route on the world map."},
  size={"How big the icons are on the world map."}, alpha={"How see-through the icons are on the world map. 100% is solid."},
  mini={"Your own finds on the minimap, while you walk."},
  routeMini={"The line to your next stops on the minimap."},
  trails={"Add-ons can't see walls or mountains. So the book uses the roads drawn on the map, and remembers where you walked."},
  near={"The icon goes faint when you're almost there, so it doesn't cover the dot the game shows."},
  msize={"How big the icons are on the minimap."}, malpha={"How see-through the icons are on the minimap. 100% is solid."},
  world={"When you walk up to a herb or vein, it gets a glow and an icon above it in the game itself."},
  zoneMap={"Open the world map, and a box beside it lists the herbs, ore and fish of that zone."},
  zoneWorld={"A small box on your screen with the herbs, ore and fish of the zone you're in."},
  flightNear={"The name of the closest flight point of your side and how far it is.", "Thelsamar, 320 yards"},
  boxMine={"One tick for all your characters, and each sees its own: your herbalist sees herbs, your miner sees ore. Off: everything that's in the zone. A character without any gathering profession always sees everything."},
  onTop={"Off: other windows can cover the add-on's boxes."},
  hideFight={"The zone box, the farm window and your list go away while you fight and come back after it."},
  hideInst={"The boxes stay away as long as you're inside."},
  minibutton={"The round button at your minimap. Click it to open the book, drag it to move it."},
  arrow={"How big the arrow is that points to what you track."},
  metric={"On: metres. Off: yards.", "Goldthorn, 120 metres"},
  flights={"The time from where you are to that flight point.", "About 2:40"},
  vendor={"At a vendor who sells something your list still needs, a button offers to buy exactly that much."},
  coolSay={"A message in your chat when something like a transmute can be used again."},
  levelSay={"A message in your chat when your skill opens something new."},
  dealSay={"After a Full Scan in Auctionator you hear in chat how many good buys there are. They're under Profit, Deals."},
  window={"A small window with what you gathered, the time and gold per hour. It comes up when you gather something, follow a route or click Start farming, and goes away when the session ends."},
  auto={"Off: you start a session yourself, with Start farming on Home."},
  routeFarm={"Follow a route, and counting starts with your first herb, vein or fish."},
  farmSize={"How big the farm window is."}, farmBack={"How dark the farm window is behind the words. At 0% you only see the words."},
  lureSay={"So you don't fish on without the extra skill."},
  contest={"It only shows up when your fishing is good enough to take part."},
  splash={"Makes the splash of a bite stand out while your line is in the water."},
  splashVol={"How loud effects are while you fish. It needs Hear the splash better."},
  routeWide={"How thick the line of your route is."},
  routeReach={"This close to a stop counts as being there. Then the route goes on to the next one."},
  book={"Drag it, and the book changes along."},
  backButton={"A button in the book that takes you to the page before."},
  mats={"Click a material in the game's profession window, and the book shows where it comes from."},
  altClick={"Hold Alt and click an item in your bags: the book shows where to get it and what it's for. Not while the auction house is open."},
  portraits={"Off: a plain icon for everyone, which looks calmer."},
  tips={"The add-on's own lines at the bottom of the game's tooltips. Off hides all of them."},
  tipList={"For things on My list and the materials for them: how many you need in total and how many you have.", "Your list needs 12, you have 5"},
  tipAlts={"How many of this item your other characters carry or have in the bank. You see it for characters you logged in with the add-on.", "Also 20 on Rosie"},
  tipUses={"The recipes that need this item, those of your own professions first. Their colours are those of your profession window: orange = a sure skill point, yellow = a good chance, green = a small one, grey = none.",
    "Used in 9 recipes: Mageweave Bag, Red Mageweave Bag", "On a recipe scroll you see which of your characters still need it, on a Craftsman's Writ who of you can make the item."},
  tipFarm={"The best zones for a herb, ore, leather, cloth or fish.", "Farm in Stranglethorn Vale, Tanaris, Feralas"},
  tipEnch={"What an enchanter can get out of a piece of gear, and the chance of it.", "Disenchants into 1-2 Strange Dust (80%), 1-2 Lesser Magic Essence (20%)"},
  tipMob={"Point at an enemy, and its tooltip tells what it's good for.", "Drops: Silk Cloth, Mageweave Cloth"},
  guildShare={"Lets guildies ask the right person for a craft, and shows you who can make what.", "Only guildies with this add-on see it, on their Guild page."},
  sharePaths={"The game shows add-ons who a message comes from, but the book doesn't keep that: it only adds the path to the map it knows."},
  shareBoxes={"What one of you finds out, everyone's book knows. It happens by itself and never shows up in guild chat."},
  takeRoutes={"Off: routes that other players send you are ignored."},
}
S.HELP = HELP
local function help(b, key, label)
  b:SetScript("OnEnter", function(self)
    local h = HELP[key]
    if not h then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:AddLine(label)
    for i, t in ipairs(h) do
      local plain = i == 1 or t:find("%.$") -- the others are what you'd read in the game
      GameTooltip:AddLine(plain and t or "Example: "..t, plain and 1 or 0.6, plain and 1 or 0.85, plain and 1 or 0.6, true)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
local function check(p, key, label, about)
  local b = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
  b:SetSize(24, 24); b:SetPoint("TOPLEFT", 14, -p.y); b.key = key
  local l = ui.write(p, "GameFontNormalSmall", 296); l:SetPoint("TOPLEFT", 42, -p.y-6); l:SetText(label)
  b:SetHitRectInsets(0, -math.ceil(l:GetStringWidth()) - 6, 0, 0) -- the words can be clicked too
  b:SetScript("OnClick", function(self) set[key] = self:GetChecked() and true or false; changed(key) end)
  help(b, key, label)
  checks[key] = b
  p.y = p.y + 20
  if about then
    local t = ui.write(p, "GameFontNormalSmall", 296, ui.FADED); t:SetPoint("TOPLEFT", 42, -p.y); t:SetText(about)
    p.y = p.y + t:GetStringHeight()
  end
  p.y = p.y + 5
end
local function button(p, label, w, x, y, f)
  local b = FF.Button(p, label, w)
  b:SetPoint("TOPLEFT", x, -y); b:SetScript("OnClick", f)
  return b
end
local function step(p, key, label, by, low, high, unit)
  local a = ui.write(p, "GameFontNormalSmall", 180); a:SetPoint("TOPLEFT", 20, -p.y-5); a:SetText(label)
  local z = CreateFrame("Frame", nil, p); z:SetSize(180, 20); z:SetPoint("TOPLEFT", 18, -p.y); z:EnableMouse(true); help(z, key, label)
  local function change(d) set[key] = math.max(low, math.min(high, set[key] + d)); changed(key) end
  button(p, "-", 26, 200, p.y, function() change(-by) end)
  local v = ui.write(p, "GameFontNormalSmall", 60); v:SetPoint("TOPLEFT", 228, -p.y-5); v:SetJustifyH("CENTER")
  button(p, "+", 26, 290, p.y, function() change(by) end)
  steps[key] = {v, unit}
  p.y = p.y + 26
end
-- For the size of the book.
local function slider(p, key, label, by, low, high, unit)
  local W_, L = 150, FF.look
  local a = ui.write(p, "GameFontNormalSmall", 80); a:SetPoint("TOPLEFT", 20, -p.y-5); a:SetText(label)
  local v = ui.write(p, "GameFontNormalSmall", 50); v:SetPoint("TOPLEFT", 282, -p.y-5); v:SetJustifyH("RIGHT")
  local b = CreateFrame("Button", nil, p); b:SetSize(W_, 22); b:SetPoint("TOPLEFT", 122, -p.y); b:SetHitRectInsets(-8, -8, 0, 0); help(b, key, label)
  local back = b:CreateTexture(nil, "BACKGROUND"); back:SetSize(W_, 4); back:SetPoint("LEFT", 0, 0); FF.Fill(back, L.track)
  local full = b:CreateTexture(nil, "BORDER"); full:SetHeight(4); full:SetPoint("LEFT", 0, 0); FF.Fill(full, L.bar)
  local knob = b:CreateTexture(nil, "ARTWORK"); knob:SetSize(10, 18); FF.Fill(knob, L.bar)
  local function draw(n)
    local x = (n - low)/(high - low)*W_
    full:SetWidth(math.max(1, x)); knob:ClearAllPoints(); knob:SetPoint("CENTER", b, "LEFT", x, 0); v:SetText(n..unit)
  end
  -- The book grows and shrinks while you drag, around the spot you hold, so the knob stays under your cursor.
  -- How far you moved counts in the size it had at the start: the book changing under your hand must not count as moving.
  local drag, from
  local function where(n) return (n - low)/(high - low)*W_ end
  local function follow()
    local cx = GetCursorPosition()
    local x = from.x + (cx - from.cx)/from.scale
    local n = math.max(low, math.min(high, math.floor((low + x/W_*(high - low))/by + 0.5)*by))
    if n == drag then return end
    drag = n; draw(n); ui.sizeBook(n/100, from.left + where(n), from.top, from.at + (where(n) - from.x)*from.scale, from.cy)
  end
  local function done()
    b:SetScript("OnUpdate", nil)
    local n = drag; drag = nil
    if n and n ~= set[key] then set[key] = n; ui.sizeBook(); changed(key) end
  end
  b:SetScript("OnMouseDown", function()
    local cx, cy = GetCursorPosition()
    local s, w = b:GetEffectiveScale(), ui.window()
    local left, top = b:GetLeft(), b:GetTop()
    if not left or not top or not w:GetLeft() then return end
    local x = cx/s - left
    if math.abs(x - where(set[key])) <= 8 then x = where(set[key]) end -- on the knob: it doesn't jump
    from = {x=x, cx=cx, cy=cy, at=(left + x)*s, scale=s, left=left - w:GetLeft(), top=w:GetTop() - cy/s}
    GameTooltip:Hide(); follow()
    b:SetScript("OnUpdate", function() if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then done() else follow() end end)
  end)
  b:SetScript("OnMouseUp", done); b:SetScript("OnHide", done)
  steps[key] = {{SetText=function() if not drag then draw(set[key]) end end}, unit}
  b.key = key; S.slider = b
  p.y = p.y + 26
end
local function note(p, t)
  local l = ui.write(p, "GameFontNormalSmall", 310, ui.FADED); l:SetPoint("TOPLEFT", 20, -p.y); l:SetText(t)
  p.y = p.y + l:GetStringHeight() + 8
end

---------------------------------------------------------------- choosing keys
-- Whoever asks has: show() draws its button and words, take(key) uses the key. take returns true to keep asking.
local ONLY = {LSHIFT=1, RSHIFT=1, LCTRL=1, RCTRL=1, LALT=1, RALT=1, LMETA=1, RMETA=1, UNKNOWN=1, PRINTSCREEN=1}
local catcher, asking
local function ask(who)
  if who and InCombatLockdown and InCombatLockdown() then ui.say("You can't choose a key in a fight.") return end
  local was = asking
  asking = who
  if who and not catcher then
    catcher = CreateFrame("Frame", nil, UIParent); catcher:SetFrameStrata("FULLSCREEN_DIALOG"); catcher:EnableKeyboard(true); catcher:Hide()
    catcher:SetScript("OnKeyDown", function(_, key)
      if ONLY[key] or not asking then return end
      local for_ = asking
      if key ~= "ESCAPE" then
        key = (IsAltKeyDown() and "ALT-" or "")..(IsControlKeyDown() and "CTRL-" or "")..(IsShiftKeyDown() and "SHIFT-" or "")..key
        if for_.take(key) then for_.show() return end
      end
      ask(nil)
    end)
    FF.keyCatcher = catcher
  end
  if catcher then catcher:SetShown(who ~= nil) end
  if was and was ~= who then was.show() end
  if who then who.show() end
end
local function keyButton(b, who, key)
  b:SetText(asking == who and "Press a key now..." or key and "Key: "..key or "Choose a key")
  b:Choose(asking == who)
end
local fish = {}
function fish.show()
  local key = set.fishKey
  local does = key and FF.Live.KeyDoes(key)
  keyButton(fish.set, fish, key); fish.clear:SetShown(key ~= nil and asking ~= fish)
  fish.note:SetText("One key to cast and to reel in, so you don't have to click the bobber. It only works like this with a fishing pole in your hand."
    ..(does and " Otherwise "..key.." is: "..does.."." or ""))
end
function fish.take(key) FF.Live.FishKey(key) end

-- These are the game's own key bindings, so they show in the game's Key Bindings too.
local function saveKeys() pcall(function() SaveBindings(GetCurrentBindingSet()) end) end
-- action: the name of the binding. store: where the key's old job is kept. about: the line under it, does: "opens the book"
-- shared: where the add-on remembers the key for all your characters. The game itself may keep keys per character.
local function binding(action, store, shared, about, does)
  local o, gone = {}, shared.."Gone" -- gone: the key it had before, {key=, was=}, so your other characters let go of it too
  function o.key() local good, key = pcall(GetBindingKey, action); return good and key or nil end
  -- Lets go of the keys it has now, and gives back what one of them did before.
  function o.free()
    for _ = 1, 4 do
      local key = o.key()
      if not key then break end
      pcall(SetBinding, key, db[store] and db[store][key])
    end
    db[store] = nil
  end
  -- What the key goes back to when you remove it here, in the game's own words
  function o.backTo(key)
    local was = key and db[store] and db[store][key]
    local good, name = pcall(GetBindingName, was)
    return was and (good and type(name) == "string" and name ~= "" and name or was) or nil
  end
  function o.show()
    local key = o.key()
    if asking ~= o then o.sure = nil end
    keyButton(o.set, o, key); o.clear:SetShown(key ~= nil and asking ~= o)
    o.note:SetText(o.sure and o.sure.." is already: "..(FF.Live.KeyDoes(o.sure) or "something else")..". Press it again to use it here, or press another key."
      or o.backTo(key) and asking ~= o and "Remove gives "..key.." back to: "..o.backTo(key).."." or about)
  end
  function o.take(key)
    if InCombatLockdown and InCombatLockdown() then ui.say("You can't change a key in a fight.") return end
    local good, now_ = pcall(GetBindingAction, key)
    now_ = good and type(now_) == "string" and now_ ~= "" and now_ or nil
    if now_ == action then return end
    if now_ and o.sure ~= key then o.sure = key return true end -- it has a job already: ask first
    local old = o.key()
    if old then db[gone] = {key=old, was=db[store] and db[store][old]} end
    o.free()
    if now_ then db[store] = {[key]=now_} end
    -- One key, one job. Left with the other one too, both would take it back from each other at every login.
    for _, other in ipairs({"bookKey", "craftKey"}) do if other ~= shared and db[other] == key then db[other] = false end end
    db[shared] = key
    pcall(SetBinding, key, action); saveKeys()
    ui.say(key.." "..does.." now.")
  end
  -- When a character comes in: the same key as on the others. A different key it was given in the game's own menu stays.
  function o.share()
    local key, want, left_ = o.key(), db[shared], db[gone]
    if want == nil then if key then db[shared] = key end return end
    local new
    if key and key ~= want and left_ and left_.key == key then pcall(SetBinding, key, left_.was); key = nil; new = true end
    if want and not key then
      local good, now_ = pcall(GetBindingAction, want)
      now_ = good and type(now_) == "string" and now_ ~= "" and now_ or nil
      if now_ and not (db[store] and db[store][want]) then db[store] = {[want]=now_} end
      pcall(SetBinding, want, action); new = true
      ui.say(want.." "..does.." on this character too.")
    end
    if new then saveKeys() end
  end
  function o.build(p, label)
    group(p, label)
    o.note = ui.write(p, "GameFontNormalSmall", 310, ui.FADED); o.note:SetPoint("TOPLEFT", 20, -p.y)
    p.y = p.y + 28
    o.set = button(p, "", 150, 18, p.y, function() ask(asking ~= o and o or nil) end)
    o.clear = button(p, "Remove", 70, 172, p.y, function()
      if InCombatLockdown and InCombatLockdown() then ui.say("You can't change a key in a fight.") return end
      local key = o.key()
      local was = o.backTo(key)
      if key then db[gone] = {key=key, was=db[store] and db[store][key]} end
      db[shared] = false
      ask(nil); o.free(); saveKeys(); ui.refresh()
      if was then ui.say(key.." is back to: "..was..".") end
    end)
    o.set:SetScript("OnHide", function() if asking == o then ask(nil) end end)
    p.y = p.y + 30
  end
  return o
end
local book = binding("SATCHELANDANVIL_TOGGLE", "bookKeyWas", "bookKey", "One key to open and close this book. Escape cancels.", "opens and closes the book")
local craft = binding("SATCHELANDANVIL_CRAFT", "craftKeyWas", "craftKey", "Each press makes the next batch from My list.", "crafts the next thing on your list")

---------------------------------------------------------------- the pages
local BUILD = {}
function BUILD.maps(l, r)
  group(l, "Icons on both maps")
  check(l, "herb", "Herbs"); check(l, "ore", "Ores"); check(l, "fish", "Fishing")
  check(l, "mineOnly", "Only my professions on the maps", "What your character can gather: your own places, known spots and routes. Untick to see every kind.")
  check(l, "live", "Bright icon when one is up near it", "Needs Find Herbs or Find Minerals to be on. The minimap only shows roughly where, so with places close together it can be the one next to it.")
  group(l, "Icon style")
  local x = 18
  for _, s in ipairs({{"item","Item picture",92}, {"symbol","Profession",86}, {"dot","Dot",46}}) do
    styles[s[1]] = button(l, s[2], s[3], x, l.y, function() set.style = s[1]; changed("style") end)
    x = x + s[3] + 2
  end
  -- One of each colour the map uses: best, good, only a little.
  for i, k in ipairs({"ore", "herb", "fish"}) do
    local p = FF.Nodes.MakePin(l)
    p:SetPoint("CENTER", l, "TOPLEFT", 268 + (i-1)*30, -l.y-11)
    if p.EnableMouse then p:EnableMouse(false) end
    preview[i] = {p, k, ({2770, 2447, 6303})[i], 4 - i}
  end
  legend = ui.write(l, "GameFontNormalSmall", 310, ui.FADED); legend:SetPoint("TOPLEFT", 20, -l.y-32)
  group(r, "World map")
  check(r, "map", "Places I gathered", "Every place where you gathered something. Shift + right-click an icon to remove it.")
  check(r, "spots", "All known spots", "Everywhere herbs, ore and schools can appear, even where you've never been. From original Classic.")
  check(r, "routeLine", "Draw my farm route", "Your journey to a zone is always drawn.")
  step(r, "size", "Icon size", 2, 8, 48, "")
  step(r, "alpha", "Opacity", 10, 10, 100, "%")
  group(r, "Minimap")
  check(r, "mini", "Places I gathered")
  check(r, "trails", "Follow roads and paths", "On a journey the line and the arrow follow the roads the book knows, and the paths you walked yourself. It learns them while you walk or ride.")
  check(r, "routeMini", "Draw my route", "The line to your next stop, for a farm route and for a journey to a zone.")
  check(r, "near", "Fade when I'm close", "So you can see the game's own dot. Needs Find Herbs or Find Minerals to be on.")
  step(r, "msize", "Icon size", 2, 6, 32, "")
  step(r, "malpha", "Opacity", 10, 10, 100, "%")
end
function BUILD.screen(l, r)
  group(l, "Open world")
  check(l, "world", "Light up herbs and ore", "A glow and an icon on the real herb or vein close to you, whichever way you look. Only for professions you have.")
  group(l, "Zone info box")
  check(l, "zoneMap", "On the world map", "What you can gather in a zone, beside the map.")
  check(l, "zoneWorld", "While I play", "The same box, always there, for the zone you are in. Drag it where you want it.")
  check(l, "flightNear", "Closest flight point", "A line at the bottom of that box. Click it for the arrow.")
  check(l, "boxMine", "Only my professions in zone lists", "In this box, on Home and on the zone pages. Cloth always stays.")
  group(l, "Boxes on screen")
  check(l, "onTop", "Keep them on top", "The zone box, the farm window and your list stay in front of the map, your bags, this book and other windows.")
  check(l, "hideFight", "Hide them in combat")
  check(l, "hideInst", "Hide them in dungeons and raids", "In battlegrounds too. They come back by themselves.")
  group(r, "Tracker arrow")
  step(r, "arrow", "Size", 10, 50, 200, "%")
  note(r, "Shows up when you track a recipe, vendor or enemy, or walk a farm route.")
  check(r, "metric", "Distances in metres", "Everywhere: the arrow, routes and trainers. Off: yards, like the game itself.")
  group(r, "Vendors and flight masters")
  check(r, "flights", "Show how long a flight takes", "On the flight master's map, when you point at a place. Flights you took before are exact.")
  check(r, "vendor", "Offer to buy what my list needs", "A button in the vendor window. It shows the price and only buys when you click it.")
  group(r, "Chat messages")
  check(r, "coolSay", "Tell me when a cooldown is ready", "Transmutes and other long ones, for all your characters. To see them all: Home, Cooldowns.")
  check(r, "levelSay", "Tell me what I can gather next", "The moment your skill is high enough for a new herb, ore, leather or fishing zone, with the best zones for it.")
  check(r, "dealSay", "Tell me about deals after a scan", "When something for your professions or your list is far below its lowest price. Needs Auctionator.")
  group(r, "Minimap button")
  check(r, "minibutton", "Show the minimap button", "Without it, type /satchel to open the book.")
end
function BUILD.farm(l, r)
  group(l, "Farm mode")
  S.play = button(l, "", 110, 206, l.y - 24, function() FF.Nodes.PlayPause(); ui.refresh() end)
  check(l, "window", "Show the farm window", "Only on screen while a farm session runs. It counts what you gather and what it's worth.")
  check(l, "auto", "Start when I gather", "Begins a session by itself as soon as you gather something.")
  check(l, "routeFarm", "Start on a farm route", "The first thing you gather on a route starts a session for it. It ends when the route does. The farm window then shows your next stop and a button to cancel the route.")
  step(l, "farmSize", "Window size", 10, 60, 160, "%")
  step(l, "farmBack", "Window background", 10, 0, 100, "%")
  group(l, "After dying")
  note(l, "Dying switches Find Herbs and Find Minerals off. Pick which one to switch back on for this character.")
  local x = 18
  for _, f in ipairs({{"off", "Neither", 64}, {"herb", "Find Herbs", 86}, {"ore", "Find Minerals", 102}}) do
    finders[f[1]] = button(l, f[2], f[3], x, l.y, function()
      FF.Nodes.Me().finder = f[1] ~= "off" and f[1] or nil
      FF.Live.FindAgain(true); ui.refresh()
    end)
    x = x + f[3] + 3
  end
  l.y = l.y + 30
  group(r, "Fishing")
  fish.note = ui.write(r, "GameFontNormalSmall", 310, ui.FADED); fish.note:SetPoint("TOPLEFT", 20, -r.y)
  r.y = r.y + 42
  fish.set = button(r, "", 150, 18, r.y, function() ask(asking ~= fish and fish or nil) end)
  fish.clear = button(r, "Remove", 70, 172, r.y, function() ask(nil); FF.Live.FishKey(nil); ui.refresh() end)
  fish.set:SetScript("OnHide", function() if asking == fish then ask(nil) end end)
  r.y = r.y + 30
  check(r, "lureSay", "Tell me when my lure runs out", "With a sound, and which lures you still have.")
  check(r, "contest", "Help with the fishing contest", "Sundays from 14:00 realm time in Stranglethorn Vale: a message when it starts, and a small window with your fish, the time left and a route.")
  check(r, "splash", "Hear the splash better", "While you fish, music and background sounds go quiet and effects play at this volume. Your own sound settings come back when you stop.")
  step(r, "splashVol", "Effects volume", 10, 10, 100, "%")
  group(r, "Farm routes")
  if next(FF.ground) then check(r, "routeHills", "Go around hills and water", "Shows what is uphill (orange) or a swim (blue) too.") end
  step(r, "routeWide", "Line thickness", 1, 1, 8, "")
  step(r, "routeReach", "At a stop when this close", 5, 15, 100, FF.Far)
  note(r, "The arrow goes on once you stood there or rode past it. Pick a bigger distance when you ride fast.")
end
function BUILD.book(l, r)
  group(l, "Look of the book")
  local x = 18
  looks = {}
  for _, k in ipairs(FF.LOOKS) do
    looks[k[1]] = button(l, k[2], 120, x, l.y, function()
      if k[1] == FF.lookName then sure = nil
      elseif sure ~= k[1] then sure = k[1]
      else set.look = k[1]; ReloadUI() return end
      ui.refresh()
    end)
    x = x + 123
  end
  l.y = l.y + 26
  looks.note = ui.write(l, "GameFontNormalSmall", 310, ui.FADED); looks.note:SetPoint("TOPLEFT", 20, -l.y)
  l.y = l.y + 26
  group(l, "This book")
  slider(l, "book", "Size", 1, 60, 150, "%")
  check(l, "backButton", "Show a Back button", "Mouse buttons 4 and 5 already go back and forward, as in a web browser. For a mouse without them.")
  check(l, "mats", "Open when I click a material", "Works in the game's own profession window. The book opens on where to get that material.")
  check(l, "altClick", "Alt+click an item to open it", "In your bags, the bank or a chat link. The book opens on where it comes from and what it's for.")
  check(l, "portraits", "Show faces", "Enemies, vendors and trainers get their own portrait instead of a plain icon.")
  book.build(l, "Key for the book")
  group(r, "Tooltips")
  check(r, "tips", "Add info to tooltips", "Hover over an item or enemy anywhere in the game. Pick what you want to see. Point at a setting for an example.")
  check(r, "tipList", "What my list still needs", "On something for My list: how many you need and have.")
  check(r, "tipAlts", "What my other characters have", "How many of it they carry or have in the bank.")
  check(r, "tipUses", "Which recipes use it", "In the colours of your profession window. Your own professions come first.")
  check(r, "tipFarm", "Where to farm it", "The best zones for a herb, ore, leather, cloth or fish.")
  check(r, "tipEnch", "What it disenchants into", "On green, blue and purple gear, when one of your characters is an enchanter.")
  check(r, "tipMob", "What enemies give", "Hover over an enemy: its cloth, leather, and meat for Cooking.")
  craft.build(r, "Key for Craft next")
end
function BUILD.guild(l, r)
  group(l, "Your guild")
  check(l, "guildShare", "Share my professions with my guild", "Fills the Guild page. Guildies with this add-on see your level, professions and recipes, and you see theirs. Off means neither.")
  check(l, "shareBoxes", "Share finds with my guild", "Books in your guild quietly tell each other what came out of which lockbox, which beasts gave which leather, what trainers teach, what enemies drop, what gear disenchants into and where enemies stand, so the lists fill up faster. Off means you don't send or receive.")
  check(l, "sharePaths", "Share paths with my guild", "The paths you walk or ride help guildies with this add-on find their way, and theirs help you. Only the path is sent, never sooner than 10 minutes after you were there. Off means nothing of yours is sent.")
  group(r, "Who sees it")
  note(r, "Only your own guild, and only people who have this add-on. Nothing goes to anyone else, and nothing is sent while all three boxes are off.")
  group(r, "Farm routes")
  check(r, "takeRoutes", "Let others share routes with me", "They show up under Farm routes on the map, never as a pop-up.")
  group(r, "Shared paths")
  button(r, "Forget them", 130, 18, r.y, function() FF.Ways.ForgetShared(); ui.say("The paths your guild shared are gone. Your own are kept.") end); r.y = r.y + 28
  note(r, "If the line on a journey goes a strange way. Your own paths are kept.")
end
local people = {}
function BUILD.me(l, r)
  group(l, "Your characters")
  note(l, "Hide one you no longer play. Its bags, recipes and cooldowns then stay out of the book.")
  l.listAt = l.y
  group(r, "Start over")
  button(r, "Reset positions", 130, 18, r.y, function() FF.ResetPlaces(); ui.say("Everything is back in its first place.") end); r.y = r.y + 28
  note(r, "Puts the book, arrow, farm window and info boxes back where they started.")
  button(r, "Reset settings", 130, 18, r.y, function()
    for k, v in pairs(FF.Nodes.Defaults) do set[k] = v end
    for _, f in pairs(AFTER) do f() end
    changed()
  end); r.y = r.y + 28
  note(r, "Puts every setting back to how it was at first. Your places, lists and totals stay.")
  group(r, "Copy places from other add-ons")
  local function copy(name, has, run)
    local b = button(r, "Copy from "..name, 164, 18, r.y, function()
      local n = run()
      ui.say(not n and name.." isn't running." or n == 0 and "You already have everything from "..name.."." or "Added "..n.." places from "..name..".")
      changed()
    end)
    b.has = has; r.copies[#r.copies+1] = b
    r.y = r.y + 27
  end
  r.copies = {}
  copy("Gatherer", FF.Nodes.HasGatherer, FF.Nodes.Import)
  copy("GatherMate2", FF.Nodes.HasGatherMate, FF.Nodes.ImportGatherMate)
  copy("GatherLite", FF.Nodes.HasGatherLite, FF.Nodes.ImportGatherLite)
  note(r, "Works while that add-on is switched on. Only adds what you don't have yet, so you can click it again any time. Gatherer is also copied by itself the first time.")
end
local function showPeople(l)
  local list = {}
  for key, c in pairs(db.chars) do if c.totals or c.bags or c.known and next(c.known) then list[#list+1] = key end end
  table.sort(list)
  for i, key in ipairs(list) do
    if i > 14 then break end
    local b = people[i]
    if not b then
      b = CreateFrame("Frame", nil, l); b:SetSize(334, 24); b:SetPoint("TOPLEFT", 14, -l.listAt - (i-1)*26)
      b.name = ui.write(b, "GameFontNormalSmall", 220); b.name:SetPoint("LEFT", 6, 0)
      b.go = FF.Button(b, "", 60); b.go:SetPoint("RIGHT", -10, 0)
      people[i] = b
    end
    local c = db.chars[key]
    local me = c == FF.Nodes.Me()
    b.name:SetText(key..(me and "  |cff6e4f30this one|r" or c.hidden and "  |cff6e4f30hidden|r" or ""))
    b.go:SetShown(not me); b.go:SetText(c.hidden and "Show" or "Hide")
    b.go:SetScript("OnClick", function() c.hidden = not c.hidden or nil; ui.refresh() end)
    b:Show()
  end
  for i = #list + 1, #people do people[i]:Hide() end
end

---------------------------------------------------------------- showing it
function S.Flip(key) set[key] = not set[key]; changed(key) end -- a switch elsewhere in the book
function S.Hide()
  for _, b in pairs(navs) do b:Hide() end
  for _, p in pairs(pages) do p[1]:Hide(); p[2]:Hide() end
end
function S.Show()
  W = ui.window()
  W.heading:SetText("Settings")
  local x = 14
  for _, t in ipairs(TABS) do
    local b = navs[t[1]]
    if not b then
      b = FF.Button(W.left, t[2], t[3]); b:SetPoint("TOPLEFT", x, -46)
      b:SetScript("OnClick", function() now = t[1]; ui.open("set", 1, nil, nil, true) end)
      navs[t[1]] = b
    end
    x = x + t[3] + 1
    b:Choose(t[1] == now); b:Show()
  end
  local p = pages[now]
  if not p then
    p = {CreateFrame("Frame", nil, W.left), CreateFrame("Frame", nil, W.right)}
    p[1]:SetAllPoints(); p[2]:SetAllPoints(); p[1].y, p[2].y = 82, 24
    pages[now] = p
    BUILD[now](p[1], p[2])
  end
  p[1]:Show(); p[2]:Show()
  if now == "me" then showPeople(p[1]); for _, b in ipairs(p[2].copies) do b:SetEnabled(b.has()) end end
  for k, b in pairs(checks) do b:SetChecked(set[k]) end
  for k, b in pairs(styles) do b:Choose(set.style == k) end
  local pick = FF.Nodes.Me().finder or "off"
  for k, b in pairs(finders) do b:Choose(k == pick) end
  if S.play then S.play:SetText((FF.Nodes.Status())) end
  if fish.set then fish.show() end
  if looks then
    local name
    for _, k in ipairs(FF.LOOKS) do looks[k[1]]:Choose(k[1] == (sure or FF.lookName)); if k[1] == sure then name = k[2] end end
    looks.note:SetText(name and "Click "..name.." again to switch. The game reloads its windows for that, which takes a few seconds." or "How the whole book looks. Everything in it stays the same.")
  end
  if book.set then book.show(); craft.show() end
  for k, v in pairs(steps) do v[1]:SetText(type(v[2]) == "function" and v[2](set[k]) or set[k]..v[2]) end
  for _, q in ipairs(preview) do FF.Nodes.Dress(q[1], q[2], q[3], math.min(set.size, 30), set.alpha, nil, q[4]) end
  if legend then
    legend:SetText(set.style == "dot" and "Dots, as on the map: |cff146b1agreen|r = one of the best zones for it, |cff995c00yellow|r = a good zone, |cff9e331ared|r = only a little. Point at one to see what it is."
      or "Borders, as on the map: |cff146b1agreen|r = one of the best zones for it, |cff995c00yellow|r = a good zone, |cff9e331ared|r = only a little.")
  end
end
function S.ShareKeys()
  if not (rawget(_G, "SetBinding") and rawget(_G, "GetBindingKey")) then return end
  if InCombatLockdown and InCombatLockdown() then return C_Timer.After(5, S.ShareKeys) end -- the game doesn't allow it in a fight
  book.share(); craft.share()
end
function S.Start(shared, saved)
  ui, db, set = shared, saved, saved.icons
  C_Timer.After(3, S.ShareKeys) -- by then the game has read this character's own keys
end
