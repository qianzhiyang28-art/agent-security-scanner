local Save = {}

local FILE_NAME = "nightgate_mobile_save.json"

local function normalize(data)
    data = type(data) == "table" and data or {}
    data.gold = math.max(0, math.floor(tonumber(data.gold) or 120))
    data.bestNight = math.max(1, math.floor(tonumber(data.bestNight) or 1))
    data.skillLevels = type(data.skillLevels) == "table" and data.skillLevels or {}
    return data
end

function Save.Load()
    if not fileSystem:FileExists(FILE_NAME) then
        return normalize(nil)
    end
    local file = File(FILE_NAME, FILE_READ)
    if not file:IsOpen() then
        return normalize(nil)
    end
    local raw = file:ReadString()
    file:Close()
    local ok, data = pcall(cjson.decode, raw)
    if not ok then
        return normalize(nil)
    end
    return normalize(data)
end

function Save.Store(battle)
    local file = File(FILE_NAME, FILE_WRITE)
    if not file:IsOpen() then
        return false
    end
    file:WriteString(cjson.encode({
        gold = math.floor(battle.gold),
        bestNight = math.floor(battle.bestNight),
        skillLevels = battle.skillLevels,
    }))
    file:Close()
    battle.dirtySave = false
    return true
end

return Save
