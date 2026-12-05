local C = require "game.config"
local P = {}
P.keys = {"damage", "stone", "money"}

local function fresh()
    return {version=1, generation=0, points=0, damage=0, stone=0, money=0}
end

local function integer(value, max)
    return type(value) == "number" and value >= 0 and value <= max and value == math.floor(value)
end

local function valid(p)
    if type(p) ~= "table" or p.version ~= 1 or
       not integer(p.generation, 10^12) or not integer(p.points, 10^12) then return false end
    for _, key in ipairs(P.keys) do
        if not integer(p[key], C.meta.max) then return false end
    end
    return true
end

function P.open(memory_only, namespace)
    local store = {data=fresh()}
    if memory_only then
        store.memory = true
        return store
    end
    namespace = namespace or "urban-flow-td"
    store.paths = {sys.get_save_file(namespace, "profile-a"),
        sys.get_save_file(namespace, "profile-b")}
    for i, path in ipairs(store.paths) do
        local file = io.open(path, "rb")
        if file then
            local bytes = file:read("*a")
            file:close()
            local ok, profile = pcall(sys.load, path)
            if ok and valid(profile) then
                if not store.slot or profile.generation > store.data.generation then
                    store.data, store.slot = profile, i
                end
            else
                store.corrupt = store.corrupt or {}
                store.corrupt[i] = bytes
            end
        end
    end
    return store
end

local function commit(store, next_profile)
    if store.corrupt then return false, "Сначала восстановите профиль" end
    next_profile.generation = store.data.generation + 1
    if not store.memory then
        local slot = store.slot == 1 and 2 or 1
        local ok, saved = pcall(sys.save, store.paths[slot], next_profile)
        if not ok or not saved then return false, "Не удалось сохранить профиль" end
        store.slot = slot
    end
    store.data = next_profile
    return true
end

function P.recover(store, reset)
    for i, bytes in pairs(store.corrupt or {}) do
        local path = store.paths[i]
        local backup = path .. ".broken-" .. os.time()
        local suffix = 0
        while true do
            local existing = io.open(backup, "rb")
            if not existing then break end
            existing:close()
            suffix = suffix + 1
            backup = path .. ".broken-" .. os.time() .. "-" .. suffix
        end
        local file = io.open(backup, "wb")
        if not file then return false, "Не удалось создать копию повреждённого файла" end
        local wrote = file:write(bytes)
        local closed = file:close()
        if not wrote or not closed then return false, "Не удалось записать копию профиля" end
        if not os.remove(path) then return false, "Не удалось убрать повреждённый файл" end
        store.corrupt[i] = nil
    end
    store.corrupt = nil
    if reset or not store.slot then return commit(store, fresh()) end
    return true
end

function P.reward(store, result)
    if result.saved then return true end
    local data = {}
    for key, value in pairs(store.data) do data[key] = value end
    data.points = data.points + result.earned + result.bonus
    local ok, reason = commit(store, data)
    if ok then result.saved = true end
    return ok, reason
end

function P.buy(store, key)
    local level = store.data[key]
    local price = C.meta.price * (level + 1)
    if level >= C.meta.max then return false, "Максимальный уровень" end
    if store.data.points < price then return false, "Не хватает осколков" end
    local data = {}
    for k, value in pairs(store.data) do data[k] = value end
    data.points, data[key] = data.points - price, level + 1
    return commit(store, data)
end

return P
