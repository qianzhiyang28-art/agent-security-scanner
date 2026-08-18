local Battle = require("nightgate.Battle")
local Config = require("nightgate.Config")
local Equipment = require("nightgate.Equipment")
local Skills = require("nightgate.Skills")
local Prestige = require("nightgate.Prestige")
local UIData = require("nightgate.OriginalUIData")
local MapData = require("nightgate.OriginalMapData")
local WallData = require("nightgate.OriginalWallData")
local Layout = require("nightgate.Layout")
local Assets = require("nightgate.Assets")
local TalentCombat = require("nightgate.TalentCombat")
local HeroSkillData = require("nightgate.HeroSkillData")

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
    lockedRosterBattle.enemies = { { dead = false, side = 1, x = 300, y = 200, tx = 300, ty = 100, boss = false, hp = 50, maxHP = 50, reservedDamage = 0 } }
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
    local firstArcherX, firstArcherY = archerBattle:GetDefenderPosition(1, 1, 2)
    archerBattle.enemies = {
        { dead = false, side = 1, x = firstArcherX, y = firstArcherY + 100,
            tx = firstArcherX, ty = firstArcherY, boss = false,
            hp = 50, maxHP = 50, reservedDamage = 0 },
    }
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
    check(campaignEnd.resultMessage:find("可进行转生", 1, true) ~= nil
        and campaignEnd.resultMessage:find("最终之夜已解锁", 1, true) == nil,
        "第30夜结算必须提示转生，不得谎报最终之夜已经解锁")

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
        and freshSaveBattle.lifetimeBestNight == 1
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
    local globalStats = statsBattle:GetStats()
    local stats = statsBattle:GetCombatStats(1, "captain")
    local otherWallStats = statsBattle:GetCombatStats(2, "captain")
    check(closeTo(globalStats.damageMultiplier, 1) and closeTo(stats.damageMultiplier, 1.2),
        "黑木弓所有伤害+20%必须只进入装备所在墙的弓箭战斗属性")
    check(closeTo(stats.archerCrit, 0.02) and closeTo(stats.globalCrit, 0)
        and closeTo(otherWallStats.archerCrit, 0) and closeTo(otherWallStats.damageMultiplier, 1),
        "队长装备不得跨墙，也不得把暴击或伤害加到指针")
    check(closeTo(stats.archerCritDamageMultiplier, 2.0), "弓箭队长必须使用原表200%基础暴击倍率")

    local scopedHeroEquipment = Battle.New({
        skillLevels = { ["3_1_1"] = 1, ["3_2_1"] = 1 },
        equipment = { [1] = { hero = { [1] = { id = 3000 } } } },
    })
    local wallOneHero = scopedHeroEquipment:GetCombatStats(1, "hero")
    local wallTwoHero = scopedHeroEquipment:GetCombatStats(2, "hero")
    check(wallOneHero.heroDamage == 3 and wallTwoHero.heroDamage == 0
        and closeTo(wallOneHero.heroCritDamageMultiplier, 1.5),
        "英雄装备必须只作用于对应墙英雄，英雄基础暴击倍率必须为原表150%")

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
            reservedDamage = 0, speed = 0, wallDamage = 1, attackInterval = 1, attackTimer = 1, wait = 0, reward = 0, crystal = 0,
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
            reservedDamage = 0, speed = 0, wallDamage = 1, attackInterval = 1, attackTimer = 1, wait = 0, reward = 3, crystal = 0,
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

    local nightOneCurve = Battle.ComputeEnemyCurve(1, "幽灵", { arenaSize = UIData.arena.size })
    local nightThirtyCurve = Battle.ComputeEnemyCurve(30, "幽灵", { arenaSize = UIData.arena.size })
    check(nightOneCurve.hp == 8 and nightOneCurve.wallDamage == 2 and closeTo(nightOneCurve.speed, 0.8 * UIData.arena.size / 12)
        and nightOneCurve.reward == 1, "第一夜幽灵必须使用基础生命8、攻击2、速度0.8与奖励1")
    check(nightThirtyCurve.hp == 1039 and nightThirtyCurve.wallDamage == 22 and nightThirtyCurve.hp ~= nightOneCurve.hp,
        "第30夜幽灵必须按原表 hp=12890% 放大，且不得与第一夜相同")

    local function spawnCampaign(saveData)
        local battle = Battle.New(saveData)
        battle:SetArena(UIData.arena.x, UIData.arena.y, UIData.arena.size)
        battle:StartNight()
        check(battle:SpawnEnemy() and #battle.enemies == 1, "战役开局必须能生成一只敌人")
        return battle, battle.enemies[1]
    end

    local freshNightOne, freshEnemy = spawnCampaign({ nextNight = 1, bestNight = 1 })
    local freshCurve = Battle.ComputeEnemyCurve(1, freshEnemy.id, {
        levelConfig = freshNightOne.levelConfig, arenaSize = freshNightOne.arena.size,
    })
    check(freshEnemy.hp == freshCurve.hp and freshEnemy.wallDamage == freshCurve.wallDamage
        and closeTo(freshEnemy.speed, freshCurve.speed) and freshEnemy.reward == freshCurve.reward,
        "第一夜生成的敌人必须贴合第一夜曲线")

    local nightThirtyBattle, nightThirtyEnemy = spawnCampaign({ nextNight = 30, bestNight = 30 })
    check(nightThirtyBattle.night == 30 and nightThirtyBattle.levelConfig.hp == 12890,
        "第30夜必须读取原表 hp=12890 的关卡行")
    local thirtyCurve = Battle.ComputeEnemyCurve(30, nightThirtyEnemy.id, {
        levelConfig = nightThirtyBattle.levelConfig, arenaSize = nightThirtyBattle.arena.size,
    })
    check(nightThirtyEnemy.hp == thirtyCurve.hp and nightThirtyEnemy.hp > freshEnemy.hp * 10,
        "第30夜敌人生命必须远高于第一夜")

    nightThirtyBattle.bestNight = 30
    check(nightThirtyBattle:PerformPrestige(), "第30夜转生必须成功")
    check(nightThirtyBattle.nextNight == 1 and nightThirtyBattle.night == nil and nightThirtyBattle.levelConfig == nil
        and #nightThirtyBattle.enemies == 0 and #nightThirtyBattle.projectiles == 0
        and nightThirtyBattle.spawnBudget == 0 and nightThirtyBattle.bossSpawned == false,
        "转生必须清空敌人、弹道、刷怪预算与 Boss 状态，并把战役夜重置为1")
    check(nightThirtyBattle.lifetimeBestNight == 30,
        "转生应保留历史最高夜记录，但该记录不得参与敌人数值曲线")
    check(nightThirtyBattle:GetCampaignNightLabel() == "第 1 晚" and nightThirtyBattle:ShouldShowFinalNightEntry(),
        "转生后战役 HUD 必须显示第1晚，最终之夜只作为独立入口")
    check(nightThirtyBattle.prestigeCount == 1, "转生次数属于永久记录，可以保留")

    local rebirthBattle, rebirthEnemy = spawnCampaign({
        nextNight = nightThirtyBattle.nextNight, bestNight = nightThirtyBattle.bestNight,
        prestigeCount = nightThirtyBattle.prestigeCount, prestigeMilestone = nightThirtyBattle.prestigeMilestone,
        prestigePoints = nightThirtyBattle.prestigePoints, prestigeLevels = nightThirtyBattle.prestigeLevels,
        lifetimeBestNight = 30, gameSpeed = nightThirtyBattle.gameSpeed,
    })
    check(rebirthBattle.night == 1 and rebirthBattle.levelConfig.hp == 0 and rebirthBattle.levelConfig.atk == 0,
        "新周目第一夜必须重新读取第一夜基础关卡表")
    local rebirthCurve = Battle.ComputeEnemyCurve(1, rebirthEnemy.id, {
        levelConfig = rebirthBattle.levelConfig, arenaSize = rebirthBattle.arena.size,
    })
    local nightThirtySame = Battle.ComputeEnemyCurve(30, rebirthEnemy.id, { arenaSize = rebirthBattle.arena.size })
    check(rebirthEnemy.hp == rebirthCurve.hp and rebirthEnemy.wallDamage == rebirthCurve.wallDamage
        and closeTo(rebirthEnemy.speed, rebirthCurve.speed) and rebirthEnemy.reward == rebirthCurve.reward,
        "第30夜转生后的第一夜敌人生命、攻击、速度和奖励必须符合新周目曲线")
    check(rebirthEnemy.hp < nightThirtySame.hp, "转生后第一夜生命必须低于第30夜同名怪物")

    local leftover = Battle.New({ nextNight = 30, bestNight = 30 })
    leftover:SetArena(UIData.arena.x, UIData.arena.y, UIData.arena.size)
    leftover:StartNight()
    leftover:SpawnEnemy()
    leftover.spawnTimer = 0.01
    leftover.bossSpawned = true
    leftover.bestNight = 30
    leftover:PerformPrestige()
    leftover:StartNight()
    leftover:SpawnEnemy()
    check(leftover.night == 1 and leftover.levelConfig.hp == 0 and leftover.bossSpawned == false
        and leftover.enemies[1].hp == Battle.ComputeEnemyCurve(1, leftover.enemies[1].id, {
            levelConfig = leftover.levelConfig, arenaSize = leftover.arena.size,
        }).hp, "转生后开局必须丢弃上一轮夜晚缓存并按第一夜重新生成")

    local previousAssetFailures = Assets.failures
    local previousWarningSuppression = Assets.suppressWarnings
    Assets.failures = {}
    Assets.suppressWarnings = true
    local requiredHeroes = { 10002, 10007, 10001, 10003, 10004, 10005, 10006, 10008, 10009 }
    for index = 1, #requiredHeroes do
        local hero = Config.HERO_BY_ID[requiredHeroes[index]]
        check(hero and hero.normalSkill and hero.specialSkill, "英雄 " .. tostring(requiredHeroes[index]) .. " 必须绑定第一、第二技能")
        check(hero.interval == hero.normalSkill.interval, "英雄普通攻击间隔必须来自原表 interval 而非默认1秒")
        check(HeroSkillData.HeroBindings[hero.id].special == hero.specialSkillId, "英雄绑定必须与 HeroSkillData 原表一致")
        local normalPath = Assets.ResolveSkillArt(hero.normalSkillId, hero.normalSkill.icon or Assets.NormalSkillIcon(), {
            hero = hero.id, skill = hero.normalSkillId,
        })
        local specialPath = Assets.ResolveSkillArt(hero.specialSkillId, hero.specialSkill.icon, {
            hero = hero.id, skill = hero.specialSkillId,
        })
        check(normalPath and Assets.FileExists(normalPath), "英雄 " .. hero.name .. " 第一技能素材必须可读取")
        check(specialPath and Assets.FileExists(specialPath), "英雄 " .. hero.name .. " 第二技能素材必须可读取")
        local vfx = Assets.SkillVfxPaths(hero.specialSkillId)
        for vfxIndex = 1, #vfx do
            local resolved = Assets.Resolve(vfx[vfxIndex], { hero = hero.id, skill = hero.specialSkillId })
            check(resolved ~= nil, "英雄 " .. hero.name .. " 技能特效 " .. tostring(vfx[vfxIndex]) .. " 必须可读取")
        end
    end
    check(Config.HERO_BY_ID[10002].specialSkill.name == "秘法斩击" and Config.HERO_BY_ID[10007].specialSkill.name == "古树突刺",
        "秘法师与德鲁伊的第二技能名称必须保持原表")
    Assets.RecordFailure({ hero = 10002, skill = 9999, path = "image/nightgate/skills/missing.png", reason = "self-test probe" })
    check(#Assets.failures >= 1 and Assets.failures[#Assets.failures].hero == 10002
        and Assets.failures[#Assets.failures].path:find("missing", 1, true), "素材失败必须记录英雄、技能、路径和原因")
    local reasonOnlyMessage = Assets.RecordFailure({ reason = "reason-only probe" })
    check(reasonOnlyMessage:find("reason=reason-only probe", 1, true) ~= nil,
        "素材失败即使没有英雄或技能上下文也不得因 nil 字段崩溃")
    local previousResourceCache = rawget(_G, "resourceCache")
    _G.resourceCache = {
        Exists = function(_, path) return path == "image/nightgate/virtual-vfs.png" end,
    }
    check(Assets.FileExists("image/nightgate/virtual-vfs.png"),
        "打包资源必须优先通过引擎 VFS 探测，不能只依赖 io.open")
    _G.resourceCache = previousResourceCache
    local caseAlias = Assets.Resolve(
        "IMAGE/NIGHTGATE/SKILLS/NATURE_FORESTRY_80X176",
        { hero = 10007, skill = 2007 }
    )
    check(caseAlias == Assets.SkillIcon(2007),
        "旧技能路径的大小写、缺失扩展名和 skills 前缀必须一起回退到已提取图标")
    local cleanVfxPaths = true
    for _, paths in pairs(Assets.SkillVfx) do
        for pathIndex = 1, #paths do
            local path = paths[pathIndex]
            cleanVfxPaths = cleanVfxPaths and not path:find("slash.png", 1, true)
                and not path:find("blood_slash.png", 1, true)
        end
    end
    check(cleanVfxPaths, "近乎空白的 slash 占位图不得再声明为运行时技能特效")
    Assets.failures = previousAssetFailures
    Assets.suppressWarnings = previousWarningSuppression

    local dprLogical = Layout.Compute({ width = 1920, height = 1080, dpr = 2 })
    check(closeTo(dprLogical.logicalW, 1920) and closeTo(dprLogical.scale, 1) and dprLogical.dpr == 1,
        "GetWidth 已是逻辑分辨率时不得再除一次 DPR")
    local physical = Layout.Compute({ width = 3840, height = 2160, dpr = 2 })
    check(closeTo(physical.logicalW, 1920) and closeTo(physical.scale, 1) and physical.dpr == 2,
        "物理像素加 DPR 必须换算到 1920x1080 铺满")
    local physicalSafe = Layout.Compute({
        width = 3840, height = 2160, dpr = 2,
        safeArea = { left = 0, top = 88, right = 0, bottom = 68 },
    })
    check(closeTo(physicalSafe.safeArea.top, 44) and closeTo(physicalSafe.safeArea.bottom, 34),
        "物理像素安全区必须随有效 DPR 归一化")
    local tiny = Layout.Compute({ width = 0, height = 0, dpr = 3 })
    check(tiny.logicalW == 1920 and tiny.logicalH == 1080 and tiny.scale > 0.5, "初始化宽高为0时必须回退到设计分辨率")
    local portrait = Layout.Compute({ width = 1080, height = 1920, dpr = 1, safeArea = { left = 0, top = 44, right = 0, bottom = 34 } })
    check(portrait.rotated == true and portrait.scale > 0.5, "竖屏必须旋转 1920x1080 布局并铺满可用区域")
    local designX, designY = 200, 400
    local sx, sy = Layout.DesignToScreen(portrait, designX, designY)
    local backX, backY = Layout.ScreenToDesign(portrait, sx, sy)
    check(math.abs(backX - designX) < 0.51 and math.abs(backY - designY) < 0.51, "竖屏坐标转换必须可逆，避免点击错位")
    local logicalX, logicalY = Layout.DesignToLogicalScreen(portrait, designX, designY)
    local logicalBackX, logicalBackY = Layout.LogicalScreenToDesign(portrait, logicalX, logicalY)
    check(math.abs(logicalBackX - designX) < 0.51 and math.abs(logicalBackY - designY) < 0.51,
        "UI 逻辑指针必须能逆旋转到技能树设计坐标")

    check(Battle.New({}).gameSpeed == 1 and closeTo(Battle.New({}).speed, Config.GAME_TIME_SCALE), "默认游戏速度必须为1×")
    local speedBattle = Battle.New({ gameSpeed = 3, nextNight = 1 })
    check(speedBattle.gameSpeed == 3 and closeTo(speedBattle.speed, Config.GAME_TIME_SCALE * 3), "3×必须叠在统一演示倍率之上")
    check(speedBattle:SetGameSpeed(2) == 2 and speedBattle:SetGameSpeed(9) == 1, "非法速度必须回退到1×")
    local function spawnConsumed(multiplier)
        local battle = Battle.New({ nextNight = 1, gameSpeed = multiplier })
        battle:StartNight()
        battle.spawnBudget = 10000
        battle.spawnTimer = 10
        battle.spawnInterval = 99
        battle:Update(0.2)
        return 10 - battle.spawnTimer + (battle.simAccumulator or 0)
    end
    check(closeTo(spawnConsumed(1), Config.GAME_TIME_SCALE * 0.2)
        and closeTo(spawnConsumed(3), Config.GAME_TIME_SCALE * 3 * 0.2),
        "1×/3×必须按倍率推进刷怪计时，且使用固定仿真步长")

    local function runEquivalentSimulation(multiplier, simulatedDuration)
        local battle = Battle.New({
            nextNight = 1, gameSpeed = multiplier,
            skillLevels = { ["4_1_1"] = 1, ["3_1_1"] = 1 },
        })
        battle:StartNight()
        battle.spawnBudget = 100000
        battle.spawnTimer = 999
        battle.wallHP, battle.wallMax = 999999, 999999
        battle.enemies = {
            { dead = false, side = 1, x = 920, y = 180, tx = 920, ty = 60, hp = 999999, maxHP = 999999,
                reservedDamage = 0, boss = false, size = 32, speed = 0, wallDamage = 0, reward = 0, crystal = 0,
                flash = 0, bob = 0, atWall = false, attackInterval = 99, attackTimer = 99, wait = 99 },
        }
        battle.testArcherShots, battle.testHeroShots = 0, 0
        battle.ShootSide = function(self) self.testArcherShots = self.testArcherShots + 1 end
        battle.HeroShoot = function(self) self.testHeroShots = self.testHeroShots + 1 end
        battle.UpdateProjectiles = function() end
        battle.UpdateEnemies = function() end
        local rawDuration = simulatedDuration / (Config.GAME_TIME_SCALE * multiplier)
        local elapsed = 0
        while elapsed + 1e-9 < rawDuration do
            local dt = math.min(1 / 60, rawDuration - elapsed)
            battle:Update(dt)
            elapsed = elapsed + dt
        end
        return battle.testArcherShots, battle.testHeroShots, battle.simAccumulator
    end
    local fixedDuration = (Config.SIM_STEP or (1 / 120)) * 240
    local a1, h1 = runEquivalentSimulation(1, fixedDuration)
    local a2, h2 = runEquivalentSimulation(2, fixedDuration)
    local a3, h3 = runEquivalentSimulation(3, fixedDuration)
    check(a1 == a2 and a2 == a3 and h1 == h2 and h2 == h3,
        "相同模拟时长下 1×/2×/3× 的弓箭与英雄攻击次数必须一致")
    local function nonCombatTimerAtFps(fps)
        local battle = Battle.New({ gameSpeed = 3 })
        battle.state = "home"
        battle.messageTimer = 1
        for _ = 1, fps do battle:Update(1 / fps) end
        return battle.messageTimer
    end
    check(closeTo(nonCombatTimerAtFps(30), 0) and closeTo(nonCombatTimerAtFps(60), 0)
        and closeTo(nonCombatTimerAtFps(144), 0),
        "非战斗提示计时必须使用真实时间，不能随倍速或帧率变化")
    local saveSpeed = Battle.New({ gameSpeed = 3 })
    check(saveSpeed.gameSpeed == 3, "玩家选择的速度必须进入战斗对象以便存档")

    local baseline = Battle.New({})
    local dummyCooldown = Skills.GetDefinition("4_4_2")
    check(dummyCooldown and dummyCooldown.values[1] == 0, "4_4_2 原表数值为0，战斗效果保持为0不得擅自改数")
    for index = 1, #Skills.Definitions do
        local definition = Skills.Definitions[index]
        local upgraded = Battle.New({ skillLevels = { [definition.id] = 1 } })
        local expected = TalentCombat.ExpectedDelta(definition, 1)
        check(expected ~= nil or TalentCombat.IsUnlockAttribute(definition.attribute),
            "天赋 " .. definition.id .. " 必须能映射到战斗属性")
        local beforeStat = TalentCombat.ReadStat(baseline:GetStats(), definition)
        local afterStat = TalentCombat.ReadStat(upgraded:GetStats(), definition)
        local beforeCombat = TalentCombat.ReadCombat(baseline, definition)
        local afterCombat = TalentCombat.ReadCombat(upgraded, definition)
        if TalentCombat.IsUnlockAttribute(definition.attribute) then
            check(beforeStat == 0 and afterStat == 1, "解锁天赋 " .. definition.id .. " 必须把英雄可用性从0变为1")
        else
            check(closeTo(afterStat - beforeStat, expected),
                "天赋 " .. definition.id .. " 必须把属性 " .. tostring(definition.attribute) .. " 改变 " .. tostring(expected)
                    .. "，实际 " .. tostring(afterStat - beforeStat))
            if expected ~= 0 then
                check(math.abs((afterCombat or 0) - (beforeCombat or 0)) > 1e-8,
                    "天赋 " .. definition.id .. " 必须改变实际战斗取值，而不是只存在于配置")
            else
                check(closeTo(afterCombat or 0, beforeCombat or 0), "原表数值为0的天赋不得产生额外战斗效果")
            end
        end
    end
    for index = 1, #Prestige.Definitions do
        local definition = Prestige.Definitions[index]
        local upgraded = Battle.New({ prestigeLevels = { [definition.id] = 1 } })
        local expected = TalentCombat.ExpectedPrestigeDelta(definition, 1)
        local beforeStat = TalentCombat.ReadPrestigeStat(baseline:GetStats(), definition)
        local afterStat = TalentCombat.ReadPrestigeStat(upgraded:GetStats(), definition)
        check(expected ~= nil and beforeStat ~= nil and afterStat ~= nil, "转生天赋 " .. definition.id .. " 必须映射到战斗属性")
        if definition.effect == "allDamageBonus" then
            check(closeTo(afterStat - beforeStat, expected), "转生伤害天赋必须进入 damageMultiplier")
        elseif definition.effect == "wallFlat" then
            check(afterStat - beforeStat == expected, "转生城墙天赋必须提高实际城墙生命")
        else
            check(math.abs((afterStat or 0) - (beforeStat or 0) - expected) < 0.0001
                or math.abs((afterStat or 0) - (beforeStat or 0)) > 1e-8,
                "转生天赋 " .. definition.id .. " 必须改变战斗数值")
        end
    end

    local function makeEnemy(side, x, y, tx, ty, hp)
        return {
            id = "幽灵", name = "幽灵", dead = false, side = side, x = x, y = y, tx = tx, ty = ty,
            hp = hp, maxHP = hp, reservedDamage = 0, boss = false, size = 32, speed = 0,
            wallDamage = 1, reward = 1, crystal = 0, flash = 0, bob = 0, atWall = false,
            attackInterval = 1, attackTimer = 1, wait = 0,
        }
    end
    local aimBattle = Battle.New({ skillLevels = { ["4_1_1"] = 1 } })
    local closeEnemy = makeEnemy(1, 300, 120, 300, 100, 8)
    local farEnemy = makeEnemy(1, 300, 280, 300, 100, 8)
    aimBattle.enemies = { farEnemy, closeEnemy }
    check(aimBattle:FindTarget(1, 1) == closeEnemy, "弓箭手必须优先攻击离墙最近的敌人")
    aimBattle:ReserveDamage(closeEnemy, 8)
    check(aimBattle:GetReservedHP(closeEnemy) == 0 and aimBattle:FindTarget(1, 1) == farEnemy,
        "预留伤害足以击杀后，后续弓箭手必须改选其他有效目标")
    aimBattle.enemies = { closeEnemy }
    check(aimBattle:FindTarget(1, 1) == closeEnemy, "没有其他目标时不得停火，允许打向已预留目标")

    local splitBattle = Battle.New({ skillLevels = { ["4_1_1"] = 1 } })
    local left = makeEnemy(1, 900, 130, 900, 60, 1)
    local right = makeEnemy(1, 940, 210, 940, 60, 1)
    splitBattle.enemies = { left, right }
    splitBattle:ShootSide(1)
    check(#splitBattle.projectiles == 2, "同一面两名弓箭手必须各射出一箭")
    check(splitBattle.projectiles[1].target ~= splitBattle.projectiles[2].target,
        "两只1血怪物时两支箭必须分配给不同目标，避免伤害溢出")
    check(splitBattle:GetReservedHP(left) == 0 and splitBattle:GetReservedHP(right) == 0,
        "飞行中的箭矢必须预留下足以击杀的伤害")

    local overkillBattle = Battle.New({ skillLevels = { ["4_1_1"] = 1 } })
    local lonely = makeEnemy(1, 920, 150, 920, 60, 1)
    overkillBattle.enemies = { lonely }
    overkillBattle:ShootSide(1)
    check(#overkillBattle.projectiles == 2 and overkillBattle.projectiles[1].target == lonely
        and overkillBattle.projectiles[2].target == lonely, "只有一个目标时两名弓箭手仍要开火，不得停顿")

    local earlyDeath = Battle.New({ skillLevels = { ["4_1_1"] = 1 } })
    local first = makeEnemy(1, 920, 140, 920, 60, 20)
    local second = makeEnemy(1, 900, 220, 900, 60, 20)
    earlyDeath.enemies = { first, second }
    earlyDeath:ShootSide(1)
    local arrow = earlyDeath.projectiles[1]
    check(arrow and arrow.target == first and (arrow.reserved or 0) > 0, "第一支箭必须预留在离墙最近的目标上")
    earlyDeath:DamageEnemy(first, 999, Config.COLORS.gold, false)
    check(first.dead, "其他伤害必须能提前击杀已被预留的目标")
    earlyDeath:UpdateProjectiles(0.01)
    check(arrow.target == second and earlyDeath:GetReservedHP(second) > 0, "原目标提前死亡时必须释放预留并改锁其他敌人")

    local inFlight = Battle.New({ skillLevels = { ["4_1_1"] = 1 } })
    local bulky = makeEnemy(1, 920, 150, 920, 60, 100)
    inFlight.enemies = { bulky }
    inFlight:ShootSide(1)
    check(#inFlight.projectiles == 2 and inFlight:GetReservedHP(bulky) == bulky.hp - inFlight.projectiles[1].damage - inFlight.projectiles[2].damage,
        "多支飞行箭必须累加预留伤害")
    inFlight:ReleaseReservation(bulky, inFlight.projectiles[1].reserved)
    inFlight.projectiles[1].reserved = 0
    check(inFlight:GetReservedHP(bulky) == bulky.hp - inFlight.projectiles[2].damage, "箭矢失效时必须释放对应预留")

    local baseRangeBattle = Battle.New({ skillLevels = { ["4_1_1"] = 1 } })
    local rangeX, rangeY = baseRangeBattle:GetDefenderPosition(1, 1, 2)
    local rangeEnemy = makeEnemy(1, rangeX, rangeY + 270, rangeX, rangeY, 100)
    baseRangeBattle.enemies = { rangeEnemy }
    baseRangeBattle:ShootSide(1)
    check(#baseRangeBattle.projectiles == 0, "普通弓箭不得攻击原表6单位射程之外的敌人")
    local boostedRangeBattle = Battle.New({
        skillLevels = { ["4_1_1"] = 1, ["4_2_2"] = 1 },
    })
    boostedRangeBattle.enemies = {
        makeEnemy(1, rangeX, rangeY + 270, rangeX, rangeY, 100),
    }
    boostedRangeBattle:ShootSide(1)
    check(#boostedRangeBattle.projectiles == 2,
        "弓箭投射物范围天赋必须扩大实际选敌距离，而不是只改变配置数字")

    local archerCritBattle = Battle.New({ skillLevels = { ["4_1_1"] = 1 } })
    archerCritBattle.enemies = { makeEnemy(1, rangeX, rangeY + 100, rangeX, rangeY, 100) }
    local forcedArcherCrit = archerCritBattle:GetCombatStats(1, "captain")
    forcedArcherCrit.archerCrit = 1
    forcedArcherCrit.archerBerserkChance = 0
    archerCritBattle:ShootSide(1, forcedArcherCrit)
    check(#archerCritBattle.projectiles == 2
        and closeTo(archerCritBattle.projectiles[1].damage, Config.ARCHER.damage * 2)
        and archerCritBattle.projectiles[1].critical == true,
        "弓箭暴击必须按原表200%倍率改变弹道实际伤害并保留暴击标记")

    local heroCritBattle = Battle.New({ skillLevels = { ["3_1_1"] = 1 } })
    local heroX, heroY = heroCritBattle:GetHeroPosition(1)
    heroCritBattle.enemies = { makeEnemy(1, heroX, heroY + 100, heroX, heroY, 100) }
    local forcedHeroCrit = heroCritBattle:GetCombatStats(1, "hero")
    forcedHeroCrit.heroCrit = 1
    heroCritBattle:HeroShoot(1, forcedHeroCrit)
    local hero = heroCritBattle:GetHeroForSide(1)
    check(#heroCritBattle.projectiles == 1
        and closeTo(heroCritBattle.projectiles[1].damage, hero.damage * 1.5)
        and heroCritBattle.projectiles[1].critical == true,
        "英雄暴击必须按原表150%倍率改变实际伤害")

    local specialRangeBattle = Battle.New({ skillLevels = { ["3_2_21"] = 1 } })
    local arcane = specialRangeBattle:GetHeroForSide(1)
    local specialX, specialY = specialRangeBattle:GetHeroPosition(1)
    specialRangeBattle.heroShots[1] = arcane.specialEvery - 1
    specialRangeBattle.enemies = {
        makeEnemy(1, specialX, specialY + 8 * WallData.pixelsPerWorldUnit, specialX, specialY, 100),
    }
    specialRangeBattle:HeroShoot(1, specialRangeBattle:GetCombatStats(1, "hero"))
    check(#specialRangeBattle.projectiles > 0
        and specialRangeBattle.projectiles[1].skillId == arcane.specialSkillId
        and specialRangeBattle.heroShots[1] == arcane.specialEvery,
        "特殊技能就绪时必须使用其自身10单位射程，不能被7单位普通攻击射程阻断")

    local penetrationBattle = Battle.New({})
    local penetrationA = makeEnemy(1, 100, 100, 100, 60, 10)
    local penetrationB = makeEnemy(1, 120, 100, 120, 60, 10)
    local penetrationC = makeEnemy(1, 140, 100, 140, 60, 10)
    penetrationA.reward, penetrationB.reward, penetrationC.reward = 0, 0, 0
    penetrationBattle.enemies = { penetrationA, penetrationB, penetrationC }
    penetrationBattle:ReserveDamage(penetrationA, 1)
    penetrationBattle.projectiles = {
        {
            x = 100, y = 100, target = penetrationA, side = 1, damage = 1, reserved = 1,
            speed = 1000, color = Config.COLORS.gold, penetration = 0,
            remainingPenetrations = 3, projectileSize = 1, life = 2,
            hitTargets = {}, critical = false,
        },
    }
    for _ = 1, 5 do penetrationBattle:UpdateProjectiles(0.02) end
    check(penetrationA.hp == 9 and penetrationB.hp == 9 and penetrationC.hp == 9
        and #penetrationBattle.projectiles == 0,
        "穿透弹道每个目标最多命中一次，不得在少量怪物间来回重复结算")
    check(penetrationA.reservedDamage == 0 and penetrationB.reservedDamage == 0
        and penetrationC.reservedDamage == 0, "穿透弹道结束后必须释放全部预留伤害")

    local chestLimitBattle = Battle.New({})
    chestLimitBattle.enemies = {}
    for index = 1, Config.MAX_ENEMIES do
        chestLimitBattle.enemies[index] = makeEnemy(1, 900, 180, 900, 60, 10)
    end
    chestLimitBattle.enemies[1].dead = true
    check(chestLimitBattle:SpawnChest(900, 180)
        and chestLimitBattle:GetActiveEnemyCount() == Config.MAX_ENEMIES
        and chestLimitBattle.enemies[#chestLimitBattle.enemies].id == "宝箱怪",
        "满数组中已有死亡怪物时，指针触发的宝箱怪不得被错误吞掉")

    return "PASS " .. tostring(passed) .. " checks"

end

return SelfTest
