local C = require "game.config"
local M = require "game.material"
local S = require "game.swarm"
local H = require "game.horde_fill"
local R = {}
local floor, sqrt, sin, cos = math.floor, math.sqrt, math.sin, math.cos
local CH, CW = C.chunk, M.w / C.chunk
local px_format = {type=graphics.TEXTURE_TYPE_2D, format=graphics.TEXTURE_FORMAT_RGBA, num_mip_maps=1}

local function tex_params(w,h)
    return {width=w,height=h,type=px_format.type,format=px_format.format,num_mip_maps=1}
end

function R.new()
    local rgba = hash("rgba")
    local chunk = buffer.create(CH*CH, {{name=rgba,type=buffer.VALUE_TYPE_UINT8,count=4}})
    local map = resource.create_texture("/runtime/city.texturec", tex_params(M.w,M.h))
    go.set("#city", "texture0", map)
    local streams = {{name=hash("position"),type=buffer.VALUE_TYPE_FLOAT32,count=3},
        {name=hash("texcoord0"),type=buffer.VALUE_TYPE_FLOAT32,count=2}}
    local actor = resource.create_buffer("/runtime/actors.bufferc", {buffer=buffer.create(3, streams)})
    go.set("#actors", "vertices", actor)
    return {map=map, chunk=chunk, pixels=buffer.get_stream(chunk, rgba),
        upload=tex_params(CH,CH), actor=actor, streams=streams, marks={}, runs={}}
end

function R.reset(a)
    for i=1,CW*M.h/CH do a.m.dirty[i]=true end
end

local landscape=sys.load_resource("/assets/wards.rgb")
local roof_colors={{141,83,63},{76,101,96},{99,101,112},{151,112,78}}
local function stone_pixel(m,k,x,y,painted)
    local b = m.owner[k]
    local grain = (x*17+y*31+(x*y)%19)%11
    if b then
        if b.state == "rubble" then
            return 96+grain*4,82+grain*3,74+grain*3
        end
        if b.state == "wall" then
            local v = floor(b.applied*46)+grain
            return 100+v,88+v,70+v
        end
        local s = M.stride
        if m.owner[k+s] ~= b or m.owner[k-1] ~= b then return 160,148,119 end
        if m.owner[k-s] ~= b or m.owner[k+1] ~= b then return 40,43,43 end
        local lx,ly=x-(b.x or 0),y-(b.y or 0)
        local width=b.width or 22
        local depth=b.height or 18
        if b.cx then
            local dx,dy=x-b.cx,y-b.cy
            lx=floor(dx*b.cos+dy*b.sin+width/2)
            ly=floor(dy*b.cos-dx*b.sin+depth/2)
        end
        if b.reinforced or b.reinforce_at then
            local across=math.min(math.abs(lx-width*0.24),math.abs(lx-width*0.76))
            if b.reinforce_at then
                if across<1.6 and ly%5<3 then return 236,177,83 end
            else
                local band=math.min(across,math.abs(ly-depth*0.5))
                if band<1.35 then
                    if across<1.35 and ly%5==1 then return 244,214,149 end
                    return 99,186,183
                elseif band<2.2 then return 37,68,75 end
            end
        end
        local hip=math.min(lx,width-lx)
        local eave=math.min(ly,depth-ly)
        local rise=math.min(hip,eave)
        local light=hip<eave and (lx<width/2 and 4 or -18) or (ly<depth/2 and -10 or 15)
        if math.abs(ly-depth/2)<0.8 and hip>=eave then light=31 end
        if lx>=4 and lx<=6 and ly>=3 and ly<=6 then
            if ly==6 or lx==4 then return 176,151,122 end
            return 64,55,51
        end
        local tile=rise%3==0 and -12 or 0
        if (lx+floor(rise/3)*3)%6==0 then tile=tile-5 end
        if m.hp[k] and m.hp[k]<C.stone_hp*0.7 then return 191,149+grain,104 end
        local tint=roof_colors[(b.style or 0)+1]
        light=light+grain+tile
        return tint[1]+light,tint[2]+light,tint[3]+light
    end
    if painted and landscape then
        local index=(y*M.w+x)*3+1
        local r,g,b=landscape:byte(index,index+2)
        if m.owner[k+M.stride] or m.owner[k+2*M.stride] then
            return r*0.64,g*0.64,b*0.64
        end
        return r,g,b
    end
    local border = x < 7 or y < 7 or x >= M.w-7 or y >= M.h-7
    if border then
        local edge = x == 6 or y == 6 or x == M.w-7 or y == M.h-7
        local v = edge and 17 or grain
        return 42+v,49+v,46+v
    end
    local ch = ((x+floor(y/5)*6)%12 == 0 or y%5 == 0) and -7 or 0
    local plaza = sqrt((x-426)^2+(y-256)^2)
    local ring = (plaza > 37 and plaza < 39) or (plaza > 32 and plaza < 34)
    local compass = plaza < 29 and (math.abs(x-426) < (29-math.abs(y-256))/7 or
        math.abs(y-256) < (29-math.abs(x-426))/7)
    if ring or compass then return 105+grain,97+grain,73+grain end
    if m.owner[k+M.stride] or m.owner[k+2*M.stride] then return 39+grain,47+grain,46+grain end
    if (floor(x/7)*17+floor(y/6)*13)%37 == 0 then return 50+grain,67+grain,54+grain end
    return 60+grain+ch,66+grain+ch,62+grain+ch
