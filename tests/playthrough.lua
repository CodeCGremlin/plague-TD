local C=require "game.config"
local A=require "game.attempt"
local P=require "game.profile"
local level=require "game.level"
local Test={}

function Test.log(line)
    print(line)
    if not sys then return end
    local path=sys.get_config_string("urban.log","")
    if path~="" then
        local f=assert(io.open(path,"ab"))
        f:write(line,"\n")
        f:close()
    end
end

local positions={}
for _,building in ipairs(level.buildings) do
    local pose=building.pose
    positions[#positions+1]={math.floor(pose[1]*2),math.floor(pose[2]*2)}
end
function Test.nearest(a,kind,x,y)
    local best,choice=math.huge,nil
    for _,p in ipairs(positions) do
        local d=(x-p[1])^2+(y-p[2])^2
        if d<best and A.preview(a,kind,p[1],p[2]) then best,choice=d,p end
    end
    assert(choice,"No intact platform")
    return choice[1],choice[2]
end

local total_wave=0
local start_time=0
local start_rate=C.opening_rate
for _,wave in ipairs(C.waves) do
    total_wave=total_wave+(wave[1]-start_time)*(start_rate+wave[2])/2
    start_rate=wave[2]
    start_time=wave[1]
end
local function defend(a)
    if a.money>=C.crystal.price then
        local best,bx,by=-math.huge
        for _,p in ipairs(positions) do
            local x,y=p[1],p[2]
            if A.preview(a,"crystal",x,y) then
                local value=x*0.002
                for i=1,a.s.n,math.max(1,math.floor(a.s.n/128)) do
                    local d=(x-a.s.x[i])^2+(y-a.s.y[i])^2
                    if d<C.crystal.range^2 then value=value+1.1-d/C.crystal.range^2 end
                end
                for _,t in ipairs(a.turrets) do
                    local d=(x-t.x)^2+(y-t.y)^2
                    if d<95^2 then value=value-15*(1-d/95^2) end
                end
                if value>best then best,bx,by=value,x,y end
            end
        end
        if bx and best>0 then A.place(a,"crystal",bx,by) end
    end
    if a.s.n>100 and a.time>=a.cooldown then
        local s=a.s
        local i=1+math.floor(a.time*37)%s.n
        A.place(a,"slow",s.x[i],s.y[i])
    end
end

function Test.start(v,count,single)
    local t={number=1, count=count or 3, wait=0, single=single}
    v.a=A.new(level,v.store.data)
    return t
end

function Test.step(t,v)
    local a=v.a
    if a.phase=="result" or t.done then return end
    if a.phase=="prep" then
        if t.number>1 or t.single then
            if a.tick==0 then
                assert(A.place(a,"crystal",Test.nearest(a,"crystal",207,322)))
                assert(A.place(a,"crystal",Test.nearest(a,"crystal",204,447)))
            end
        elseif a.tick==0 then
            assert(A.place(a,"crystal",Test.nearest(a,"crystal",1301,399)))
            assert(A.place(a,"crystal",Test.nearest(a,"crystal",1399,381)))
        end
        if a.tick==60 then A.start(a) end
    elseif a.battle_tick%15==0 and (t.number>1 or t.single) then
        defend(a)
    end
    A.step(a)
end

function Test.after(t,v,dt)
    if t.done or not v.a.result then return end
    local a,r=v.a,v.a.result
    if not r.saved then
        assert(P.reward(v.store,r))
        local first=v.store.data.points
        assert(P.reward(v.store,r) and v.store.data.points==first)
        Test.log(string.format("PLAY %d win=%s time=%.2f kills=%d hp=%d spawned=%d lost=%d reward=%d bonus=%d points=%d",
            t.number,tostring(r.win),r.time,r.kills,a.hp,a.spawned,a.m.lost,r.earned,r.bonus,first))
        assert((a.hp==0 and not r.win) or (r.win and a.s.n==0 and a.queue==0 and a.spawned==total_wave))
        if t.number<t.count and first>=C.meta.price*(v.store.data.money+1) then
            assert(P.buy(v.store,"money"))
        end
    end
    t.wait=t.wait+dt
    if t.wait<0.5 then return end
    t.wait=0
    if t.number>=t.count then
        t.done=true
        local p=v.store.data
        Test.log(string.format("PROFILE generation=%d points=%d damage=%d stone=%d money=%d",
            p.generation,p.points,p.damage,p.stone,p.money))
    else
        t.number=t.number+1
        v.a=A.new(level,v.store.data)
        assert(v.a.m.lost==0 and #v.a.turrets==0 and v.a.hp==C.base_hp)
        assert(v.a.money==C.money+v.store.data.money*C.meta.money)
    end
end

function Test.verify_restart(v)
    local c=sys.get_config_int
    local p=v.store.data
    assert(not v.store.corrupt and v.store.slot)
    assert(p.generation==c("urban.expected_generation",p.generation))
    assert(p.points==c("urban.expected_points",p.points))
    assert(p.money==c("urban.expected_money",p.money))
    assert(v.a.money==C.money+p.money*C.meta.money and v.a.m.lost==0 and #v.a.turrets==0)
    Test.log("RESTART persisted profile and restored original map")

    local isolated=P.open(false,"urban-flow-td-corrupt-test")
    if isolated.corrupt then assert(P.recover(isolated,false)) end
    assert(P.reward(isolated,{earned=1,bonus=0}))
    assert(P.reward(isolated,{earned=1,bonus=0}))
    local damaged=isolated.paths[isolated.slot]
    local file=assert(io.open(damaged,"wb"))
    local marker="corrupt-profile-fixture"
    assert(file:write(marker))
    assert(file:close())
    local recovered=P.open(false,"urban-flow-td-corrupt-test")
    assert(recovered.corrupt[isolated.slot]==marker and recovered.slot~=isolated.slot)
    assert(recovered.data.points==isolated.data.points-1)
    assert(P.recover(recovered,false))
    assert(not recovered.corrupt and P.open(false,"urban-flow-td-corrupt-test").data.points==recovered.data.points)
    Test.log("RECOVERY flagged corrupted slot, archived bytes and loaded latest readable copy")
end

-- Reproducible real-time visual check, started with --config=urban.playtest=4.
function Test.impact_step(v)
    local a=v.a
    if a.tick==0 then
        v.zoom,v.x,v.y=2.0,235,385
        v.clamp_camera()
    elseif a.tick==30 then
        assert(A.place(a,"reinforce",208,318))
    elseif a.tick==96 then
        assert(A.start(a))
    elseif a.tick==126 then
        assert(A.wall(a,210,342,210,418))
    end
end

return Test
