local Config = require("nightgate.Config")

local Skills = {}

-- The opening branches of battle_tbupgradetree.json. Costs, level caps,
-- parent requirements and effect values match the desktop demo.
Skills.Definitions = {
    { id = "0_0_0", name = "指针精通", description = "指针基础攻击 +3", icon = "image/nightgate/skill_tree/asset_6a5857c5.png", costs = { 3, 21, 147 }, parent = nil, requireLevel = 0, effect = "cursorBase", value = 3 },
    { id = "1_1_1", name = "指针攻速", description = "指针攻击速度 +15%", icon = "image/nightgate/skill_tree/asset_6b06ffb8.png", costs = { 5, 40, 320 }, parent = "0_0_0", requireLevel = 1, effect = "cursorSpeed", value = 0.15 },
    { id = "1_2_1", name = "指针攻击", description = "指针基础攻击 +5", icon = "image/nightgate/skill_tree/asset_4d66aaa7.png", costs = { 380, 950, 2375 }, parent = "1_1_1", requireLevel = 3, effect = "cursorBase", value = 5 },
    { id = "1_2_2", name = "指针范围", description = "指针作用范围 +15%", icon = "image/nightgate/skill_tree/asset_7264f7cd.png", costs = { 55, 440, 3520 }, parent = "1_1_1", requireLevel = 2, effect = "cursorRadius", value = 0.15 },
    { id = "1_2_3", name = "指针暴击率", description = "指针暴击率 +5%", icon = "image/nightgate/skill_tree/asset_97025161.png", costs = { 325, 1235, 4693 }, parent = "1_1_1", requireLevel = 2, effect = "cursorCrit", value = 0.05 },
    { id = "2_1_1", name = "城墙血量", description = "城墙血量 +60", icon = "image/nightgate/skill_tree/asset_9b506db9.png", costs = { 12, 60, 300 }, parent = "0_0_0", requireLevel = 1, effect = "wallFlat", value = 60 },
    { id = "2_2_1", name = "城墙防御", description = "城墙防御 +10", icon = "image/nightgate/skill_tree/asset_63a6ecc0.png", costs = { 18, 72, 288 }, parent = "2_1_1", requireLevel = 1, effect = "wallDefense", value = 10 },
    { id = "2_2_2", name = "城墙血量强化", description = "城墙血量 +120", icon = "image/nightgate/skill_tree/asset_0e9622a6.png", costs = { 550, 1265, 2910 }, parent = "2_1_1", requireLevel = 3, effect = "wallFlat", value = 120 },
    { id = "4_1_1", name = "弓箭手人数", description = "弓箭手人数 +8", icon = "image/nightgate/skill_tree/asset_be96737b.png", costs = { 6, 26, 116 }, parent = "0_0_0", requireLevel = 1, effect = "archerCount", value = 8 },
    { id = "4_2_1", name = "弓箭手增援", description = "弓箭手人数 +12", icon = "image/nightgate/skill_tree/asset_be96737b.png", costs = { 145, 435, 1305 }, parent = "4_1_1", requireLevel = 2, effect = "archerCount", value = 12 },
    { id = "4_2_3", name = "弓箭手攻速", description = "弓箭手攻速 +15%", icon = "image/nightgate/skill_tree/asset_7ab7669d.png", costs = { 325, 1300, 5200 }, parent = "4_1_1", requireLevel = 3, effect = "archerSpeed", value = 0.15 },
}

local byId = {}
for index = 1, #Skills.Definitions do
    byId[Skills.Definitions[index].id] = Skills.Definitions[index]
end

function Skills.GetDefinition(id)
    return byId[id]
end

function Skills.GetLevel(levels, id)
    return math.max(0, math.floor(tonumber(levels[id]) or 0))
end

function Skills.IsUnlocked(levels, definition)
    if not definition.parent then
        return true
    end
    return Skills.GetLevel(levels, definition.parent) >= definition.requireLevel
end

function Skills.GetCost(levels, id)
    local definition = byId[id]
    if not definition then
        return nil
    end
    local level = Skills.GetLevel(levels, id)
    return definition.costs[level + 1]
