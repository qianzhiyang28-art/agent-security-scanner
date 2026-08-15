local Battle = require("nightgate.Battle")
local Config = require("nightgate.Config")
local Equipment = require("nightgate.Equipment")
local Skills = require("nightgate.Skills")

local SelfTest = {}

local function expect(condition, message)
    if not condition then
        error(message, 2)
    end
end

local function closeTo(actual, expected)
    return math.abs(actual - expected) < 0.0001
end

function SelfTest.Run()
    local passed = 0
    local function check(condition, message)
        expect(condition, message)
        passed = passed + 1
    end

    check(#Skills.Definitions == 78, "技能树节点数量必须为78")
    check(#Config.LEVELS == 32, "原作夜数必须为32")
    check(#Config.EQUIPMENT_ORDER == 60, "装备配置记录必须为60")

    local allNightsSpawnFromCenter = true
    for night = 1, #Config.LEVELS do
        local nightBattle = Battle.New({ nextNight = night, bestNight = 32 })
        nightBattle:SetArena(100, 50, 400)
        nightBattle:StartNight()
        if not nightBattle:SpawnEnemy() or #nightBattle.enemies ~= 1 then
            allNightsSpawnFromCenter = false
            break
        end
        local enemy = nightBattle.enemies[1]
        local centerX, centerY = 300, 250
        local startsAtCenter = math.abs(enemy.x - centerX) <= 9.01 and math.abs(enemy.y - centerY) <= 9.01
        local targetsWall = enemy.tx == 124 or enemy.tx == 476 or enemy.ty == 74 or enemy.ty == 426
        if not startsAtCenter or not targetsWall or enemy.side < 1 or enemy.side > 4 then
            allNightsSpawnFromCenter = false
            break
        end
    end
    check(allNightsSpawnFromCenter, "全部32夜都必须从中心出怪并向四面墙之一移动")

    local levels = {}
    local root = Skills.GetDefinition("0_0_0")
    local firstChild = Skills.GetDefinition("1_1_1")
    check(Skills.GetNodeState(levels, root, 1) == "available", "根节点初始应可点亮")
    check(Skills.GetNodeState(levels, firstChild, 1) == "locked", "未满足前置时子节点应锁定")
    levels["0_0_0"] = 1
    check(Skills.GetNodeState(levels, firstChild, 1) == "available", "前置达到1级后子节点应点亮为可用")
    levels["1_1_1"] = 1
    check(Skills.GetNodeState(levels, firstChild, 1) == "owned", "购买后节点应保持点亮")
    levels["1_1_1"] = #firstChild.costs
    check(Skills.GetNodeState(levels, firstChild, 1) == "maxed", "满级节点应显示满级点亮")

    local gated = Skills.GetDefinition("3_1_1")
    check(Skills.GetNodeState(levels, gated, 2) == "locked", "通关夜数不足时英雄节点应锁定")
    check(Skills.GetNodeState(levels, gated, 3) == "available", "守过第3晚后英雄节点应可用")
    local multiParent = Skills.GetDefinition("3_3_1")
    levels["3_2_1"] = 1
    levels["3_2_2"] = 0
    check(Skills.GetNodeState(levels, multiParent, 11) == "locked", "多前置缺一时节点应锁定")
    levels["3_2_2"] = 1
    check(Skills.GetNodeState(levels, multiParent, 11) == "available", "多前置全部满足后节点应可用")
    local maxedLevels = {}
    for index = 1, #Skills.Definitions do
        maxedLevels[Skills.Definitions[index].id] = #Skills.Definitions[index].costs
    end
    local allReachable = true
    for index = 1, #Skills.Definitions do
        if not Skills.IsUnlocked(maxedLevels, Skills.Definitions[index], 32) then
            allReachable = false
            break
        end
    end
    check(allReachable, "全部78个节点在满足前置和夜数后必须可达")
    check(Skills.IsUnlocked({ ["1_2_1"] = 3 }, Skills.GetDefinition("1_3_1"), 32), "前置满级应满足高于前置上限的原表解锁条件")

    local upgradeBattle = Battle.New({ gold = 3, bestNight = 1 })
    check(upgradeBattle:TryUpgrade("0_0_0") == true, "有足够金币应能点亮根节点")
    check(upgradeBattle.gold == 0 and upgradeBattle.skillLevels["0_0_0"] == 1, "点亮应扣除原表金币并写入等级")

    local equipBattle = Battle.New({
        inventory = { { id = 1000, level = 0 }, { id = 1000, level = 0 }, { id = 2000, level = 0 } },
        equipmentShards = 10,
    })
    check(equipBattle:EquipInventoryItem(3, 1) == true, "箭矢应能自动装配")
    check(Equipment.GetEquipped(equipBattle, 1, "captain", 2).id == 2000, "箭矢必须进入队长第2槽")
    check(equipBattle:QuickMergeEquipment() == true, "两件相同种类品质装备应可一键合成")
    check(#equipBattle.inventory == 1 and equipBattle.inventory[1].id == 1001, "黑木弓应合成为下一品质1001")
    check(equipBattle:EquipInventoryItem(1, 1) == true, "弓应能自动装配")
    check(Equipment.GetEquipped(equipBattle, 1, "captain", 1).id == 1001, "弓必须进入队长第1槽")
    check(equipBattle:StrengthenEquipment(1, "captain", 1) == true, "有碎片时装备应可强化")
    check(Equipment.GetEquipped(equipBattle, 1, "captain", 1).level == 1 and equipBattle.equipmentShards == 9, "0到1级应消耗原表1碎片")

    local recycleBattle = Battle.New({ inventory = { { id = 1000 }, { id = 1001 } } })
    check(recycleBattle:RecycleInventory() == true, "背包装备应可批量分解")
    check(recycleBattle.equipmentShards == 9 and #recycleBattle.inventory == 0, "普通与精良分解应按原表获得3+6碎片")

    local statsBattle = Battle.New({ equipment = { [1] = { captain = { [1] = { id = 1000 } } } } })
    local stats = statsBattle:GetStats()
    check(closeTo(stats.damageMultiplier, 1.2), "黑木弓所有伤害+20%应进入战斗属性")
    check(closeTo(stats.globalCrit, 0.02), "黑木弓暴击率+2%应进入战斗属性")

    local migrated = Battle.New({ inventory = { 1, 2 } })
    check(migrated.inventory[1].id == 1000 and migrated.inventory[2].id == 2000, "旧版存档装备编号应自动迁移")

    return "PASS " .. tostring(passed) .. " checks"
end

return SelfTest
