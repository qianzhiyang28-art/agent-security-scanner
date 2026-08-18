local Config = require("nightgate.Config")
local Skills = require("nightgate.Skills")
local Equipment = require("nightgate.Equipment")
local Prestige = require("nightgate.Prestige")
local WallData = require("nightgate.OriginalWallData")

local Battle = {}
Battle.__index = Battle

local HERO_SKILL_COLORS = {
    [1] = { 255, 210, 83, 255 },
    [2] = { 143, 119, 255, 255 },
    [3] = { 91, 213, 107, 255 },
    [4] = { 255, 112, 52, 255 },
}

local CURSOR_DAMAGE_COLOR = { 255, 247, 153, 255 }
local CURSOR_CRIT_COLOR = { 255, 194, 55, 255 }

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function distance(x1, y1, x2, y2)
    local dx = x2 - x1
    local dy = y2 - y1
    return math.sqrt(dx * dx + dy * dy)
end

local function weightedChoice(pairs, fallback)
    local total = 0
    for index = 1, #(pairs or {}) do
        total = total + math.max(0, tonumber(pairs[index][2]) or 0)
    end
    if total <= 0 then
        return fallback
    end
    local roll = math.random() * total
    for index = 1, #pairs do
        roll = roll - math.max(0, tonumber(pairs[index][2]) or 0)
        if roll <= 0 then
            return tonumber(pairs[index][1]) or fallback
        end
    end
    return fallback
end

local function copyTable(source)
    local result = {}
    if type(source) == "table" then
        for key, value in pairs(source) do
            if type(value) == "table" then
                result[key] = copyTable(value)
            else
                result[key] = value
            end
        end
    end
    return result
end

