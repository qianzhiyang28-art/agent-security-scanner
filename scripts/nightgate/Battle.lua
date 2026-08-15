local Config = require("nightgate.Config")
local Skills = require("nightgate.Skills")
local Equipment = require("nightgate.Equipment")

local Battle = {}
Battle.__index = Battle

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
    self.gold = saveData.gold or 3
    self.crystals = saveData.crystals or 0
    self.bestNight = saveData.bestNight or 1
    self.nextNight = clamp(saveData.nextNight or 1, 1, #Config.LEVELS)
    self.skillLevels = copyTable(saveData.skillLevels)
    self.quickDamageLevel = saveData.quickDamageLevel or 0
    self.quickWallLevel = saveData.quickWallLevel or 0
    self.inventory = Equipment.NormalizeInventory(saveData.inventory)
    self.equipment = Equipment.NormalizeEquipped(saveData.equipment)
    self.equipmentShards = math.max(0, math.floor(tonumber(saveData.equipmentShards) or 0))
    self.speed = 1
    self.events = {}
    self.dirtySave = false
    self.arena = { x = 210, y = 38, size = 440 }
    self.cursor = { x = 430, y = 270, visible = false, pulse = 0 }
    self.state = "home"
    self.resultMessage = ""
    self.message = ""
    self.messageTimer = 0
    self:ClearTransient()
    return self
end

function Battle:ClearTransient()
    self.enemies = {}
    self.projectiles = {}
    self.particles = {}
    self.rings = {}
    self.floatingText = {}
    self.defenderTimers = { 0.1, 0.25, 0.4, 0.55 }
    self.heroTimers = { 0.35, 0.55, 0.75, 0.95 }
    self.heroShots = { 0, 0, 0, 0 }
    self.cursorTimer = 0.2
    self.randomCursorTimer = 4
    self.wallRegenTimer = 4
    self.equipmentDrops = 0
    self.wallFlash = { 0, 0, 0, 0 }
    self.shake = 0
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
    return Config.LEVELS[clamp(self.night or self.nextNight, 1, #Config.LEVELS)]
end

function Battle:GetStats()
    return Skills.GetStats(self)
end

function Battle:GetArcherCountPerSide()
    return math.max(2, math.ceil(self:GetStats().archerCount / 4))
end

function Battle:StartNight()
    self.night = self.nextNight
    self.levelConfig = self:GetLevelConfig()
    self.state = "running"
    self.resultMessage = ""
    self:ClearTransient()
    local stats = self:GetStats()
    self.wallMax = stats.wallMax
    self.wallHP = self.wallMax
    self.spawnBudget = self.levelConfig.difficulty
    self.initialBudget = self.spawnBudget
    self.spawnedDifficulty = 0
    self.spawnTimer = 0.25
    self.bossSpawned = false
    self.waveSpawnCounts = {}
    self.crystalRemaining = (self.levelConfig.crystal or 0) + math.floor(stats.extraCrystalMonsters or 0)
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
    self.spawnInterval = math.max(0.08, self.levelConfig.duration / expectedCount)
    self.message = "第 " .. tostring(self.night) .. " 晚"
    self.messageTimer = 2.2
    self.cursor.visible = true
    self:PushEvent("wave")
end

function Battle:ReturnHome()
    if self.state == "running" then
        self.state = "home"
        self.resultMessage = "本轮已暂停"
    end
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

function Battle:AddRing(x, y, color, radius, speed, life)
    self.rings[#self.rings + 1] = { x = x, y = y, color = color, radius = radius or 8, speed = speed or 80, life = life or 0.5, maxLife = life or 0.5 }
end

function Battle:AddFloatingText(x, y, text, color, size)
    if #self.floatingText >= Config.MAX_FLOATING_TEXT then
        table.remove(self.floatingText, 1)
    end
    self.floatingText[#self.floatingText + 1] = { x = x, y = y, text = text, color = color, size = size or 13, life = 0.8, maxLife = 0.8 }
end

function Battle:GetWallTarget(sideIndex)
    local side = Config.SIDES[sideIndex]
    local arena = self.arena
    local inset = 24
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
    for index = 1, #self.levelConfig.waves do
        local waveId = self.levelConfig.waves[index]
        local wave = Config.MONSTER_WAVES[waveId]
        if wave and wave.boss and not self.bossSpawned and wave.difficulty <= self.spawnBudget then
            if self.spawnBudget <= wave.difficulty then
                self.bossSpawned = true
                local monsterId = wave.monsterIds[math.random(1, #wave.monsterIds)]
                return monsterId, wave.difficulty, waveId
            end
        elseif wave and not wave.boss and wave.difficulty <= self.spawnBudget then
            candidates[#candidates + 1] = wave
        end
    end
    if #candidates == 0 then
        return nil
    end
    local wave = candidates[math.random(1, #candidates)]
    local monsterId = wave.monsterIds[math.random(1, #wave.monsterIds)]
    return monsterId, wave.difficulty, wave.id
end

function Battle:SpawnEnemy()
    if #self.enemies >= Config.MAX_ENEMIES or self.spawnBudget <= 0 then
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
    local hp = math.max(1, math.floor(archetype.hp * hpScale + 0.5))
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
        speed = archetype.speed * arena.size / 12,
        wallDamage = math.max(1, math.floor(archetype.wallDamage * atkScale + 0.5)),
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
    local arena = self.arena
    local t = count <= 1 and 0.5 or (slot - 0.5) / count
    local padding = 0.12
    t = padding + t * (1 - padding * 2)
    if sideIndex == 1 then
        return arena.x + arena.size * t, arena.y + 10
    elseif sideIndex == 2 then
        return arena.x + arena.size - 10, arena.y + arena.size * t
    elseif sideIndex == 3 then
        return arena.x + arena.size * (1 - t), arena.y + arena.size - 10
    end
    return arena.x + 10, arena.y + arena.size * (1 - t)
end

function Battle:FindTarget(sideIndex)
    local target = nil
    local best = math.huge
    for index = 1, #self.enemies do
        local enemy = self.enemies[index]
        if not enemy.dead and enemy.side == sideIndex then
            local remaining = distance(enemy.x, enemy.y, enemy.tx, enemy.ty)
            if remaining < best then
                best = remaining
                target = enemy
            end
        end
    end
    return target
end

function Battle:ShootSide(sideIndex)
    local target = self:FindTarget(sideIndex)
    if not target then
        return
    end
    local stats = self:GetStats()
    local total = self:GetArcherCountPerSide()
    local visualCount = math.min(12, total)
    local damageScale = total / visualCount
    for slot = 1, visualCount do
        if #self.projectiles >= Config.MAX_PROJECTILES then
            break
        end
        local x, y = self:GetDefenderPosition(sideIndex, slot, visualCount)
        local berserk = math.random() < stats.archerBerserkChance
        local bossMultiplier = target.boss and (1 + stats.archerBossBonus) or 1
        self.projectiles[#self.projectiles + 1] = {
            x = x, y = y, target = target,
            side = sideIndex,
            damage = stats.archerDamage * damageScale * stats.damageMultiplier * bossMultiplier * (berserk and 2 or 1),
            speed = Config.ARCHER.projectileSpeed,
            color = berserk and Config.COLORS.danger or Config.COLORS.gold,
            penetration = stats.projectilePenetration,
            life = 2.2,
        }
    end
    self:PushEvent("bow")
end

function Battle:HeroShoot(sideIndex)
    local target = self:FindTarget(sideIndex)
    if not target or #self.projectiles >= Config.MAX_PROJECTILES then
        return
    end
    local x, y = self:GetDefenderPosition(sideIndex, 1, 1)
    self.heroShots[sideIndex] = self.heroShots[sideIndex] + 1
    local special = self.heroShots[sideIndex] % Config.HERO.specialEvery == 0
    local stats = self:GetStats()
    local projectileCount = 1 + stats.projectileExtraCount
    if math.random() < stats.projectileExtraChance then
        projectileCount = projectileCount + 1
    end
    for projectileIndex = 1, math.min(6, projectileCount) do
        self.projectiles[#self.projectiles + 1] = {
            x = x + (projectileIndex - 1) * 2, y = y, target = target, side = sideIndex,
            damage = (stats.heroDamage + stats.heroSkillDamage * (special and 1 or 0)) * stats.damageMultiplier * (special and 3 or 1),
            speed = 460,
            color = special and Config.COLORS.crystal or { 119, 174, 255, 255 },
            penetration = stats.projectilePenetration,
            life = 2.2,
            special = special,
        }
    end
end

function Battle:DamageEnemy(enemy, amount, color, critical)
    if not enemy or enemy.dead then
        return
    end
    enemy.hp = enemy.hp - amount
    enemy.flash = 0.1
    local text = (critical and "暴击 " or "") .. tostring(math.max(1, math.floor(amount + 0.5)))
    self:AddFloatingText(enemy.x, enemy.y - enemy.size * 0.55, text, color or Config.COLORS.text, critical and 17 or 13)
    if enemy.hp <= 0 then
        enemy.dead = true
        local stats = self:GetStats()
        local goldReward = math.max(0, enemy.reward + math.floor(stats.goldDropFlat or 0))
        local crystalReward = enemy.crystal
        if crystalReward <= 0 and not enemy.boss and math.random() < stats.normalCrystalChance then
            crystalReward = 1
        end
        self.gold = self.gold + goldReward
        self.crystals = self.crystals + crystalReward
        self:RollEquipmentDrop(enemy, stats)
        self:AddBurst(enemy.x, enemy.y, enemy.crystal > 0 and Config.COLORS.crystal or Config.COLORS.gold, enemy.boss and 22 or 8, enemy.boss and 150 or 75)
        if goldReward > 0 then
            self:AddFloatingText(enemy.x, enemy.y - 18, "+" .. tostring(goldReward), Config.COLORS.gold, 14)
        end
        if crystalReward > 0 then
            self:AddFloatingText(enemy.x, enemy.y + 2, "+" .. tostring(crystalReward), Config.COLORS.crystal, 14)
        end
        self.dirtySave = true
        self:PushEvent("kill")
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
                self:DamageEnemy(enemy, damage, Config.COLORS.cursor, critical)
            end
            didHit = true
        end
    end
    self.cursor.pulse = 0.28
    self:AddRing(self.cursor.x, self.cursor.y, Config.COLORS.cursor, stats.cursorRadius * 0.45, stats.cursorRadius * 1.7, 0.28)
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
        self:DamageEnemy(target, stats.cursorBase * stats.damageMultiplier, Config.COLORS.cursor, false)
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
    self.inventory[#self.inventory + 1] = { id = itemId, level = 0, locked = false }
    self.equipmentDrops = self.equipmentDrops + 1
    local item = Config.EQUIPMENT_BY_ID[itemId]
    self:AddFloatingText(self.arena.x + self.arena.size * 0.5, self.arena.y + self.arena.size * 0.42, "获得 " .. item.name, Config.COLORS.crystal, 15)
    self:PushEvent("upgrade")
    if stats.materialDoubleChance > 0 and math.random() < stats.materialDoubleChance and #self.inventory < Config.EQUIPMENT_CAPACITY then
        self.inventory[#self.inventory + 1] = { id = itemId, level = 0, locked = false }
        self.equipmentDrops = self.equipmentDrops + 1
    end
    return true
end

function Battle:RollEquipmentDrop(enemy, stats)
    local drop = Config.LEVEL_DROPS[self.night]
    if not drop or #self.inventory >= Config.EQUIPMENT_CAPACITY then
        return false
    end
    if self.equipmentDrops >= (drop.maxPerRun or 0) then
        return false
    end
    local guaranteed = enemy.boss and (drop.bossGuaranteed or 0) > 0
    if not guaranteed and math.random() * 100 >= (drop.dropRate or 0) then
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
    self.bestNight = math.max(self.bestNight, self.night)
    if self.night < #Config.LEVELS then
        self.nextNight = self.night + 1
        self.resultMessage = "第 " .. tostring(self.night) .. " 晚守卫成功"
    else
        self.nextNight = #Config.LEVELS
        self.resultMessage = "已通过演示版最终之夜"
    end
    self.gold = self.gold + (self.night == 1 and 3 or 0)
    self.dirtySave = true
    self:PushEvent("win")
end

function Battle:FinishDefeat()
    self.state = "defeat"
    self.resultMessage = "城墙失守 · 可重新挑战第 " .. tostring(self.night) .. " 晚"
    self.dirtySave = true
    self:PushEvent("defeat")
end

function Battle:UpdateProjectiles(dt)
    for index = #self.projectiles, 1, -1 do
        local projectile = self.projectiles[index]
        projectile.life = projectile.life - dt
        local target = projectile.target
        if projectile.life <= 0 or not target or target.dead then
            table.remove(self.projectiles, index)
        else
            local d = distance(projectile.x, projectile.y, target.x, target.y)
            local step = projectile.speed * dt
            if d <= step + 3 then
                self:DamageEnemy(target, projectile.damage, projectile.color, false)
                if projectile.special then
                    self:AddRing(target.x, target.y, Config.COLORS.crystal, 6, 120, 0.35)
                end
                local nextTarget = nil
                local nextDistance = math.huge
                if math.random() < (projectile.penetration or 0) then
                    for enemyIndex = 1, #self.enemies do
                        local enemy = self.enemies[enemyIndex]
                        if enemy ~= target and not enemy.dead and enemy.side == projectile.side then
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
                    projectile.penetration = math.max(0, (projectile.penetration or 0) - 0.15)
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
                    enemy.attackTimer = enemy.attackInterval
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
    self.shake = math.max(0, self.shake - dt * 18)
    for index = 1, 4 do
        self.wallFlash[index] = math.max(0, self.wallFlash[index] - dt)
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

function Battle:Update(timeStep)
    local dt = math.min(0.05, timeStep) * self.speed
    self:UpdateVFX(dt)
    if self.state ~= "running" then
        return
    end

    self.spawnTimer = self.spawnTimer - dt
    if self.spawnBudget > 0 and self.spawnTimer <= 0 then
        self:SpawnEnemy()
        self.spawnTimer = self.spawnInterval
    end

    local stats = self:GetStats()
    self.wallRegenTimer = self.wallRegenTimer - dt
    if stats.wallRegen > 0 and self.wallRegenTimer <= 0 then
        local recovered = math.min(stats.wallRegen, self.wallMax - self.wallHP)
        if recovered > 0 then
            self.wallHP = self.wallHP + recovered
            self:AddFloatingText(self.arena.x + self.arena.size * 0.5, self.arena.y + 18, "+" .. tostring(recovered), Config.COLORS.unlocked, 14)
        end
        self.wallRegenTimer = 4
    end
    self.randomCursorTimer = self.randomCursorTimer - dt
    if stats.randomCursorEnabled > 0 and self.randomCursorTimer <= 0 then
        self:RandomCursorAttack()
        self.randomCursorTimer = stats.randomCursorInterval
    end
    for sideIndex = 1, 4 do
        self.defenderTimers[sideIndex] = self.defenderTimers[sideIndex] - dt
        if self.defenderTimers[sideIndex] <= 0 then
            self:ShootSide(sideIndex)
            self.defenderTimers[sideIndex] = Config.ARCHER.interval / stats.archerSpeed
        end
        self.heroTimers[sideIndex] = self.heroTimers[sideIndex] - dt
        if self.heroTimers[sideIndex] <= 0 then
            self:HeroShoot(sideIndex)
            self.heroTimers[sideIndex] = Config.HERO.interval / stats.heroSpeed
        end
    end

    self.cursorTimer = self.cursorTimer - dt
    if self.cursorTimer <= 0 then
        self:CursorAttack()
        self.cursorTimer = Config.CURSOR.interval / stats.cursorSpeed
    end

    self:UpdateProjectiles(dt)
    self:UpdateEnemies(dt)

    if self.wallHP <= 0 then
        self:FinishDefeat()
    elseif self.spawnBudget <= 0 and #self.enemies == 0 then
        self:FinishVictory()
    end
end

return Battle
