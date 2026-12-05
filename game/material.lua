local C = require "game.config"
local M = {}
local W, H = C.width / C.cell, C.height / C.cell
local S = W + 2
M.w, M.h, M.stride = W, H, S
local floor = math.floor

function M.index(x, y)
    return floor(y / C.cell) * S + floor(x / C.cell) + S + 2
end

function M.coords(k)
    local i = k - S - 2
    return i % S, floor(i / S)
end

local function dirty(m, k)
    local x, y = M.coords(k)
    local wide = W / C.chunk
    local i = floor(y / C.chunk) * wide + floor(x / C.chunk) + 1
    m.dirty[i] = true
    if x%C.chunk==0 and x>0 then m.dirty[i-1]=true end
    if x%C.chunk==C.chunk-1 and x<W-1 then m.dirty[i+1]=true end
    if y%C.chunk<2 and y>=C.chunk then m.dirty[i-wide]=true end
    if y%C.chunk==C.chunk-1 and y<H-1 then m.dirty[i+wide]=true end
end

function M.add(m, kind, cells, name, time)
    local b = {kind = kind, cells = cells, initial = #cells, left = #cells,
        name = name, born = time, applied = 0, state = kind}
    m.structures[#m.structures + 1] = b
    local hp = kind == "wall" and C.wall_hp * C.wall_initial or C.stone_hp
    for _, k in ipairs(cells) do
        m.owner[k], m.hp[k] = b, hp
        dirty(m, k)
    end
    return b
end

function M.new(level, resistance)
    local m = {owner = {}, hp = {}, structures = {}, dirty = {},
        resistance = 1 / (1 + resistance * C.meta.stone), lost = 0, collapsed = 0}
    for _, shape in ipairs(level.buildings) do
        local cells, seen = {}, {}
        for i = 2, #shape do
            local r = shape[i]
            for y = r[2], r[4] - C.cell, C.cell do
                for x = r[1], r[3] - C.cell, C.cell do
                    local k = M.index(x, y)
                    if not seen[k] then
                        cells[#cells + 1], seen[k] = k, true
                    end
                end
            end
        end
        local b=M.add(m, "roof", cells, shape[1])
        local left,bottom,right=C.width,C.height,0
        for i=2,#shape do
            local r=shape[i]
            left,bottom,right=math.min(left,r[1]),math.min(bottom,r[2]),math.max(right,r[3])
        end
        b.x,b.y,b.width=left/C.cell,bottom/C.cell,(right-left)/C.cell
        if shape.pose then
            local cx,cy,w,h,angle=unpack(shape.pose)
            b.cx,b.cy,b.width,b.height=cx,cy,w,h
            b.cos,b.sin=math.cos(angle),math.sin(angle)
        end
        -- Neighbouring roofs share district colours, with occasional contrasting tiles.
        local block=floor(b.x/84)+3*floor(b.y/66)
        b.style=(block+(#m.structures%5==0 and 1 or 0))%4
    end
    return m
end

function M.erode(m, k, amount, time)
    local b = m.owner[k]
    if not b then return end
    if b.state=="roof" then amount=amount*C.roof_damage_factor end
    local hp = m.hp[k] - amount * m.resistance * (b.reinforced and C.reinforce_factor or 1)
    if hp > 0 then
        m.hp[k] = hp
        return
    end
    m.owner[k], m.hp[k] = nil, nil
    m.lost = m.lost + 1
    dirty(m, k)
    b.left = b.left - 1
    if b.state ~= "rubble" and b.left <= b.initial * (1 - C.collapse) then
        b.state, b.expire, b.reinforced = "rubble", time + C.rubble_time, nil
        m.collapsed = m.collapsed + 1
        for _, cell in ipairs(b.cells) do
            if m.owner[cell] == b then
                m.hp[cell] = C.rubble_hp
                dirty(m, cell)
            end
        end
    end
end

function M.refresh_roof(m,b)
    for _,k in ipairs(b.cells) do
        if m.owner[k]==b then dirty(m,k) end
    end
end

function M.update(m, time)
    local i = 1
    local refund = 0
    while i <= #m.structures do
        local b = m.structures[i]
        if b.state == "rubble" then
            if b.reinforce_at then
                refund, b.reinforce_at = refund + C.reinforce_price, nil
            end
            if time >= b.expire or b.left == 0 then
                for _, k in ipairs(b.cells) do
                    if m.owner[k] == b then
                        m.owner[k], m.hp[k] = nil, nil
                        dirty(m, k)
                    end
                end
                b.left = 0
                m.structures[i] = m.structures[#m.structures]
                m.structures[#m.structures] = nil
                i = i - 1
            end
        elseif b.state == "wall" and b.applied < 1 then
            local p = math.min(1, (time - b.born + 1e-9) / C.build_time)
            local gain = (p - b.applied) * C.wall_hp * (1 - C.wall_initial)
            for _, k in ipairs(b.cells) do
                if m.owner[k] == b then
                    m.hp[k] = m.hp[k] + gain
                    if floor(p * 5) ~= floor(b.applied * 5) then dirty(m, k) end
                end
            end
            b.applied = p
        elseif b.reinforce_at and time + 1e-9 >= b.reinforce_at then
            b.reinforced, b.reinforce_at = true, nil
            M.refresh_roof(m,b)
        end
        i = i + 1
    end
    return refund
end

return M
