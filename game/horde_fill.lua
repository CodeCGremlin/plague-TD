local C=require "game.config"
local M=require "game.material"
local F,cell=C.field,C.cell
local width,height=C.width/F,C.height/F
local stride=width+2
local H={}

-- Return horizontal runs in material coordinates so surviving masonry stays visible.
function H.runs(s,material,out,levels,dt)
    local nout=0
    local core,exterior={},{}
    local x0,y0,x1,y1=width,height,-1,-1
    for _,k in ipairs(s.touched) do
        local x,y=(k-1)%stride-1,math.floor((k-1)/stride)-1
        if s.count[k]>1 or s.count[k-1] or s.count[k+1] or
           s.count[k-stride] or s.count[k+stride] then
            core[k]=true
            x0,y0=math.min(x0,x),math.min(y0,y)
            x1,y1=math.max(x1,x),math.max(y1,y)
        end
    end
    if x1<x0 and not next(levels) then return 0 end
    x0,y0,x1,y1=x0-1,y0-1,x1+1,y1+1
    local queue={}
    local function visit(x,y)
        local k=(y+1)*stride+x+2
        if x>=x0 and x<=x1 and y>=y0 and y<=y1 and not core[k] and not exterior[k] then
            exterior[k]=true
            queue[#queue+1]=k
        end
    end
    if x0<x1 then visit(x0,y0) end
    local head=1
    while head<=#queue do
        local k=queue[head]
        head=head+1
        local x,y=(k-1)%stride-1,math.floor((k-1)/stride)-1
        visit(x-1,y)
        visit(x+1,y)
        visit(x,y-1)
        visit(x,y+1)
    end
    -- Interpolate the outer contour on the finer material grid. Sealed pockets
    -- belong to the interior even if no creature is standing in that cell.
    for y=y0+1,y1-1 do
        for x=x0+1,x1-1 do
            local k=(y+1)*stride+x+2
            if not exterior[k] then core[k]=true end
        end
    end
    -- Integrate coverage independently of rendering cadence. A cell that
    -- disappears for one frame loses only a fraction of its previous fill.
    for k in pairs(core) do
        levels[k]=math.min(1,(levels[k] or 0)+dt/0.22)
    end
    x0,y0,x1,y1=width,height,-1,-1
    for k,value in pairs(levels) do
        if not core[k] then value=math.max(0,value-dt/0.46) end
        if value==0 then
            levels[k]=nil
        else
            levels[k]=value
            local x,y=(k-1)%stride-1,math.floor((k-1)/stride)-1
            x0,y0=math.min(x0,x),math.min(y0,y)
            x1,y1=math.max(x1,x),math.max(y1,y)
        end
    end
    if x1<x0 then return 0 end
    x0,y0,x1,y1=x0-1,y0-1,x1+1,y1+1
    local function inside(k) return levels[k] or 0 end
    for y=math.max(0,y0*F),math.min(C.height,(y1+1)*F)-cell,cell do
        local gy=(y+cell/2)/F-0.5
        local row=math.floor(gy)
        local v=gy-row
        local start,opacity
        local function finish(x)
            if start then
                out[nout+1],out[nout+2],out[nout+3],out[nout+4]=start,y,x,opacity
                nout=nout+4
                start=nil
            end
        end
        for gx=x0,x1-1 do
            local k=(row+1)*stride+gx+2
            local l=(1-v)*inside(k)+v*inside(k+stride)
            local r=(1-v)*inside(k+1)+v*inside(k+stride+1)
            local left=math.max(0,gx*F+F/2)
            local right=math.min(C.width,(gx+1)*F+F/2)
            if row<y0 or row>=y1 or math.max(l,r)<0.14 then
                finish(left)
            else
                for x=left,right-cell,cell do
                    local u=(x+cell/2)/F-gx-0.5
                    local coverage=l+(r-l)*u
                    local alpha=math.min(1,math.max(0,(coverage-0.14)/0.72))
                    alpha=math.floor(alpha*24+0.5)/24
                    if material.owner[M.index(x,y)] then alpha=0 end
                    if alpha~=opacity then
                        finish(x)
                        opacity=alpha
                    end
                    if alpha>0 then start=start or x end
                end
            end
        end
        finish(math.min(C.width,x1*F+F/2))
    end
    return nout
end

return H
