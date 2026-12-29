-- The two looks of the book, and the buttons, boxes and lists every page uses.
local _, FF = ...
local MEDIA = "Interface\\AddOns\\SatchelAndAnvil\\Media\\"
FF.MEDIA = MEDIA
FF.release = "2.39.1" -- the newest one people can download, and what the version check tells the guild
FF.build = "2.39.1" -- the first file of the add-on. Core, the last one, checks that both are of the same version.

---------------------------------------------------------------- the looks of the book
-- clean: flat pages with the chapters down the left side. night: dark, with tabs on top.
-- Chosen in Settings and read once at login, before anything of the book is made.
local function hex(s) return {tonumber(s:sub(1, 2), 16)/255, tonumber(s:sub(3, 4), 16)/255, tonumber(s:sub(5, 6), 16)/255} end
local LOOKS = {
  clean = {side=126, top=0, ink=hex("2b2118"), faded=hex("67523a"), box=hex("2f1d13"), boxEdge=hex("8d7448"), cover=hex("3b2519"), page=hex("eee5d0"), line=hex("d6c7a2"),
    card=hex("f6efdd"), cardEdge=hex("d6c7a2"), ring=hex("4a3524"), sel=hex("dccda6"), track=hex("d3c39c"), bar=hex("2f5d46"),
    tab=hex("eee5d0"), tabInk=hex("e8d6b0"), tabOnInk=hex("2b2118"),
    button={hex("f6efdd"), hex("8d7448"), hex("2b2118")}, chosen={hex("2b2118"), hex("2b2118"), hex("fbf6e9")},
    main={hex("f3c65b"), hex("a8781c"), hex("2b2118")}, off={hex("e2d7bd"), hex("c9b88f"), hex("7d6b52")}},
  night = {dark=true, side=0, top=40, head=hex("1c2026"), ink=hex("e9ebee"), faded=hex("b3bac4"), box=hex("15181d"), boxEdge=hex("4c5560"), cover=hex("15181d"), page=hex("15181d"), line=hex("39404a"),
    card=hex("1c2026"), cardEdge=hex("39404a"), ring=hex("39404a"), sel=hex("39404a"), track=hex("39404a"), bar=hex("f0a63c"),
    tab=hex("15181d"), tabInk=hex("b3bac4"), tabOnInk=hex("ffffff"), tabLine=hex("f0a63c"),
    button={hex("222831"), hex("6a7482"), hex("e9ebee")}, chosen={hex("39404a"), hex("f0a63c"), hex("ffffff")},
    main={hex("f0a63c"), hex("f0a63c"), hex("1b1406")}, off={hex("1c2026"), hex("39404a"), hex("8d96a2")}},
}
FF.LOOKS = {{"clean", "Clean journal"}, {"night", "Night forge"}}
FF.look = LOOKS.clean
function FF.SetLook(name) FF.look = LOOKS[name] or LOOKS.clean; FF.lookName = LOOKS[name] and name or "clean" end
function FF.Fill(t, c, a) t:SetColorTexture(c[1], c[2], c[3], a or 1) end
-- The words of the book are written in dark colours, for paper. On the dark look the same colours come out light.
local LIGHT = {["146b1a"]="7ddc6f", ["6e4f30"]="b3bac4", ["9c1c10"]="ff7a6b", ["995c00"]="f0a63c", ["9e331a"]="ff8a5c", ["9c4a00"]="ff9247", ["a84300"]="ff9247",
  ["806000"]="f2d44b", ["8c1f14"]="ff7a6b", ["1f4a8c"]="7db4ff", ["3b2412"]="e9ebee", ["1c8d9c"]="5cc8d6", ["c01010"]="ff6b6b"}
local function lighter(r, g, b)
  local l = 0.3*r + 0.59*g + 0.11*b
  if l >= 0.5 then return r, g, b end
  local m = (0.62 - l)/(1 - l)
  return r + (1 - r)*m, g + (1 - g)*m, b + (1 - b)*m
