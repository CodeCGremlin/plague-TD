local footprints = require "game.lots"
local buildings = {}
for line in footprints:gmatch("[^\n]+") do
    local house = {"House " .. (#buildings + 1)}
    local pose,runs=line:match("^(.-)|(.+)$")
    local transform={}
    for n in pose:gmatch("%S+") do transform[#transform+1]=tonumber(n) end
    house.pose=transform
    for x,y,right,top in runs:gmatch("(%d+),(%d+),(%d+),(%d+)") do
        house[#house+1] = {tonumber(x),tonumber(y),tonumber(right),tonumber(top)}
    end
    buildings[#buildings+1] = house
end
return {base={1430,512,36},source={24,345,70,411},buildings=buildings,landscape=true}
