-- Paths, learned by walking them. Add-ons can't see roads or walls, so the book remembers where you really went,
-- and leads a journey along that. Everything is in yards of the world: n = north, w = west.
local _, FF = ...
local W = {}
FF.Ways = W
local floor, sqrt, abs, max = math.floor, math.sqrt, math.abs, math.max
local CELL, SHIFT, WIDE = 10, 5000, 10000 -- squares of 10 yards
local MOST = 40000 -- squares remembered for a continent
-- A yard away from any path counts as this many: it can be blocked. The further, the likelier a mountain is in between.
local function offPath(far) return 1.6 + 1.6*math.min(1, math.max(0, far - 120)/400) + 1.8*math.min(1, math.max(0, far - 500)/1500) end
-- The eight directions, and the bit of each
local DIR = {{1,0}, {1,1}, {0,1}, {-1,1}, {-1,0}, {-1,-1}, {0,-1}, {1,-1}}
local BIT, NUM = {}, {}
for i, d in ipairs(DIR) do BIT[i] = 2^(i-1); NUM[d[1]*10 + d[2]] = i end
local function has(mask, i) return floor(mask/BIT[i]) % 2 == 1 end
local function keyOf(cn, cw) return (cn + SHIFT)*WIDE + cw + SHIFT end
local function cellOf(n, w) return floor(n/CELL), floor(w/CELL) end
local function mid(key) return (floor(key/WIDE) - SHIFT + 0.5)*CELL, (key % WIDE - SHIFT + 0.5)*CELL end

---------------------------------------------------------------- remembering
-- db.trails[land][square] = the directions you left it in; book = the same, as it came with the add-on
local store, count, book = nil, {}, {}
local function land_(land)
  if not store then return end
  local t = store[land]
  if not t then t = {}; store[land] = t end
  if not count[land] then local n = 0; for _ in pairs(t) do n = n + 1 end count[land] = n end
  return t
end
local function mark(t, land, key, i)
  local m = t[key]
  if not m then
    if land and count[land] >= MOST then return end
    if land then count[land] = count[land] + 1 end
    m = 0
  end
  if not has(m, i) then t[key] = m + BIT[i] end
end
-- From one spot to another close by, square by square. oneWay: you fell, so you can't go back up.
local function line(t, land, n1, w1, n2, w2, oneWay)
  local steps = max(1, math.ceil(sqrt((n2-n1)^2 + (w2-w1)^2)/(CELL*0.4)))
  local cn, cw = cellOf(n1, w1)
  for i = 1, steps do
    local dn, dw = cellOf(n1 + (n2-n1)*i/steps, w1 + (w2-w1)*i/steps)
    if dn ~= cn or dw ~= cw then
      local k = NUM[(dn-cn)*10 + (dw-cw)]
      if k then
        mark(t, land, keyOf(cn, cw), k)
        if not oneWay then mark(t, land, keyOf(dn, dw), (k + 3) % 8 + 1) end
      end
      cn, cw = dn, dw
    end
  end
end
-- FF.trails[zone] = "x,y x,y ...|x,y ..." in percent of its map: the roads that came with the add-on
local read, ends = {}, {}
-- Where two zones meet, the road of one ends close to where the other begins: those belong together.
local function join()
  -- Only where a road really stops: not a junction in the middle of a zone or city
  local n = {}
  for _, e in ipairs(ends) do local k = e.zone..e.at; n[k] = (n[k] or 0) + 1 end
  for _, e in ipairs(ends) do e.loose = n[e.zone..e.at] == 1 end
  local function nearest(e, reach)
    local found, far = nil, reach or 250
    if not e.loose then return end
    for _, o in ipairs(ends) do
      if o.loose and o.zone ~= e.zone and o.land == e.land then
        local d = sqrt((o.n-e.n)^2 + (o.w-e.w)^2)
        if d < far then found, far = o, d end
      end
    end
    return found
  end
  for _, e in ipairs(ends) do
    local o = not e.joined and nearest(e)
    if o and nearest(o) == e then e.joined, o.joined = true, true; line(book[e.land], nil, e.n, e.w, o.n, o.w) end
  end
  -- A third road at the same crossing, like at the furbolgs' tunnel
  for _, e in ipairs(ends) do
    local o = not e.joined and nearest(e, 150)
    if o then e.joined = true; line(book[e.land], nil, e.n, e.w, o.n, o.w) end
  end