end
local function lightText(s)
  if type(s) ~= "string" or issecretvalue and issecretvalue(s) then return s end
  return (s:gsub("|c(%x%x)(%x%x%x%x%x%x)", function(a, c)
    c = c:lower()
    if not LIGHT[c] then local h = hex(c); LIGHT[c] = ("%02x%02x%02x"):format((function(r, g, b) return math.floor(r*255 + .5), math.floor(g*255 + .5), math.floor(b*255 + .5) end)(lighter(h[1], h[2], h[3]))) end
    return "|c"..a..LIGHT[c]
  end))
end
-- Everything written on a page of the book goes through here once, when it's made.
function FF.OnPage(t)
  if not FF.look.dark then return t end
  local text, colour = t.SetText, t.SetTextColor
  t.SetText = function(self, s, ...) return text(self, lightText(s), ...) end
  t.SetTextColor = function(self, r, g, b, a) r, g, b = lighter(r, g, b); return colour(self, r, g, b, a) end
  return t
end
-- A flat box with a thin edge
local function panel(f, face, edge, layer)
  local e, p = f:CreateTexture(nil, layer or "BACKGROUND", nil, -2), f:CreateTexture(nil, layer or "BACKGROUND", nil, -1)
  e:SetAllPoints(); p:SetPoint("TOPLEFT", 1, -1); p:SetPoint("BOTTOMRIGHT", -1, 1)
  FF.Fill(e, edge); FF.Fill(p, face)
  return e, p
end
FF.Panel = panel

local fonts = {}
-- The game's small letters in a colour of our own
local function letters(c)
  local make = rawget(_G, "CreateFont")
  if not make then return end
  local key = c[1]..","..c[2]..","..c[3]
  if not fonts[key] then
    FF.fontCount = (FF.fontCount or 0) + 1
    local f = make("SatchelAndAnvilFont"..FF.fontCount)
    f:CopyFontObject("GameFontNormalSmall"); f:SetTextColor(c[1], c[2], c[3]); f:SetShadowOffset(0, 0)
    fonts[key] = f
  end
  return fonts[key]
end
function FF.Button(parent, label, w, h)
  h = h or 22
  local L = FF.look
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local edge, face = panel(b, L.button[1], L.button[2])
  b.parts = {edge, face}
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(L.dark and 1 or 0.4, L.dark and 1 or 0.25, L.dark and 1 or 0.1, 0.12)
  hl:SetPoint("TOPLEFT", 1, -1); hl:SetPoint("BOTTOMRIGHT", -1, 1)
  b:SetText(label or "")
  local on, off = false, false
  local function dress()
    local c = off and L.off or on and L.chosen or b.main and L.main or L.button
    FF.Fill(edge, c[2]); FF.Fill(face, c[1])
    b.ink = c[3]
    local f = letters(c[3])
    if f then b:SetNormalFontObject(f); b:SetHighlightFontObject(f); b:SetDisabledFontObject(f) end
  end
  b:HookScript("OnDisable", function() off = true; dress() end)
  b:HookScript("OnEnable", function() off = false; dress() end)
  function b:Choose(yes) on = yes and true or false; dress() end
  function b:Main() self.main = true; dress() end
  dress()
  return b
end

-- Hover over it and the game's own tooltip opens beside the book. b.id = the item.
function FF.ItemTip(b)
  b:SetScript("OnEnter", function(self) FF.Craft.Tip(self) end)
  b:SetScript("OnLeave", function() FF.Craft.HideTip() end)
end
-- A thin edge around an icon.
function FF.Frame(parent, icon)
  icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local e = parent:CreateTexture(nil, "BORDER", nil, -3)
  e:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1); e:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1); FF.Fill(e, FF.look.ring)
  return e
end
function FF.Card(parent, x, y, w, h)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h); f:SetPoint("TOPLEFT", x, y)
  panel(f, FF.look.card, FF.look.cardEdge)
  return f
end

