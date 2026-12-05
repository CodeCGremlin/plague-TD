local C=require "game.config"
local M=require "game.material"
local S=require "game.swarm"
local A=require "game.attempt"
local P=require "game.profile"
local game=require "game.level"
local p={damage=0,stone=0,money=0}
local function step(a,n)
    for _=1,n do A.step(a) end
end
local fixture={base=game.base,source=game.source,buildings={
    {"West",{136,312,184,352}},{"Support",{190,322,234,366}},{"East",{242,322,278,364}}}}
local function new() return A.new(fixture,p) end

local a=new()
local ok,_,t=A.place(a,"bolt",210,342)
assert(ok and a.money==300 and t.ready_at)
assert(not A.preview(a,"bolt",225,357))
a.paused=true
assert(not A.start(a) and not A.place(a,"bolt",245,342) and not A.sell(a,t))
step(a,150)
assert(a.time==0 and t.ready_at)
a.paused=false
step(a,60)
assert(not t.ready_at and A.upgrade(a,t))
assert(A.damage(a,t)==16 and A.sale(t)==90)
assert(A.sell(a,t) and a.money==310 and not A.sell(a,t))
assert(not A.preview(a,"bolt",139,310) and not A.preview(a,"bolt",30,480))

a=new()
local _,_,pending=A.place(a,"bolt",210,342)
local cell=M.index(pending.x,pending.y)
M.erode(a.m,cell,100,a.time)
step(a,2)
assert(a.money==400 and pending.removed and not a.m.owner[cell])
local _,_,built=A.place(a,"bolt",260,342)
step(a,60)
M.erode(a.m,M.index(built.x,built.y),100,a.time)
step(a,2)
assert(a.money==300 and built.removed)

a=new()
local b=A.target(a,210,342)
local initial=b.initial
M.erode(a.m,b.cells[1],100,a.time)
assert(A.place(a,"reinforce",210,342) and not A.place(a,"reinforce",210,342))
step(a,60)
assert(b.reinforced and b.initial==initial and b.left==initial-1)
local _,_,roof_t=A.place(a,"bolt",210,342)
step(a,60)
for i=2,math.ceil(initial/2) do M.erode(a.m,b.cells[i],100,a.time) end
assert(b.state=="rubble" and a.m.collapsed==1)
step(a,1)
assert(roof_t.removed and a.money==200)
step(a,150)
assert(b.left==0 and not a.m.owner[b.cells[#b.cells]])

a=new()
b=A.target(a,210,342)
assert(A.place(a,"reinforce",210,342))
for i=1,math.ceil(b.initial/2) do M.erode(a.m,b.cells[i],100,a.time) end
step(a,2)
assert(a.money==400 and b.state=="rubble" and not b.reinforce_at)

a=new()
assert(A.wall(a,105,460,169,460))
local wall=A.target(a,110,460)
local wall_cell=M.index(110,460)
assert(wall and wall.state=="wall" and wall.applied<1)
M.erode(a.m,wall_cell,5,0)
step(a,60)
assert(wall.applied==1 and not a.m.owner[wall_cell])
assert(not A.preview(a,"bolt",118,460))
assert(A.wall(a,160,460,192,460))
S.add(a.s,195,460)
assert(not A.wall(a,175,460,205,460))
assert(not A.wall(a,130,315,200,315))
assert(not A.wall(a,145,292,145,387))
local collapse_before=a.m.collapsed
for _,k in ipairs(wall.cells) do
    M.erode(a.m,k,100,a.time)
    if wall.state=="rubble" then break end
end
assert(wall.left<=wall.initial/2 and a.m.collapsed==collapse_before+1)

a=new()
assert(A.start(a) and A.place(a,"slow",90,345))
a.paused=true
assert(not A.place(a,"slow",80,345))
step(a,800)
assert(a.time==0 and a.slow and a.queue==0 and a.cooldown==25)
a.paused=false
step(a,150)
assert(not a.slow and a.time<a.cooldown)
step(a,600)
assert(A.place(a,"slow",90,345))

a=new()
assert(A.start(a))
a.wave=#C.waves+1
S.add(a.s,158,180)
S.add(a.s,1430,512)
step(a,1)
assert(a.hp==199 and a.money==400 and a.s.n==1)
S.add(a.s,100,180)
S.add(a.s,105,180)
A.splash(a,100,180,10)
assert(a.kills==2 and a.money==400 and a.s.n==1)
a.wave=#C.waves+1
step(a,1)
assert(a.phase=="battle")
A.hit(a,1,10)
step(a,1)
assert(a.phase=="result" and a.result.win and not A.finish(a,false))

local store=P.open(true)
assert(P.reward(store,a.result) and store.data.points==100)
assert(P.reward(store,a.result) and store.data.points==100)
assert(P.buy(store,"money") and store.data.points==50)
assert(A.new(game,store.data).money==475)

a=new()
assert(A.start(a))
a.wave=#C.waves+1
a.queue=10
a.level={base={1430,512,36},source={210,342,210,342}}
step(a,1)
assert(a.phase=="battle" and a.queue==10 and a.s.n==0)
a.hp=1
S.add(a.s,1430,512)
step(a,1)
assert(a.phase=="result" and not a.result.win and a.result.bonus==0)

local Test=require "tests.playthrough"
local function same_budget(x1,y1,x2,y2)
    local run=A.new(game,p)
    assert(A.place(run,"crystal",Test.nearest(run,"crystal",x1,y1)) and A.place(run,"crystal",Test.nearest(run,"crystal",x2,y2)))
    step(run,60)
    A.start(run)
    while run.phase=="battle" and run.battle<550 do A.step(run) end
    assert(run.phase=="result")
    assert(not run.result.win)
    return run.kills,run.battle
end
local near,near_time=same_budget(207,322,204,447)
local far,far_time=same_budget(1301,399,1399,381)
assert(near>far)
print(string.format("POSITIONS equal spend 360 | west %d in %.2fs | east %d in %.2fs",near,near_time,far,far_time))

local v={store=P.open(true)}
local t=Test.start(v,3)
while not t.done do
    Test.step(t,v)
    Test.after(t,v,1)
    assert(v.a.battle<550)
end
print("ACCEPTANCE OK")
