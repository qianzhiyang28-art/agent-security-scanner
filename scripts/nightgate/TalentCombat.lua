-- Maps every upgrade-tree / prestige talent onto a live combat stat and a
-- battle probe. Tests must compare before/after combat numbers, not just config.

local TalentCombat = {}
local Config = require("nightgate.Config")
local WallData = require("nightgate.OriginalWallData")

local function identity(value)
    return value
end

local function percent(value)
    return value / 100
end

local STAT_FIELDS = {
    [3] = { field = "wallDefense", convert = identity, combat = "wallDefense" },
    [4] = { field = "crit", convert = percent, combat = "crit" },
    [5] = { field = "critDamage", convert = percent, combat = "critDamage" },
    [7] = { field = "wallDodge", convert = percent, combat = "wallDodge" },
    [8] = { field = "allDamageBonus", convert = percent, combat = "damageMultiplier" },
    [9] = { field = "wallRegen", convert = identity, combat = "wallRegen" },
    [13] = { field = "projectilePoints", convert = identity, combat = "projectileExtra" },
    [15] = { field = "projectileSizeBonus", convert = percent, combat = "projectileSize" },
    [16] = { field = "projectilePenetration", convert = percent, combat = "penetration" },
    [17] = { field = "projectileRadiusBonus", convert = percent, combat = "radius" },
    [24] = { field = "cursorBase", convert = identity, combat = "cursorDamage" },
    [26] = { field = "cursorCrit", convert = percent, combat = "cursorCrit" },
    [27] = { field = "cursorCritDamage", convert = percent, combat = "cursorCritDamage" },
    [28] = { field = "cursorRadiusBonus", convert = percent, combat = "cursorRadius" },
    [29] = { field = "cursorCooldownReduction", convert = percent, combat = "cursorInterval" },
    [30] = { field = "cursorDoubleChance", convert = percent, combat = "cursorDoubleChance" },
    [31] = { field = "archerDamage", convert = identity, combat = "archerDamage" },
    [32] = { field = "archerCooldownReduction", convert = percent, combat = "archerInterval" },
    [33] = { field = "archerCount", convert = identity, combat = "archerCount" },
    [34] = { field = "archerBerserkChance", convert = percent, combat = "archerBerserkChance" },
    [35] = { field = "archerBossBonus", convert = percent, combat = "archerBossBonus" },
    [46] = { field = "heroDamage", convert = identity, combat = "heroDamage" },
    [47] = { field = "heroCooldownReduction", convert = percent, combat = "heroInterval" },
    [48] = { field = "heroMagicSkillDamage", convert = identity, combat = "heroSkillDamage" },
    [49] = { field = "heroHolySkillDamage", convert = identity, combat = "heroSkillDamage" },
    [50] = { field = "heroNatureSkillDamage", convert = identity, combat = "heroSkillDamage" },
    [52] = { field = "wallFlat", convert = identity, combat = "wallMax" },
    [54] = { field = "randomCursorEnabled", convert = identity, combat = "randomCursorEnabled" },
    [55] = { field = "randomCursorCooldownReduction", convert = percent, combat = "randomCursorInterval" },
    [56] = { field = "randomCursorCount", convert = identity, combat = "randomCursorCount" },
    [57] = { field = "cursorChestChance", convert = percent, combat = "cursorChestChance" },
    [58] = { field = "goldDropFlat", convert = identity, combat = "goldDrop" },
    [59] = { field = "extraCrystalMonsters", convert = identity, combat = "extraCrystalMonsters" },
    [60] = { field = "materialDoubleChance", convert = percent, combat = "materialDoubleChance" },
    [61] = { field = "crystalQualityChance", convert = percent, combat = "crystalQualityChance" },
    [63] = { field = "normalCrystalChance", convert = percent, combat = "normalCrystalChance" },
    [64] = { field = "goldSettlementBonus", convert = identity, combat = "goldSettlementBonus" },
    [65] = { field = "crystalSettlementBonus", convert = identity, combat = "crystalSettlementBonus" },
    [66] = { field = "dragonAssist", convert = identity, combat = "dragonAssist" },
    [69] = { field = "archerEileenPassiveUnlocked", convert = function(v) return v > 0 and 1 or 0 end, combat = "eileenPassive" },
    [70] = { field = "archerMiaUnlocked", convert = function(v) return v > 0 and 1 or 0 end, combat = "miaUnlocked" },
    [71] = { field = "explosiveArrowUnlocked", convert = function(v) return v > 0 and 1 or 0 end, combat = "explosiveArrow" },
}

