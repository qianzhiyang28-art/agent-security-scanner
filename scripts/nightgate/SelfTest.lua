local Battle = require("nightgate.Battle")
local Config = require("nightgate.Config")
local Equipment = require("nightgate.Equipment")
local Skills = require("nightgate.Skills")
local Prestige = require("nightgate.Prestige")
local UIData = require("nightgate.OriginalUIData")
local MapData = require("nightgate.OriginalMapData")
local WallData = require("nightgate.OriginalWallData")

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
    check(#Config.LEVELS == 30, "原作普通战役必须为30夜")
    check(Config.FINAL_NIGHT_LEVEL.id == 10999, "最终之夜必须使用原表10999关卡")
    check(Config.TEST_LEVEL.id == 99999, "内部测试关必须与正式进度隔离")
    check(#Config.HEROES == 9, "英雄表必须包含原作9名英雄")
    local finalDifficultyCount = 0
    for difficulty = 0, Config.MAX_FINAL_DIFFICULTY do
        if Config.FINAL_NIGHT_DIFFICULTIES[difficulty] then finalDifficultyCount = finalDifficultyCount + 1 end
    end
    check(finalDifficultyCount == 6, "最终之夜必须包含0到5共6档难度")
    check(#Config.EQUIPMENT_ORDER == 60, "装备配置记录必须为60")
    check(UIData.designWidth == 1920 and UIData.designHeight == 1080, "原版UI设计分辨率必须为1920x1080")
    check(UIData.arena.x == 462 and UIData.arena.y == 31 and UIData.arena.size == 996, "战场必须使用原版固定矩形")
    check(#UIData.characterRows == 8, "装备页必须显示四墙队长与英雄共8行")
    check(#MapData.decorations == 81, "战场必须装载原版地图prefab中的81个装饰实例")
    local wallPositionsComplete = true
    for side = 1, 4 do
        wallPositionsComplete = wallPositionsComplete and #WallData.positions[side] == 52
    end
    check(wallPositionsComplete, "四面墙必须各使用原版prefab的52个守军站位")
    check(closeTo(WallData.heroes[1][2], 11.65) and closeTo(WallData.heroes[4][1], -10.956), "英雄必须使用原版四面墙HeroPos坐标")
    local positionedSkills = 0
    local allSkillsPositioned = true
    for index = 1, #Skills.Definitions do
        if UIData.skillPositions[Skills.Definitions[index].id] then
            positionedSkills = positionedSkills + 1
        else
            allSkillsPositioned = false
        end
    end
    check(positionedSkills == 78 and allSkillsPositioned, "全部78个技能节点必须使用原版prefab坐标")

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
        local targetsWall = enemy.tx == 182 or enemy.tx == 418 or enemy.ty == 132 or enemy.ty == 368
        if not startsAtCenter or not targetsWall or enemy.side < 1 or enemy.side > 4 then
            allNightsSpawnFromCenter = false
            break
        end
    end
    check(allNightsSpawnFromCenter, "全部30个普通夜都必须从中心出怪并向四面墙之一移动")

    local lateContentValid = true
    for night = 11, Config.CAMPAIGN_NIGHT_COUNT do
        local level = Config.LEVELS[night]
        if not level or #level.waves == 0 or not Config.LEVEL_DROPS[level.dropDay] then
            lateContentValid = false
            break
        end
        for waveIndex = 1, #level.waves do
            local wave = Config.MONSTER_WAVES[level.waves[waveIndex]]
            if not wave or #wave.monsterIds == 0 then
                lateContentValid = false
                break
            end
            for monsterIndex = 1, #wave.monsterIds do
                if not Config.MONSTERS[wave.monsterIds[monsterIndex]] then lateContentValid = false end
            end
        end
    end
    check(lateContentValid, "第11到30夜必须具有完整波次、怪物与掉落引用")

    local levels = {}
    local root = Skills.GetDefinition("0_0_0")
    local firstChild = Skills.GetDefinition("1_1_1")
    local function revealedCount(currentLevels)
        local count = 0
        for index = 1, #Skills.Definitions do
            if Skills.IsRevealed(currentLevels, Skills.Definitions[index]) then count = count + 1 end
        end
        return count
    end
    check(revealedCount(levels) == 1, "技能树开局只能看见中央根节点，不能提前显示其他77个节点")
    check(Skills.IsRevealed(levels, root), "技能树初始必须只显露中央根节点")
    check(not Skills.IsRevealed(levels, firstChild), "中央根节点未点亮前第一圈分支必须完全隐藏")
    check(Skills.GetNodeState(levels, root, 1) == "available", "根节点初始应可点亮")
    check(Skills.GetNodeState(levels, firstChild, 1) == "locked", "未满足前置时子节点应锁定")
    levels["0_0_0"] = 1
    check(revealedCount(levels) == 5, "点亮中央根节点后只能显露与其直连的四个第一圈节点")
    check(Skills.IsRevealed(levels, firstChild), "中央根节点点亮后必须显露直接相连的第一圈分支")
    check(not Skills.IsRevealed(levels, Skills.GetDefinition("1_2_1")), "未点亮第一圈分支时更深节点必须保持隐藏")
    check(Skills.GetNodeState(levels, firstChild, 1) == "available", "前置达到1级后子节点应点亮为可用")
    levels["1_1_1"] = 1
    check(revealedCount(levels) == 8, "点亮单条第一圈分支后只能新增该分支的三个直接子节点")
    check(Skills.IsRevealed(levels, Skills.GetDefinition("1_2_1")), "点亮一条分支后只能继续显露它的直接子节点")
    check(not Skills.IsRevealed(levels, Skills.GetDefinition("1_3_1")), "分支不得越级显示隔代节点")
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
    check(revealedCount(maxedLevels) == 78, "完全点亮技能树后必须显露全部78个节点")
    local allReachable = true
    for index = 1, #Skills.Definitions do
        if not Skills.IsUnlocked(maxedLevels, Skills.Definitions[index], 32) then
            allReachable = false
            break
        end
    end
    check(allReachable, "全部78个节点在满足前置和夜数后必须可达")
    check(Skills.IsUnlocked({ ["1_2_1"] = 3 }, Skills.GetDefinition("1_3_1"), 32), "前置满级应满足高于前置上限的原表解锁条件")

    local lateHeroNodes = { "3_2_12", "3_2_13", "3_2_21", "3_2_22", "3_2_23" }
    local lateHeroGateValid = true
    for index = 1, #lateHeroNodes do
        local testLevels = {}
        for definitionIndex = 1, #Skills.Definitions do
            local definition = Skills.Definitions[definitionIndex]
            testLevels[definition.id] = definition.id == lateHeroNodes[index] and 0 or #definition.costs
        end
        local definition = Skills.GetDefinition(lateHeroNodes[index])
        if Skills.GetNodeState(testLevels, definition, 10) ~= "locked" or Skills.GetNodeState(testLevels, definition, 11) ~= "available" then
            lateHeroGateValid = false
            break
        end
    end
    check(lateHeroGateValid, "五个后期英雄节点必须在第11夜按原表开放")

    local heroLevels = { ["3_1_1"] = 1, ["3_2_1"] = 1, ["3_2_11"] = 1, ["3_2_12"] = 1 }
    local unlockedHeroes = Skills.GetUnlockedHeroes(heroLevels)
    check(#unlockedHeroes == 4, "已购买的四个英雄解锁节点必须生成四名可用英雄")
    local heroBattle = Battle.New({ skillLevels = heroLevels, bestNight = 11 })
    check(heroBattle:GetHeroForSide(4) and heroBattle:GetHeroForSide(4).name == "野性祭司", "后期英雄必须能实际分配到四墙战斗")

    local lockedRosterBattle = Battle.New({ inventory = { { id = 2000 } } })
    check(lockedRosterBattle:GetStats().archerCount == 0 and not lockedRosterBattle:IsArcherUnlocked(), "新存档不得默认赠送弓箭手")
    local allArcherSidesLocked = true
    for side = 1, 4 do
        allArcherSidesLocked = allArcherSidesLocked and lockedRosterBattle:GetArcherCountForSide(side) == 0
    end
    check(allArcherSidesLocked, "未点亮弓箭节点时四面墙都不得出现弓箭手")
    lockedRosterBattle.enemies = { { dead = false, side = 1, x = 300, y = 200, tx = 300, ty = 100, boss = false } }
    lockedRosterBattle:ShootSide(1)
    check(#lockedRosterBattle.projectiles == 0, "未点亮弓箭节点时战斗后台不得发射箭矢")
    check(lockedRosterBattle:EquipInventoryItem(1, 1) == false and #lockedRosterBattle.inventory == 1, "弓箭手未解锁时队长装备槽必须保持锁定")
    check(not lockedRosterBattle:IsRoleUnlocked(1, "hero"), "未购买英雄节点时英雄装备槽必须保持锁定")

    local archerBattle = Battle.New({ skillLevels = { ["4_1_1"] = 1 } })
    check(archerBattle:GetStats().archerCount == 8 and archerBattle:IsArcherUnlocked(), "弓箭节点4_1_1一级必须按原表解锁总计8名弓箭手")
    check(#archerBattle:GetUnlockedArchers() == 1 and archerBattle:GetArcherForSide(1).id == 20001, "首批弓箭手只能使用原表默认队长艾琳")
    local firstArcherDistributionValid = true
    for side = 1, 4 do
        firstArcherDistributionValid = firstArcherDistributionValid and archerBattle:GetArcherCountForSide(side) == 2
    end
    check(firstArcherDistributionValid, "首级8名弓箭手必须均分到四面墙各2名")
    archerBattle.enemies = { { dead = false, side = 1, x = 300, y = 200, tx = 300, ty = 100, boss = false } }
    archerBattle:ShootSide(1)
    check(#archerBattle.projectiles == 2, "解锁首级弓箭手后单面必须按2名守军发射箭矢")
    local archerRosterBattle = Battle.New({
        skillLevels = { ["4_1_1"] = 1, ["4_4_3"] = 1, ["4_4_31"] = 1, ["4_5_2"] = 1 },
        selectedArchers = { [3] = 20002 },
    })
    local archerRosterStats = archerRosterBattle:GetStats()
    check(#archerRosterBattle:GetUnlockedArchers() == 2 and archerRosterBattle:GetArcherForSide(3).id == 20002, "米娅必须由属性70节点独立解锁并可按城墙选择")
    check(archerRosterStats.archerEileenPassiveUnlocked and archerRosterStats.archerMiaUnlocked and archerRosterStats.explosiveArrowUnlocked, "艾琳被动、米娅和爆炸箭必须保持三个独立解锁状态")
    check(archerRosterBattle:CycleArcher(1) and archerRosterBattle:GetArcherForSide(1).id == 20002, "队长头像必须能在已解锁的艾琳与米娅之间切换")
    local unevenArcherBattle = Battle.New({ skillLevels = { ["4_1_1"] = 3, ["4_2_1"] = 3, ["4_3_1"] = 1 } })
    local distributedTotal, minSide, maxSide = 0, math.huge, 0
    for side = 1, 4 do
        local count = unevenArcherBattle:GetArcherCountForSide(side)
        distributedTotal = distributedTotal + count
        minSide = math.min(minSide, count)
        maxSide = math.max(maxSide, count)
    end
    check(distributedTotal == 75 and maxSide - minSide <= 1, "非4倍数弓箭手总数必须无重复地均匀分配到四墙")

    local postTen = Battle.New({ nextNight = 10, bestNight = 9 })
    postTen.night = 10
    postTen.activeMode = "campaign"
    postTen:FinishVictory()
    check(postTen.nextNight == 11 and postTen.bestNight == 10, "通关第10夜必须连续推进到第11夜")
    check(postTen.state == "victory" and postTen:DismissResult() and postTen.state == "home", "胜利结算窗必须可返回升级页")

    local campaignEnd = Battle.New({ nextNight = 30, bestNight = 29 })
    campaignEnd.night = 30
    campaignEnd.activeMode = "campaign"
    campaignEnd:FinishVictory()
    check(not campaignEnd:IsFinalNightUnlocked() and campaignEnd.nextNight == 30, "最终之夜必须由原作转生仪式解锁，而非直接通关第30夜")

    local prestigeBattle = Battle.New({
        bestNight = 10, nextNight = 11, gold = 123, crystals = 17, equipmentShards = 9,
        quickDamageLevel = 3, quickWallLevel = 2, skillLevels = { ["1_1_1"] = 1 },
        inventory = { { id = 1000 } },
    })
    check(Prestige.CalculateReward(10) == 4 and Prestige.CalculateReward(20) == 7
        and Prestige.CalculateReward(30) == 10, "转生点必须随本轮坚持夜数单调提高")
    check(prestigeBattle:CanPrestige(), "完成第10夜后必须满足转生条件")
    check(prestigeBattle:PerformPrestige(), "满足条件时必须可以执行转生")
    check(prestigeBattle.prestigeCount == 1 and prestigeBattle.prestigeMilestone == 10
        and prestigeBattle:IsFinalNightUnlocked(), "转生后必须永久记录第10夜祝福并解锁最终之夜")
    check(prestigeBattle.prestigePoints == 4 and prestigeBattle.prestigePointsTotal == 4,
        "完成第10夜转生必须获得4点可消费转生点")
    check(prestigeBattle.gold == 6 and prestigeBattle.crystals == 0 and prestigeBattle.equipmentShards == 0
        and #prestigeBattle.inventory == 0 and next(prestigeBattle.skillLevels) == nil
        and prestigeBattle.quickDamageLevel == 0 and prestigeBattle.quickWallLevel == 0 and prestigeBattle.nextNight == 1,
        "转生必须重置普通成长并携带6枚基础金币，避免第一夜卡死")
    check(prestigeBattle:TryUpgrade("0_0_0"), "转生后基础金币必须足够重新点亮普通技能树根节点")

    local function prestigeRevealedCount(levels)
        local count = 0
        for index = 1, #Prestige.Definitions do
            if Prestige.IsRevealed(levels, Prestige.Definitions[index]) then count = count + 1 end
        end
        return count
    end
    check(prestigeRevealedCount(prestigeBattle.prestigeLevels) == 1,
        "转生技能树初始只能显示中央黄金火种")
    check(prestigeBattle:TryPrestigeUpgrade("p_root") and prestigeBattle.prestigePoints == 3 and prestigeBattle.gold == 3,
        "点亮黄金火种必须消耗1转生点，且不能伪装成即时补发金币")
    check(prestigeRevealedCount(prestigeBattle.prestigeLevels) == 5,
        "点亮转生树中央节点后只能显示四条第一层分支")
    check(prestigeBattle:TryPrestigeUpgrade("p_power") and prestigeBattle:TryPrestigeUpgrade("p_wall"),
        "转生点必须可以点亮伤害与城墙两条永久分支")
    local prestigeStats = prestigeBattle:GetStats()
    check(closeTo(prestigeStats.damageMultiplier, 1.08) and prestigeStats.wallMax == 130
        and closeTo(prestigeStats.goldGainBonus, 0.20), "已点亮的转生伤害、城墙与金币获取节点必须进入战斗属性")
    check(prestigeStats.goldSettlementBonus == 50 and prestigeStats.crystalSettlementBonus == 50
        and prestigeStats.extraCrystalMonsters == 2 and closeTo(prestigeStats.wallDodge, 0),
        "第10夜转生必须结算原作前三项永久祝福，但不能提前获得第20夜属性")
    local supplyStats = Battle.New({ prestigeCount = 1, prestigeMilestone = 10,
        prestigeLevels = { p_root = 1, p_supply = 1 } }):GetStats()
    check(closeTo(supplyStats.goldGainBonus, 0.50) and Prestige.GetStartingGold({ p_supply = 4 }) == 0,
        "开拓储备每级必须增加30%金币获取，不得继续增加或补发开局金币")
    prestigeBattle.bestNight = 20
    check(prestigeBattle:CanPrestige() and prestigeBattle:PerformPrestige(), "达到条件后必须允许重复转生")
    check(prestigeBattle.prestigeCount == 2 and prestigeBattle.prestigePoints == 8
        and prestigeBattle.prestigePointsTotal == 11 and prestigeBattle.prestigeMilestone == 20 and prestigeBattle.gold == 6,
        "第二次转生必须累加夜数奖励、基础金币并将永久祝福提升到第20夜")
    check(Prestige.GetLevel(prestigeBattle.prestigeLevels, "p_power") == 1
        and closeTo(prestigeBattle:GetStats().damageMultiplier, 1.08), "重复转生不得清除已点亮的转生技能")
    local tierTwentyStats = prestigeBattle:GetStats()
    check(closeTo(tierTwentyStats.wallDodge, 0.10) and closeTo(tierTwentyStats.cursorDoubleChance, 0.10)
        and closeTo(tierTwentyStats.cursorRadiusBonus, 0.15) and closeTo(tierTwentyStats.archerBerserkChance, 0),
        "第20夜转生必须追加闪避、双击和指针范围，但不能提前获得第30夜属性")

    local tierThirtyStats = Battle.New({ prestigeCount = 1, prestigeMilestone = 30 }):GetStats()
    check(closeTo(tierThirtyStats.archerBerserkChance, 0.05) and closeTo(tierThirtyStats.archerBossBonus, 0.50)
        and tierThirtyStats.dragonAssist == 1, "第30夜转生必须结算狂暴、Boss增伤与古龙助战")

    local legacyPrestige = Battle.New({ prestigeCount = 1, gold = 0 })
    check(legacyPrestige.prestigePoints == 5 and Prestige.GetLevel(legacyPrestige.prestigeLevels, "p_root") == 1
        and legacyPrestige.prestigeMilestone == 10 and legacyPrestige.gold == 6,
        "旧版已转生存档必须迁移补偿点数、中央节点、第10夜祝福与开局金币")

    local freshSaveBattle = Battle.New({
        prestigeCount = 2, prestigePoints = 9, prestigePointsTotal = 15, prestigeLevels = { p_root = 1, p_power = 2 },
        gold = 99, crystals = 8, equipmentShards = 4, bestNight = 20, skillLevels = { ["1_1_1"] = 2 },
    })
    freshSaveBattle:StartNewSave()
    check(freshSaveBattle.prestigeCount == 0 and freshSaveBattle.prestigeMilestone == 0
        and freshSaveBattle.gold == 3 and freshSaveBattle.crystals == 0
        and freshSaveBattle.equipmentShards == 0 and freshSaveBattle.bestNight == 1 and freshSaveBattle.nextNight == 1
        and freshSaveBattle.prestigePoints == 0 and freshSaveBattle.prestigePointsTotal == 0
        and next(freshSaveBattle.prestigeLevels) == nil and next(freshSaveBattle.skillLevels) == nil,
        "新游戏必须建立完全独立的新存档并清除全部转生状态")

    local finalBattle = Battle.New({ prestigeCount = 1, finalDifficultyUnlocked = 1, finalDifficultySelected = 1 })
    check(finalBattle:StartFinalNight(1), "已解锁的最终之夜难度必须可进入")
    check(finalBattle.levelConfig.difficulty == 1300 and finalBattle.levelConfig.hp == 5100 and finalBattle.levelConfig.atk == 400, "最终难度1必须应用原表难度、血量与攻击加成")
    check(finalBattle.levelConfig.moveSpeed == 10 and finalBattle.levelConfig.crystal == 10 and finalBattle.levelConfig.dropRateBonus == 20, "最终难度1必须应用移速、晶石与装备掉率加成")

    local bossBattle = Battle.New({ nextNight = 26, bestNight = 30 })
    bossBattle:StartNight()
    local bossSpawned = false
    local spawnGuard = 0
    while bossBattle.spawnBudget > 0 and spawnGuard < 2500 do
        spawnGuard = spawnGuard + 1
        local before = #bossBattle.enemies
        bossBattle:SpawnEnemy()
        if #bossBattle.enemies > before and bossBattle.enemies[#bossBattle.enemies].boss then bossSpawned = true end
        bossBattle.enemies = {}
    end
    check(bossSpawned, "第26夜原表哥布林王波次必须保证生成")

    local finalBossBattle = Battle.New({ prestigeCount = 1, finalDifficultyUnlocked = 0 })
    finalBossBattle:StartFinalNight(0)
    local finalBossIds = {}
    spawnGuard = 0
    while finalBossBattle.spawnBudget > 0 and spawnGuard < 2500 do
        spawnGuard = spawnGuard + 1
        local before = #finalBossBattle.enemies
        finalBossBattle:SpawnEnemy()
        if #finalBossBattle.enemies > before then
            local enemy = finalBossBattle.enemies[#finalBossBattle.enemies]
            if enemy.boss then finalBossIds[enemy.id] = true end
        end
        finalBossBattle.enemies = {}
    end
    check(finalBossIds["boss死灵"] and finalBossIds["boss哥布林王"], "最终之夜必须各生成一次死灵与哥布林王")

    local cappedWaveBattle = Battle.New({ nextNight = 2, bestNight = 30 })
    cappedWaveBattle:StartNight()
    spawnGuard = 0
    while cappedWaveBattle.spawnBudget > 0 and spawnGuard < 300 do
        spawnGuard = spawnGuard + 1
        cappedWaveBattle:SpawnEnemy()
        cappedWaveBattle.enemies = {}
    end
    check((cappedWaveBattle.waveSpawnCounts["普通-牛头人10"] or 0) <= 10, "带数量上限的原表波次不得超额生成")

    local upgradeBattle = Battle.New({ gold = 3, bestNight = 1 })
    check(upgradeBattle:TryUpgrade("0_0_0") == true, "有足够金币应能点亮根节点")
    check(upgradeBattle.gold == 0 and upgradeBattle.skillLevels["0_0_0"] == 1, "点亮应扣除原表金币并写入等级")

    local equipBattle = Battle.New({
        skillLevels = { ["4_1_1"] = 1 },
        inventory = { { id = 1000, level = 0, new = true }, { id = 1000, level = 0 }, { id = 2000, level = 0, new = true } },
        equipmentShards = 10,
    })
    check(equipBattle:EquipInventoryItem(3, 1) == true, "箭矢应能自动装配")
    check(Equipment.GetEquipped(equipBattle, 1, "captain", 2).id == 2000, "箭矢必须进入队长第2槽")
    check(Equipment.GetEquipped(equipBattle, 1, "captain", 2).new == true, "装备new标记必须随装配与存档保留")
    check(equipBattle:QuickMergeEquipment() == true, "两件相同种类品质装备应可一键合成")
    check(#equipBattle.inventory == 1 and equipBattle.inventory[1].id == 1001, "黑木弓应合成为下一品质1001")
    check(equipBattle.inventory[1].new == true, "合成装备必须显示原版new标记")
    check(equipBattle:EquipInventoryItem(1, 1) == true, "弓应能自动装配")
    check(Equipment.GetEquipped(equipBattle, 1, "captain", 1).id == 1001, "弓必须进入队长第1槽")
    check(equipBattle:StrengthenEquipment(1, "captain", 1) == true, "有碎片时装备应可强化")
    check(Equipment.GetEquipped(equipBattle, 1, "captain", 1).level == 1 and equipBattle.equipmentShards == 9, "0到1级应消耗原表1碎片")
    check(Equipment.DescribeEffects(Equipment.GetEquipped(equipBattle, 1, "captain", 1)):find("所有伤害加成", 1, true) ~= nil, "装备详情窗必须显示原表属性名称")

    local dropBattle = Battle.New()
    check(dropBattle:AddEquipmentDrop({ commonWeights = { { 0, 1 } }, weaponWeights = { { 1, 1 } }, maxQuality = 0 }, { materialDoubleChance = 0 }) == true
        and #dropBattle.runDrops == 1 and #dropBattle.inventory == 1, "战斗结算窗必须记录本轮真实装备掉落")

    local recycleBattle = Battle.New({ inventory = { { id = 1000 }, { id = 1001 } } })
    check(recycleBattle:RecycleInventory() == true, "背包装备应可批量分解")
    check(recycleBattle.equipmentShards == 9 and #recycleBattle.inventory == 0, "普通与精良分解应按原表获得3+6碎片")

    local lockedStatsBattle = Battle.New({ equipment = { [1] = { captain = { [1] = { id = 1000 } } } } })
    check(closeTo(lockedStatsBattle:GetStats().damageMultiplier, 1), "未解锁角色身上的旧存档装备不得后台生效")
    local statsBattle = Battle.New({ skillLevels = { ["4_1_1"] = 1 }, equipment = { [1] = { captain = { [1] = { id = 1000 } } } } })
    local stats = statsBattle:GetStats()
    check(closeTo(stats.damageMultiplier, 1.2), "黑木弓所有伤害+20%应进入战斗属性")
    check(closeTo(stats.globalCrit, 0.02), "黑木弓暴击率+2%应进入战斗属性")

    check(Config.CURSOR.interval >= 0.9, "手机端指针基础攻击间隔必须放慢到可辨识扩张圆环的节奏")
    check(Config.GAME_TIME_SCALE <= 0.6 and closeTo(Battle.New({}).speed, Config.GAME_TIME_SCALE), "战斗必须使用统一慢速时间倍率，避免局部系统呈现二倍速")
    local pacingBattle = Battle.New({ nextNight = 1 })
    pacingBattle:StartNight()
    check(pacingBattle.spawnInterval > Config.LEVELS[1].duration / Config.LEVELS[1].difficulty, "第一夜刷怪间隔必须比原始预算换算值更舒缓")
    check(Config.HERO_BY_ID[10002].specialSkill.name == "秘法斩击" and Config.HERO_BY_ID[10002].specialEvery == 10,
        "秘法师必须按原表每10次普通攻击触发秘法斩击")
    check(Config.HERO_BY_ID[10007].specialSkill.name == "古树突刺" and Config.HERO_BY_ID[10007].specialSkill.damage == 18,
        "德鲁伊必须按原表使用18点基础伤害的古树突刺")
    check(Config.HERO_BY_ID[10009].specialSkill.description:find("死亡时爆发", 1, true) ~= nil,
        "花灵寄生花种必须保留死亡爆炸说明")

    local heroVfxBattle = Battle.New({ skillLevels = { ["3_1_1"] = 1 } })
    heroVfxBattle.enemies = {
        { id = "test", name = "测试怪", side = 1, x = 420, y = 280, tx = 420, ty = 100, hp = 999, maxHP = 999,
            speed = 0, wallDamage = 1, attackInterval = 1, attackTimer = 1, wait = 0, reward = 0, crystal = 0,
            difficulty = 1, size = 30, boss = false, flash = 0, bob = 0, atWall = false, dead = false },
    }
    local arcaneHero = Config.HERO_BY_ID[10001]
    check(heroVfxBattle:ActivateHeroSpecial(1, arcaneHero, heroVfxBattle.enemies[1], 420, 120, heroVfxBattle:GetStats())
        and #heroVfxBattle.skillEffects == 1 and heroVfxBattle.skillEffects[1].skillId == 2001,
        "英雄技能触发时必须创建与原作技能编号绑定的独立美术特效")
    heroVfxBattle:DamageEnemy(heroVfxBattle.enemies[1], 12, Config.COLORS.cursor, false, "cursor")
    local cursorText = heroVfxBattle.floatingText[#heroVfxBattle.floatingText]
    check(cursorText.style == "cursor" and cursorText.size >= 23 and cursorText.color[1] >= 250 and cursorText.color[2] >= 240,
        "指针伤害数字必须比普通伤害更大、更亮并启用粗描边样式")

    local coinBattle = Battle.New({ gold = 10, nextNight = 1 })
    coinBattle:StartNight()
    coinBattle.enemies = {
        { id = "test", name = "测试怪", side = 1, x = 420, y = 280, tx = 420, ty = 100, hp = 1, maxHP = 1,
            speed = 0, wallDamage = 1, attackInterval = 1, attackTimer = 1, wait = 0, reward = 3, crystal = 0,
            difficulty = 1, size = 30, boss = false, flash = 0, bob = 0, atWall = false, dead = false },
    }
    coinBattle:DamageEnemy(coinBattle.enemies[1], 2, Config.COLORS.cursor, false)
    check(coinBattle.gold == 10 and #coinBattle.coinPickups > 0, "怪物死亡时金币不得立即入账，必须先生成飞行动画")
    coinBattle:UpdateVFX(2)
    check(coinBattle.gold == 13 and #coinBattle.coinPickups == 0, "金币飞到左侧HUD后才可完成入账")

    local boostedCoinBattle = Battle.New({ gold = 10, nextNight = 1, prestigeCount = 1,
        prestigeMilestone = 10, prestigeLevels = { p_root = 1 } })
    boostedCoinBattle:StartNight()
    boostedCoinBattle:AddGoldPickups(420, 280, 5)
    boostedCoinBattle:UpdateVFX(2)
    check(boostedCoinBattle.gold == 16 and closeTo(boostedCoinBattle:GetStats().goldGainBonus, 0.20),
        "黄金火种必须把怪物掉落的5金币提高到6，并在飞行动画结束后入账")

    local migrated = Battle.New({ inventory = { 1, 2 } })
    check(migrated.inventory[1].id == 1000 and migrated.inventory[2].id == 2000, "旧版存档装备编号应自动迁移")

    return "PASS " .. tostring(passed) .. " checks"
end

return SelfTest
