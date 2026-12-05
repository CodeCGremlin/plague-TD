local S=require "game.swarm"
local H=require "game.horde_fill"
local M=require "game.material"
local s=S.new()
local function mob(x,y) S.add(s,x*8+4,y*8+4) end
for x=0,20 do
    for y=0,16 do
        if x<3 or x>16 or y<3 or y>12 then mob(x,y) end
    end
end
mob(28,8)
mob(29,8)
mob(40,6)
S.density(s)
local mat={owner={}}
mat.owner[M.index(80,68)]=true
local runs,covered={},{}
local levels={}
local n=H.runs(s,mat,runs,levels,1/60)
local k=next(levels)
assert(levels[k]>0 and levels[k]<0.1)
n=H.runs(s,mat,runs,levels,1)
for i=1,n,4 do
    for x=runs[i],runs[i+2]-2,2 do covered[M.index(x,runs[i+1])]=true end
end
for y=8,126,2 do
    for x=8,158,2 do
        local k=M.index(x,y)
        assert(covered[k]==(not mat.owner[k] or nil))
    end
end
assert(covered[M.index(0,60)] and covered[M.index(28*8+4,68)])
assert(not covered[M.index(24*8,68)] and not covered[M.index(40*8+4,52)])
print("PASS: closed interior, wall cutout, map border, separate packs and solitary creature")

H.runs(S.new(),mat,runs,levels,1/60)
assert(levels[k]>0.9 and levels[k]<1)
assert(H.runs(S.new(),mat,runs,levels,1)==0 and not next(levels))