local UNLOCK_ATTRIBUTES = {
    [37] = true, [38] = true, [39] = true, [40] = true,
    [41] = true, [42] = true, [43] = true, [44] = true, [45] = true,
}

function TalentCombat.IsUnlockAttribute(attribute)
    return UNLOCK_ATTRIBUTES[attribute] == true
end

function TalentCombat.GetMapping(attribute)
    return STAT_FIELDS[attribute]
end

function TalentCombat.ExpectedDelta(definition, levelIndex)
    levelIndex = math.max(1, math.floor(tonumber(levelIndex) or 1))
    local raw = tonumber(definition.values[levelIndex]) or 0
    if TalentCombat.IsUnlockAttribute(definition.attribute) then
        return raw
    end
    local mapping = STAT_FIELDS[definition.attribute]
    if not mapping then
        return nil
    end
    return mapping.convert(raw)
end

function TalentCombat.ReadStat(stats, definition)
    local attribute = definition.attribute
    local target = tonumber(definition.effectTarget) or 0
    if TalentCombat.IsUnlockAttribute(attribute) then
        return stats.heroUnlocks[attribute] and 1 or 0
    end
    if attribute == 4 then
        if target == 1 then return stats.archerCrit end
        if target == 2 then return stats.heroCrit end
        return stats.globalCrit
    elseif attribute == 5 then
        if target == 1 then return stats.archerCritDamage end
        if target == 2 then return stats.heroCritDamage end
        return stats.globalCritDamage
    elseif attribute == 15 then
        if target == 1 then return stats.archerProjectileSizeBonus end
        if target == 2 then return stats.heroProjectileSizeBonus end
        return stats.projectileSizeBonus
    elseif attribute == 16 then
        if target == 1 then return stats.archerPenetration end
        if target == 2 then return stats.heroPenetration end
        return stats.projectilePenetration
    elseif attribute == 17 then
        if target == 1 then return stats.archerRadiusBonus end
        if target == 2 then return stats.heroRadiusBonus end
        return stats.projectileRadiusBonus
    elseif attribute == 48 then
        return stats.heroSkillDamageByAttribute[48]
    elseif attribute == 49 then
        return stats.heroSkillDamageByAttribute[49]
    elseif attribute == 50 then
        return stats.heroSkillDamageByAttribute[50]
    elseif attribute == 69 then
        return stats.archerEileenPassiveUnlocked and 1 or 0
    elseif attribute == 70 then
        return stats.archerMiaUnlocked and 1 or 0
    elseif attribute == 71 then
        return stats.explosiveArrowUnlocked and 1 or 0
    end
    local mapping = STAT_FIELDS[attribute]
    if not mapping then
        return nil
    end
    if mapping.field == "crit" or mapping.field == "critDamage" then
        return nil
    end
    return stats[mapping.field]
end