end
local function fromBook(land)
  book[land] = book[land] or {}
  local more
  for zone, text in pairs(FF.trails) do
    if not read[zone] then
      local there = FF.Extras.Spot(zone, 0.5, 0.5)
      if there then
        read[zone], more = true, true
        local t = book[there] or {}
        book[there] = t
        for part in text:gmatch("[^|]+") do
          local n1, w1, at
          for x, y in part:gmatch("([%d.]+),([%d.]+)") do
            local _, n, w = FF.Extras.Spot(zone, tonumber(x)/100, tonumber(y)/100)
            if n and n1 then line(t, nil, n1, w1, n, w) elseif n then ends[#ends+1] = {zone=zone, land=there, n=n, w=w, at=x..","..y} end
            n1, w1, at = n, w, x..","..y
          end
          if n1 then ends[#ends+1] = {zone=zone, land=there, n=n1, w=w1, at=at} end
        end
      end
    end
  end
  if more then
    join()
    for _, p in ipairs(FF.passes) do -- where they stop further apart
      local a, n1, w1 = FF.Extras.Spot(p[1], p[2]/100, p[3]/100)
      local b, n2, w2 = FF.Extras.Spot(p[4], p[5]/100, p[6]/100)
      if a and a == b and book[a] then line(book[a], nil, n1, w1, n2, w2) end
    end
  end
  return book[land]
end
local last
local function yes(f)
  local fn = rawget(_G, f)
  if not fn then return false end
  local good, v = pcall(fn, "player")
  return good and v ~= nil and ((issecretvalue and issecretvalue(v)) or v == true)
end
-- A few times a second. Only on your own feet or mount: not in the air, in the water, on a boat, or as a ghost.
function W.Walk()
  local good, speed = pcall(GetUnitSpeed, "player")
  if not good or type(speed) ~= "number" or (issecretvalue and issecretvalue(speed)) or speed <= 0 or yes("UnitOnTaxi") or yes("IsSwimming") or yes("IsFlying") or yes("UnitIsDeadOrGhost") then last = nil return end
  local land, n, w = FF.Extras.Here()
  if not land then last = nil return end
  local now = GetTime()
  if last and last.land == land then
    local d = sqrt((n-last.n)^2 + (w-last.w)^2)
    if d < 3 then return end -- standing about
    -- Further than your legs carry you: a boat, a blink or a portal
    if now - last.t < 2 and d <= speed*(now - last.t)*1.6 + 4 and d < 40 then line(land_(land), land, last.n, last.w, n, w, yes("IsFalling")) end
  end
  last = {land=land, n=n, w=w, t=now}
end
function W.Count() local n = 0; for land in pairs(store or {}) do land_(land); n = n + count[land] end return n end
function W.Forget() if store then wipe(store); wipe(count) end end

---------------------------------------------------------------- finding the way
-- A heap: the square that looks best comes out first
local function push(h, f, k)
  local i = #h + 1
  while i > 1 do
    local p = floor(i/2)
    if h[p][1] <= f then break end
    h[i] = h[p]; i = p
  end
  h[i] = {f, k}
end
local function pop(h)
  local top, x = h[1], table.remove(h)
  local n = #h
  if n > 0 then
    local i = 1
    while true do
      local c = i*2
      if c > n then break end
      if c < n and h[c+1][1] < h[c][1] then c = c + 1 end
      if h[c][1] >= x[1] then break end
      h[i] = h[c]; i = c
    end
    h[i] = x
  end
  return top
end
-- Leaves out the points that are almost on a straight line
local function simple(pts, tolerance)
  local keep = {[1]=true, [#pts]=true}
  local todo = {{1, #pts}}
  while #todo > 0 do
    local r = table.remove(todo)
    local a, b = pts[r[1]], pts[r[2]]
    local dn, dw = b.n - a.n, b.w - a.w
    local long = sqrt(dn*dn + dw*dw)
    local worst, at = tolerance, nil
    for i = r[1] + 1, r[2] - 1 do
      local p = pts[i]
      local d = long > 0 and abs((p.n-a.n)*dw - (p.w-a.w)*dn)/long or sqrt((p.n-a.n)^2 + (p.w-a.w)^2)
      if d > worst then worst, at = d, i end
    end
    if at then keep[at] = true; todo[#todo+1] = {r[1], at}; todo[#todo+1] = {at, r[2]} end
  end
  local out = {}
  for i, p in ipairs(pts) do if keep[i] then out[#out+1] = p end end
  return out
end
local function find(land, a, b, off, pause, city)
  local own, given = land_(land) or {}, fromBook(land)
  local g, from, done, heap = {}, {}, {}, {}
  local function away(n, w) return sqrt((n-b.n)^2 + (w-b.w)^2) end
  -- A short hop to or from the road is no problem, except in a city: there it goes through a wall.
  local function off_(d) return d*(city and off or 1.6 + (off - 1.6)*math.min(1, max(0, d - 100)/200)) end
  local best, last_ = off*away(a.n, a.w), nil -- straight at it
  -- Onto a path from where you stand
  local cn, cw = cellOf(a.n, a.w)
  local R = 40
  for i = -R, R do
    for j = -R, R do
      local k = keyOf(cn + i, cw + j)
      if own[k] or given[k] then
        local n, w = mid(k)
        g[k] = off_(sqrt((n-a.n)^2 + (w-a.w)^2))
        push(heap, g[k] + away(n, w), k)
      end
    end
  end
  local looked = 0
  while heap[1] do
    local x = pop(heap)
    if x[1] >= best then break end
    local k = x[2]
    if not done[k] then
      done[k] = true
      looked = looked + 1
      if looked > 60000 then break end
      if looked % 100 == 0 then pause() end
      local n, w = mid(k)
      local total = g[k] + off_(away(n, w))
      if total < best then best, last_ = total, k end
      local mine, theirs = own[k] or 0, given[k] or 0
      for i = 1, 8 do
        local m = has(mine, i)
        if m or has(theirs, i) then
          local d = DIR[i]
          local to = k + d[1]*WIDE + d[2]
          local c = g[k] + (d[1] ~= 0 and d[2] ~= 0 and 14.142 or 10)*(m and 1 or 1.05)
          if not done[to] and (not g[to] or c < g[to]) then
            g[to], from[to] = c, k
            local tn, tw = mid(to)
            push(heap, c + away(tn, tw), to)
          end
        end
      end
    end
  end
  if not last_ then return end
  local pts = {{n=b.n, w=b.w}}
  local k = last_
  while k do local n, w = mid(k); table.insert(pts, {n=n, w=w}); k = from[k] end
  pts[#pts+1] = {n=a.n, w=a.w}
  local turned = {}
  for i = #pts, 1, -1 do turned[#turned+1] = pts[i] end
  return simple(turned, 7)
end

---------------------------------------------------------------- one question after the other, in small bites
local jobs, worker, thread, job = {}, nil, nil, nil
local clock = debugprofilestop or function() return GetTime()*1000 end
local function work()
  local since = clock()
  repeat
    if not thread then
      job = table.remove(jobs, 1)
      if not job then worker:Hide() return end
      local j = job
      thread = coroutine.create(function() return "done", find(j.land, j.a, j.b, j.off, coroutine.yield, j.city) end)
    end
    local good, what, pts = coroutine.resume(thread)
    if not good or what == "done" then
      local j = job
      thread, job = nil, nil
      if not j.dropped then j.done(good and pts or nil) end
    end
  until clock() - since > 3
end
-- a, b = {n=, w=}. done gets the points of the way, or nothing when straight on is as good a guess as any.
-- city: between walls straight on is hardly ever right, so a known path may be a lot longer.
function W.Ask(land, a, b, done, city, first)
  local j = {land=land, a={n=a.n, w=a.w}, b={n=b.n, w=b.w}, city=city, off=city and 3 or offPath(sqrt((a.n-b.n)^2 + (a.w-b.w)^2)), done=done}
  if first then table.insert(jobs, 1, j) else jobs[#jobs+1] = j end
  if not worker then worker = CreateFrame("Frame"); worker:SetScript("OnUpdate", work); W.worker = worker end
  worker:Show()
end
function W.Clear()
  wipe(jobs)
  if job then job.dropped = true end
end
function W.Knows() return false end -- farm routes go from spot to spot, off the paths
function W.Speed() end
function W.Login(saved)
  saved.trails = saved.trails or {}
  store = saved.trails; wipe(count)
  local f = CreateFrame("Frame")
  local wait = 0
  f:SetScript("OnUpdate", function(_, dt)
    wait = wait + dt
    if wait < 0.4 then return end
    wait = 0
    if saved.icons and saved.icons.trails ~= false then pcall(W.Walk) end
  end)
end
