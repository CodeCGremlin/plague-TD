local C = require "game.config"
local M = require "game.material"
local S = require "game.swarm"
local A = require "game.attempt"
local B = {}
B.sizes = {1000,5000,10000,20000}
B.names = {"Движение", "Скопление", "Массовая эрозия", "Площадной урон"}
local tags = {"flow","crowd","erosion","splash"}

local function place_agent(b,i)
    local x=170+(i%185)*2.55
    local y=74+(math.floor(i/185)%110)*7.85
    if b.stage==2 or b.stage==3 then x=x+240 end
    return x,y
end

function B.setup(b,stage)
    b.stage,b.elapsed,b.ticks = stage,0,0
    b.started,b.last=socket.gettime(),nil
    b.sim_ms,b.material_ms,b.mesh_ms=0,0,0
    local buildings = stage==2 or stage==3
    local map = {base={1460,512,28}, source={24,298,102,428},
        buildings=buildings and {{"Dam",{900,0,908,1024}}} or
        {{"Block",{760,424,860,600}}}}
    b.a = A.new(map,{damage=0,stone=0,money=0})
    b.a.phase = "bench"
    if stage==2 then b.a.m.resistance=0 end
    for i=1,b.size do S.add(b.a.s,place_agent(b,i)) end
end

function B.new(size, stage, seconds)
    local b={size=size,seconds=seconds or 60,warm=5,frames={},summary={},first_stage=stage or 1}
    B.setup(b,b.first_stage)
    return b
end

function B.step(b)
    local a=b.a
    b.ticks=b.ticks+1
    a.time=b.ticks*C.dt
    S.density(a.s)
    S.move(a.s,a.m,a.level,a.time,C.dt,nil,function(s,i)
        s.x[i],s.y[i]=place_agent(b,s.id[i])
        s.vx[i],s.vy[i]=0,0
        return "retained"
    end)
    M.update(a.m,a.time)
    if b.stage==3 and b.ticks%210==0 then
        local cells={}
        for y=0,C.height-C.cell,C.cell do
            for x=900,908-C.cell,C.cell do
                local k=M.index(x,y)
                if not a.m.owner[k] then cells[#cells+1]=k end
            end
        end
        if #cells>0 then
            for i=a.s.n,1,-1 do
                if a.s.x[i]>898 then
                    a.s.x[i],a.s.y[i]=place_agent(b,a.s.id[i])
                    a.s.vx[i],a.s.vy[i]=0,0
                end
            end
            M.add(a.m,"roof",cells,"Dam",a.time)
        end
    elseif b.stage==4 and b.ticks%5==0 then
        local at=(b.ticks*43)%a.s.n+1
        local x,y=a.s.x[at],a.s.y[at]
        A.splash(a,x,y,C.hp)
        a.effects={{x=x,y=y,r=C.crystal.splash,kind="blast"}}
        while a.s.n<b.size do S.add(a.s,place_agent(b,a.s.n+1)) end
    end
end

function B.frame(b,now,sim,material,mesh)
    if b.done then return end
    local last=b.last
    b.last,b.elapsed=now,now-b.started
    if last and last-b.started>=b.warm then
        b.frames[#b.frames+1]=(now-last)*1000
        b.sim_ms,b.material_ms,b.mesh_ms=b.sim_ms+sim*1000,b.material_ms+material*1000,b.mesh_ms+mesh*1000
    end
    if b.elapsed<b.warm+b.seconds then return end
    local f=b.frames
    table.sort(f)
    local sum=0
    for _,ms in ipairs(f) do sum=sum+ms end
    local line=string.format("BENCH %d %s frames=%d mean=%.2fms p95=%.2fms fps=%.1f sim=%.1fs lost=%d kills=%d cpu=%.2f/%.2f/%.2fms",
        b.size,tags[b.stage],#f,sum/#f,f[math.ceil(#f*0.95)],1000*#f/sum,
        b.a.time,b.a.m.lost,b.a.kills,b.sim_ms/#f,b.material_ms/#f,b.mesh_ms/#f)
    print(line)
    local path=sys.get_config_string("urban.log","")
    if path~="" then
        local file=assert(io.open(path,"ab"))
        file:write(line,"\n")
        file:close()
    end
    b.summary[#b.summary+1]=line
    b.frames={}
    if b.first_stage~=1 or b.stage==#tags then
        b.done=true
    else
        B.setup(b,b.stage+1)
        return true
    end
end

return B