function Battle.New(saveData)
    local self = setmetatable({}, Battle)
    saveData = type(saveData) == "table" and saveData or {}
    local rawPrestigeCount = math.max(0, math.floor(tonumber(saveData.prestigeCount) or 0))
    local legacyPrestige = rawPrestigeCount > 0 and saveData.prestigePoints == nil and saveData.prestigeLevels == nil
    self.gold = saveData.gold or 3
    self.crystals = saveData.crystals or 0
    self.bestNight = saveData.bestNight or 1
    self.nextNight = clamp(saveData.nextNight or 1, 1, #Config.LEVELS)
    self.finalDifficultyUnlocked = clamp(math.floor(tonumber(saveData.finalDifficultyUnlocked) or 0), 0, Config.MAX_FINAL_DIFFICULTY)
    self.finalDifficultySelected = clamp(math.floor(tonumber(saveData.finalDifficultySelected) or 0), 0, Config.MAX_FINAL_DIFFICULTY)
    self.selectedArchers = copyTable(saveData.selectedArchers)
    self.selectedHeroes = copyTable(saveData.selectedHeroes)
    self.skillLevels = copyTable(saveData.skillLevels)
    self.quickDamageLevel = saveData.quickDamageLevel or 0
    self.quickWallLevel = saveData.quickWallLevel or 0
    self.inventory = Equipment.NormalizeInventory(saveData.inventory)
    self.equipment = Equipment.NormalizeEquipped(saveData.equipment)
    self.equipmentShards = math.max(0, math.floor(tonumber(saveData.equipmentShards) or 0))
    self.prestigeCount = rawPrestigeCount
    local milestoneSource = saveData.prestigeMilestone
    if milestoneSource == nil and rawPrestigeCount > 0 then milestoneSource = 10 end
    self.prestigeMilestone = Prestige.GetMilestone(milestoneSource)
    self.prestigePoints = math.max(0, math.floor(tonumber(saveData.prestigePoints) or 0))
    self.prestigePointsTotal = math.max(self.prestigePoints, math.floor(tonumber(saveData.prestigePointsTotal) or self.prestigePoints))
    self.prestigeLevels = copyTable(saveData.prestigeLevels)
    if legacyPrestige then
        self.prestigeLevels.p_root = math.max(1, Prestige.GetLevel(self.prestigeLevels, "p_root"))
        self.prestigePoints = math.max(self.prestigePoints, 5)
        self.prestigePointsTotal = math.max(self.prestigePointsTotal, 6)
        self.gold = math.max(self.gold, 6)
    end
    local requestedSpeed = math.floor(tonumber(saveData.gameSpeed) or Config.DEFAULT_GAME_SPEED)
    if requestedSpeed ~= 1 and requestedSpeed ~= 2 and requestedSpeed ~= 3 then
        requestedSpeed = Config.DEFAULT_GAME_SPEED
    end
    self.gameSpeed = requestedSpeed
    self.speed = Config.GAME_TIME_SCALE * self.gameSpeed
    -- lifetimeBestNight is a record only. Enemy HP/ATK/speed never read it.
    self.lifetimeBestNight = math.max(
        math.floor(tonumber(saveData.bestNight) or 1),
        math.floor(tonumber(saveData.lifetimeBestNight) or 0)
    )
    self.events = {}
    self.dirtySave = false
    self.arena = { x = 210, y = 38, size = 440 }
    self.cursor = { x = 430, y = 270, visible = false, pulse = 0 }
    self.state = "home"
    self.activeMode = "campaign"
    self.finalDifficulty = 0
    self.resultMessage = ""
    self.message = ""
    self.messageTimer = 0
    self:ClearRunState()
    return self
end

function Battle:ClearTransient()
    self.enemies = {}
    self.projectiles = {}
    self.particles = {}
    self.rings = {}
    self.skillEffects = {}
    self.coinPickups = {}
    self.floatingText = {}
    self.defenderTimers = { 0.1, 0.25, 0.4, 0.55 }
    self.heroTimers = { 0.35, 0.55, 0.75, 0.95 }
    self.heroShots = { 0, 0, 0, 0 }
    self.cursorTimer = 0.2
    self.randomCursorTimer = 4
    self.wallRegenTimer = 4
    self.equipmentDrops = 0
    self.runDrops = {}
    ---@type number[]
    self.wallFlash = { 0, 0, 0, 0 }
    self.shake = 0
    self.dragonAssistsRemaining = 0
    self.dragonAssistTimer = 0
    self.dragonAssistLife = 0
    self.dragonAssistShotTimer = 0
    self.dragonAssistType = 1
    self.goldGainRemainder = 0
    self.simAccumulator = 0
end

function Battle:ClearRunState()
    self:ClearTransient()
    self.spawnBudget = 0
    self.initialBudget = 0
    self.spawnedDifficulty = 0
    self.spawnTimer = 0
    self.spawnInterval = 0
    self.bossSpawned = false
    self.waveSpawnCounts = {}
    self.crystalRemaining = 0
    self.night = nil
    self.levelConfig = nil
    self.wallHP = nil
    self.wallMax = nil
    self.activeMode = "campaign"
    self.finalDifficulty = 0
    self.cursor.visible = false
end

function Battle:SetGameSpeed(multiplier)
    local speed = math.floor(tonumber(multiplier) or Config.DEFAULT_GAME_SPEED)
    if speed ~= 1 and speed ~= 2 and speed ~= 3 then
        speed = Config.DEFAULT_GAME_SPEED
    end
    self.gameSpeed = speed
    self.speed = Config.GAME_TIME_SCALE * self.gameSpeed
    self.dirtySave = true
    return self.gameSpeed
end

function Battle:SetArena(x, y, size)
    self.arena.x = x
    self.arena.y = y
    self.arena.size = size
    if not self.cursor.visible then
        self.cursor.x = x + size * 0.5
        self.cursor.y = y + size * 0.68
    end
end

function Battle:GetLevelConfig()
    local night = clamp(self.night or self.nextNight, 1, #Config.LEVELS)
    return copyTable(Config.LEVELS[night])
end

function Battle:GetCampaignNightLabel()
    return "第 " .. tostring(self.nextNight) .. " 晚"
end

function Battle:ShouldShowFinalNightEntry()
    return self:IsFinalNightUnlocked()
end

function Battle.ComputeEnemyCurve(night, monsterId, options)
    options = options or {}
    -- Campaign nights scale only from the current run night table
    -- (Config.LEVELS[night].hp/atk/moveSpeed). bestNight, lifetimeBestNight,
    -- prestigeCount and cached multipliers are intentionally ignored so a
    -- rebirth always restarts on the night-1 curve.
    night = clamp(math.floor(tonumber(night) or 1), 1, #Config.LEVELS)
    local level = options.levelConfig or Config.LEVELS[night]
    local archetype = Config.MONSTERS[monsterId]
    if not level or not archetype then
        return nil
    end
    local arenaSize = tonumber(options.arenaSize) or 996
    local hpScale = 1 + (level.hp or 0) / 100
    local atkScale = 1 + (level.atk or 0) / 100
    local speedScale = 1 + (level.moveSpeed or 0) / 100
    return {
        night = night,
        id = monsterId,
        hp = math.max(1, math.floor(archetype.hp * hpScale + 0.5)),
        wallDamage = math.max(1, math.floor(archetype.wallDamage * atkScale + 0.5)),
        speed = archetype.speed * arenaSize / 12 * speedScale,
        reward = archetype.reward,
        attackInterval = archetype.attackInterval,
        hpScale = hpScale,
        atkScale = atkScale,
        speedScale = speedScale,
    }
end

function Battle:GetStats()
    return Skills.GetStats(self)
end

function Battle:GetCombatStats(sideIndex, role)
    return Skills.GetCombatStats(self, sideIndex, role)
end

function Battle:GetArcherCountForSide(sideIndex, stats)
    sideIndex = clamp(math.floor(tonumber(sideIndex) or 1), 1, 4)
    local total = math.max(0, math.floor((stats or self:GetStats()).archerCount or 0))
    local base = math.floor(total / 4)
    return base + (sideIndex <= total % 4 and 1 or 0)
end

function Battle:GetArcherCountPerSide(sideIndex, stats)
    return self:GetArcherCountForSide(sideIndex, stats)
end

function Battle:IsArcherUnlocked()
    return Skills.IsArcherUnlocked(self.skillLevels)
end

function Battle:GetUnlockedArchers()
    return Skills.GetUnlockedArchers(self.skillLevels)
end

function Battle:GetArcherForSide(sideIndex)
    return Skills.GetArcherForSide(self.skillLevels, self.selectedArchers, sideIndex)
end

function Battle:CycleArcher(sideIndex)
    sideIndex = clamp(math.floor(tonumber(sideIndex) or 1), 1, 4)
    local archers = self:GetUnlockedArchers()
    if #archers == 0 then
        self.message = self:GetRoleUnlockMessage(sideIndex, "captain")
        self.messageTimer = 1.8
        return false
    end
    local current = self:GetArcherForSide(sideIndex)
    local nextIndex = 1
    for index = 1, #archers do
        if current and archers[index].id == current.id then
            nextIndex = index % #archers + 1
            break
        end
    end
    self.selectedArchers[sideIndex] = archers[nextIndex].id
    self.message = "已选择 " .. archers[nextIndex].name
    self.messageTimer = 1.8
    self.dirtySave = true
    return true
end

function Battle:IsFinalNightUnlocked()
    return self.prestigeCount > 0
end

function Battle:CanPrestige()
    if self.bestNight < Config.PRESTIGE_UNLOCK_NIGHT then
        return false, "完成第 " .. tostring(Config.PRESTIGE_UNLOCK_NIGHT) .. " 晚后可转生"
    end
    return true
end

function Battle:ResetProgress(keepPrestige)
    local prestigeCount = keepPrestige and self.prestigeCount or 0
    local prestigeMilestone = keepPrestige and self.prestigeMilestone or 0
    local prestigePoints = keepPrestige and self.prestigePoints or 0
    local prestigePointsTotal = keepPrestige and self.prestigePointsTotal or 0
    local prestigeLevels = keepPrestige and copyTable(self.prestigeLevels) or {}
    self.gold = 3 + (keepPrestige and (3 + Prestige.GetStartingGold(prestigeLevels)) or 0)
    self.crystals = 0
    self.equipmentShards = 0
    self.bestNight = 1
    self.nextNight = 1
    self.finalDifficultyUnlocked = 0
    self.finalDifficultySelected = 0
    self.selectedArchers = {}
    self.selectedHeroes = {}
    self.skillLevels = {}
    self.quickDamageLevel = 0
    self.quickWallLevel = 0
    self.inventory = Equipment.NormalizeInventory(nil)
    self.equipment = Equipment.NormalizeEquipped(nil)
    self.prestigeCount = prestigeCount
    self.prestigeMilestone = prestigeMilestone
    self.prestigePoints = prestigePoints
    self.prestigePointsTotal = prestigePointsTotal
    self.prestigeLevels = prestigeLevels
    if not keepPrestige then
        self.lifetimeBestNight = 1
    end
    self.speed = Config.GAME_TIME_SCALE * (self.gameSpeed or Config.DEFAULT_GAME_SPEED)
    self.state = "home"
    self.activeMode = "campaign"
    self.finalDifficulty = 0
    self.night = nil
    self.levelConfig = nil
    self.cursor.visible = false
    self:ClearRunState()
    self.dirtySave = true
end

function Battle:StartNewSave()
    self:ResetProgress(false)
    self.resultMessage = "新存档已创建"
    self.message = ""
    self.messageTimer = 0
    return true
end

function Battle:PerformPrestige()
    local canPrestige, reason = self:CanPrestige()
    if not canPrestige then
        return false, reason
    end
    local reward = Prestige.CalculateReward(self.bestNight)
    local previousMilestone = self.prestigeMilestone
    self.prestigeMilestone = math.max(self.prestigeMilestone, Prestige.GetMilestone(self.bestNight))
    self.prestigeCount = self.prestigeCount + 1
    self.prestigePoints = self.prestigePoints + reward
    self.prestigePointsTotal = self.prestigePointsTotal + reward
    self.lifetimeBestNight = math.max(self.lifetimeBestNight or 0, self.bestNight)
    self:ResetProgress(true)
    self.resultMessage = "转生成功 · 获得 " .. tostring(reward) .. " 转生点"
    if self.prestigeMilestone > previousMilestone then
        self.resultMessage = self.resultMessage .. " · 解锁第" .. tostring(self.prestigeMilestone) .. "夜祝福"
    end
    self.message = self.resultMessage
    self.messageTimer = 2.5
    self:PushEvent("upgrade")
    return true, self.resultMessage
end

function Battle:GetPrestigeReward()
    return Prestige.CalculateReward(self.bestNight)
end

function Battle:TryPrestigeUpgrade(id)
    local ok, message = Prestige.TryUpgrade(self, id)
    self.message = message
    self.messageTimer = 1.8
    if ok then self:PushEvent("upgrade") end
    return ok, message
end

function Battle:GetUnlockedHeroes()
    return Skills.GetUnlockedHeroes(self.skillLevels)
end

function Battle:GetHeroForSide(sideIndex)
    return Skills.GetHeroForSide(self.skillLevels, self.selectedHeroes, sideIndex)
end

function Battle:IsRoleUnlocked(sideIndex, role)
    if role == "captain" then
        return self:IsArcherUnlocked()
    elseif role == "hero" then
        return self:GetHeroForSide(sideIndex) ~= nil
    end
    return false
end

function Battle:GetRoleUnlockMessage(sideIndex, role)
    if role == "captain" then
        return "需在技能树点亮「召唤弓箭手人数」"
    elseif #self:GetUnlockedHeroes() == 0 then
        return "需先在技能树单独解锁英雄"
    elseif not self:GetHeroForSide(sideIndex) then
        return "点击头像为这面城墙部署英雄"
    end
    return "角色已解锁"
end

function Battle:CycleHero(sideIndex)
    sideIndex = clamp(math.floor(tonumber(sideIndex) or 1), 1, 4)
    local heroes = self:GetUnlockedHeroes()
    if #heroes == 0 then
        self.message = "尚未在技能树中解锁英雄"
        self.messageTimer = 1.8
        return false
    end
    local current = self:GetHeroForSide(sideIndex)
    local nextIndex = 1
    for index = 1, #heroes do
        if current and heroes[index].id == current.id then
            nextIndex = index % #heroes + 1
            break
        end
    end
    self.selectedHeroes[sideIndex] = heroes[nextIndex].id
    self.message = "已选择 " .. heroes[nextIndex].name
    self.messageTimer = 1.8
    self.dirtySave = true
    return true
end

function Battle:GetFinalDifficultyConfig(difficulty)
    difficulty = clamp(math.floor(tonumber(difficulty) or 0), 0, Config.MAX_FINAL_DIFFICULTY)
    return Config.FINAL_NIGHT_DIFFICULTIES[difficulty]
end

function Battle:BuildFinalLevelConfig(difficulty)
    local source = Config.FINAL_NIGHT_LEVEL
    local difficultyConfig = self:GetFinalDifficultyConfig(difficulty)
    local modifiers = difficultyConfig.modifiers or {}
    local level = copyTable(source)
    level.difficulty = level.difficulty + (difficultyConfig.levelDifficultyAdd or 0)
    level.hp = level.hp + (modifiers[79] or 0)
    level.atk = level.atk + (modifiers[80] or 0)
    level.moveSpeed = modifiers[81] or 0
    level.crystal = level.crystal + (modifiers[59] or 0)
    level.settlementGoldBonus = modifiers[64] or 0
    level.settlementCrystalBonus = modifiers[65] or 0
    level.dropRateBonus = modifiers[82] or 0
    level.finalDifficulty = difficultyConfig.difficulty
    return level
end

function Battle:UnlockFinalDifficulty(difficulty)
    difficulty = clamp(math.floor(tonumber(difficulty) or 0), 0, Config.MAX_FINAL_DIFFICULTY)
    if not self:IsFinalNightUnlocked() then
        return false, "最终之夜尚未解锁"
    end
    if difficulty <= self.finalDifficultyUnlocked then
        return true, "已解锁"
    end
    if difficulty ~= self.finalDifficultyUnlocked + 1 then
        return false, "请先解锁上一难度"
    end
    local config = self:GetFinalDifficultyConfig(difficulty)
    if self.gold < config.cost then
        return false, "金币不足"
    end
    self.gold = self.gold - config.cost
    self.finalDifficultyUnlocked = difficulty
    self.finalDifficultySelected = difficulty
    self.dirtySave = true
    return true, "难度 " .. tostring(difficulty) .. " 已解锁"
end

function Battle:BeginLevel(levelConfig, mode)
    self.levelConfig = levelConfig
    self.activeMode = mode or "campaign"
    self.state = "running"
    self.resultMessage = ""
    self:ClearTransient()
    local stats = self:GetStats()
    self.wallMax = stats.wallMax
    self.wallHP = self.wallMax
    self.spawnBudget = self.levelConfig.difficulty
    self.initialBudget = self.spawnBudget
    self.spawnedDifficulty = 0
    local earlyPace = self.activeMode == "campaign" and (Config.EARLY_SPAWN_MULTIPLIER[self.night] or 1) or 1
    self.spawnTimer = earlyPace > 1 and 0.7 or 0.25
    self.bossSpawned = false
    self.waveSpawnCounts = {}
    self.crystalRemaining = (self.levelConfig.crystal or 0) + math.floor(stats.extraCrystalMonsters or 0)
    self.dragonAssistsRemaining = math.max(0, math.floor(stats.dragonAssist or 0))
    self.dragonAssistTimer = 3.5 + math.random() * 2.5
    self.dragonAssistLife = 0
    self.dragonAssistShotTimer = 0
    self.runStartGold = self.gold
    self.runStartCrystals = self.crystals
    local averageDifficulty = 0
    local normalCount = 0
    for index = 1, #self.levelConfig.waves do
        local wave = Config.MONSTER_WAVES[self.levelConfig.waves[index]]
        if wave and not wave.boss then
            averageDifficulty = averageDifficulty + wave.difficulty
            normalCount = normalCount + 1
        end
    end
    averageDifficulty = normalCount > 0 and averageDifficulty / normalCount or 1
    local expectedCount = math.max(1, self.levelConfig.difficulty / averageDifficulty)
    self.spawnInterval = math.max(0.08, self.levelConfig.duration / expectedCount) * earlyPace
    self.message = self.activeMode == "final" and ("最终之夜 · 难度 " .. tostring(self.finalDifficulty)) or ("第 " .. tostring(self.night) .. " 晚")
    self.messageTimer = 2.2
    self.cursor.visible = true
    self:PushEvent("wave")
    return true
end

function Battle:StartNight()
    self.night = clamp(self.nextNight, 1, #Config.LEVELS)
    self.finalDifficulty = 0
    self.activeMode = "campaign"
    return self:BeginLevel(self:GetLevelConfig(), "campaign")
end

function Battle:StartFinalNight(difficulty)
    difficulty = clamp(math.floor(tonumber(difficulty) or self.finalDifficultySelected or 0), 0, Config.MAX_FINAL_DIFFICULTY)
    if not self:IsFinalNightUnlocked() then
        self.message = "完成一次转生后解锁最终之夜"
        self.messageTimer = 1.8
        return false
    end
    if difficulty > self.finalDifficultyUnlocked then
        self.message = "该难度尚未解锁"
        self.messageTimer = 1.8
        return false
    end
    self.night = Config.CAMPAIGN_NIGHT_COUNT
    self.finalDifficulty = difficulty
    self.finalDifficultySelected = difficulty
    return self:BeginLevel(self:BuildFinalLevelConfig(difficulty), "final")
end

function Battle:ReturnHome()
    if self.state == "running" then
        self.state = "home"
        self.resultMessage = "本轮已暂停"
    end
end

function Battle:DismissResult()
    if self.state == "victory" or self.state == "defeat" then
        self.state = "home"
        self.cursor.visible = false
        return true
    end
    return false
end

function Battle:PushEvent(name)
    if #self.events >= 32 then
        table.remove(self.events, 1)
    end
    self.events[#self.events + 1] = name
end

function Battle:DrainEvents()
    local events = self.events
    self.events = {}
    return events
end

function Battle:AddParticle(x, y, color, vx, vy, life, size)
    if #self.particles >= Config.MAX_PARTICLES then
        table.remove(self.particles, 1)
    end
    self.particles[#self.particles + 1] = { x = x, y = y, color = color, vx = vx or 0, vy = vy or 0, life = life or 0.45, maxLife = life or 0.45, size = size or 3 }
end

function Battle:AddBurst(x, y, color, count, force)
    for index = 1, count do
        local angle = math.random() * math.pi * 2
        local speed = force * (0.45 + math.random() * 0.55)
        self:AddParticle(x, y, color, math.cos(angle) * speed, math.sin(angle) * speed, 0.28 + math.random() * 0.35, 2 + math.random() * 3)
    end
end

function Battle:AddRing(x, y, color, radius, speed, life, style)
    self.rings[#self.rings + 1] = { x = x, y = y, color = color, radius = radius or 8, speed = speed or 80, life = life or 0.5, maxLife = life or 0.5, style = style }
end

function Battle:AddSkillEffect(skillId, x, y, radius, sideIndex)
    if #self.skillEffects >= 48 then
        table.remove(self.skillEffects, 1)
    end
    local lifeBySkill = {
        [2002] = 0.48, [2003] = 0.58, [2004] = 0.68,
        [2005] = 0.62, [2007] = 0.72, [2008] = 0.54, [2009] = 0.64,
    }
    local life = lifeBySkill[skillId] or 0.5
    self.skillEffects[#self.skillEffects + 1] = {
        skillId = skillId, x = x, y = y, radius = radius or 42,
        side = sideIndex or 1, age = 0, life = life, maxLife = life,
    }
end

function Battle:AddGoldPickups(x, y, amount)
    amount = math.max(0, math.floor(tonumber(amount) or 0))
    if amount <= 0 then return end
    local stats = self:GetStats()
    local exactAmount = amount * (1 + (stats.goldGainBonus or 0)) + (self.goldGainRemainder or 0)
    amount = math.floor(exactAmount + 0.000001)
    self.goldGainRemainder = exactAmount - amount
    if amount <= 0 then return end
    local count = math.min(6, amount)
    local baseValue = math.floor(amount / count)
    local remainder = amount % count
    for index = 1, count do
        local angle = math.random() * math.pi * 2
        local scatter = 20 + math.random() * 34
        local duration = 0.64 + (index - 1) * 0.045 + math.random() * 0.08
        self.coinPickups[#self.coinPickups + 1] = {
            x = x, y = y, startX = x, startY = y,
            burstX = x + math.cos(angle) * scatter,
            burstY = y + math.sin(angle) * scatter - 10,
            targetX = 47.5, targetY = 118.5,
            value = baseValue + (index <= remainder and 1 or 0),
            age = -math.random() * 0.08, scatterTime = 0.18, duration = duration,
            rotation = math.random() * math.pi * 2,
        }
    end
end

function Battle:UpdateCoinPickups(dt)
    for index = #self.coinPickups, 1, -1 do
        local coin = self.coinPickups[index]
        coin.age = coin.age + dt
        if coin.age >= coin.duration then
            self.gold = self.gold + coin.value
            self.dirtySave = true
            self:PushEvent("coin")
            table.remove(self.coinPickups, index)
        elseif coin.age >= 0 then
            if coin.age < coin.scatterTime then
                local t = coin.age / coin.scatterTime
                local ease = 1 - (1 - t) * (1 - t)
                coin.x = coin.startX + (coin.burstX - coin.startX) * ease
                coin.y = coin.startY + (coin.burstY - coin.startY) * ease
            else
                local t = clamp((coin.age - coin.scatterTime) / math.max(0.01, coin.duration - coin.scatterTime), 0, 1)
                local ease = t * t * (3 - 2 * t)
                coin.x = coin.burstX + (coin.targetX - coin.burstX) * ease
                coin.y = coin.burstY + (coin.targetY - coin.burstY) * ease - math.sin(t * math.pi) * 42
            end
            coin.rotation = coin.rotation + dt * 11
        end
    end
end

function Battle:AddFloatingText(x, y, text, color, size, style)
    if #self.floatingText >= Config.MAX_FLOATING_TEXT then
        table.remove(self.floatingText, 1)
    end
    local life = style == "cursor" and 0.92 or 0.8
    self.floatingText[#self.floatingText + 1] = {
        x = x, y = y, text = text, color = color, size = size or 13,
        style = style, life = life, maxLife = life,
    }
end

function Battle:GetWallTarget(sideIndex)
    local side = Config.SIDES[sideIndex]
    local arena = self.arena
    -- The shipped arena's damage line is the inner edge of its thick stone wall.
    local inset = 82
    local along = 0.18 + math.random() * 0.64
    if side.id == "top" then
        return arena.x + arena.size * along, arena.y + inset
    elseif side.id == "right" then
        return arena.x + arena.size - inset, arena.y + arena.size * along
    elseif side.id == "bottom" then
        return arena.x + arena.size * along, arena.y + arena.size - inset
    end
    return arena.x + inset, arena.y + arena.size * along
end

function Battle:ChooseMonsterId()
    if self.crystalRemaining > 0 and self.spawnedDifficulty >= self.initialBudget * 0.16 then
        self.crystalRemaining = self.crystalRemaining - 1
        local stats = self:GetStats()
        local crystalWaveId = math.random() < stats.crystalQualityChance and "高品质晶石怪" or "低品质晶石怪"
        local crystalWave = Config.MONSTER_WAVES[crystalWaveId]
        return crystalWave.monsterIds[math.random(1, #crystalWave.monsterIds)], 0, crystalWaveId
    end
    local candidates = {}
    local bossWaves = {}
    local totalBossDifficulty = 0
    local minimumNormalDifficulty = math.huge
    for index = 1, #self.levelConfig.waves do
        local waveId = self.levelConfig.waves[index]
        local wave = Config.MONSTER_WAVES[waveId]
        local spawned = self.waveSpawnCounts[waveId] or 0
        local withinLimit = wave and (wave.maxRandomCount < 0 or spawned < wave.maxRandomCount)
        if wave and withinLimit and wave.boss and wave.difficulty <= self.spawnBudget then
            bossWaves[#bossWaves + 1] = wave
            totalBossDifficulty = totalBossDifficulty + wave.difficulty
        elseif wave and withinLimit and not wave.boss and wave.difficulty <= self.spawnBudget then
            candidates[#candidates + 1] = wave
            minimumNormalDifficulty = math.min(minimumNormalDifficulty, wave.difficulty)
        end
    end
    if #bossWaves > 0 and (#candidates == 0 or self.spawnBudget <= totalBossDifficulty + minimumNormalDifficulty) then
        local bossWave = bossWaves[1]
        local monsterId = bossWave.monsterIds[math.random(1, #bossWave.monsterIds)]
        return monsterId, bossWave.difficulty, bossWave.id
    end
    if #candidates == 0 then
        return nil
    end
    local wave = candidates[math.random(1, #candidates)]
    local monsterId = wave.monsterIds[math.random(1, #wave.monsterIds)]
    return monsterId, wave.difficulty, wave.id
end

function Battle:GetActiveEnemyCount()
    local count = 0
    for index = 1, #self.enemies do
        if not self.enemies[index].dead then count = count + 1 end
    end
    return count
end

function Battle:SpawnEnemy()
    if self:GetActiveEnemyCount() >= Config.MAX_ENEMIES or self.spawnBudget <= 0 then
        return false
    end
    local id, difficulty, waveId = self:ChooseMonsterId()
    if not id then
        self.spawnBudget = 0
        return false
    end
    local archetype = Config.MONSTERS[id]
    local sideIndex = math.random(1, 4)
    local tx, ty = self:GetWallTarget(sideIndex)
    local arena = self.arena
    local hpScale = 1 + (self.levelConfig.hp or 0) / 100
    local atkScale = 1 + (self.levelConfig.atk or 0) / 100
    local curve = Battle.ComputeEnemyCurve(self.night or self.nextNight, id, {
        levelConfig = self.levelConfig,
        arenaSize = arena.size,
    })
    local hp = curve and curve.hp or math.max(1, math.floor(archetype.hp * hpScale + 0.5))
    self.enemies[#self.enemies + 1] = {
        id = id,
        name = archetype.name,
        sprite = archetype.sprite,
        side = sideIndex,
        x = arena.x + arena.size * 0.5 + (math.random() - 0.5) * 18,
        y = arena.y + arena.size * 0.5 + (math.random() - 0.5) * 18,
        tx = tx,
        ty = ty,
        hp = hp,
        maxHP = hp,
        reservedDamage = 0,
        speed = curve and curve.speed or (archetype.speed * arena.size / 12 * (1 + (self.levelConfig.moveSpeed or 0) / 100)),
        wallDamage = curve and curve.wallDamage or math.max(1, math.floor(archetype.wallDamage * atkScale + 0.5)),
        attackInterval = archetype.attackInterval,
        attackTimer = 0.2 + math.random() * 0.35,
        wait = archetype.wait or 0.2,
        reward = archetype.reward,
        crystal = archetype.crystal or 0,
        difficulty = difficulty,
        size = archetype.size,
        boss = archetype.boss,
        flash = 0,
        bob = math.random() * math.pi * 2,
        atWall = false,
        dead = false,
    }
    if difficulty > 0 then
        self.spawnBudget = math.max(0, self.spawnBudget - difficulty)
        self.spawnedDifficulty = self.spawnedDifficulty + difficulty
        self.waveSpawnCounts[waveId] = (self.waveSpawnCounts[waveId] or 0) + 1
    end
    return true
end

function Battle:GetDefenderPosition(sideIndex, slot, count)
    local sidePositions = WallData.positions[sideIndex]
    local source = sidePositions and sidePositions[math.max(1, math.min(#sidePositions, slot))]
    if source then
        return WallData.centerX + source[1] * WallData.pixelsPerWorldUnit,
            WallData.centerY - source[2] * WallData.pixelsPerWorldUnit
    end
    local arena = self.arena
    local t = count <= 1 and 0.5 or (slot - 0.5) / count
    local padding = 0.12
    t = padding + t * (1 - padding * 2)
    if sideIndex == 1 then
        return arena.x + arena.size * t, arena.y + 45
    elseif sideIndex == 2 then
        return arena.x + arena.size - 45, arena.y + arena.size * t
    elseif sideIndex == 3 then
        return arena.x + arena.size * (1 - t), arena.y + arena.size - 45
    end
    return arena.x + 45, arena.y + arena.size * (1 - t)
end

function Battle:GetHeroPosition(sideIndex)
    local source = WallData.heroes[sideIndex]
    if source then
        return WallData.centerX + source[1] * WallData.pixelsPerWorldUnit,
            WallData.centerY - source[2] * WallData.pixelsPerWorldUnit
    end
    return self:GetDefenderPosition(sideIndex, 1, 1)
end

function Battle:GetReservedHP(enemy)
    if not enemy or enemy.dead then
        return 0
    end
    local hp = tonumber(enemy.hp) or 0
    return math.max(0, hp - (enemy.reservedDamage or 0))
end

function Battle:ReserveDamage(enemy, amount)
    if not enemy or enemy.dead then
        return 0
    end
    amount = math.max(0, tonumber(amount) or 0)
    enemy.reservedDamage = (enemy.reservedDamage or 0) + amount
    return amount
end

function Battle:ReleaseReservation(enemy, amount)
    if not enemy then
        return
    end
    amount = math.max(0, tonumber(amount) or 0)
    enemy.reservedDamage = math.max(0, (enemy.reservedDamage or 0) - amount)
end

function Battle:FindTarget(sideIndex, predictedDamage, options)
    options = options or {}
    predictedDamage = math.max(0, tonumber(predictedDamage) or 0)
    local allowOverkill = options.allowOverkill ~= false
    local exclude = options.exclude
    local excluded = options.excluded
    local sourceX, sourceY = tonumber(options.sourceX), tonumber(options.sourceY)
    local maxRange = tonumber(options.maxRange)
    local primary, fallback = nil, nil
    local bestPrimary, bestFallback = math.huge, math.huge
    for index = 1, #self.enemies do
        local enemy = self.enemies[index]
        local inRange = not maxRange or not sourceX or not sourceY
            or distance(sourceX, sourceY, enemy.x, enemy.y) <= maxRange
        if not enemy.dead and enemy.side == sideIndex and enemy ~= exclude
            and not (excluded and excluded[enemy]) and inRange then
            local remaining = distance(enemy.x, enemy.y, enemy.tx, enemy.ty)
            if remaining < bestFallback then
                bestFallback = remaining
                fallback = enemy
            end
            -- Original demo archers prioritize the enemy closest to the wall.
            -- Skip targets whose remaining HP is already covered by in-flight shots.
            if self:GetReservedHP(enemy) > 0 then
                if remaining < bestPrimary then
                    bestPrimary = remaining
                    primary = enemy
                end
            end
        end
    end
    if primary then
        return primary
    end
    if allowOverkill then
        return fallback
    end
    return nil
end

function Battle:GetCursorInterval(stats)
    stats = stats or self:GetStats()
    return Config.CURSOR.interval / stats.cursorSpeed
end

function Battle:GetArcherInterval(stats)
    stats = stats or self:GetStats()
    return Config.ARCHER.interval / stats.archerSpeed
end

function Battle:GetHeroInterval(hero, stats)
    stats = stats or self:GetStats()
    local interval = hero and hero.interval or Config.HERO.interval
    return interval / stats.heroSpeed
end

function Battle:ShootSide(sideIndex, stats)
    stats = stats or self:GetCombatStats(sideIndex, "captain")
    local total = self:GetArcherCountForSide(sideIndex, stats)
    if total <= 0 then
        return
    end
    local archer = self:GetArcherForSide(sideIndex) or Config.ARCHER
    local visualCount = math.min(12, total)
    local damageScale = total / visualCount
    local fired = 0
    for slot = 1, visualCount do
        local rapidFire = archer.id == 20001 and stats.archerEileenPassiveUnlocked and math.random() < 0.02
        local shotCount = rapidFire and 2 or 1
        for shot = 1, shotCount do
            if #self.projectiles >= Config.MAX_PROJECTILES then break end
            local berserk = math.random() < stats.archerBerserkChance
            local critical = math.random() < stats.archerCrit
            local baseDamage = stats.archerDamage * damageScale * stats.damageMultiplier * (berserk and 2 or 1)
            if critical then
                baseDamage = baseDamage * stats.archerCritDamageMultiplier
            end
            local x, y = self:GetDefenderPosition(sideIndex, slot, visualCount)
            local maxRange = (Config.ARCHER.range or 6) * WallData.pixelsPerWorldUnit
                * (1 + stats.archerRadiusBonus)
            local target = self:FindTarget(sideIndex, baseDamage, {
                sourceX = x, sourceY = y, maxRange = maxRange,
            })
            if not target then
                break
            end
            local bossMultiplier = target.boss and (1 + stats.archerBossBonus) or 1
            local damage = baseDamage * bossMultiplier
            self:ReserveDamage(target, damage)
            self.projectiles[#self.projectiles + 1] = {
                x = x + (shot - 1) * 3, y = y, target = target,
                side = sideIndex,
                damage = damage,
                reserved = damage,
                speed = Config.ARCHER.projectileSpeed,
                color = berserk and Config.COLORS.danger or Config.COLORS.gold,
                penetration = stats.archerPenetration,
                remainingPenetrations = 0,
                projectileSize = 1 + stats.archerProjectileSizeBonus,
                life = 2.2,
                archerId = archer.id,
                kind = "archer",
                explosive = stats.explosiveArrowUnlocked and math.random() < 0.05,
                explosiveRadius = 38 * (1 + stats.archerProjectileSizeBonus),
                critical = critical,
                hitTargets = {},
            }
            fired = fired + 1
        end
    end
    if fired > 0 then
        self:PushEvent("bow")
    end
end

function Battle:DamageEnemiesInRadius(x, y, radius, amount, color, status, critical)
    local hit = 0
    for index = 1, #self.enemies do
        local enemy = self.enemies[index]
        if not enemy.dead and distance(x, y, enemy.x, enemy.y) <= radius then
            if status == "burn" then
                enemy.burnLife = math.max(enemy.burnLife or 0, 3)
                enemy.burnTimer = math.min(enemy.burnTimer or 0.5, 0.5)
                enemy.burnDamage = math.max(enemy.burnDamage or 0, amount * 0.2)
            end
            self:DamageEnemy(enemy, amount, color, critical == true)
            hit = hit + 1
        end
    end
    return hit
end

function Battle:ActivateHeroSpecial(sideIndex, hero, target, x, y, stats)
    local skill = hero.specialSkill
    if not skill then return false end
    local color = HERO_SKILL_COLORS[hero.profession] or Config.COLORS.crystal
    local damage = (skill.damage + (stats.heroSkillDamageByAttribute[hero.skillAttribute] or 0)) * stats.damageMultiplier
    local critical = math.random() < stats.heroCrit
    if critical then
        damage = damage * stats.heroCritDamageMultiplier
    end
    local radius = math.max(34, (skill.size or 1) * 22 * (1 + stats.heroProjectileSizeBonus))
    self:AddFloatingText(target.x, target.y - target.size * 0.85, skill.name, color, 16)
    self:AddSkillEffect(skill.id, target.x, target.y, radius, sideIndex)

    if skill.skillType == 3 or skill.skillType == 5 or skill.skillType == 6
        or skill.skillType == 7 or skill.skillType == 9 or skill.skillType == 10 then
        local hits = skill.hitCount or math.max(1, skill.count or 1)
        self:AddRing(target.x, target.y, color, radius * 0.25, radius * 2.4, 0.42, "hero_skill")
        self:AddBurst(target.x, target.y, color, 10 + hits * 2, 95)
        for hitIndex = 1, hits do
            self:DamageEnemiesInRadius(target.x, target.y, radius, damage, color,
                skill.skillType == 9 and "burn" or nil, critical)
        end
        return true
    end

    local projectileCount = math.max(1, skill.count or 1) + stats.projectileExtraCount
    if math.random() < stats.projectileExtraChance then projectileCount = projectileCount + 1 end
    for projectileIndex = 1, math.min(6, projectileCount) do
        if #self.projectiles >= Config.MAX_PROJECTILES then break end
        self.projectiles[#self.projectiles + 1] = {
            x = x + (projectileIndex - 1) * 3, y = y, target = target, side = sideIndex,
            damage = damage, reserved = damage, speed = (skill.speed or 10) * 42, color = color,
            penetration = stats.heroPenetration,
            remainingPenetrations = math.max(0, skill.penetration or 0),
            projectileSize = (skill.size or 1) * (1 + stats.heroProjectileSizeBonus),
            life = 2.4, special = true, skillId = skill.id, skillName = skill.name, kind = "hero",
            critical = critical, hitTargets = {},
        }
        self:ReserveDamage(target, damage)
    end
    return true
end

function Battle:HeroShoot(sideIndex, stats)
    local hero = self:GetHeroForSide(sideIndex)
    if not hero or #self.projectiles >= Config.MAX_PROJECTILES then
        return
    end
    stats = stats or self:GetCombatStats(sideIndex, "hero")
    local x, y = self:GetHeroPosition(sideIndex)
    local normalSkill = hero.normalSkill or {}
    local nextShot = self.heroShots[sideIndex] + 1
    local special = nextShot % hero.specialEvery == 0
    local attackSkill = special and hero.specialSkill or normalSkill
    local maxRange = ((attackSkill and attackSkill.range) or normalSkill.range or 7)
        * WallData.pixelsPerWorldUnit
        * (1 + stats.heroRadiusBonus)
    local target = self:FindTarget(sideIndex, 0, {
        sourceX = x, sourceY = y, maxRange = maxRange,
    })
    if not target then return end
    self.heroShots[sideIndex] = nextShot
    if special and self:ActivateHeroSpecial(sideIndex, hero, target, x, y, stats) then
        return
    end
    local projectileCount = 1 + stats.projectileExtraCount
    if math.random() < stats.projectileExtraChance then
        projectileCount = projectileCount + 1
    end
    local critical = math.random() < stats.heroCrit
    local damage = (hero.damage + stats.heroDamage) * stats.damageMultiplier
    if critical then
        damage = damage * stats.heroCritDamageMultiplier
    end
    local color = HERO_SKILL_COLORS[hero.profession] or { 119, 174, 255, 255 }
    for projectileIndex = 1, math.min(6, projectileCount) do
        local shotTarget = projectileIndex == 1 and target or (self:FindTarget(sideIndex, damage, {
            sourceX = x, sourceY = y, maxRange = maxRange,
        }) or target)
        self:ReserveDamage(shotTarget, damage)
        self.projectiles[#self.projectiles + 1] = {
            x = x + (projectileIndex - 1) * 2, y = y, target = shotTarget, side = sideIndex,
            damage = damage,
            reserved = damage,
            speed = hero.projectileSpeed,
            color = color,
            penetration = stats.heroPenetration,
            remainingPenetrations = math.max(0, normalSkill.penetration or 0),
            projectileSize = (normalSkill.size or 0.8) * (1 + stats.heroProjectileSizeBonus),
            skillId = normalSkill.id,
            life = 2.2,
            special = false,
            kind = "hero",
            critical = critical,
            hitTargets = {},
        }
    end
end

function Battle:ExplodeSeed(enemy)
    local damage = enemy.seedDamage
    if not damage or damage <= 0 then return end
    enemy.seedDamage = nil
    local radius = enemy.seedRadius or 52
    local color = HERO_SKILL_COLORS[3]
    self:AddSkillEffect(2009, enemy.x, enemy.y, radius, enemy.side)
    self:AddRing(enemy.x, enemy.y, color, 8, radius * 2.8, 0.42, "seed")
    self:AddBurst(enemy.x, enemy.y, color, 14, 115)
    for index = 1, #self.enemies do
        local target = self.enemies[index]
        if target ~= enemy and not target.dead and distance(enemy.x, enemy.y, target.x, target.y) <= radius then
            self:DamageEnemy(target, damage, color, false)
        end
    end
end

function Battle:SpawnChest(x, y)
    local archetype = Config.MONSTERS["宝箱怪"]
    if not archetype or self:GetActiveEnemyCount() >= Config.MAX_ENEMIES then
        return false
    end
    local sideIndex = 1
    local best = math.huge
    for index = 1, 4 do
        local tx, ty = self:GetWallTarget(index)
        local d = distance(x, y, tx, ty)
        if d < best then
            best = d
            sideIndex = index
        end
    end
    local tx, ty = self:GetWallTarget(sideIndex)
    local hp = math.max(1, math.floor(archetype.hp + 0.5))
    self.enemies[#self.enemies + 1] = {
        id = "宝箱怪", name = archetype.name, sprite = archetype.sprite, side = sideIndex,
        x = x, y = y, tx = tx, ty = ty, hp = hp, maxHP = hp, reservedDamage = 0,
        speed = 0, wallDamage = 0, attackInterval = 999, attackTimer = 999,
        wait = 999, reward = archetype.reward, crystal = archetype.crystal or 0,
        difficulty = 0, size = archetype.size, boss = false, flash = 0.12,
        bob = 0, atWall = true, dead = false, chest = true,
    }
    self:AddFloatingText(x, y - 18, "宝箱怪", Config.COLORS.crystal, 16)
    return true
end

function Battle:DamageEnemy(enemy, amount, color, critical, source)
    if not enemy or enemy.dead then
        return
    end
    enemy.hp = enemy.hp - amount
    enemy.flash = 0.1
    local text = (critical and "暴击 " or "") .. tostring(math.max(1, math.floor(amount + 0.5)))
    local textColor = color or Config.COLORS.text
    local textSize = critical and 17 or 13
    local textStyle = nil
    if source == "cursor" then
        textColor = critical and CURSOR_CRIT_COLOR or CURSOR_DAMAGE_COLOR
        textSize = critical and 29 or 23
        textStyle = "cursor"
    end
    self:AddFloatingText(enemy.x, enemy.y - enemy.size * 0.55, text, textColor, textSize, textStyle)
    if enemy.hp <= 0 then
        enemy.dead = true
        enemy.reservedDamage = 0
        local stats = self:GetStats()
        local goldReward = math.max(0, enemy.reward + math.floor(stats.goldDropFlat or 0))
        local crystalReward = enemy.crystal
        if crystalReward <= 0 and not enemy.boss and math.random() < stats.normalCrystalChance then
            crystalReward = 1
        end
        self.crystals = self.crystals + crystalReward
        self:RollEquipmentDrop(enemy, stats)
        self:AddBurst(enemy.x, enemy.y, enemy.crystal > 0 and Config.COLORS.crystal or Config.COLORS.gold, enemy.boss and 22 or 8, enemy.boss and 150 or 75)
        if goldReward > 0 then
            self:AddGoldPickups(enemy.x, enemy.y, goldReward)
        end
        if crystalReward > 0 then
            self:AddFloatingText(enemy.x, enemy.y + 2, "+" .. tostring(crystalReward), Config.COLORS.crystal, 14)
        end
        if source == "cursor" and not enemy.chest and stats.cursorChestChance > 0 and math.random() < stats.cursorChestChance then
            self:SpawnChest(enemy.x, enemy.y)
        end
        self.dirtySave = true
        self:PushEvent("kill")
        self:ExplodeSeed(enemy)
    else
        self:AddBurst(enemy.x, enemy.y, color or Config.COLORS.text, 2, 35)
        self:PushEvent("hit")
    end
end

function Battle:SetCursor(x, y)
    if self.state ~= "running" then
        return
    end
    local arena = self.arena
    self.cursor.x = clamp(x, arena.x + 18, arena.x + arena.size - 18)
    self.cursor.y = clamp(y, arena.y + 18, arena.y + arena.size - 18)
    self.cursor.visible = true
end

function Battle:CursorAttack()
    if not self.cursor.visible then
        return
    end
    local stats = self:GetStats()
    local didHit = false
    local critical = math.random() < stats.cursorCrit
    local damage = stats.cursorBase * stats.damageMultiplier * (critical and stats.cursorCritDamageMultiplier or 1)
    local hitCount = math.random() < stats.cursorDoubleChance and 2 or 1
    for index = 1, #self.enemies do
        local enemy = self.enemies[index]
        if not enemy.dead and distance(self.cursor.x, self.cursor.y, enemy.x, enemy.y) <= stats.cursorRadius then
            for hitIndex = 1, hitCount do
                self:DamageEnemy(enemy, damage, Config.COLORS.cursor, critical, "cursor")
            end
            didHit = true
        end
    end
    self.cursor.pulse = 0.28
    self:AddRing(self.cursor.x, self.cursor.y, Config.COLORS.cursor, stats.cursorRadius * 0.45, stats.cursorRadius * 1.7, 0.36, "cursor")
    if didHit then
        self:PushEvent("hit")
    end
end

function Battle:RandomCursorAttack()
    local stats = self:GetStats()
    if stats.randomCursorEnabled <= 0 or #self.enemies == 0 then
        return
    end
    local shots = math.max(1, 1 + math.floor(stats.randomCursorCount))
    for shotIndex = 1, shots do
        local candidates = {}
        for enemyIndex = 1, #self.enemies do
            if not self.enemies[enemyIndex].dead then
                candidates[#candidates + 1] = self.enemies[enemyIndex]
            end
        end
        if #candidates == 0 then
            break
        end
        local target = candidates[math.random(1, #candidates)]
        self:AddRing(target.x, target.y, Config.COLORS.cursor, 6, 100, 0.3)
        self:DamageEnemy(target, stats.cursorBase * stats.damageMultiplier, Config.COLORS.cursor, false, "cursor")
    end
end

local DRAGON_ASSISTS = {
    { name = "红龙", color = { 255, 91, 45, 255 }, penetration = 3 },
    { name = "冰龙", color = { 92, 196, 255, 255 }, penetration = 5 },
    { name = "土龙", color = { 212, 155, 71, 255 }, penetration = 5 },
    { name = "雷龙", color = { 190, 111, 255, 255 }, penetration = 5 },
}

function Battle:StartDragonAssist()
    if self.dragonAssistsRemaining <= 0 or #self.enemies == 0 then
        return false
    end
    self.dragonAssistType = math.random(1, #DRAGON_ASSISTS)
    self.dragonAssistLife = 10
    self.dragonAssistShotTimer = 0
    local assist = DRAGON_ASSISTS[self.dragonAssistType]
    local cx = self.arena.x + self.arena.size * 0.5
    local cy = self.arena.y + self.arena.size * 0.5
    self.message = assist.name .. "降临 · 随机助战"
    self.messageTimer = 2.2
    self:AddRing(cx, cy, assist.color, 12, 118, 0.65, "dragon")
    self:AddBurst(cx, cy, assist.color, 18, 125)
    self:PushEvent("upgrade")
    return true
end

function Battle:UpdateDragonAssist(dt)
    if self.dragonAssistLife > 0 then
        self.dragonAssistLife = math.max(0, self.dragonAssistLife - dt)
        self.dragonAssistShotTimer = self.dragonAssistShotTimer - dt
        if self.dragonAssistShotTimer <= 0 and #self.projectiles < Config.MAX_PROJECTILES then
            local candidates = {}
            for index = 1, #self.enemies do
                if not self.enemies[index].dead then
                    candidates[#candidates + 1] = self.enemies[index]
                end
            end
            if #candidates > 0 then
                local assist = DRAGON_ASSISTS[self.dragonAssistType]
                local target = candidates[math.random(1, #candidates)]
                local stats = self:GetStats()
                local damage = math.max(1, stats.cursorBase * 0.5) * stats.damageMultiplier
                self:ReserveDamage(target, damage)
                self.projectiles[#self.projectiles + 1] = {
                    x = self.arena.x + self.arena.size * 0.5,
                    y = self.arena.y + self.arena.size * 0.5,
                    target = target,
                    side = target.side,
                    damage = damage,
                    reserved = damage,
                    speed = 300,
                    color = assist.color,
                    penetration = 0,
                    remainingPenetrations = assist.penetration,
                    projectileSize = 2.2,
                    life = 2.5,
                    special = true,
                    hitTargets = {},
                }
            end
            self.dragonAssistShotTimer = self.dragonAssistShotTimer + 0.3
        end
        if self.dragonAssistLife <= 0 then
            self.dragonAssistsRemaining = math.max(0, self.dragonAssistsRemaining - 1)
            self.dragonAssistTimer = 4 + math.random() * 3
        end
    elseif self.dragonAssistsRemaining > 0 then
        self.dragonAssistTimer = self.dragonAssistTimer - dt
        if self.dragonAssistTimer <= 0 then
            self:StartDragonAssist()
        end
    end
end

function Battle:TryUpgrade(id)
    local ok, message = Skills.TryUpgrade(self, id)
    self.message = message
    self.messageTimer = 1.4
    self:PushEvent(ok and "upgrade" or "deny")
    return ok
end

function Battle:TryQuickUpgrade(kind)
    local ok, message = Skills.TryQuickUpgrade(self, kind)
    self.message = message
    self.messageTimer = 1.4
    self:PushEvent(ok and "upgrade" or "deny")
    return ok
end

function Battle:AddEquipmentDrop(drop, stats)
    if #self.inventory >= Config.EQUIPMENT_CAPACITY then
        return false
    end
    local quality = weightedChoice(drop.commonWeights, 0)
    quality = clamp(quality, 0, drop.maxQuality or 0)
    local position = weightedChoice(drop.weaponWeights, math.random(1, 4))
    local candidates = {}
    for index = 1, #Config.EQUIPMENT_ORDER do
        local item = Config.EQUIPMENT_BY_ID[Config.EQUIPMENT_ORDER[index]]
        if item.quality == quality and item.pos == position then
            candidates[#candidates + 1] = item.id
        end
    end
    if #candidates == 0 then
        return false
    end
    local itemId = candidates[math.random(1, #candidates)]
    self.inventory[#self.inventory + 1] = { id = itemId, level = 0, locked = false, new = true }
    self.runDrops[#self.runDrops + 1] = { id = itemId, level = 0, locked = false, new = true }
    self.equipmentDrops = self.equipmentDrops + 1
    local item = Config.EQUIPMENT_BY_ID[itemId]
    self:AddFloatingText(self.arena.x + self.arena.size * 0.5, self.arena.y + self.arena.size * 0.42, "获得 " .. item.name, Config.COLORS.crystal, 15)
    self:PushEvent("upgrade")
    if stats.materialDoubleChance > 0 and math.random() < stats.materialDoubleChance and #self.inventory < Config.EQUIPMENT_CAPACITY then
        self.inventory[#self.inventory + 1] = { id = itemId, level = 0, locked = false, new = true }
        self.runDrops[#self.runDrops + 1] = { id = itemId, level = 0, locked = false, new = true }
        self.equipmentDrops = self.equipmentDrops + 1
    end
    return true
end

function Battle:RollEquipmentDrop(enemy, stats)
    local levelConfig = self.levelConfig
    if not levelConfig then
        return false
    end
    local drop = Config.LEVEL_DROPS[levelConfig.dropDay or self.night]
    if not drop or #self.inventory >= Config.EQUIPMENT_CAPACITY then
        return false
    end
    if self.equipmentDrops >= (drop.maxPerRun or 0) then
        return false
    end
    local guaranteed = enemy.boss and (drop.bossGuaranteed or 0) > 0
    local dropRate = (drop.dropRate or 0) + (self.levelConfig.dropRateBonus or 0)
    if not guaranteed and math.random() * 100 >= dropRate then
        return false
    end
    return self:AddEquipmentDrop(drop, stats or self:GetStats())
end

local function finishEquipmentAction(self, ok, message)
    self.message = message
    self.messageTimer = 1.8
    self:PushEvent(ok and "upgrade" or "deny")
    if ok then
        self.dirtySave = true
    end
    return ok, message
end

function Battle:EquipInventoryItem(inventoryIndex, sideIndex)
    return finishEquipmentAction(self, Equipment.EquipInventoryItem(self, inventoryIndex, sideIndex))
end

function Battle:UnequipItem(sideIndex, role, slot)
    return finishEquipmentAction(self, Equipment.Unequip(self, sideIndex, role, slot))
end

function Battle:SortInventory()
    return finishEquipmentAction(self, Equipment.SortInventory(self))
end

function Battle:QuickMergeEquipment()
    return finishEquipmentAction(self, Equipment.QuickMerge(self))
end

function Battle:RecycleInventory()
    return finishEquipmentAction(self, Equipment.RecycleInventory(self))
end

function Battle:StrengthenEquipment(sideIndex, role, slot)
    return finishEquipmentAction(self, Equipment.Strengthen(self, sideIndex, role, slot))
end

function Battle:FinishVictory()
    self.state = "victory"
    local stats = self:GetStats()
    local levelConfig = self.levelConfig or {}
    local earnedGold = math.max(0, self.gold - (self.runStartGold or self.gold))
    local earnedCrystals = math.max(0, self.crystals - (self.runStartCrystals or self.crystals))
    local goldBonusPercent = (levelConfig.settlementGoldBonus or 0) + (stats.goldSettlementBonus or 0)
    local crystalBonusPercent = (levelConfig.settlementCrystalBonus or 0) + (stats.crystalSettlementBonus or 0)
    local bonusGold = math.floor(earnedGold * goldBonusPercent / 100 + 0.5)
    local bonusCrystals = math.floor(earnedCrystals * crystalBonusPercent / 100 + 0.5)
    self.gold = self.gold + bonusGold
    self.crystals = self.crystals + bonusCrystals
    if self.activeMode == "final" then
        self.resultMessage = "最终之夜 · 难度 " .. tostring(self.finalDifficulty) .. " 通关"
        self.finalDifficultySelected = self.finalDifficulty
    else
        self.bestNight = math.max(self.bestNight, self.night)
    end
    if self.activeMode == "campaign" and self.night < Config.CAMPAIGN_NIGHT_COUNT then
        self.nextNight = self.night + 1
        self.resultMessage = "第 " .. tostring(self.night) .. " 晚守卫成功"
    elseif self.activeMode == "campaign" then
        self.nextNight = Config.CAMPAIGN_NIGHT_COUNT
        self.resultMessage = "第 30 晚守卫成功 · 可进行转生"
    end
    if self.night == 1 then
        self.gold = self.gold + math.floor(3 * (1 + (stats.goldGainBonus or 0)) + 0.5)
    end
    self.dirtySave = true
    self:PushEvent("win")
end

function Battle:FinishDefeat()
    self.state = "defeat"
    self.resultMessage = "城墙失守 · 可重新挑战第 " .. tostring(self.night) .. " 晚"
    self.dirtySave = true
    self:PushEvent("defeat")
end

function Battle:RetargetProjectile(projectile)
    local previous = projectile.target
    if projectile.reserved and previous then
        self:ReleaseReservation(previous, projectile.reserved)
        projectile.reserved = 0
    end
    local nextTarget = self:FindTarget(projectile.side, projectile.damage, {
        exclude = previous, excluded = projectile.hitTargets,
    })
    if not nextTarget then
        return false
    end
    projectile.target = nextTarget
    projectile.reserved = projectile.damage
    self:ReserveDamage(nextTarget, projectile.damage)
    return true
end

function Battle:UpdateProjectiles(dt)
    for index = #self.projectiles, 1, -1 do
        local projectile = self.projectiles[index]
        projectile.life = projectile.life - dt
        local target = projectile.target
        if projectile.life <= 0 then
            if projectile.reserved then self:ReleaseReservation(target, projectile.reserved) end
            table.remove(self.projectiles, index)
        elseif not target or target.dead then
            if not self:RetargetProjectile(projectile) then
                table.remove(self.projectiles, index)
            end
        else
            local d = distance(projectile.x, projectile.y, target.x, target.y)
            local step = projectile.speed * dt
            if d <= step + 3 then
                if projectile.reserved then
                    self:ReleaseReservation(target, projectile.reserved)
                    projectile.reserved = 0
                end
                if projectile.skillId == 2009 then
                    target.seedDamage = projectile.damage
                    target.seedRadius = math.max(44, (projectile.projectileSize or 2) * 24)
                end
                projectile.hitTargets = projectile.hitTargets or {}
                projectile.hitTargets[target] = true
                self:DamageEnemy(target, projectile.damage, projectile.color, projectile.critical == true)
                if projectile.explosive then
                    local radius = projectile.explosiveRadius or 38
                    self:AddRing(target.x, target.y, Config.COLORS.gold, 5, 125, 0.34, "explosive_arrow")
                    self:DamageEnemiesInRadius(target.x, target.y, radius, projectile.damage, Config.COLORS.gold)
                end
                if projectile.special then
                    self:AddRing(target.x, target.y, projectile.color, 6, 120, 0.35, "hero_skill")
                    self:AddSkillEffect(projectile.skillId, target.x, target.y, math.max(34, (projectile.projectileSize or 1) * 24), projectile.side)
                end
                local nextTarget = nil
                local nextDistance = math.huge
                local remaining = math.max(0, math.floor(projectile.remainingPenetrations or 0))
                local canPenetrate = remaining > 0 or math.random() < (projectile.penetration or 0)
                if canPenetrate then
                    for enemyIndex = 1, #self.enemies do
                        local enemy = self.enemies[enemyIndex]
                        if enemy ~= target and not enemy.dead and enemy.side == projectile.side
                            and not projectile.hitTargets[enemy] then
                            local candidateDistance = distance(projectile.x, projectile.y, enemy.x, enemy.y)
                            if candidateDistance < nextDistance then
                                nextDistance = candidateDistance
                                nextTarget = enemy
                            end
                        end
                    end
                end
                if nextTarget then
                    projectile.target = nextTarget
                    projectile.reserved = projectile.damage
                    self:ReserveDamage(nextTarget, projectile.damage)
                    if remaining > 0 then
                        projectile.remainingPenetrations = remaining - 1
                    else
                        projectile.penetration = math.max(0, (projectile.penetration or 0) - 0.15)
                    end
                else
                    table.remove(self.projectiles, index)
                end
            else
                projectile.x = projectile.x + (target.x - projectile.x) / d * step
                projectile.y = projectile.y + (target.y - projectile.y) / d * step
            end
        end
    end
end

function Battle:UpdateEnemies(dt)
    local stats = self:GetStats()
    for index = #self.enemies, 1, -1 do
        local enemy = self.enemies[index]
        if enemy.dead then
            table.remove(self.enemies, index)
        else
            if (enemy.burnLife or 0) > 0 then
                enemy.burnLife = math.max(0, enemy.burnLife - dt)
                enemy.burnTimer = (enemy.burnTimer or 0.5) - dt
                if enemy.burnTimer <= 0 then
                    enemy.burnTimer = enemy.burnTimer + 0.5
                    self:DamageEnemy(enemy, math.max(1, enemy.burnDamage or 1), HERO_SKILL_COLORS[4], false)
                end
            end
            enemy.flash = math.max(0, enemy.flash - dt)
            enemy.bob = enemy.bob + dt * 4
            if enemy.wait > 0 then
                enemy.wait = enemy.wait - dt
            elseif not enemy.atWall then
                local d = distance(enemy.x, enemy.y, enemy.tx, enemy.ty)
                local step = enemy.speed * dt
                if d <= step + 3 then
                    enemy.x, enemy.y = enemy.tx, enemy.ty
                    enemy.atWall = true
                else
                    enemy.x = enemy.x + (enemy.tx - enemy.x) / d * step
                    enemy.y = enemy.y + (enemy.ty - enemy.y) / d * step
                end
            else
                enemy.attackTimer = enemy.attackTimer - dt
                if enemy.attackTimer <= 0 then
                    enemy.attackTimer = enemy.attackTimer + enemy.attackInterval
                    if math.random() < stats.wallDodge then
                        self:AddFloatingText(enemy.x, enemy.y - 15, "闪避", Config.COLORS.crystal, 15)
                    else
                        local damage = math.max(1, enemy.wallDamage - stats.wallDefense)
                        self.wallHP = math.max(0, self.wallHP - damage)
                        self.wallFlash[enemy.side] = 0.16
                        self.shake = math.min(7, self.shake + 2.5)
                        self:AddBurst(enemy.x, enemy.y, Config.COLORS.danger, 5, 60)
                        self:AddFloatingText(enemy.x, enemy.y - 15, "-" .. tostring(damage), Config.COLORS.danger, 15)
                        self:PushEvent("wall_hit")
                    end
                end
            end
        end
    end
end

function Battle:UpdateVFX(dt)
    self.messageTimer = math.max(0, self.messageTimer - dt)
    self.cursor.pulse = math.max(0, self.cursor.pulse - dt)
    self:UpdateCoinPickups(dt)
    self.shake = math.max(0, self.shake - dt * 18)
    for index = 1, 4 do
        local flash = tonumber(self.wallFlash[index]) or 0
        self.wallFlash[index] = math.max(0, flash - dt)
    end
    for index = #self.particles, 1, -1 do
        local particle = self.particles[index]
        particle.life = particle.life - dt
        if particle.life <= 0 then
            table.remove(self.particles, index)
        else
            particle.x = particle.x + particle.vx * dt
            particle.y = particle.y + particle.vy * dt
            particle.vx = particle.vx * (1 - math.min(0.9, dt * 3))
            particle.vy = particle.vy * (1 - math.min(0.9, dt * 3))
        end
    end
    for index = #self.rings, 1, -1 do
        local ring = self.rings[index]
        ring.life = ring.life - dt
        if ring.life <= 0 then
            table.remove(self.rings, index)
        else
            ring.radius = ring.radius + ring.speed * dt
        end
    end
    for index = #self.skillEffects, 1, -1 do
        local effect = self.skillEffects[index]
        effect.age = effect.age + dt
        effect.life = effect.life - dt
        if effect.life <= 0 then
            table.remove(self.skillEffects, index)
        end
    end
    for index = #self.floatingText, 1, -1 do
        local item = self.floatingText[index]
        item.life = item.life - dt
        if item.life <= 0 then
            table.remove(self.floatingText, index)
        else
            item.y = item.y - 22 * dt
        end
    end
end

function Battle:UpdateSim(dt)
    self:UpdateVFX(dt)
    if self.state ~= "running" then
        return
    end

    self.spawnTimer = self.spawnTimer - dt
    if self.spawnBudget > 0 and self.spawnTimer <= 0 then
        self:SpawnEnemy()
        self.spawnTimer = self.spawnTimer + self.spawnInterval
    end

    local stats = self:GetStats()
    self.wallRegenTimer = self.wallRegenTimer - dt
    if stats.wallRegen > 0 and self.wallRegenTimer <= 0 then
        local recovered = math.min(stats.wallRegen, self.wallMax - self.wallHP)
        if recovered > 0 then
            self.wallHP = self.wallHP + recovered
            self:AddFloatingText(self.arena.x + self.arena.size * 0.5, self.arena.y + 18, "+" .. tostring(recovered), Config.COLORS.unlocked, 14)
        end
        self.wallRegenTimer = self.wallRegenTimer + 4
    end
    self.randomCursorTimer = self.randomCursorTimer - dt
    if stats.randomCursorEnabled > 0 and self.randomCursorTimer <= 0 then
        self:RandomCursorAttack()
        self.randomCursorTimer = self.randomCursorTimer + stats.randomCursorInterval
    end
    for sideIndex = 1, 4 do
        self.defenderTimers[sideIndex] = self.defenderTimers[sideIndex] - dt
        if self.defenderTimers[sideIndex] <= 0 then
            local archerStats = self:GetCombatStats(sideIndex, "captain")
            self:ShootSide(sideIndex, archerStats)
            self.defenderTimers[sideIndex] = self.defenderTimers[sideIndex] + self:GetArcherInterval(archerStats)
        end
        self.heroTimers[sideIndex] = self.heroTimers[sideIndex] - dt
        if self.heroTimers[sideIndex] <= 0 then
            local hero = self:GetHeroForSide(sideIndex)
            if hero then
                local heroStats = self:GetCombatStats(sideIndex, "hero")
                self:HeroShoot(sideIndex, heroStats)
                self.heroTimers[sideIndex] = self.heroTimers[sideIndex] + self:GetHeroInterval(hero, heroStats)
            else
                self.heroTimers[sideIndex] = self.heroTimers[sideIndex] + 0.5
            end
        end
    end

    self.cursorTimer = self.cursorTimer - dt
    if self.cursorTimer <= 0 then
        self:CursorAttack()
        self.cursorTimer = self.cursorTimer + self:GetCursorInterval(stats)
    end

    self:UpdateDragonAssist(dt)
    self:UpdateProjectiles(dt)
    self:UpdateEnemies(dt)

    if self.wallHP <= 0 then
        self:FinishDefeat()
    elseif self.spawnBudget <= 0 and #self.enemies == 0 and #self.coinPickups == 0 then
        self:FinishVictory()
    end
end

function Battle:Update(timeStep)
    local rawDelta = clamp(tonumber(timeStep) or 0, 0, Config.MAX_FRAME_DELTA or 0.25)
    if rawDelta <= 0 then
        return
    end
    if self.state ~= "running" then
        -- Menus/result overlays stay on real time and must not inherit the
        -- player's 1x/2x/3x battle multiplier.
        self.simAccumulator = 0
        self:UpdateVFX(rawDelta)
        return
    end
    local fixedStep = math.min(Config.SIM_STEP or (1 / 120), Config.MAX_SIM_STEP or 0.02)
    local maxSteps = Config.MAX_SIM_STEPS_PER_UPDATE or 64
    self.simAccumulator = (self.simAccumulator or 0) + rawDelta * self.speed
    local steps = 0
    while self.simAccumulator + 1e-9 >= fixedStep and steps < maxSteps do
        self:UpdateSim(fixedStep)
        self.simAccumulator = self.simAccumulator - fixedStep
        steps = steps + 1
        if self.state ~= "running" and #self.coinPickups == 0 then
            self.simAccumulator = 0
            break
        end
    end
    if steps >= maxSteps and self.simAccumulator >= fixedStep then
        -- Drop excessive catch-up time after a long OS stall, retaining only
        -- interpolation remainder. This prevents a visible post-resume warp.
        self.simAccumulator = self.simAccumulator % fixedStep
    end
end

return Battle
