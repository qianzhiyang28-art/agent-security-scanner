local Config = require("nightgate.Config")
local OriginalData = require("nightgate.OriginalData")

local Skills = {}

-- All 78 records come directly from battle_tbupgradetree.json.
Skills.Definitions = OriginalData.SkillDefinitions

local byId = {}
for index = 1, #Skills.Definitions do
    byId[Skills.Definitions[index].id] = Skills.Definitions[index]
end

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function getItemInstance(value)
    if type(value) == "number" then
        return value, 0
    end
    if type(value) == "table" then
        return tonumber(value.id), math.max(0, math.floor(tonumber(value.level) or 0))
    end
    return nil, 0
end

function Skills.GetDefinition(id)
    return byId[id]
end

function Skills.GetLevel(levels, id)
    return math.max(0, math.floor(tonumber(levels and levels[id]) or 0))
end

function Skills.GetUnlockReason(levels, definition, bestNight)
    bestNight = math.max(0, math.floor(tonumber(bestNight) or 0))
    if bestNight < definition.survivorNight then
        return "需守过第 " .. tostring(definition.survivorNight) .. " 晚"
    end
    for index = 1, #definition.parents do
        local parentId = definition.parents[index]
        local parentLevel = Skills.GetLevel(levels, parentId)
        local parentDefinition = byId[parentId]
        local requiredLevelMet = parentLevel >= definition.requireLevel
        local parentMaxed = definition.parentMaxed and parentDefinition and parentLevel >= #parentDefinition.costs
        if not requiredLevelMet and not parentMaxed then
            local requirement = definition.requireLevel
            if parentDefinition then
                requirement = math.min(requirement, #parentDefinition.costs)
            end
            return "前置 " .. parentId .. " 需 " .. tostring(requirement) .. " 级或满级"
        end
    end
    return nil
end

function Skills.IsUnlocked(levels, definition, bestNight)
    return Skills.GetUnlockReason(levels, definition, bestNight) == nil
end

function Skills.GetNodeState(levels, definition, bestNight)
    local level = Skills.GetLevel(levels, definition.id)
    if not Skills.IsUnlocked(levels, definition, bestNight) then
        return "locked"
    elseif level >= #definition.costs then
        return "maxed"
    elseif level > 0 then
        return "owned"
    end
    return "available"
end

function Skills.GetCost(levels, id)
    local definition = byId[id]
    if not definition then
        return nil
    end
    return definition.costs[Skills.GetLevel(levels, id) + 1]
end

function Skills.GetEffectText(definition, levelIndex)
    levelIndex = math.max(1, math.floor(tonumber(levelIndex) or 1))
    local value = definition.values[levelIndex] or definition.values[#definition.values] or 0
    if string.sub(definition.name, 1, 6) == "解锁" then
        return definition.name
    end
    return definition.name .. " +" .. tostring(value) .. (definition.percent and "%" or "")
end

local function addAttribute(stats, attribute, value)
    if attribute == 3 then
        stats.wallDefense = stats.wallDefense + value
    elseif attribute == 4 then
        stats.globalCrit = stats.globalCrit + value / 100
    elseif attribute == 5 then
        stats.globalCritDamage = stats.globalCritDamage + value / 100
    elseif attribute == 7 then
        stats.wallDodge = stats.wallDodge + value / 100
    elseif attribute == 8 then
        stats.allDamageBonus = stats.allDamageBonus + value / 100
    elseif attribute == 9 then
        stats.wallRegen = stats.wallRegen + value
    elseif attribute == 13 then
        stats.projectilePoints = stats.projectilePoints + value
    elseif attribute == 15 then
        stats.projectileSizeBonus = stats.projectileSizeBonus + value / 100
    elseif attribute == 16 then
        stats.projectilePenetration = stats.projectilePenetration + value / 100
    elseif attribute == 17 then
        stats.projectileRadiusBonus = stats.projectileRadiusBonus + value / 100
    elseif attribute == 24 then
        stats.cursorBase = stats.cursorBase + value
    elseif attribute == 26 then
        stats.cursorCrit = stats.cursorCrit + value / 100
    elseif attribute == 27 then
        stats.cursorCritDamage = stats.cursorCritDamage + value / 100
    elseif attribute == 28 then
        stats.cursorRadiusBonus = stats.cursorRadiusBonus + value / 100
    elseif attribute == 29 then
        stats.cursorCooldownReduction = stats.cursorCooldownReduction + value / 100
    elseif attribute == 30 then
        stats.cursorDoubleChance = stats.cursorDoubleChance + value / 100
    elseif attribute == 31 then
        stats.archerDamage = stats.archerDamage + value
    elseif attribute == 32 then
        stats.archerCooldownReduction = stats.archerCooldownReduction + value / 100
    elseif attribute == 33 then
        stats.archerCount = stats.archerCount + value
    elseif attribute == 34 then
        stats.archerBerserkChance = stats.archerBerserkChance + value / 100
    elseif attribute == 35 then
        stats.archerBossBonus = stats.archerBossBonus + value / 100
    elseif attribute == 46 then
        stats.heroDamage = stats.heroDamage + value
    elseif attribute == 47 then
        stats.heroCooldownReduction = stats.heroCooldownReduction + value / 100
    elseif attribute == 48 or attribute == 49 or attribute == 50 then
        stats.heroSkillDamage = stats.heroSkillDamage + value
    elseif attribute == 52 then
        stats.wallFlat = stats.wallFlat + value
    elseif attribute == 54 then
        stats.randomCursorEnabled = stats.randomCursorEnabled + value
    elseif attribute == 55 then
        stats.randomCursorCooldownReduction = stats.randomCursorCooldownReduction + value / 100
    elseif attribute == 56 then
        stats.randomCursorCount = stats.randomCursorCount + value
    elseif attribute == 57 then
        stats.cursorChestChance = stats.cursorChestChance + value / 100
    elseif attribute == 58 then
        stats.goldDropFlat = stats.goldDropFlat + value
    elseif attribute == 59 then
        stats.extraCrystalMonsters = stats.extraCrystalMonsters + value
    elseif attribute == 60 then
        stats.materialDoubleChance = stats.materialDoubleChance + value / 100
    elseif attribute == 61 then
        stats.crystalQualityChance = stats.crystalQualityChance + value / 100
    elseif attribute == 63 then
        stats.normalCrystalChance = stats.normalCrystalChance + value / 100
    end
end

local function addEquipment(stats, equipment)
    if type(equipment) ~= "table" then
        return
    end
    for _, wall in pairs(equipment) do
        if type(wall) == "table" then
            for _, roleSlots in pairs(wall) do
                if type(roleSlots) == "table" then
                    for _, instance in pairs(roleSlots) do
                        local itemId, level = getItemInstance(instance)
                        local item = Config.EQUIPMENT_BY_ID[itemId]
                        if item then
                            local strengthen = Config.EQUIPMENT_STRENGTHEN[level + 1]
                            local multiplier = 1 + (strengthen and strengthen.effectAdd or 0)
                            for attrIndex = 1, #item.attributes do
                                local attr = item.attributes[attrIndex]
                                addAttribute(stats, attr.type, attr.value * multiplier)
                            end
                        end
                    end
                end
            end
        end
    end
end

function Skills.GetStats(battle)
    local stats = {
        cursorBase = Config.CURSOR.baseDamage,
        cursorCooldownReduction = 0,
        cursorRadiusBonus = 0,
        cursorCrit = 0,
        cursorCritDamage = 0.5,
        cursorDoubleChance = 0,
        wallFlat = 0,
        wallDefense = 0,
        wallDodge = 0,
        wallRegen = 0,
        archerCount = 8,
        archerDamage = Config.ARCHER.damage,
        archerCooldownReduction = 0,
        archerBerserkChance = 0,
        archerBossBonus = 0,
        heroDamage = Config.HERO.damage,
        heroCooldownReduction = 0,
        heroSkillDamage = 0,
        allDamageBonus = 0,
        globalCrit = 0,
        globalCritDamage = 0,
        projectilePoints = 0,
        projectileSizeBonus = 0,
        projectilePenetration = 0,
        projectileRadiusBonus = 0,
        randomCursorEnabled = 0,
        randomCursorCooldownReduction = 0,
        randomCursorCount = 0,
        cursorChestChance = 0,
        goldDropFlat = 0,
        extraCrystalMonsters = 0,
        materialDoubleChance = 0,
        crystalQualityChance = 0,
        normalCrystalChance = 0,
    }
    local levels = battle.skillLevels or {}
    for index = 1, #Skills.Definitions do
        local definition = Skills.Definitions[index]
        local level = math.min(Skills.GetLevel(levels, definition.id), #definition.values)
        for valueIndex = 1, level do
            addAttribute(stats, definition.attribute, definition.values[valueIndex])
        end
    end
    addEquipment(stats, battle.equipment)

    local damageLevel = math.max(0, math.floor(tonumber(battle.quickDamageLevel) or 0))
    local wallLevel = math.max(0, math.floor(tonumber(battle.quickWallLevel) or 0))
    stats.damageMultiplier = 1 + stats.allDamageBonus + damageLevel * 0.05
    stats.wallMax = math.max(1, math.floor((110 + stats.wallFlat) * (1 + wallLevel * 0.10) + 0.5))
    stats.cursorRadius = Config.CURSOR.radius * (1 + stats.cursorRadiusBonus)
    stats.cursorSpeed = 1 / math.max(0.15, 1 - clamp(stats.cursorCooldownReduction, 0, 0.85))
    stats.archerSpeed = 1 / math.max(0.15, 1 - clamp(stats.archerCooldownReduction, 0, 0.85))
    stats.heroSpeed = 1 / math.max(0.15, 1 - clamp(stats.heroCooldownReduction, 0, 0.85))
    stats.wallDodge = clamp(stats.wallDodge, 0, 0.85)
    stats.cursorCrit = clamp(stats.cursorCrit + stats.globalCrit, 0, 1)
    stats.cursorCritDamageMultiplier = 1 + stats.cursorCritDamage + stats.globalCritDamage
    stats.cursorDoubleChance = clamp(stats.cursorDoubleChance, 0, 1)
    stats.archerBerserkChance = clamp(stats.archerBerserkChance, 0, 1)
    stats.archerBossBonus = math.max(0, stats.archerBossBonus)
    stats.projectilePenetration = clamp(stats.projectilePenetration, 0, 1)
    stats.projectileExtraCount = math.floor(stats.projectilePoints / 100)
    stats.projectileExtraChance = (stats.projectilePoints % 100) / 100
    stats.randomCursorInterval = 4 * math.max(0.15, 1 - clamp(stats.randomCursorCooldownReduction, 0, 0.85))
    stats.materialDoubleChance = clamp(stats.materialDoubleChance, 0, 1)
    stats.normalCrystalChance = clamp(stats.normalCrystalChance, 0, 1)
    return stats
end

function Skills.TryUpgrade(battle, id)
    local definition = byId[id]
    if not definition then
        return false, "未知技能"
    end
    local reason = Skills.GetUnlockReason(battle.skillLevels, definition, battle.bestNight)
    if reason then
        return false, reason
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
    return true, "节点已点亮"
end

function Skills.GetQuickCost(kind, level)
    level = math.max(0, math.floor(tonumber(level) or 0))
    local definition = OriginalData.QuickUpgrade[kind]
    if definition and definition.costs[level + 1] then
        return definition.costs[level + 1]
    end
    if kind == "damage" then
        return math.floor(level * 0.75 + 0.5) + 1
    end
    return math.floor(level * 0.8 + 0.5) + 3
end

function Skills.TryQuickUpgrade(battle, kind)
    local definition = OriginalData.QuickUpgrade[kind]
    if not definition then
        return false, "未知强化"
    end
    local field = kind == "damage" and "quickDamageLevel" or "quickWallLevel"
    local level = math.max(0, math.floor(tonumber(battle[field]) or 0))
    if level >= definition.maxLevel then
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
