-- Stand on a stop: the arrow goes on to the next one and stays there, also on a short route.
local W = WOW
W.login()
local FF, x, y = W.FF, 0, 0
FF.Nodes.Distance = function(t) return math.sqrt(((t.x - x)*1000)^2 + ((t.y - y)*1000)^2) end
local spots = {{x=0.1, y=0.1}, {x=0.2, y=0.1}, {x=0.2, y=0.2}, {x=0.1, y=0.2}, {x=0.05, y=0.15}, {x=0.05, y=0.05}}
local me = FF.Nodes.Me()
for n = 2, 6 do
  local pts = {}
  for i = 1, n do pts[i] = {x=spots[i].x, y=spots[i].y} end
  x, y = pts[1].x, pts[1].y
  FF.Routes.Start("Elwynn Forest", 1429, "Test", pts)
  local log = {}
  for _ = 1, 20 do W.pass(0.4, 0.4); log[#log + 1] = me.route and me.route.at or "-" end
  W.check(n.." stops: "..table.concat(log), table.concat(log):find("^1*2+$") ~= nil)
end
W.clean("routes")