-- Something on the left page you can scroll through. Only the ones a page uses are shown.
local lists = {}
local function scroll(parent, wheel)
  local s = CreateFrame("ScrollFrame", "SatchelAndAnvilList"..(#lists + 1), parent, "UIPanelScrollFrameTemplate")
  local c, bar = CreateFrame("Frame", nil, s), s.ScrollBar
  c:SetSize(314, 10); s:SetScrollChild(c); s.child = c
  if bar then bar.scrollStep = wheel end
  -- height: of everything in it. top and bottom: where on the page. now: how far down to start.
  function s:Place(height, top, bottom, now)
    self:ClearAllPoints(); self:SetPoint("TOPLEFT", 14, -top); self:SetSize(314, bottom - top)
    local most = math.max(0, math.floor(height - (bottom - top) + 0.5))
    now = math.max(0, math.min(now, most))
    c:SetHeight(math.max(10, height))
    if bar then bar:SetMinMaxValues(0, most); bar:SetValue(now); bar:SetShown(most > 0) end
    self:SetVerticalScroll(now); self:Show()
    self.used, FF.list = true, self -- the one you're looking at
  end
  lists[#lists+1] = s
  return s
end
-- One long list. It only makes as many lines as you can see, and fills them again while you scroll.
-- step = height of a line, per = how many stand next to each other, make(parent) = builds one.
function FF.List(parent, step, per, make)
  local s = scroll(parent, step*(per > 1 and 1 or 3))
  s.count, s.lines = 0, {}
  local function fill()
    local first = math.floor((s:GetVerticalScroll() or 0)/step)*per
    local need = (math.ceil(s.room/step) + 1)*per
    for i = 1, math.max(need, #s.lines) do -- lines left over from a taller list have to go
      local k, b = first + i, s.lines[i]
      if i <= need and k <= s.count then
        if not b then b = make(s.child); s.lines[i] = b end
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", (k-1) % per*(314/per), -math.floor((k-1)/per)*step)
        b.at = k; s.put(b, k); b:Show()
      elseif b then b:Hide() end
    end
  end
  -- write(line, number) fills a line. at: nothing = stay, a number = have that line in sight, "top", or {how far down}.
  function s:Set(count, top, bottom, write, at)
    self.count, self.put, self.room = count, write, bottom - top
    local now = self:GetVerticalScroll() or 0
    if at == "top" then now = 0
    elseif type(at) == "table" then now = at[1]
    elseif at then
      local y = math.floor((at-1)/per)*step
      if y < now or y + step > now + self.room then now = y - (self.room - step)/2 end
    end
    self:Place(math.ceil(count/per)*step, top, bottom, now); fill()
  end
  s:HookScript("OnVerticalScroll", function() if s.put then fill(); FF.Craft.Scrolled() end end)
  return s
end
-- For a page that isn't made of equal lines: put things on sheet.child, then say how high it all got.
function FF.Sheet(parent)
  local s = scroll(parent, 90)
  function s:Set(height, top, bottom, at)
    self:Place(height, top, bottom, at == "top" and 0 or type(at) == "table" and at[1] or self:GetVerticalScroll() or 0)
  end
  s:HookScript("OnVerticalScroll", function() FF.Craft.Scrolled() end)
  return s
end
-- Around drawing a page: lists it didn't use go away. The others are never hidden, not even for a moment,
-- because that would take the keyboard away from the number you're typing.
function FF.StartLists() FF.list = nil; for _, s in ipairs(lists) do s.used = false end end
function FF.EndLists() for _, s in ipairs(lists) do if not s.used then s:Hide() end end end
-- Where a list should start after going to another page. Used up by the first list that shows.
function FF.Start() local at = FF.at; FF.at = nil; return at end

BINDING_HEADER_SATCHELANDANVIL = "Satchel & Anvil"
BINDING_NAME_SATCHELANDANVIL_TOGGLE = "Open or close the book"
BINDING_NAME_SATCHELANDANVIL_CRAFT = "Craft the next thing on my list"
