local Save = {}

local FILE_NAME = "nightgate_mobile_save.json"

local function normalize(data)
    data = type(data) == "table" and data or {}
    local rawPrestigeCount = math.max(0, math.floor(tonumber(data.prestigeCount) or 0))
    local legacyPrestige = rawPrestigeCount > 0 and data.prestigePoints == nil and data.prestigeLevels == nil
    data.gold = math.max(0, math.floor(tonumber(data.gold) or 3))
    data.crystals = math.max(0, math.floor(tonumber(data.crystals) or 0))
    data.bestNight = math.max(1, math.floor(tonumber(data.bestNight) or 1))
    data.nextNight = math.max(1, math.floor(tonumber(data.nextNight) or 1))
    data.quickDamageLevel = math.max(0, math.floor(tonumber(data.quickDamageLevel) or 0))
    data.quickWallLevel = math.max(0, math.floor(tonumber(data.quickWallLevel) or 0))
    data.equipmentShards = math.max(0, math.floor(tonumber(data.equipmentShards) or 0))
    data.finalDifficultyUnlocked = math.max(0, math.floor(tonumber(data.finalDifficultyUnlocked) or 0))
    data.finalDifficultySelected = math.max(0, math.floor(tonumber(data.finalDifficultySelected) or 0))
    data.prestigeCount = rawPrestigeCount
    local milestoneSource = data.prestigeMilestone
    if milestoneSource == nil and rawPrestigeCount > 0 then milestoneSource = 10 end
    local milestone = math.max(0, math.floor(tonumber(milestoneSource) or 0))
    data.prestigeMilestone = milestone >= 30 and 30 or (milestone >= 20 and 20 or (milestone >= 10 and 10 or 0))
    data.prestigePoints = math.max(0, math.floor(tonumber(data.prestigePoints) or 0))
    data.prestigePointsTotal = math.max(data.prestigePoints, math.floor(tonumber(data.prestigePointsTotal) or data.prestigePoints))
    data.prestigeLevels = type(data.prestigeLevels) == "table" and data.prestigeLevels or {}
    if legacyPrestige then
        data.prestigeLevels.p_root = math.max(1, math.floor(tonumber(data.prestigeLevels.p_root) or 0))
        data.prestigePoints = math.max(data.prestigePoints, 5)
        data.prestigePointsTotal = math.max(data.prestigePointsTotal, 6)
        data.gold = math.max(data.gold, 6)
    end
    local speed = math.floor(tonumber(data.gameSpeed) or 1)
    if speed ~= 1 and speed ~= 2 and speed ~= 3 then speed = 1 end
    data.gameSpeed = speed
    data.lifetimeBestNight = math.max(
        data.bestNight or 1,
        math.floor(tonumber(data.lifetimeBestNight) or 0)
    )
    data.selectedArchers = type(data.selectedArchers) == "table" and data.selectedArchers or {}
    data.selectedHeroes = type(data.selectedHeroes) == "table" and data.selectedHeroes or {}
    data.skillLevels = type(data.skillLevels) == "table" and data.skillLevels or {}
    data.inventory = type(data.inventory) == "table" and data.inventory or {}
    data.equipment = type(data.equipment) == "table" and data.equipment or {}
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
    return normalize(ok and data or nil)
end

function Save.Store(battle)
    local file = File(FILE_NAME, FILE_WRITE)
    if not file:IsOpen() then
        return false
    end
    file:WriteString(cjson.encode({
        gold = math.floor(battle.gold),
        crystals = math.floor(battle.crystals),
        bestNight = math.floor(battle.bestNight),
        nextNight = math.floor(battle.nextNight),
        quickDamageLevel = math.floor(battle.quickDamageLevel),
        quickWallLevel = math.floor(battle.quickWallLevel),
        equipmentShards = math.floor(battle.equipmentShards),
        finalDifficultyUnlocked = math.floor(battle.finalDifficultyUnlocked),
        finalDifficultySelected = math.floor(battle.finalDifficultySelected),
        prestigeCount = math.floor(battle.prestigeCount or 0),
        prestigeMilestone = math.floor(battle.prestigeMilestone or 0),
        prestigePoints = math.floor(battle.prestigePoints or 0),
        prestigePointsTotal = math.floor(battle.prestigePointsTotal or 0),
        prestigeLevels = battle.prestigeLevels,
        gameSpeed = math.floor(battle.gameSpeed or 1),
        lifetimeBestNight = math.floor(battle.lifetimeBestNight or battle.bestNight or 1),
        selectedArchers = battle.selectedArchers,
        selectedHeroes = battle.selectedHeroes,
        skillLevels = battle.skillLevels,
        inventory = battle.inventory,
        equipment = battle.equipment,
    }))
    file:Close()
    battle.dirtySave = false
    return true
end

return Save
