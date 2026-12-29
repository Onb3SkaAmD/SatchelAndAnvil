-- luacheck SatchelAndAnvil
std = "lua51"
max_line_length = false
-- Style, not faults: names used twice, unused arguments, empty branches, spaces at the end of a line
ignore = {"211", "212", "213", "311", "411", "421", "431", "432", "542", "612"}
-- What the add-on makes itself
globals = {"SatchelAndAnvilDB", "SatchelAndAnvil_Toggle", "SatchelAndAnvil_CraftNext", "SlashCmdList", "SLASH_SATCHELANDANVIL1", "SLASH_SATCHELANDANVIL2",
  "BINDING_HEADER_SATCHELANDANVIL", "BINDING_NAME_SATCHELANDANVIL_TOGGLE", "BINDING_NAME_SATCHELANDANVIL_CRAFT"}
-- What the game gives. A name that is not in here is most likely a typing mistake, or a local used above the line that makes it.
read_globals = {
  "Ambiguate", "BuyMerchantItem", "C_AddOns", "C_Calendar", "C_ChatInfo", "C_Club", "C_Container", "C_CVar", "C_DateTime", "C_GuildInfo",
  "ChatFrame_SendTell", "ChatFrameUtil", "C_Item", "ClearOverrideBindings", "C_Map", "C_MerchantFrame", "C_Minimap", "C_NamePlate", "C_QuestLog", "C_Reputation",
  "CreateFrame", "CreateVector2D", "C_SkillInfo", "C_Spell", "C_SpellBook", "C_SuperTrack", "C_TaxiMap", "C_Timer", "C_TooltipInfo",
  "C_TradeSkillUI", "date", "debugprofilestop", "DEFAULT_CHAT_FRAME", "Enum", "FlightMap_FlightPointPinMixin", "GameTooltip",
  "GameTooltip_ShowCompareItem", "GetBindingAction", "GetBindingKey", "GetBindingName", "GetCurrentBindingSet", "GetCursorPosition", "GetCVar",
  "GetGameTime", "GetGuildInfo", "GetGuildRosterInfo", "GetGuildRosterShowOffline", "GetInventoryItemID", "GetItemCount", "GetItemIcon", "GetLocale",
  "GetLootSlotInfo", "GetLootSlotLink", "GetLootSourceInfo", "GetMerchantItemID", "GetMerchantItemMaxStack", "GetMerchantNumItems", "GetMoney",
  "GetMouseFoci", "GetNumGroupMembers", "GetNumGuildMembers", "GetNumLootItems", "GetNumRoutes", "GetNumSkillLines", "GetNumTrainerServices",
  "GetPlayerFacing", "GetProfessionInfo", "GetProfessions", "GetRealmName", "GetSkillLineInfo", "GetSpellDescription", "GetSpellInfo",
  "GetSpellTexture", "GetTaxiMapID", "GetTime", "GetTrainerServiceInfo", "GetTrainerServiceTypeFilter", "GetUnitName", "GetUnitSpeed",
  "GetWeaponEnchantInfo", "GuildRoster", "hooksecurefunc", "InCombatLockdown", "IsAltKeyDown", "IsControlKeyDown", "IsFishingLoot", "IsInGroup",
  "IsInGuild", "IsInInstance", "IsInRaid", "IsModifierKeyDown", "IsMounted", "IsMouseButtonDown", "IsPlayerSpell", "IsResting", "issecretvalue",
  "IsShiftKeyDown", "IsTradeskillTrainer", "ItemLocation", "ItemRefTooltip", "ITEM_SPELL_TRIGGER_ONEQUIP", "ITEM_SPELL_TRIGGER_ONPROC",
  "ITEM_SPELL_TRIGGER_ONUSE", "LE_PARTY_CATEGORY_INSTANCE", "LibStub", "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "MerchantFrame", "Minimap",
  "OpenWorldMap", "PlaySound", "ProfessionsFrame", "ReloadUI", "RETRIEVING_ITEM_INFO", "SaveBindings", "ScrollFrameTemplate_OnMouseWheel",
  "SELL_PRICE", "SendChatMessage", "SetBinding", "SetCVar", "SetOverrideBinding", "SetOverrideBindingSpell", "SetPortraitTexture",
  "SetPortraitTextureFromCreatureDisplayID", "ShoppingTooltip1", "ShoppingTooltip2", "SOUNDKIT", "strtrim", "TakeTaxiNode", "TaxiGetNodeSlot",
  "TaxiNodeGetType", "TaxiNodeOnButtonEnter", "TaxiRequestEarlyLanding", "time", "tinsert", "ToggleCalendar", "TooltipDataProcessor",
  "TRANSMOGRIFY_TOOLTIP_APPEARANCE_UNKNOWN", "UIErrorsFrame", "UiMapPoint", "UIParent", "UISpecialFrames", "UnitCastingInfo", "UnitClass",
  "UnitCreatureType", "UnitExists", "UnitFactionGroup", "UnitGUID", "UnitIsDeadOrGhost", "UnitIsPlayer", "UnitIsUnit", "UnitLevel", "UnitName",
  "UnitOnTaxi", "UnitTokenFromGUID", "wipe", "WorldMapFrame",
}
