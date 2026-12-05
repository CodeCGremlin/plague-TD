local C = require "game.config"
local M = require "game.material"
local S = {}
local floor, sqrt, min, max, abs = math.floor, math.sqrt, math.min, math.max, math.abs
local F, R = C.field, C.radius
local W = C.width / F
local P = W + 2
local function bucket(x, y)
    return floor(y / F) * P + floor(x / F) + P + 2
end

function S.new()
    return {x = {}, y = {}, vx = {}, vy = {}, hp = {}, id = {}, n = 0,
        serial = 0, count = {}, sx = {}, sy = {}, touched = {}, mean_vx = {}, mean_vy = {}}
end

function S.add(s, x, y)
    local i = s.n + 1
    s.n, s.serial = i, s.serial + 1
    s.x[i], s.y[i], s.vx[i], s.vy[i], s.hp[i], s.id[i] = x, y, 0, 0, C.hp, s.serial
    return i
end

function S.remove(s, i)
    local n = s.n
    s.x[i], s.y[i], s.vx[i], s.vy[i], s.hp[i], s.id[i] =
        s.x[n], s.y[n], s.vx[n], s.vy[n], s.hp[n], s.id[n]
    s.n = n - 1
end

function S.density(s)
    local count, sx, sy, touched = s.count, s.sx, s.sy, s.touched
    local mx,my=s.mean_vx,s.mean_vy
    for i = 1, #touched do
        count[touched[i]], touched[i] = nil, nil
    end
    for i = 1, s.n do
        local x, y = s.x[i], s.y[i]
        local k = bucket(x, y)
        local n = count[k]
        if n then
            mx[k],my[k]=mx[k]+s.vx[i],my[k]+s.vy[i]
            count[k], sx[k], sy[k] = n + 1, sx[k] + x, sy[k] + y
        else
            mx[k],my[k]=s.vx[i],s.vy[i]
            count[k], sx[k], sy[k] = 1, x, y
            touched[#touched + 1] = k
        end
    end
end

function S.spawn(s, m, rect, random)
    local owner = m.owner
    for attempt = 1, 12 do
        -- Several dozen consecutive arrivals share a moving mouth of the rift.
        local band = math.sin(math.floor(s.serial/48)*0.83)*0.32+0.5
        local cy = floor(rect[2]+(rect[4]-rect[2])*band)
        local x = random(rect[1],rect[3])
        local y = random(max(rect[2],cy-7),min(rect[4],cy+7))
        if attempt > 4 then y = random(rect[2],rect[4]) end
        local k = bucket(x, y)
        if (s.count[k] or 0) < C.spawn_density and
            not (owner[M.index(x-R,y-R)] or owner[M.index(x+R,y-R)] or
                 owner[M.index(x-R,y+R)] or owner[M.index(x+R,y+R)]) then
            S.add(s, x, y)
            if s.count[k] then
                s.count[k], s.sx[k], s.sy[k] = s.count[k] + 1, s.sx[k] + x, s.sy[k] + y
            else
                s.count[k], s.sx[k], s.sy[k] = 1, x, y
                s.mean_vx[k],s.mean_vy[k]=0,0
                s.touched[#s.touched + 1] = k
            end
            return true
        end
    end
    return false
end

local function blend(a,k,wx,wy)
    local low=(a[k] or 0)*(1-wx)+(a[k+1] or 0)*wx
    local high=(a[k+P] or 0)*(1-wx)+(a[k+P+1] or 0)*wx
    return low*(1-wy)+high*wy
end

function S.move(s, m, level, time, dt, slow, arrival)
    local bx, by, br = unpack(level.base)
    local count, sx, sy, owner = s.count, s.sx, s.sy, m.owner
    local x, y, vx, vy = s.x, s.y, s.vx, s.vy
    local max_speed = (C.cell-0.01)/dt
    local i = 1
    while i <= s.n do
        local px, py = x[i], y[i]
        local k = bucket(px, py)
        local gx,gy=px/F-0.5,py/F-0.5
        local left,low=floor(gx),floor(gy)
        local corner=low*P+left+P+2
        local wx,wy=gx-left,gy-low
        -- A constant attraction and nearby bodies are the only steering inputs.
        local fx,fy=bx-px,by-py
        local distance=max(1,sqrt(fx*fx+fy*fy))
        fx,fy=fx/distance,fy/distance
        local speed = C.speed * (0.88 + (s.id[i] % 19) * 0.013)
        if slow then
            local dx, dy = px - slow.x, py - slow.y
            if dx * dx + dy * dy <= C.slow.radius ^ 2 then speed = speed * C.slow.factor end
        end
        local n = count[k] or 0
        local push_x, push_y = 0, 0
        if n > 1 then
            local dx, dy = px - sx[k] / n, py - sy[k] / n
            local push = min(2.8, (n - 1) * 0.28) * C.pressure
            local distance = sqrt(dx * dx + dy * dy)
            if distance < 0.01 then
                dx, dy, distance = s.id[i] % 3 - 1, s.id[i] % 5 - 2, 2
            end
            push_x, push_y = dx / distance * push, dy / distance * push
        end
        -- The pressure gradient crosses cell boundaries. Crowded streams
        -- expand into empty space, while local viscosity carries momentum.
        local dx=blend(count,corner-1,wx,wy)-blend(count,corner+1,wx,wy)
        local dy=blend(count,corner-P,wx,wy)-blend(count,corner+P,wx,wy)
        local limit=math.max(1,sqrt(dx*dx+dy*dy)/9)
        local viscosity=math.min(0.36,n*0.055)
        local advect_x=(s.mean_vx[k] or 0)/max(1,n)
        local advect_y=(s.mean_vy[k] or 0)/max(1,n)
        local ux=vx[i]+((1-viscosity)*fx*speed+viscosity*advect_x+
            push_x*0.27+dx/limit*6-vx[i])*C.acceleration*dt
        local uy=vy[i]+((1-viscosity)*fy*speed+viscosity*advect_y+
            push_y*0.27+dy/limit*6-vy[i])*C.acceleration*dt
        if abs(ux) > max_speed then ux = ux < 0 and -max_speed or max_speed end
        if abs(uy) > max_speed then uy = uy < 0 and -max_speed or max_speed end
        -- Sweep the four sides as the body slides along masonry. Nearby agents
        -- abrade the same edge, even when navigation has a clear lane ahead.
        local reach=C.scrape_radius
        local damage = C.erosion * dt * (1 + min(4, n * 0.22))
        local side=(s.id[i]+floor(time/dt+0.5))%4
        local ex=side==0 and reach or side==1 and -reach or 0
        local ey=side==2 and reach or side==3 and -reach or 0
        local edge=M.index(px+ex,py+ey)
        if owner[edge] and owner[edge].state=="roof" then
            local tangent=ex==0 and abs(ux) or abs(uy)
            M.erode(m,edge,damage*(1+tangent/C.speed),time)
        end
        local nx = max(R, min(C.width - R - 0.01, px + ux * dt))
        local front = nx + (ux >= 0 and R or -R)
        local hit = M.index(front, py)
        if not owner[hit] then hit = M.index(front, py + R * 0.65) end
        if not owner[hit] then hit = M.index(front, py - R * 0.65) end
        if owner[hit] then
            M.erode(m, hit, damage * (1 + abs(uy) / C.speed), time)
            local side=abs(uy)>1 and uy or (py%F-F/2)
            uy=uy+(side>=0 and 1 or -1)*abs(ux)*0.48
            uy=max(-max_speed,min(max_speed,uy))
            nx, ux = px, -ux*C.restitution
        end
        local ny = max(R, min(C.height - R - 0.01, py + uy * dt))
        front = ny + (uy >= 0 and R or -R)
        hit = M.index(nx, front)
        if not owner[hit] then hit = M.index(nx + R * 0.65, front) end
        if not owner[hit] then hit = M.index(nx - R * 0.65, front) end
        if owner[hit] then
            M.erode(m, hit, damage * (1 + abs(ux) / C.speed), time)
            local side=abs(ux)>1 and ux or (px%F-F/2)
            ux=max(-max_speed,min(max_speed,ux+(side>=0 and 1 or -1)*abs(uy)*0.48))
            ny, uy = py, -uy*C.restitution
        end
        x[i], y[i], vx[i], vy[i] = nx, ny, ux, uy
        if (bx - nx)^2 + (by - ny)^2 <= br^2 then
            local outcome = arrival(s, i)
            if outcome=="stop" then return end
            if outcome=="retained" then i=i+1 end
        else
            i = i + 1
        end
    end
end

return S
