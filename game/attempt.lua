local C = require "game.config"
local M = require "game.material"
local S = require "game.swarm"
local A = {}
local floor, ceil, min, max, sqrt, abs = math.floor, math.ceil, math.min, math.max, math.sqrt, math.abs

function A.new(level, profile)
    return {level = level, m = M.new(level, profile.stone), s = S.new(),
        profile = profile, phase = "prep", paused = false, tick = 0, time = 0,
        battle_tick = 0, battle = 0, wave = 1, queue = 0, emit = 0, spawned = 0,
        hp = C.base_hp, money = C.money + profile.money * C.meta.money, kills = 0,
        turrets = {}, shots = {}, effects = {}, cooldown = 0, rng = 41}
end

local function random(a, lo, hi)
    a.rng = (a.rng * 48271) % 2147483647
    return lo + a.rng % (hi - lo + 1)
end

function A.can_change(a)
    return not a.paused and (a.phase == "prep" or a.phase == "battle")
end

function A.target(a, x, y)
    if x<0 or x>=C.width or y<0 or y>=C.height then return nil end
    for _, t in ipairs(a.turrets) do
        if (t.x - x)^2 + (t.y - y)^2 <= (C.footprint + 3)^2 then return t end
    end
    return a.m.owner[M.index(x, y)]
end

function A.damage(a, t)
    return C[t.kind].damage[t.rank] * (1 + C.meta.damage * a.profile.damage)
end

function A.sale(t)
    return floor(t.spent * 0.5)
end

local function roof(a, x, y)
    local b = a.m.owner[M.index(x, y)]
    return b and b.state == "roof" and b
end

function A.preview(a, kind, x, y)
    if not A.can_change(a) then return false, "Изменения недоступны" end
    if x < 0 or x >= C.width or y < 0 or y >= C.height then return false, "За границей города" end
    if kind == "slow" then
        if a.phase ~= "battle" then return false, "Только в бою" end
        if a.time < a.cooldown then return false, "Заклинание на перезарядке" end
        return true
    end
    local cost = kind == "reinforce" and C.reinforce_price or C[kind].price
    if a.money < cost then return false, "Не хватает монет", cost end
    local b = roof(a, x, y)
    if not b then return false, "Нужна сохранившаяся крыша", cost end
    if kind == "reinforce" then
        if b.reinforced or b.reinforce_at then return false, "Укрепление уже заказано", cost end
        return true, nil, cost, b
    end
    for _, t in ipairs(a.turrets) do
        if abs(t.x-x) < C.footprint*2 and abs(t.y-y) < C.footprint*2 then
            return false, "Площадка занята", cost
        end
    end
    local r = C.footprint
    for iy = floor((y-r)/C.cell), floor((y+r)/C.cell) do
        for ix = floor((x-r)/C.cell), floor((x+r)/C.cell) do
            if a.m.owner[M.index(ix*C.cell, iy*C.cell)] ~= b then
                return false, "Основание выходит за край крыши", cost
            end
        end
    end
    return true, nil, cost, b
end

