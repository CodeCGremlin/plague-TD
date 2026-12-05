local C = require "game.config"
local V = {left=20,right=958,bottom=45,top=640,keys={}}
V.mid_x, V.mid_y = (V.left+V.right)/2,(V.bottom+V.top)/2
V.fit = math.min((V.right-V.left)/C.width,(V.top-V.bottom)/C.height)

function V.reset_camera()
    V.x,V.y,V.zoom = C.width/2,C.height/2,V.fit
end

function V.world(x,y)
    return V.x+(x-V.mid_x)/V.zoom,V.y+(y-V.mid_y)/V.zoom
end

function V.in_map(x,y)
    return x and y and x>=V.left and x<=V.right and y>=V.bottom and y<=V.top
end

function V.clamp_camera()
    local w,h=(V.right-V.left)/V.zoom,(V.top-V.bottom)/V.zoom
    local minx,miny=math.min(C.width/2,w/2),math.min(C.height/2,h/2)
    V.x=math.max(minx,math.min(C.width-minx,V.x))
    V.y=math.max(miny,math.min(C.height-miny,V.y))
end

function V.zoom_at(x,y,amount)
    local wx,wy=V.world(x,y)
    V.zoom=math.max(V.fit,math.min(3.2,V.zoom*amount))
    V.x,V.y=wx-(x-V.mid_x)/V.zoom,wy-(y-V.mid_y)/V.zoom
    V.clamp_camera()
end

V.reset_camera()
return V