function TalentCombat.ReadCombat(battle, definition)
    local stats = battle:GetStats()
    local attribute = definition.attribute
    local target = tonumber(definition.effectTarget) or 0
    if attribute == 24 then
        return stats.cursorBase * stats.damageMultiplier
    elseif attribute == 29 then
        return battle:GetCursorInterval(stats)
    elseif attribute == 28 then
        return stats.cursorRadius
    elseif attribute == 31 then
        return stats.archerDamage * stats.damageMultiplier
    elseif attribute == 32 then
        return battle:GetArcherInterval(stats)
    elseif attribute == 33 then
        return stats.archerCount
    elseif attribute == 46 then
        return (4 + stats.heroDamage) * stats.damageMultiplier
    elseif attribute == 47 then
        return battle:GetHeroInterval({ interval = 0.5 }, stats)
    elseif attribute == 52 then
        return stats.wallMax
    elseif attribute == 8 then
        return stats.damageMultiplier
    elseif attribute == 3 then
        return math.max(1, 4 - stats.wallDefense)
    elseif attribute == 58 then
        return 1 + (stats.goldDropFlat or 0)
    elseif attribute == 4 then
        if target == 1 then return stats.archerCrit end
        if target == 2 then return stats.heroCrit end
        return stats.cursorCrit
    elseif attribute == 16 then
        if target == 1 then return stats.archerPenetration end
        if target == 2 then return stats.heroPenetration end
        return stats.projectilePenetration
    elseif attribute == 15 then
        if target == 1 then return 1 + stats.archerProjectileSizeBonus end
        if target == 2 then return 1 + stats.heroProjectileSizeBonus end
        return 1 + stats.projectileSizeBonus
    elseif attribute == 17 then
        if target == 1 then
            return (Config.ARCHER.range or 6) * WallData.pixelsPerWorldUnit
                * (1 + stats.archerRadiusBonus)
        end
        if target == 2 then
            return 7 * WallData.pixelsPerWorldUnit * (1 + stats.heroRadiusBonus)
        end
        return stats.cursorRadius
    elseif attribute == 57 then
        return stats.cursorChestChance
    elseif attribute == 13 then
        return stats.projectileExtraCount + stats.projectileExtraChance
    elseif attribute == 48 or attribute == 49 or attribute == 50 then
        return (12 + (stats.heroSkillDamageByAttribute[attribute] or 0)) * stats.damageMultiplier
    end
    return TalentCombat.ReadStat(stats, definition)
end

TalentCombat.PRESTIGE = {
    goldGainBonus = { field = "goldGainBonus", convert = percent },
    allDamageBonus = { field = "allDamageBonus", convert = percent, combat = "damageMultiplier" },
    cursorBase = { field = "cursorBase", convert = identity, combat = "cursorDamage" },
    archerDamage = { field = "archerDamage", convert = identity, combat = "archerDamage" },
    wallFlat = { field = "wallFlat", convert = identity, combat = "wallMax" },
    wallDefense = { field = "wallDefense", convert = identity },
    wallDodge = { field = "wallDodge", convert = percent },
    goldSettlementBonus = { field = "goldSettlementBonus", convert = identity },
    crystalSettlementBonus = { field = "crystalSettlementBonus", convert = identity },
    cursorRadiusBonus = { field = "cursorRadiusBonus", convert = percent, combat = "cursorRadius" },
    extraCrystalMonsters = { field = "extraCrystalMonsters", convert = identity },
    dragonAssist = { field = "dragonAssist", convert = identity },
}

function TalentCombat.ReadPrestigeStat(stats, definition)
    local mapping = TalentCombat.PRESTIGE[definition.effect]
    if not mapping then
        return nil
    end
    if mapping.combat == "damageMultiplier" then
        return stats.damageMultiplier
    elseif mapping.combat == "cursorDamage" then
        return stats.cursorBase * stats.damageMultiplier
    elseif mapping.combat == "archerDamage" then
        return stats.archerDamage * stats.damageMultiplier
    elseif mapping.combat == "wallMax" then
        return stats.wallMax
    elseif mapping.combat == "cursorRadius" then
        return stats.cursorRadius
    end
    return stats[mapping.field]
end

function TalentCombat.ExpectedPrestigeDelta(definition, levelIndex)
    levelIndex = math.max(1, math.floor(tonumber(levelIndex) or 1))
    local raw = tonumber(definition.values[levelIndex]) or 0
    local mapping = TalentCombat.PRESTIGE[definition.effect]
    if not mapping then
        return nil
    end
    return mapping.convert(raw)
end

return TalentCombat