function A.place(a, kind, x, y)
    local ok, reason, cost, b = A.preview(a, kind, x, y)
    if not ok then return false, reason end
    if kind == "slow" then
        a.slow, a.cooldown = {x = x, y = y, until_time = a.time + C.slow.duration},
            a.time + C.slow.cooldown
        return true
    end
    a.money = a.money - cost
    if kind == "reinforce" then
        b.reinforce_at = a.time + C.build_time
        M.refresh_roof(a.m,b)
    else
        local t = {kind = kind, rank = 1, spent = cost, x = x, y = y, building = b,
            ready_at = a.time + C.build_time, next_fire = 0}
        a.turrets[#a.turrets + 1] = t
        return true, nil, t
    end
    return true
end

function A.wall_preview(a, x1, y1, x2, y2)
    if not A.can_change(a) then return false, "Изменения недоступны" end
    local dx, dy = x2 - x1, y2 - y1
    local length = sqrt(dx * dx + dy * dy)
    if length < C.cell then return false, "Протяните отрезок" end
    local radius = C.wall_width / 2
    local bx, by, br = unpack(a.level.base)
    local src, owner = a.level.source, a.m.owner
    local sections, cells, reason = {}, {}, nil
    local count, duplicate = 0, 0
    local y0, ymax = floor((min(y1,y2)-radius)/C.cell), floor((max(y1,y2)+radius)/C.cell)
    local x0, xmax = floor((min(x1,x2)-radius)/C.cell), floor((max(x1,x2)+radius)/C.cell)
    for iy = y0, ymax do
        for ix = x0, xmax do
            local x, y = (ix+0.5)*C.cell, (iy+0.5)*C.cell
            local t = max(0, min(1, ((x-x1)*dx + (y-y1)*dy) / length^2))
            if (x-x1-t*dx)^2 + (y-y1-t*dy)^2 < radius^2 then
                local k = M.index(x, y)
                local b = owner[k]
                if ix < 0 or iy < 0 or ix >= M.w or iy >= M.h or
                    (x-bx)^2 + (y-by)^2 <= (br+C.cell)^2 or
                    (x >= src[1]-C.cell and x <= src[3]+C.cell and
                     y >= src[2]-C.cell and y <= src[4]+C.cell) or
                    (b and b.state ~= "wall") then
                    reason = "Стена пересекает препятствие или защищённую зону"
                elseif b then
                    duplicate = duplicate + 1
                else
                    local east,west,north,south = owner[k+1],owner[k-1],owner[k+M.stride],owner[k-M.stride]
                    if (east and east.state=="roof") or (west and west.state=="roof") or
                       (north and north.state=="roof") or (south and south.state=="roof") then
                        reason = "Оставьте зазор между стеной и зданием"
                    end
                    local i = min(ceil(length/C.wall_section), floor(t*length/C.wall_section)+1)
                    sections[i] = sections[i] or {}
                    sections[i][#sections[i] + 1], cells[k] = k, true
                    count = count + 1
                end
            end
        end
    end
    local cost = ceil(length / C.wall_price_unit * count / max(1, count + duplicate))
    if reason then return false, reason, cost end
    if count == 0 then return false, "Здесь уже есть стена", cost end
    for i = 1, a.s.n do
        local x, y = a.s.x[i], a.s.y[i]
        local r = C.radius
        if x >= min(x1,x2)-radius-r and x <= max(x1,x2)+radius+r and
           y >= min(y1,y2)-radius-r and y <= max(y1,y2)+radius+r then
            for cy = floor((y-r)/C.cell), floor((y+r)/C.cell) do
                for cx = floor((x-r)/C.cell), floor((x+r)/C.cell) do
                    if cells[M.index(cx*C.cell,cy*C.cell)] then
                        return false, "На линии стены есть паразиты", cost
                    end
                end
            end
        end
    end
    if a.money < cost then return false, "Не хватает монет", cost end
    return true, nil, cost, sections
end

function A.wall(a, x1, y1, x2, y2)
    local ok, reason, cost, sections = A.wall_preview(a, x1, y1, x2, y2)
    if not ok then return false, reason end
    a.money = a.money - cost
    for i = 1, ceil(sqrt((x2-x1)^2+(y2-y1)^2)/C.wall_section) do
        if sections[i] then M.add(a.m, "wall", sections[i], "Стена", a.time) end
    end
    return true
end

function A.upgrade(a, t)
    if not A.can_change(a) or not t or t.removed or t.ready_at then return false, "Улучшение недоступно" end
    local cost = C[t.kind].upgrade[t.rank]
    if not cost then return false, "Максимальный уровень" end
    if a.money < cost then return false, "Не хватает монет" end
    a.money, t.spent, t.rank = a.money - cost, t.spent + cost, t.rank + 1
    return true
end

function A.sell(a, t)
    if not A.can_change(a) or not t or t.removed or t.ready_at then return false, "Продажа недоступна" end
    for i, other in ipairs(a.turrets) do
        if t == other then
            table.remove(a.turrets, i)
            a.money, t.removed = a.money + A.sale(t), true
            return true
        end
    end
    return false, "Орудие уже снято"
end

function A.hit(a, i, damage)
    local s = a.s
    s.hp[i] = s.hp[i] - damage
    if s.hp[i] <= 0 then
        a.kills = a.kills + 1
        if a.kills % C.kills_per_coin == 0 then a.money = a.money + 1 end
        S.remove(s, i)
        return true
    end
    return false
end

function A.splash(a, x, y, damage)
    local targets = {}
    for i = a.s.n, 1, -1 do
        if (x-a.s.x[i])^2 + (y-a.s.y[i])^2 <= C.crystal.splash^2 then
            targets[#targets+1] = i
        end
    end
    if #targets == 0 then return end
    local share = damage * min(1, C.crystal.full_damage_targets / #targets)
    for _, i in ipairs(targets) do A.hit(a, i, share) end
end

function A.maintain(a, complete)
    a.money = a.money + M.update(a.m, a.time)
    for i = #a.turrets, 1, -1 do
        local t = a.turrets[i]
        if roof(a, t.x, t.y) ~= t.building then
            if t.ready_at then a.money = a.money + t.spent end
            t.removed = true
            table.remove(a.turrets, i)
            a.effects[#a.effects + 1] = {x=t.x,y=t.y,r=24,end_at=a.time+0.55,kind="loss"}
        elseif complete and t.ready_at and a.time + 1e-9 >= t.ready_at then
            t.ready_at = nil
        end
    end
end

local function fire(a, dt)
    local s, time = a.s, a.time
    for i = #a.shots, 1, -1 do
        local p = a.shots[i]
        local dx, dy = p.tx-p.x, p.ty-p.y
        local distance = sqrt(dx*dx+dy*dy)
        local step = dt*C.crystal.speed
        if distance <= step then
            A.splash(a, p.tx, p.ty, p.damage)
            a.effects[#a.effects+1] = {x=p.tx,y=p.ty,r=C.crystal.splash,end_at=time+0.25,kind="blast"}
            table.remove(a.shots, i)
        else
            p.x, p.y = p.x+dx/distance*step, p.y+dy/distance*step
        end
    end
    for _, t in ipairs(a.turrets) do
        if not t.ready_at and time >= t.next_fire then
            local spec, best, target = C[t.kind], C[t.kind].range^2, nil
            for i = 1, s.n do
                local d = (t.x-s.x[i])^2+(t.y-s.y[i])^2
                if d <= best then best, target = d, i end
            end
            if target then
                local tx, ty, damage = s.x[target], s.y[target], A.damage(a,t)
                t.angle = math.atan2(ty-t.y,tx-t.x)-math.pi/2
                t.flash_until = time+0.11
                t.next_fire = max(time-dt, t.next_fire) + spec.period
                if t.kind == "bolt" then
                    A.hit(a,target,damage)
                    a.effects[#a.effects+1] = {x=t.x,y=t.y,tx=tx,ty=ty,end_at=time+0.1,kind="bolt"}
                else
                    a.shots[#a.shots+1] = {x=t.x,y=t.y,tx=tx,ty=ty,damage=damage}
                end
            end
        end
    end
end

function A.start(a)
    if A.can_change(a) and a.phase == "prep" then
        a.phase, a.cooldown = "battle", a.time
        return true
    end
    return false
end

function A.finish(a, victory)
    if a.phase ~= "battle" then return false end
    a.phase = "result"
    a.result = {win=victory, time=a.battle, kills=a.kills,
        earned=floor(a.kills/C.meta.per_kills), bonus=victory and C.meta.victory or 0}
    return true
end

function A.step(a)
    if not A.can_change(a) then return end
    local dt = C.dt
    a.tick = a.tick + 1
    a.time = a.tick * dt
    for i = #a.effects, 1, -1 do
        if a.time >= a.effects[i].end_at then table.remove(a.effects, i) end
    end
    if a.phase == "prep" then
        A.maintain(a, true)
        return
    end
    a.battle_tick = a.battle_tick + 1
    a.battle = a.battle_tick * dt
    local wave = C.waves[a.wave]
    if wave then
        local previous=C.waves[a.wave-1]
        local start=previous and previous[1] or 0
        local rate=previous and previous[2] or C.opening_rate
        local duration=wave[1]-start
        local u=min(1,(a.battle-start)/duration)
        -- Integral of a smoothstep rate ramp. Counts stay exact across stages.
        local due=floor(duration*(rate*u+(wave[2]-rate)*u^3*(1-u/2))+1e-8)
        a.queue,a.emit=a.queue+due-a.emit,due
        if a.battle>=wave[1] then a.wave,a.emit=a.wave+1,0 end
    end
    if a.slow and a.time >= a.slow.until_time then a.slow = nil end
    S.density(a.s)
    for _ = 1, min(32, a.queue) do
        if not S.spawn(a.s, a.m, a.level.source, function(lo, hi) return random(a,lo,hi) end) then break end
        a.spawned, a.queue = a.spawned + 1, a.queue - 1
    end
    S.move(a.s, a.m, a.level, a.time, dt, a.slow, function(s, i)
        a.hp = max(0,a.hp-C.contact)
        a.base_hit = a.time + 0.24
        S.remove(s,i)
        if a.hp==0 then return "stop" end
    end)
    A.maintain(a, true)
    if a.hp == 0 then
        A.finish(a, false)
        return
    end
    fire(a, dt)
    if not C.waves[a.wave] and a.queue == 0 and a.s.n == 0 then A.finish(a, true) end
end

return A