end

function R.city(r,a)
    local n = 0
    for chunk in pairs(a.m.dirty) do
        local x = (chunk-1)%CW*CH
        local y = floor((chunk-1)/CW)*CH
        local pixels, i = r.pixels, 1
        for cy=y,y+CH-1 do
            local k = M.index(x*C.cell,cy*C.cell)
            for cx=x,x+CH-1 do
                local rr,gg,bb = stone_pixel(a.m,k,cx,cy,a.level.landscape)
                pixels[i],pixels[i+1],pixels[i+2],pixels[i+3] = rr,gg,bb,255
                i,k = i+4,k+1
            end
        end
        r.upload.x,r.upload.y = x,y
        resource.set_texture(r.map,r.upload,r.chunk)
        a.m.dirty[chunk] = nil
        n = n+1
    end
    return n
end

local function sprite(r,x,y,radius,tile,angle)
    local p, u, i = r.positions,r.uv,r.vertices*3+1
    local d = radius*4.02
    p[i],p[i+1],p[i+2] = x-radius,y-radius,tile
    p[i+3],p[i+4],p[i+5] = x-radius+d,y-radius,tile
    p[i+6],p[i+7],p[i+8] = x-radius,y-radius+d,tile
    if angle then
        local c,s=cos(angle),sin(angle)
        for j=i,i+6,3 do
            local dx,dy=p[j]-x,p[j+1]-y
            p[j],p[j+1]=x+c*dx-s*dy,y+s*dx+c*dy
        end
    end
    i = r.vertices*2+1
    u[i],u[i+1],u[i+2],u[i+3],u[i+4],u[i+5] = 0,0,2.01,0,0,2.01
    r.vertices = r.vertices+3
end

local function triangle(r,x,y,u,v,q,w,tile)
    local p, i = r.positions,r.vertices*3+1
    p[i],p[i+1],p[i+2] = x,y,tile
    p[i+3],p[i+4],p[i+5] = u,v,tile
    p[i+6],p[i+7],p[i+8] = q,w,tile
    local stream = r.uv
    i = r.vertices*2+1
    stream[i],stream[i+1],stream[i+2],stream[i+3],stream[i+4],stream[i+5] = 0.5,0.5,0.5,0.5,0.5,0.5
    r.vertices = r.vertices+3
end

