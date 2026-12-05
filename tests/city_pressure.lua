local A=require "game.attempt"
local C=require "game.config"
local city=require "game.level"
local a=A.new(city,{money=0,damage=0,stone=0})
assert(A.start(a))
local peak,first=0,nil
while a.phase=="battle" and a.battle<120 do
    A.step(a)
    if a.battle_tick==300 then
        assert(a.spawned>=130 and a.spawned<=150 and a.m.collapsed==0)
        print("first ten seconds: "..a.spawned.." arrivals")
    end
    peak=math.max(peak,a.s.n)
    if not first and a.m.collapsed>0 then first=a.battle end
end
print(string.format("city: peak %d, removed %d cells, collapsed %d, first %.1fs",
    peak,a.m.lost,a.m.collapsed,first or -1))
assert(peak>3000 and first and first>15 and a.m.lost>100)
local defended=A.new(city,{money=0,damage=0,stone=0})
local ok,_,bolt=A.place(defended,"bolt",require("tests.playthrough").nearest(defended,"bolt",215,330))
assert(ok)
for _=1,60 do A.step(defended) end
assert(A.start(defended))
local initial
for _=1,330 do
    A.step(defended)
    if bolt.angle then
        if initial and math.abs(bolt.angle-initial)>0.01 then
            print("turret: firing direction changed")
            return
        end
        initial=initial or bolt.angle
    end
end
error("Turret did not change its firing direction")
