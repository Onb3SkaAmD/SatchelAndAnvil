-- A small stand-in for the game, enough to load the add-on and drive its event handlers offline.
-- It knows the names of the game's functions and gives plain answers. It is not the game: what a test proves here still needs a look there.
-- Usage: lua5.1 tests/wow.lua SatchelAndAnvil tests/test_load.lua
local DIR, TEST = arg[1], arg[2]
local W = {frames = {}, sent = {}, said = {}, now = 1000, clock = 1798545600, errors = {}}
_G.WOW = W

---------------------------------------------------------------- a thing that takes any call
local mt = {}
local function new(kind) return setmetatable({__kind = kind}, mt) end
local FALSE = {IsMouseOver=1, IsForbidden=1, IsProtected=1, HasFocus=1, IsDragging=1, IsEnabled=1, GetChecked=1, IsTruncated=1, IsUserPlaced=1}
local NUM = {GetWidth=100, GetHeight=20, GetStringWidth=50, GetStringHeight=12, GetLeft=10, GetRight=110, GetTop=100, GetBottom=80, GetScale=1, GetEffectiveScale=1,
  GetFrameLevel=1, GetAlpha=1, GetValue=1, GetVerticalScroll=0, GetVerticalScrollRange=0, GetNumPoints=1, GetID=0, GetNumLines=0, GetNumRegions=0, GetNumChildren=0, GetZoom=0, GetCanvasScale=1, GetMapID=1429}
local methods = {}
function methods:SetScript(what, f) self.__scripts = self.__scripts or {}; self.__scripts[what] = f end
function methods:HookScript(what, f) local old = self.__scripts and self.__scripts[what]; methods.SetScript(self, what, old and function(...) old(...); f(...) end or f) end
function methods:GetScript(what) return self.__scripts and self.__scripts[what] end
function methods:RegisterEvent(e) self.__events = self.__events or {}; self.__events[e] = true; return true end
function methods:RegisterUnitEvent(e) self.__events = self.__events or {}; self.__events[e] = true; return true end
function methods:UnregisterEvent(e) if self.__events then self.__events[e] = nil end end
function methods:UnregisterAllEvents() self.__events = {} end
function methods:IsEventRegistered(e) return self.__events and self.__events[e] or false end
function methods:Show() self.__hidden = nil end
function methods:Hide() self.__hidden = true end
function methods:SetShown(v) self.__hidden = not v or nil end
function methods:IsShown() return not self.__hidden end
function methods:IsVisible() local f = self; while type(f) == "table" do if f.__hidden then return false end f = rawget(f, "__parent") end return true end
function methods:EnableMouse(on) self.__nomouse = not on or nil end
function methods:IsMouseEnabled() return not self.__nomouse end
function methods:SetText(t) self.__text = t end
function methods:GetText() return self.__text or "" end
function methods:GetCenter() return 400, 300 end
function methods:GetSize() return 100, 20 end
function methods:GetPoint() return "CENTER", _G.UIParent, "CENTER", 0, 0 end
function methods:GetRect() return 10, 80, 100, 20 end
function methods:GetTextColor() return 1, 1, 1, 1 end
function methods:GetVertexColor() return 1, 1, 1, 1 end
function methods:GetBackdropColor() return 0, 0, 0, 1 end
function methods:GetName() return self.__name end
function methods:GetParent() return self.__parent end
function methods:GetRegions() return end
function methods:GetChildren() return end
function methods:GetNormalizedCursorPosition() return 0.5, 0.5 end
function methods:CreateTexture() return new("Texture") end
function methods:CreateFontString() return new("FontString") end
function methods:CreateLine() return new("Line") end
function methods:CreateMaskTexture() return new("Mask") end
function methods:CreateAnimationGroup() return new("AnimationGroup") end
function methods:CreateAnimation() return new("Animation") end
function methods:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
function methods:GetFontObject() return new("Font") end
function methods:GetItem() return nil end
function methods:GetUnit() return nil end
function methods:GetSpell() return nil end
function methods:GetOwner() return nil end
function methods:GetAttribute() return nil end
function methods:GetMinMaxValues() return 0, 1 end
function methods:GetThumbTexture() return new("Texture") end
function methods:GetNormalTexture() return new("Texture") end
function methods:GetPushedTexture() return new("Texture") end
function methods:GetHighlightTexture() return new("Texture") end
function methods:GetFontString() return new("FontString") end
function methods:GetScrollChild() return self.__child end
function methods:SetScrollChild(c) self.__child = c end
function methods:GetCanvas() self.__canvas = self.__canvas or new("Frame"); return self.__canvas end
function methods:GetCanvasContainer() self.__canvas = self.__canvas or new("Frame"); return self.__canvas end
function methods:AddDataProvider() end
function methods:EnumeratePinsByTemplate() return function() end end
function methods:EnumerateAllPins() return function() end end
mt.__index = function(t, k)
  if type(k) ~= "string" then return nil end
  if methods[k] then return methods[k] end
  if FALSE[k] then return function() return false end end
  if NUM[k] then local v = NUM[k]; return function() return v end end
  if k:find("^Get") or k:find("^Is") or k:find("^Has") or k:find("^Can") then return function() return nil end end
  if k:find("^%u") then return function() end end -- SetPoint, Show, Hide and the like: nothing to give back
  return nil -- a plain field nobody set
