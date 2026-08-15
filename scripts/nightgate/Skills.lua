local Skills = {}

Skills.Definitions = {
    {
        id = "arrow_mastery",
        name = "箭术精通",
        description = "英雄射速与伤害提升",
        icon = "image/nightgate/skills/enemyshoot2.png",
        color = { 33, 189, 174, 255 },
    },
    {
        id = "frost_seal",
        name = "寒霜刻印",
        description = "霜爆伤害与冻结时间提升",
        icon = "image/nightgate/skills/ice_chunk_mid_03.png",
        color = { 83, 211, 255, 255 },
    },
    {
        id = "holy_ward",
        name = "圣墙誓约",
        description = "城墙上限与圣盾治疗提升",
        icon = "image/nightgate/skills/holy_devotion_sword_48x48.png",
        color = { 255, 225, 126, 255 },
    },
    {
        id = "soul_harvest",
        name = "灵魂收割",
        description = "击杀金币与过夜奖励提升",
        icon = "image/nightgate/skills/res_48.png",
        color = { 181, 112, 255, 255 },
    },
}

Skills.MAX_LEVEL = 5

function Skills.GetLevel(levels, id)
    return math.max(0, math.min(Skills.MAX_LEVEL, tonumber(levels[id]) or 0))
end

function Skills.GetCost(levels, id)
    local level = Skills.GetLevel(levels, id)
    if level >= Skills.MAX_LEVEL then
        return 0
    end
    return 40 + level * 55
end

function Skills.GetStats(levels)
    local arrows = Skills.GetLevel(levels, "arrow_mastery")
    local frost = Skills.GetLevel(levels, "frost_seal")
    local ward = Skills.GetLevel(levels, "holy_ward")
    local souls = Skills.GetLevel(levels, "soul_harvest")
    return {
        heroDamage = 1.0 + arrows * 0.16,
        heroAttackSpeed = 1.0 + arrows * 0.09,
        frostDamage = 1.0 + frost * 0.24,
        frostDuration = 2.8 + frost * 0.55,
        wallMax = 260 + ward * 55,
        wardHeal = 62 + ward * 24,
        goldMultiplier = 1.0 + souls * 0.12,
        nightBonus = 20 + souls * 14,
    }
end

function Skills.TryUpgrade(battle, id)
    local current = Skills.GetLevel(battle.skillLevels, id)
    if current >= Skills.MAX_LEVEL then
        return false, "已满级"
    end
    local cost = Skills.GetCost(battle.skillLevels, id)
    if battle.gold < cost then
        return false, "金币不足"
    end
    local oldStats = Skills.GetStats(battle.skillLevels)
    battle.gold = battle.gold - cost
    battle.skillLevels[id] = current + 1
    local newStats = Skills.GetStats(battle.skillLevels)
    if newStats.wallMax > oldStats.wallMax then
        battle.wallHP = math.min(newStats.wallMax, battle.wallHP + (newStats.wallMax - oldStats.wallMax))
    end
    battle.dirtySave = true
    return true, "升级成功"
end

return Skills