end

local function addEquipment(stats, equipment)
    if type(equipment) ~= "table" then
        return
    end
    for _, wall in pairs(equipment) do
        if type(wall) == "table" then
            for _, itemIndex in pairs(wall) do
                local item = Config.EQUIPMENT[tonumber(itemIndex)]
                if item then
                    stats.allDamageFlat = stats.allDamageFlat + (item.damage or 0)
                    stats.wallFlat = stats.wallFlat + (item.wall or 0)
                end
            end
        end
    end
end

function Skills.GetStats(battle)
    local stats = {
        cursorBase = Config.CURSOR.baseDamage,
        cursorSpeed = 1,
        cursorRadius = Config.CURSOR.radius,
        cursorCrit = 0,
        wallFlat = 0,
        wallDefense = 0,
        archerCount = 8,
        archerSpeed = 1,
        allDamageFlat = 0,
    }
    local levels = battle.skillLevels or {}
    for index = 1, #Skills.Definitions do
        local definition = Skills.Definitions[index]
        local level = Skills.GetLevel(levels, definition.id)
        if level > 0 then
            if definition.effect == "cursorBase" then
                stats.cursorBase = stats.cursorBase + definition.value * level
            elseif definition.effect == "cursorSpeed" then
                stats.cursorSpeed = stats.cursorSpeed + definition.value * level
            elseif definition.effect == "cursorRadius" then
                stats.cursorRadius = stats.cursorRadius * (1 + definition.value * level)
            elseif definition.effect == "cursorCrit" then
                stats.cursorCrit = stats.cursorCrit + definition.value * level
            elseif definition.effect == "wallFlat" then
                stats.wallFlat = stats.wallFlat + definition.value * level
            elseif definition.effect == "wallDefense" then
                stats.wallDefense = stats.wallDefense + definition.value * level
            elseif definition.effect == "archerCount" then
                stats.archerCount = stats.archerCount + definition.value * level
            elseif definition.effect == "archerSpeed" then
                stats.archerSpeed = stats.archerSpeed + definition.value * level
            end
        end
    end
    addEquipment(stats, battle.equipment)
    local damageLevel = math.max(0, math.floor(tonumber(battle.quickDamageLevel) or 0))
    local wallLevel = math.max(0, math.floor(tonumber(battle.quickWallLevel) or 0))
    stats.damageMultiplier = 1 + damageLevel * 0.05
    stats.wallMax = math.floor((110 + stats.wallFlat) * (1 + wallLevel * 0.10))
    return stats
end

function Skills.TryUpgrade(battle, id)
    local definition = byId[id]
    if not definition then
        return false, "未知技能"
    end
    if not Skills.IsUnlocked(battle.skillLevels, definition) then
        return false, "前置节点尚未解锁"
    end
    local level = Skills.GetLevel(battle.skillLevels, id)
    local cost = definition.costs[level + 1]
    if not cost then
        return false, "已满级"
    end
    if battle.gold < cost then
        return false, "金币不足"
    end
    battle.gold = battle.gold - cost
    battle.skillLevels[id] = level + 1
    battle.dirtySave = true
    return true, "升级成功"
end

function Skills.GetQuickCost(kind, level)
    level = math.max(0, math.floor(tonumber(level) or 0))
    if kind == "damage" then
        return math.floor(level * 0.75 + 0.5) + 1
    end
    return math.floor(level * 0.8 + 0.5) + 3
end

function Skills.TryQuickUpgrade(battle, kind)
    local field = kind == "damage" and "quickDamageLevel" or "quickWallLevel"
    local level = math.max(0, math.floor(tonumber(battle[field]) or 0))
    if level >= 500 then
        return false, "已满级"
    end
    local cost = Skills.GetQuickCost(kind, level)
    if battle.crystals < cost then
        return false, "晶石不足"
    end
    battle.crystals = battle.crystals - cost
    battle[field] = level + 1
    battle.dirtySave = true
    return true, "强化成功"
end

return Skills
