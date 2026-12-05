local C = require "game.config"
local M = require "game.material"
local S = require "game.swarm"

local level = require "game.level"
local city = M.new(level,0)
local seed = M.index(level.base[1],level.base[2])
local seen,queue,head = {[seed]=true},{seed},1
local offsets = {1,-1,M.stride,-M.stride}
while head<=#queue do
    local k=queue[head]
    head=head+1
    for _,offset in ipairs(offsets) do
        local next_k=k+offset
        if not seen[next_k] and not city.owner[next_k] then
            local x,y=M.coords(next_k)
            if x>=0 and x<M.w and y>=0 and y<M.h then
                seen[next_k]=true
                queue[#queue+1]=next_k
            end
        end
    end
end
local occupied=0
for _ in pairs(city.owner) do occupied=occupied+1 end
assert(#queue+occupied==M.w*M.h)
assert(occupied > 0.42*M.w*M.h and seen[M.index(48,378)])
print(string.format("CITY %d free cells connected to the shelter",#queue))

-- A compressed drop must spread across streamlines on open ground.
local drop=S.new()
local plain={base={1410,512,24},buildings={}}
local mat=M.new(plain,0)
for i=0,799 do S.add(drop,260+i%20,503+math.floor(i/20)%18) end
for tick=1,75 do
    S.density(drop)
    S.move(drop,mat,plain,tick*C.dt,C.dt,nil,error)
end
local ys={}
for i=1,drop.n do ys[i]=drop.y[i] end
table.sort(ys)
local spread=ys[760]-ys[40]
assert(spread>38)
print(string.format("DROP middle 90%% spread from 16 to %.1f units in 2.5s",spread))

-- Pair identical currents; insert a barrier into just one after motion starts.
-- A full-width seal must be indistinguishable upstream until local contact.
for _,span in ipairs({32,C.height/2}) do
    local open,closed=S.new(),S.new()
    local ground,dam=M.new(plain,0),M.new(plain,0)
    for _,s in ipairs({open,closed}) do
        S.add(s,300,512)
        S.add(s,180,512)
    end
    local bounced=false
    for tick=1,90 do
        if tick==10 then
            local cells={}
            for y=512-span,512+span-C.cell,C.cell do
                for x=341,347,C.cell do cells[#cells+1]=M.index(x,y) end
            end
            M.add(dam,"wall",cells,"Test wall",0)
            M.update(dam,C.build_time)
        end
        S.density(open)
        S.density(closed)
        S.move(open,ground,plain,tick*C.dt,C.dt,nil,error)
        S.move(closed,dam,plain,tick*C.dt,C.dt,nil,error)
        assert(closed.x[2]==open.x[2] and closed.y[2]==open.y[2])
        if not bounced then
            if closed.vx[1]<0 then
                assert(closed.x[1]>=336 and closed.x[1]<340)
                bounced=true
            else
                assert(closed.x[1]==open.x[1] and closed.y[1]==open.y[1])
            end
        end
    end
    assert(bounced)
end
print("WALL partial and full seal: no advance steering, contact rebound, unchanged rear trajectory")

for _, size in ipairs({1000, 5000}) do
    local map = {base = {1410, 512, 24},
        buildings = {{"block", {410, 380, 500, 644}}, {"dam", {730, 0, 738, 1024}}}}
    local mat, swarm = M.new(map, 0), S.new()
    local top, bottom, crossings = false, false, 0
    for i = 1, size do
        S.add(swarm, 260 - math.floor((i - 1) / 125) * 3, 265 + (i % 125) * 4)
    end
    local start = os.clock()
    local first_breach, arrivals
    arrivals = 0
    for tick = 1, 780 do
        S.density(swarm)
        S.move(swarm, mat, map, tick * C.dt, C.dt, nil, function(s, i)
            arrivals = arrivals + 1
            S.remove(s, i)
        end)
        M.update(mat, tick * C.dt)
        crossings = arrivals
        for i = 1, swarm.n do
            local x, y = swarm.x[i], swarm.y[i]
            if x > 500 and x < 730 then
                top, bottom = top or y > 644, bottom or y < 380
            end
            if x > 742 then crossings = crossings + 1 end
        end
        if crossings > 0 and not first_breach then first_breach = tick * C.dt end
    end
    assert(top and bottom and first_breach and mat.lost > 0)
    print(string.format("%d agents | CPU %.2fs / 26s sim | lost %d | first crossing %.2fs | crossed %d",
        size, os.clock() - start, mat.lost, first_breach, crossings))
end