local function line(r,x,y,u,v,width,tile)
    local length = sqrt((u-x)^2+(v-y)^2)
    if length < 0.01 then
        triangle(r,x,y,x,y,x,y,tile)
        triangle(r,x,y,x,y,x,y,tile)
        return
    end
    local dx,dy = (v-y)/length*width/2,(x-u)/length*width/2
    triangle(r,x+dx,y+dy,u+dx,v+dy,u-dx,v-dy,tile)
    triangle(r,x+dx,y+dy,u-dx,v-dy,x-dx,y-dy,tile)
end

local function ring(r,x,y,radius,tile,pieces,width)
    for k=0,pieces-1 do
        local a,b = k*2*math.pi/pieces,(k+0.84)*2*math.pi/pieces
        line(r,x+cos(a)*radius,y+sin(a)*radius,x+cos(b)*radius,y+sin(b)*radius,width,tile)
    end
end

function R.actors(r,a,view,dt)
    local s, marks = a.s,r.marks
    local count = 0
    local xl,yl,xh,yh = view.xl,view.yl,view.xh,view.yh
    for i=1,s.n do
        local x,y = s.x[i],s.y[i]
        if x >= xl and y >= yl and x <= xh and y <= yh then
            count=count+1
            marks[count]=i
        end
    end
    S.density(s)
    if r.fill_swarm~=s then r.fill_swarm,r.coverage=s,{} end
    local run_values=H.runs(s,a.m,r.runs,r.coverage,a.paused and 0 or dt)
    local total=run_values/4*6+(count+#a.turrets+#a.shots+2)*3
    for _,t in ipairs(a.turrets) do if t.ready_at then total=total+72 end end
    for _,e in ipairs(a.effects) do total=total+(e.kind=="bolt" and 6 or 72) end
    if a.slow then total=total+144 end
    if r.preview then total=total+(r.preview.radius and 144 or 6) end
    if a.base_hit and a.base_hit>a.time then total=total+72 end
    local buf = buffer.create(total,r.streams)
    r.positions,r.uv,r.vertices = buffer.get_stream(buf,"position"),buffer.get_stream(buf,"texcoord0"),0
    local base,src = a.level.base,a.level.source
    sprite(r,base[1],base[2],base[3]*1.08,5)
    sprite(r,(src[1]+src[3])/2,(src[2]+src[4])/2,35,6)
    for i=1,run_values,4 do
        local l,y,h=r.runs[i],r.runs[i+1],r.runs[i+2]
        triangle(r,l,y,h,y,h,y+C.cell,-r.runs[i+3])
        triangle(r,l,y,h,y+C.cell,l,y+C.cell,-r.runs[i+3])
    end
    local frame=floor(a.time*8)
    for j=1,count do
        local i=marks[j]
        local facing=math.atan2(s.vy[i],s.vx[i])-math.pi/2
        sprite(r,s.x[i],s.y[i],4.2+(s.id[i]%5)*0.22,(frame+s.id[i])%2,facing)
    end
    for _,t in ipairs(a.turrets) do
        sprite(r,t.x,t.y,C.footprint+(t.flash_until and t.flash_until>a.time and 7 or 5),t.kind=="bolt" and 2 or 3,t.angle)
        if t.ready_at then ring(r,t.x,t.y,14,8,12,1.5) end
    end
    for _,p in ipairs(a.shots) do sprite(r,p.x,p.y,6,4) end
    for _,e in ipairs(a.effects) do
        if e.kind=="bolt" then
            line(r,e.x,e.y,e.tx,e.ty,1.6,8)
        else
            ring(r,e.x,e.y,e.r,e.kind=="loss" and 9 or 10,12,2.5)
        end
    end
    if a.slow then ring(r,a.slow.x,a.slow.y,C.slow.radius,11,24,3) end
    if a.base_hit and a.base_hit>a.time then ring(r,base[1],base[2],base[3],9,12,3) end
    local p = r.preview
    if p then
        if p.radius then ring(r,p.x,p.y,p.radius,p.color,24,2)
        elseif p.tx then line(r,p.x,p.y,p.tx,p.ty,C.wall_width,p.color) end
    end
    resource.set_buffer(r.actor,buf,{transfer_ownership=true})
end

return R
