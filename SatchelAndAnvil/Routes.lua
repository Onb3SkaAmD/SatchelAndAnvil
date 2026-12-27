-- Farm routes: a loop past the places where something grows, or one you draw yourself.
-- The line shows on the world map and the arrow leads you from one place to the next.
local _, FF = ...
local R = {}
FF.Routes = R
local ui, db, me
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local MOST = 40 -- places in one route

---------------------------------------------------------------- working out a loop
local function far(a, b) return math.sqrt((a.e-b.e)^2 + (a.s-b.s)^2) end
-- Places close together become one stop.
local function gather(list, reach)
  local out = {}
  for _, p in ipairs(list) do
    local home
    for _, c in ipairs(out) do if far(p, c) < reach then home = c break end end
    if home then
      home.e = (home.e*home.n + p.e)/(home.n+1); home.s = (home.s*home.n + p.s)/(home.n+1); home.n = home.n + 1
    else out[#out+1] = {e=p.e, s=p.s, n=1} end
  end
  return out
end
-- Shortest loop, near enough: always the nearest next, then uncross the lines.
local function loop(list)
  local left, out = {}, {}
  for i, p in ipairs(list) do left[i] = p end
  out[1] = table.remove(left, 1)
  while #left > 0 do
    local best, d
    for i, p in ipairs(left) do
      local x = far(out[#out], p)
      if not d or x < d then best, d = i, x end
    end
    out[#out+1] = table.remove(left, best)
  end
  local n, better, rounds = #out, true, 0
  while better and rounds < 30 do
    better, rounds = false, rounds + 1
    for i = 1, n-1 do
      for j = i+1, n do
        local a, b, c, d = out[i], out[i+1], out[j], out[j % n + 1]
        if b ~= c and a ~= d and far(a, c) + far(b, d) < far(a, b) + far(c, d) - 0.01 then
          local lo, hi = i+1, j
          while lo < hi do out[lo], out[hi] = out[hi], out[lo]; lo, hi = lo+1, hi-1 end
          better = true
        end
      end
    end
  end
  return out
end
-- A lonely spot far off the loop costs more time than it gives.
local function trim(list)
  while #list > 8 do
    local n, total, worst, cost = #list, 0, nil, 0
    for i, p in ipairs(list) do
      local a, b = list[(i-2) % n + 1], list[i % n + 1]
      total = total + far(p, b)
      local extra = (far(a, p) + far(p, b) - far(a, b))/p.n
      if extra > cost then worst, cost = i, extra end
    end
    if cost < 3*total/n then break end
    table.remove(list, worst)
    list = loop(list)
  end
  return list
end
-- key: an item, a fishing school, or nothing for all your professions. Gives {{x=, y=}, ...} or nothing.
function R.Plan(zone, map, key)
  local w, h = FF.Nodes.MapSize(map)
  local all = {}
  local function out_(e, s) -- a spot you left out for good
    for _, k in ipairs(db.routeSkip[map] or {}) do if far({e=e, s=s}, {e=k.x*w, s=k.y*h}) <= k.r then return true end end
  end
  for _, p in ipairs(FF.Nodes.Places(zone, map, key)) do if not out_(p.x*w, p.y*h) then all[#all+1] = {e=p.x*w, s=p.y*h} end end
  if #all < 3 then return end
  local reach = 45
  local list = gather(all, reach)
  while #list > MOST do reach = reach*1.25; list = gather(all, reach) end
  if #list < 3 then return end
  list = trim(loop(list))
  local out = {}
  for i, p in ipairs(list) do out[i] = {x=p.e/w, y=p.s/h, r=reach} end
  return out
end

---------------------------------------------------------------- walking it
local function aim()
  local r = me.route
  local p = r.pts[r.at]
  me.goal = {map=r.map, x=p.x, y=p.y, zone=r.zone, name=("%s  %d/%d"):format(r.name, r.at, #r.pts), route=true}
  FF.Nodes.Retarget()
end
function R.Active() return me and me.route end
function R.Stop()
  me.route = nil
  if me.goal and me.goal.route then me.goal = nil end
  FF.Nodes.Retarget(); ui.updateMap()
end
function R.Next(step)
  local r = me.route
  if not r then return end
  r.at = (r.at - 1 + (step or 1)) % #r.pts + 1
  aim(); FF.Nodes.LayoutMap()
end
-- Leaves a stop out, now and in every later route here. r = how far around it, in yards: a stop can stand for a few places close together.
-- Your own and shared routes simply lose that point.
function R.LeaveOut(i)
  local r = me.route
  local p = r and r.pts[i or r.at]
  if not p then return end
  i = i or r.at
  if #r.pts <= 3 then ui.say("This route is too short to leave out another stop.") return end
  if p.r then
    db.routeSkip[r.map] = db.routeSkip[r.map] or {}
    table.insert(db.routeSkip[r.map], {x=p.x, y=p.y, r=p.r*1.25}) -- a bit wider: the middle of a group moves as it grows
  else
    for _, set in ipairs({db.routes[r.map] or {}, db.shared and db.shared[r.map] or {}}) do
      for _, own in ipairs(set) do
        if own.name == r.name and #own.pts > 3 then
          for n, q in ipairs(own.pts) do if q.x == p.x and q.y == p.y then table.remove(own.pts, n) break end end
        end
      end
    end
  end
  table.remove(r.pts, i)
  if i < r.at then r.at = r.at - 1 end
  if r.at > #r.pts then r.at = 1 end
  aim(); ui.updateMap()
  ui.say(p.r and "That spot is left out from now on. Bring it back with the Farm routes button on the map." or "That stop is taken out of the route.")
end
function R.GoTo(i) local r = me.route; if r and r.pts[i] then r.at = i; aim(); FF.Nodes.LayoutMap() end end
function R.Start(zone, map, name, pts)
  local r = {zone=zone, map=map, name=name, pts={}, at=1}
  for i, p in ipairs(pts) do r.pts[i] = {x=p.x, y=p.y, r=p.r} end
  local near -- begin with the place nearest to you
  for i, p in ipairs(r.pts) do
    local d = FF.Nodes.Distance({map=map, x=p.x, y=p.y})
    if d and (not near or d < near) then near = d; r.at = i end
  end
  me.route = r
  aim(); ui.updateMap()
  ui.say(("%s: %d stops in %s. The arrow leads the way. Click it to skip a stop, shift-click it to leave that spot out for good, right-click it to end the route."):format(name, #pts, zone))
end
local function tick()
  local r = me.route
  if not r then return end
  if not (me.goal and me.goal.route) then -- you picked something else to track
    me.route = nil; FF.Nodes.LayoutMap()
    return
  end
  -- Also counts when you cut a corner and reach one of the next stops first.
  for i = 0, math.min(3, #r.pts - 1) do
    local p = r.pts[(r.at - 1 + i) % #r.pts + 1]
    local d = FF.Nodes.Distance({map=r.map, x=p.x, y=p.y})
    if d and d < db.icons.routeReach then return R.Next(i + 1) end
  end
end

---------------------------------------------------------------- the line on the map
local lay, lines, dots, stops = nil, {}, {}, {}
local edit -- the route you are drawing: {map, zone, pts}
function R.Layout(child, map)
  local r = edit and edit.map == map and edit or me and me.route and me.route.map == map and me.route or nil
  if r and r ~= edit and not db.icons.routeLine then r = nil end
  local n = r and #r.pts or 0
  if n == 0 and not lay then return end
  if not lay then
    lay = CreateFrame("Frame", nil, child); lay:SetAllPoints(child); lay:SetFrameLevel(2250)
  end
  local w, h = child:GetSize()
  local scale = child:GetScale()
  if not scale or scale <= 0 then scale = 1 end
  local legs = n >= 3 and n or n - 1
  for i = 1, math.max(legs, 0) do
    local l = lines[i]
    if not l then l = lay:CreateLine(nil, "ARTWORK"); l:SetColorTexture(1, 0.82, 0.2, 0.85); lines[i] = l end
    local a, b = r.pts[i], r.pts[i % n + 1]
    l:SetThickness(db.icons.routeWide/scale)
    l:SetStartPoint("TOPLEFT", lay, a.x*w, -a.y*h); l:SetEndPoint("TOPLEFT", lay, b.x*w, -b.y*h); l:Show()
  end
  for i = math.max(legs, 0) + 1, #lines do lines[i]:Hide() end
  for i = 1, n do
    local d = dots[i]
    if not d then d = lay:CreateTexture(nil, "OVERLAY"); d:SetTexture(ROUND); dots[i] = d end
    local now = r.at == i or r == edit and i == n
    d:SetSize((now and 14 or 8)/scale, (now and 14 or 8)/scale)
    if now then d:SetVertexColor(0.3, 1, 0.3, 1) else d:SetVertexColor(1, 0.82, 0.2, 1) end
    d:ClearAllPoints(); d:SetPoint("CENTER", lay, "TOPLEFT", r.pts[i].x*w, -r.pts[i].y*h); d:Show()
  end
  for i = n + 1, #dots do dots[i]:Hide() end
  -- Each stop can be clicked, but not while you draw.
  local many = r and r ~= edit and n or 0
  for i = 1, many do
    local s = stops[i]
    if not s then
      s = CreateFrame("Button", nil, lay); stops[i] = s
      s:SetFrameLevel(3300); s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      s:SetScript("OnClick", function(self, button)
        GameTooltip:Hide()
        if button == "RightButton" then R.LeaveOut(self.i) else R.GoTo(self.i) end
      end)
      s:SetScript("OnEnter", function(self)
        local now = me.route
        if not now then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Stop "..self.i.." of "..#now.pts)
        GameTooltip:AddLine("Click: go here next", 1, 1, 1)
        GameTooltip:AddLine("Right-click: leave this spot out, next time too", 1, 1, 1)
        GameTooltip:Show()
      end)
      s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    s.i = i
    s:SetSize(16/scale, 16/scale); s:ClearAllPoints(); s:SetPoint("CENTER", lay, "TOPLEFT", r.pts[i].x*w, -r.pts[i].y*h); s:Show()
  end
  for i = many + 1, #stops do stops[i]:Hide() end
end

---------------------------------------------------------------- drawing your own
local pad, bar
local function endEdit()
  edit = nil
  if pad then pad:Hide(); bar:Hide() end
  FF.Nodes.LayoutMap()
end
local function save()
  if not edit then return end
  if #edit.pts < 2 then ui.say("A route needs at least two points. Click the map to add them.") return end
  local list = db.routes[edit.map] or {}
  db.routes[edit.map] = list
  local name = strtrim(bar.name:GetText() or "")
  if name == "" then name = edit.name end
  local new = {name=name, pts=edit.pts}
  list[#list+1] = new
  local e = edit
  endEdit()
  R.Start(e.zone, e.map, name, new.pts)
end
function R.Draw(zone, map)
  local sc = WorldMapFrame.ScrollContainer
  if not pad then
    pad = CreateFrame("Button", "SatchelAndAnvilRoutePad", sc.Child)
    pad:SetAllPoints(sc.Child); pad:SetFrameLevel(3600); pad:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pad:SetScript("OnClick", function(_, button)
      if not edit or WorldMapFrame:GetMapID() ~= edit.map then return end
      if button == "RightButton" then table.remove(edit.pts)
      else
        local x, y = sc:GetNormalizedCursorPosition()
        if #edit.pts >= FF.Share.MOST then ui.say("That's the most points a route can have.")
        elseif x and x >= 0 and x <= 1 and y >= 0 and y <= 1 then edit.pts[#edit.pts+1] = {x=x, y=y} end
      end
      bar.count:SetText(#edit.pts == 1 and "1 point" or #edit.pts.." points")
      FF.Nodes.LayoutMap()
    end)
    bar = CreateFrame("Frame", "SatchelAndAnvilRouteBar", WorldMapFrame, "BackdropTemplate")
    ui.skin(bar, 0.92); bar:SetSize(420, 82); bar:SetFrameLevel(4100); bar:SetPoint("TOP", sc, "TOP", 0, -8); bar:EnableMouse(true)
    local t = ui.text(bar, "GameFontNormal", 300); t:SetPoint("TOPLEFT", 12, -10); t:SetText("Draw your farm route")
    bar.count = ui.text(bar, "GameFontHighlightSmall", 90); bar.count:SetPoint("TOPRIGHT", -12, -12); bar.count:SetJustifyH("RIGHT")
    t = ui.text(bar, "GameFontHighlightSmall", 396); t:SetPoint("TOPLEFT", 12, -28)
    t:SetText("Click the map to add a point. Right-click takes the last one back.")
    bar.name = CreateFrame("EditBox", "SatchelAndAnvilRouteName", bar, "InputBoxTemplate")
    bar.name:SetSize(190, 22); bar.name:SetPoint("BOTTOMLEFT", 18, 10); bar.name:SetAutoFocus(false)
    bar.name:SetScript("OnEscapePressed", bar.name.ClearFocus); bar.name:SetScript("OnEnterPressed", function(b) b:ClearFocus(); save() end)
    local b = FF.Button(bar, "Save and start", 104, 22); b:SetPoint("BOTTOMRIGHT", -76, 10); b:SetScript("OnClick", save); bar.save = b
    b = FF.Button(bar, "Cancel", 60, 22); b:SetPoint("BOTTOMRIGHT", -10, 10); b:SetScript("OnClick", endEdit); bar.cancel = b
  end
  local n = #(db.routes[map] or {}) + 1
  edit = {zone=zone, map=map, name="My route "..n, pts={}}
  bar.name:SetText(edit.name); bar.count:SetText("0 points")
  pad:Show(); bar:Show(); FF.Nodes.LayoutMap()
end

---------------------------------------------------------------- the list to pick from
local menu
local function entry(i)
  local b = menu.rows[i]
  if b then return b end
  b = CreateFrame("Button", nil, menu)
  b:SetSize(212, 18)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0.3, 0.25)
  b.name = ui.text(b, "GameFontHighlightSmall", 180); b.name:SetPoint("LEFT", 6, 0); b.name:SetWordWrap(false)
  b.x = FF.Button(b, "x", 20, 18); b.x:SetPoint("RIGHT", 0, 0)
  b.share = FF.Button(b, "Share", 44, 18); b.share:SetPoint("RIGHT", -22, 0)
  b:SetScript("OnClick", function(self) if self.go then self.go() end end)
  menu.rows[i] = b
  return b
end
function R.Menu(zone, map, parent, stay)
  if not menu then
    menu = CreateFrame("Frame", "SatchelAndAnvilRoutes", parent, "BackdropTemplate")
    ui.skin(menu, 0.92); menu:SetWidth(232); menu:SetFrameLevel(4200); menu:EnableMouse(true); menu:SetClampedToScreen(true)
    menu:SetPoint("TOPLEFT", parent, "TOPRIGHT", 4, 0)
    menu.rows, menu.title = {}, ui.text(menu, "GameFontNormal", 190); menu.title:SetPoint("TOPLEFT", 10, -9)
    local b = FF.Button(menu, "x", 22, 20); b:SetPoint("TOPRIGHT", -6, -5); b:SetScript("OnClick", function() menu:Hide() end)
    menu:Hide()
  end
  if menu:IsShown() and menu.map == map and not stay then menu:Hide() return end
  menu.map = map
  menu.title:SetText("Farm routes")
  local y, n = 32, 0
  local function add(label, go, del, share)
    n = n + 1
    local b = entry(n)
    b.name:SetText(label); b.go = go; b:EnableMouse(go ~= nil)
    b.x:SetShown(del ~= nil); b.x:SetScript("OnClick", del)
    b.share:SetShown(share ~= nil); b.share:SetScript("OnClick", share); b.name:SetWidth(share and 138 or 180)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 10, -y); b:Show(); y = y + 19
  end
  local function begin(name, key)
    return function()
      local pts = R.Plan(zone, map, key)
      if not pts then ui.say("I know too few places for that here.") return end
      menu:Hide(); R.Start(zone, map, name, pts)
    end
  end
  if me.route then add("|cffed6b57Stop: "..me.route.name.."|r", function() menu:Hide(); R.Stop() end)
    local r = me.route
    add("Share this route", function() menu:Hide(); FF.Share.Open(parent, r.map, r.zone, r.name, r.pts) end); y = y + 6 end
  add("|cffffd100Best loop for|r")
  local all, list = FF.Nodes.RouteChoices(zone, map)
  if all then add("Everything I can gather", begin(zone.." route")) end
  for _, c in ipairs(list) do add(c.label, begin(c.name.." route", c.key)) end
  if not all and #list == 0 then add("|cffaaaaaaNothing here for your professions|r") end
  local left = db.routeSkip[map] or {}
  if #left > 0 then
    add("|cffaaaaaa"..(#left == 1 and "Bring back the spot I left out" or "Bring back "..#left.." spots I left out").."|r", function()
      db.routeSkip[map] = nil
      ui.say("All spots count again. Start the route once more to include them."); R.Menu(zone, map, parent, true)
    end)
  end
  y = y + 6; add("|cffffd100My own routes|r")
  local mine = db.routes[map] or {}
  for i, r in ipairs(mine) do
    add(r.name, function() menu:Hide(); R.Start(zone, map, r.name, r.pts) end, function() table.remove(mine, i); R.Menu(zone, map, parent, true) end,
      function() menu:Hide(); FF.Share.Open(parent, map, zone, r.name, r.pts) end)
  end
  add("|cff4dff4d+ Draw a new one|r", function() menu:Hide(); R.Draw(zone, map) end)
  add("|cff4dff4d+ Paste a shared code|r", function() menu:Hide(); FF.Share.Paste(parent) end)
  local given = db.shared and db.shared[map] or {}
  if #given > 0 then
    y = y + 6; add("|cffffd100Shared with me|r")
    for i, r in ipairs(given) do
      add(r.name.."  |cffaaaaaa"..r.from.."|r", function() menu:Hide(); R.Start(zone, map, r.name, r.pts) end, function() table.remove(given, i); R.Menu(zone, map, parent, true) end)
    end
  end
  for i = n + 1, #menu.rows do menu.rows[i]:Hide() end
  menu:SetHeight(y + 10); menu:Show()
end
function R.MapChanged(map)
  if menu and menu.map ~= map then menu:Hide() end
  if pad then local on = edit ~= nil and edit.map == map; pad:SetShown(on); bar:SetShown(on) end
end
function R.Login(shared, saved, mine)
  ui, db, me = shared, saved, mine
  db.routes, db.routeSkip = db.routes or {}, db.routeSkip or {}
  local f, wait = CreateFrame("Frame"), 0
  f:SetScript("OnUpdate", function(_, dt) wait = wait + dt; if wait > 0.3 then wait = 0; tick() end end)
  R.driver = f
  FF.Share.Login(ui, db, me)
end