end

local function CreateFrame(kind, name, parent, template)
  local f = new(kind or "Frame")
  f.__name, f.__parent = name, parent
  if kind == "ScrollFrame" then f.ScrollBar = new("Slider") end
  if template and tostring(template):find("SearchBox") then f.Instructions = new("FontString") end
  if kind == "CheckButton" then f.Text = new("FontString"); f.text = f.Text end
  if kind == "Slider" then f.Low, f.High, f.Text = new("FontString"), new("FontString"), new("FontString") end
  if name then rawset(_G, name, f) end
  W.frames[#W.frames + 1] = f
  return f
end
function W.fire(event, ...)
  local n = 0
  for i = 1, #W.frames do
    local f = W.frames[i]
    if f.__events and f.__events[event] and f.__scripts and f.__scripts.OnEvent then
      n = n + 1
      local a = {n = select("#", ...), ...}
      local good, e = xpcall(function() f.__scripts.OnEvent(f, event, unpack(a, 1, a.n)) end, debug.traceback)
      if not good then W.errors[#W.errors + 1] = event..": "..tostring(e) end
    end
  end
  return n
end
-- Let time pass: every frame's OnUpdate, in steps
function W.pass(seconds, step)
  step = step or 0.5
  for _ = 1, math.floor(seconds/step) do
    W.now, W.clock = W.now + step, W.clock + step
    for i = 1, #W.frames do
      local f = W.frames[i]
      local u = f.__scripts and f.__scripts.OnUpdate
      if u and methods.IsVisible(f) then
        local good, e = xpcall(function() u(f, step) end, debug.traceback)
        if not good then W.errors[#W.errors + 1] = "OnUpdate: "..tostring(e) end
      end
    end
    local due = {}
    for i = #W.timers, 1, -1 do if W.timers[i].at <= W.now then due[#due + 1] = table.remove(W.timers, i) end end
    for _, t in ipairs(due) do
      local good, e = xpcall(t.f, debug.traceback)
      if not good then W.errors[#W.errors + 1] = "timer: "..tostring(e) end
    end
  end
end
W.timers = {}

---------------------------------------------------------------- the game's own functions, as far as the add-on asks
local G = {}
G.CreateFrame = CreateFrame
G.UIParent, G.WorldFrame, G.Minimap, G.GameTooltip, G.ItemRefTooltip = CreateFrame("Frame", "UIParent"), CreateFrame("Frame"), CreateFrame("Frame", "Minimap"), CreateFrame("GameTooltip", "GameTooltip"), CreateFrame("GameTooltip")
G.ShoppingTooltip1, G.ShoppingTooltip2 = CreateFrame("GameTooltip"), CreateFrame("GameTooltip")
G.WorldMapFrame = CreateFrame("Frame", "WorldMapFrame"); G.WorldMapFrame.ScrollContainer = CreateFrame("Frame"); G.WorldMapFrame.ScrollContainer.Child = CreateFrame("Frame"); G.WorldMapFrame:Hide(); G.WorldMapFrame.BorderFrame = CreateFrame("Frame")
G.MerchantFrame = CreateFrame("Frame", "MerchantFrame")
G.UIErrorsFrame = CreateFrame("Frame")
G.DEFAULT_CHAT_FRAME = CreateFrame("Frame"); G.DEFAULT_CHAT_FRAME.AddMessage = function(_, text) W.said[#W.said + 1] = tostring(text) end
G.UISpecialFrames, G.SlashCmdList = {}, {}
G.issecretvalue = function() return false end
G.strtrim = function(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end
G.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
G.tinsert = table.insert
G.time = function(t) if t then return os.time(t) end return math.floor(W.clock) end
G.date = function(f, t) return os.date(f, t or math.floor(W.clock)) end
G.GetTime = function() return W.now end
G.debugprofilestop = function() return W.now*1000 end
G.GetLocale = function() return "enUS" end
G.GetRealmName = function() return "Testrealm" end
G.UnitName = function(u) if u == "player" then return W.player or "Tester", nil end end
G.GetUnitName = function(u) if u == "player" then return W.player or "Tester" end end
G.UnitFactionGroup = function() return "Alliance", "Alliance" end
G.UnitLevel = function() return 60 end
G.UnitClass = function() return "Rogue", "ROGUE", 4 end
G.UnitGUID = function(u) if u == "player" then return "Player-1-00000001" end end
G.UnitExists = function() return false end
G.UnitIsPlayer = function() return false end
G.UnitIsDeadOrGhost = function() return false end
G.UnitOnTaxi = function() return false end
G.UnitIsUnit = function() return false end
G.UnitCreatureType = function() return nil end
G.UnitCastingInfo = function() return nil end
G.UnitTokenFromGUID = function() return nil end
G.InCombatLockdown = function() return W.combat or false end
G.IsInGuild = function() return W.guild ~= nil end
G.GetGuildInfo = function() if W.guild then return W.guild, "Member", 1, nil end end
G.GetNumGuildMembers = function() return W.roster and #W.roster or 0 end
G.GetGuildRosterInfo = function(i) local r = W.roster and W.roster[i]; if r then return r, "Member", 1, 60, "Rogue", "Stormwind City", "", "", true, 0, "ROGUE" end end
G.GetGuildRosterShowOffline = function() return true end
G.GuildRoster = function() end
G.Ambiguate = function(name) return (name:gsub("%-Testrealm$", "")) end
G.IsInGroup, G.IsInRaid, G.IsInInstance, G.IsResting, G.IsMounted = function() return false end, function() return false end, function() return false, "none" end, function() return false end, function() return false end
G.GetNumGroupMembers = function() return 0 end
G.IsShiftKeyDown, G.IsAltKeyDown, G.IsControlKeyDown, G.IsModifierKeyDown, G.IsMouseButtonDown = function() return false end, function() return false end, function() return false end, function() return false end, function() return false end
G.IsFishingLoot, G.IsTradeskillTrainer, G.IsPlayerSpell = function() return false end, function() return false end, function() return false end
G.GetCursorPosition = function() return 400, 300 end
G.GetPlayerFacing = function() return 0 end
G.GetUnitSpeed = function() return 0 end
G.GetMoney = function() return 1000000 end
G.GetGameTime = function() return 12, 0 end
G.GetItemCount, G.GetItemIcon, G.GetSpellTexture, G.GetSpellInfo, G.GetSpellDescription = function() return 0 end, function() return 134400 end, function() return 134400 end, function() return nil end, function() return "" end
G.GetInventoryItemID = function() return nil end
G.GetWeaponEnchantInfo = function() return false end
G.GetProfessions = function() return nil end
G.GetProfessionInfo = function() return nil end
G.GetNumSkillLines = function() return 0 end
G.GetSkillLineInfo = function() return nil end
G.GetNumLootItems, G.GetLootSlotInfo, G.GetLootSlotLink, G.GetLootSourceInfo = function() return 0 end, function() return nil end, function() return nil end, function() return nil end
G.GetMerchantNumItems, G.GetMerchantItemID, G.GetMerchantItemMaxStack, G.BuyMerchantItem = function() return 0 end, function() return nil end, function() return 1 end, function() end
G.GetNumTrainerServices, G.GetTrainerServiceInfo, G.GetTrainerServiceTypeFilter = function() return 0 end, function() return nil end, function() return true end
G.GetBindingAction, G.GetBindingKey, G.GetBindingName, G.GetCurrentBindingSet = function() return "" end, function() return nil end, function(n) return n end, function() return 1 end
G.SetBinding, G.SaveBindings, G.SetOverrideBinding, G.SetOverrideBindingSpell, G.ClearOverrideBindings = function() return true end, function() end, function() end, function() end, function() end
G.GetCVar, G.SetCVar = function(k) return W.cvars and W.cvars[k] or "0" end, function(k, v) W.cvars = W.cvars or {}; W.cvars[k] = tostring(v) end
G.GetMouseFoci = function() return {} end
G.GetNumRoutes, G.GetTaxiMapID, G.TaxiGetNodeSlot, G.TaxiNodeGetType, G.TakeTaxiNode, G.TaxiRequestEarlyLanding = function() return 0 end, function() return nil end, function() return nil end, function() return "NONE" end, function() end, function() end
G.PlaySound, G.ReloadUI, G.OpenWorldMap, G.ToggleCalendar, G.SendChatMessage, G.ChatFrame_SendTell = function() end, function() end, function() end, function() end, function() end, function() end
G.SetPortraitTexture, G.SetPortraitTextureFromCreatureDisplayID, G.GameTooltip_ShowCompareItem, G.ScrollFrameTemplate_OnMouseWheel = function() end, function() end, function() end, function() end
G.hooksecurefunc = function() end
G.CreateVector2D = function(x, y) return {x = x, y = y, GetXY = function(s) return s.x, s.y end} end
G.UiMapPoint = {CreateFromCoordinates = function(m, x, y) return {uiMapID = m, position = {x = x, y = y}} end}
G.ItemLocation = {CreateFromBagAndSlot = function() return {} end}
G.SOUNDKIT = setmetatable({}, {__index = function() return 1 end})
G.Enum = setmetatable({}, {__index = function(t, k) local v = setmetatable({}, {__index = function() return 0 end}); rawset(t, k, v); return v end})
G.LOOT_ITEM_SELF, G.LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %s.", "You receive loot: %sx%d."
G.ITEM_SPELL_TRIGGER_ONEQUIP, G.ITEM_SPELL_TRIGGER_ONPROC, G.ITEM_SPELL_TRIGGER_ONUSE = "Equip:", "Chance on hit:", "Use:"
G.RETRIEVING_ITEM_INFO, G.SELL_PRICE, G.TRANSMOGRIFY_TOOLTIP_APPEARANCE_UNKNOWN = "Retrieving item information", "Sell Price", "You haven't collected this appearance"
G.LE_PARTY_CATEGORY_INSTANCE = 2
-- Namespaces: any function asked of them exists and gives nothing, unless written out here
local function space(t) return setmetatable(t or {}, {__index = function(_, k) if type(k) == "string" and k:find("^%u") then return function() return nil end end end}) end
G.C_ChatInfo = space({
  RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(prefix, text, channel, target) W.sent[#W.sent + 1] = {prefix = prefix, text = text, channel = channel, target = target}; return 0 end,
})
G.C_Timer = space({After = function(s, f) W.timers[#W.timers + 1] = {at = W.now + s, f = f} end,
  NewTicker = function(s, f) local t = {}; return t end, NewTimer = function(s, f) W.timers[#W.timers + 1] = {at = W.now + s, f = f}; return {Cancel = function() end} end})
G.C_AddOns = space({GetAddOnMetadata = function(_, what) return what == "Version" and W.version or "" end, IsAddOnLoaded = function() return false end})
G.C_Map = space({GetBestMapForUnit = function() return 1429 end, GetMapInfo = function(id) return {mapID = id, name = W.mapNames and W.mapNames[id] or "Elwynn Forest", mapType = 3, parentMapID = 1415} end,
  GetPlayerMapPosition = function() return G.CreateVector2D(0.5, 0.5) end, GetMapChildrenInfo = function() return {} end,
  GetWorldPosFromMapPos = function() return 0, G.CreateVector2D(0, 0) end})
G.C_Item = space({GetItemInfoInstant = function(id) if id and id < 300000 then return id, "Misc", "Junk", "", 134400, 15, 0 end end, GetItemCount = function() return 0 end,
  GetItemIconByID = function() return 134400 end})
G.C_Container = space({GetContainerNumSlots = function() return 0 end})
G.C_CVar = space({GetCVar = G.GetCVar, SetCVar = G.SetCVar, GetCVarBool = function() return false end})
G.C_Minimap = space(); G.C_Spell = space(); G.C_SpellBook = space(); G.C_TradeSkillUI = space(); G.C_TooltipInfo = space(); G.C_QuestLog = space()
G.C_SuperTrack = space(); G.C_TaxiMap = space(); G.C_MerchantFrame = space(); G.C_NamePlate = space(); G.C_Calendar = space(); G.C_DateTime = space()
G.C_Club = space(); G.C_GuildInfo = space(); G.C_SkillInfo = space(); G.C_Reputation = space()
G.TooltipDataProcessor = space({AddTooltipPostCall = function() end})
for k, v in pairs(G) do rawset(_G, k, v) end
-- Anything else the add-on asks of the game and I forgot: say so once, and give nil like a function that isn't there
local asked = {}
setmetatable(_G, {__index = function(_, k) if not asked[k] then asked[k] = true; W.missing = W.missing or {}; W.missing[#W.missing + 1] = k end end})

---------------------------------------------------------------- load it the way the game does
local FF = {}
W.FF = FF
function W.load()
  for line in io.lines(DIR.."/SatchelAndAnvil.toc") do
    line = line:gsub("\r", "")
    if line:find("%.lua$") then
      local chunk, e = loadfile(DIR.."/"..line)
      if not chunk then error(e) end
      local good, err = xpcall(function() chunk("SatchelAndAnvil", FF) end, debug.traceback)
      if not good then W.errors[#W.errors + 1] = "loading "..line..": "..tostring(err) end
    end
  end
end
---------------------------------------------------------------- what a test uses
local failed = 0
function W.check(what, good)
  if not good then failed = failed + 1 end
  print((good and "  ok    " or "  FAIL  ")..what)
end
-- No error since the last time? Shows each different one, with where it came from.
function W.clean(what)
  local seen = {}
  W.check(what..": no errors", #W.errors == 0)
  for _, e in ipairs(W.errors) do
    local first = e:match("^[^\n]+")
    if not seen[first] then seen[first] = true; print("          "..first) end
  end
  W.errors = {}
end
function W.login()
  W.version = W.version or "0.0.0"
  W.load(); W.fire("ADDON_LOADED", "SatchelAndAnvil"); W.fire("PLAYER_LOGIN"); W.fire("PLAYER_ENTERING_WORLD", true, false); W.pass(5)
  W.db = SatchelAndAnvilDB
end
function W.count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end return n end
print(TEST)
dofile(TEST)
os.exit(failed == 0 and 0 or 1)
