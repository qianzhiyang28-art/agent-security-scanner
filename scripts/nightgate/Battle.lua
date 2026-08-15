local Config = require("nightgate.Config")
local Skills = require("nightgate.Skills")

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

function Battle.New(saveData)
    local self = setmetatable({}, Battle)
    self.gold = saveData.gold or 120
    self.bestNight = saveData.bestNight or 1
    self.skillLevels = saveData.skillLevels or {}
    self.speed = 1
    self.viewW = 960
    self.viewH = 540
    self.topY = 76
    self.bottomY = 450
    self.events = {}
    self.dirtySave = false
    self:ResetRun()
    return self
end

function Battle:ResetRun()
    self.night = 1
    self.kills = 0
    self.waveState = "running"
    self.intermission = 0
    self.spawned = 0
    self.spawnTimer = 0.25
    self.enemies = {}
    self.projectiles = {}
    self.particles = {}
    self.rings = {}
    self.floatingText = {}
    self.cooldowns = { volley = 0, frost = 0, ward = 0 }
    self.heroTimers = {}
    for index = 1, #Config.HEROES do
        self.heroTimers[index] = 0.18 + index * 0.13
    end
    self.wallHP = Skills.GetStats(self.skillLevels).wallMax
    self.wallFlash = 0
    self.shake = 0
    self.gameOver = false
    self.message = "守住城墙，熬过黑夜"
    self.messageTimer = 3.0
end

function Battle:SetViewport(width, height, topY, bottomY)
    self.viewW = width
    self.viewH = height
    self.topY = topY
    self.bottomY = bottomY
end

function Battle:GetWallX()
    return math.max(84, self.viewW * Config.WALL_X_RATIO)
end

function Battle:GetStats()
    return Skills.GetStats(self.skillLevels)
end

function Battle:GetWaveTotal()
    return math.min(42, 8 + self.night * 3)
end

function Battle:GetWaveProgress()
    local total = self:GetWaveTotal()
    local resolved = self.spawned - #self.enemies
    return clamp(resolved / math.max(1, total), 0, 1)
end

function Battle:PushEvent(name)
    if #self.events >= 24 then
        table.remove(self.events, 1)
    end
    self.events[#self.events + 1] = name
end

function Battle:DrainEvents()
    local result = self.events
    self.events = {}
    return result
end

function Battle:AddParticle(x, y, color, vx, vy, life, size)
    if #self.particles >= Config.MAX_PARTICLES then
        table.remove(self.particles, 1)
    end
    self.particles[#self.particles + 1] = {
        x = x,
        y = y,
        vx = vx or 0,
        vy = vy or 0,
        life = life or 0.5,
        maxLife = life or 0.5,
        size = size or 3,
        color = color,
    }
end

function Battle:AddBurst(x, y, color, count, force)
    for index = 1, count do
        local angle = (index / count) * math.pi * 2 + math.random() * 0.4
        local speed = force * (0.45 + math.random() * 0.55)
        self:AddParticle(x, y, color, math.cos(angle) * speed, math.sin(angle) * speed, 0.35 + math.random() * 0.45, 2 + math.random() * 3)
    end
end

function Battle:AddFloatingText(x, y, text, color, size)
    if #self.floatingText >= Config.MAX_FLOATING_TEXT then
        table.remove(self.floatingText, 1)
    end
    self.floatingText[#self.floatingText + 1] = {
        x = x,
        y = y,
        text = text,
        color = color,
        size = size or 16,
        life = 0.85,
        maxLife = 0.85,
    }
end

function Battle:AddRing(x, y, color, radius, speed, life)
    self.rings[#self.rings + 1] = {
        x = x,
        y = y,
        color = color,
        radius = radius or 8,
        speed = speed or 110,
        life = life or 0.6,
        maxLife = life or 0.6,
    }
end

function Battle:ChooseEnemyArchetype()
    local unlocked = math.min(#Config.ENEMIES, 2 + math.floor((self.night - 1) / 2))
    local roll = math.random(1, unlocked)
    if self.night >= 4 and self.spawned == self:GetWaveTotal() - 1 then
        roll = math.min(#Config.ENEMIES, unlocked + 1)
    end
    return Config.ENEMIES[roll]
end

function Battle:SpawnEnemy()
    if #self.enemies >= Config.MAX_ENEMIES then
        return
    end
    local archetype = self:ChooseEnemyArchetype()
    local nightScale = 1 + (self.night - 1) * 0.14
    local laneTop = self.topY + 82
    local laneBottom = math.max(laneTop + 20, self.bottomY - 34)
    local enemy = {
        id = archetype.id,
        sprite = archetype.sprite,
        tint = archetype.tint,
        x = self.viewW + 34 + math.random() * 36,
        y = laneTop + math.random() * (laneBottom - laneTop),
        hp = math.floor(archetype.hp * nightScale),
        maxHP = math.floor(archetype.hp * nightScale),
        speed = archetype.speed * (1 + (self.night - 1) * 0.018),
        attack = math.floor(archetype.attack * (1 + (self.night - 1) * 0.09)),
        reward = archetype.reward,
        size = archetype.size,
        attackTimer = 0.5 + math.random() * 0.5,
        slow = 0,
        flash = 0,
        bob = math.random() * math.pi * 2,
        dead = false,
    }
    self.enemies[#self.enemies + 1] = enemy
end

function Battle:FindTarget()
    local target = nil
    local closestX = math.huge
    for index = 1, #self.enemies do
        local enemy = self.enemies[index]
        if not enemy.dead and enemy.x < closestX then
            closestX = enemy.x
            target = enemy
        end
    end
    return target
end

function Battle:HeroShoot(heroIndex)
    local target = self:FindTarget()
    if not target or #self.projectiles >= Config.MAX_PROJECTILES then
        return
    end
    local hero = Config.HEROES[heroIndex]
    local stats = self:GetStats()
    local wallX = self:GetWallX()
    self.projectiles[#self.projectiles + 1] = {
        x = wallX + 34,
        y = self.bottomY + hero.yOffset,
        target = target,
        damage = hero.damage * stats.heroDamage,
        speed = 440 + heroIndex * 30,
        color = hero.color,
        life = 2.4,
    }
    self:PushEvent("bow")
end

function Battle:DamageEnemy(enemy, amount, color)
    if enemy.dead then
        return
    end
    enemy.hp = enemy.hp - amount
    enemy.flash = 0.1
    self:AddFloatingText(enemy.x, enemy.y - enemy.size * 0.55, tostring(math.floor(amount)), color or Config.COLORS.text, 14)
    if enemy.hp <= 0 then
        enemy.dead = true
        local reward = math.max(1, math.floor(enemy.reward * self:GetStats().goldMultiplier))
        self.gold = self.gold + reward
        self.kills = self.kills + 1
        self.dirtySave = true
        self:AddBurst(enemy.x, enemy.y, enemy.tint, 10, 95)
        self:AddFloatingText(enemy.x, enemy.y - 22, "+" .. tostring(reward), Config.COLORS.gold, 15)
        self:PushEvent("kill")
    else
        self:AddBurst(enemy.x, enemy.y, color or Config.COLORS.text, 3, 50)
        self:PushEvent("hit")
    end
end

function Battle:CastSpell(id)
    if self.gameOver or self.cooldowns[id] == nil or self.cooldowns[id] > 0 then
        return false
    end
    local spell = Config.SPELLS[id]
    if id == "volley" then
        local damage = 22 * self:GetStats().heroDamage
        for index = 1, #self.enemies do
            local enemy = self.enemies[index]
            if not enemy.dead then
                self:DamageEnemy(enemy, damage, Config.COLORS.primary)
                self:AddParticle(enemy.x + 10, enemy.y - 25, Config.COLORS.primary, -95, 120, 0.55, 4)
            end
        end
        self:AddRing(self.viewW * 0.58, (self.topY + self.bottomY) * 0.5, Config.COLORS.primary, 20, 250, 0.55)
        self.message = "箭雨倾泻！"
        self:PushEvent("cast_volley")
    elseif id == "frost" then
        local stats = self:GetStats()
        local damage = 18 * stats.frostDamage
        for index = 1, #self.enemies do
            local enemy = self.enemies[index]
            if not enemy.dead then
                enemy.slow = math.max(enemy.slow, stats.frostDuration)
                self:DamageEnemy(enemy, damage, Config.COLORS.frost)
                self:AddBurst(enemy.x, enemy.y, Config.COLORS.frost, 5, 62)
            end
        end
        self:AddRing(self.viewW * 0.62, (self.topY + self.bottomY) * 0.5, Config.COLORS.frost, 18, 300, 0.7)
        self.message = "寒霜封锁战线！"
        self:PushEvent("cast_frost")
    elseif id == "ward" then
        local stats = self:GetStats()
        local before = self.wallHP
        self.wallHP = math.min(stats.wallMax, self.wallHP + stats.wardHeal)
        local healed = math.floor(self.wallHP - before)
        self:AddRing(self:GetWallX(), (self.topY + self.bottomY) * 0.5, Config.COLORS.holy, 24, 170, 0.9)
        self:AddFloatingText(self:GetWallX() + 15, self.topY + 78, "+" .. tostring(healed), Config.COLORS.holy, 20)
        self.message = "圣盾修复城墙！"
        self:PushEvent("cast_ward")
    end
    self.cooldowns[id] = spell.cooldown
    self.messageTimer = 1.6
    return true
end

function Battle:TryUpgrade(id)
    local ok, message = Skills.TryUpgrade(self, id)
    self.message = message
    self.messageTimer = 1.5
    if ok then
        self:PushEvent("upgrade")
    else
        self:PushEvent("deny")
    end
    return ok
end

function Battle:StartNextNight()
    self.night = self.night + 1
    self.bestNight = math.max(self.bestNight, self.night)
    local bonus = self:GetStats().nightBonus + self.night * 3
    self.gold = self.gold + bonus
    self.dirtySave = true
    self.waveState = "running"
    self.spawned = 0
    self.spawnTimer = 0.4
    self.message = "第 " .. tostring(self.night) .. " 夜"
    self.messageTimer = 2.0
    self:PushEvent("wave")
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
            if d <= step + 4 then
                self:DamageEnemy(target, projectile.damage, projectile.color)
                table.remove(self.projectiles, index)
            else
                projectile.x = projectile.x + (target.x - projectile.x) / d * step
                projectile.y = projectile.y + (target.y - projectile.y) / d * step
            end
        end
    end
end

function Battle:UpdateEnemies(dt)
    local wallX = self:GetWallX()
    for index = #self.enemies, 1, -1 do
        local enemy = self.enemies[index]
        if enemy.dead then
            table.remove(self.enemies, index)
        else
            enemy.flash = math.max(0, enemy.flash - dt)
            enemy.slow = math.max(0, enemy.slow - dt)
            enemy.bob = enemy.bob + dt * 4
            if enemy.x > wallX + 40 then
                local speedScale = enemy.slow > 0 and 0.28 or 1.0
                enemy.x = enemy.x - enemy.speed * speedScale * dt
            else
                enemy.attackTimer = enemy.attackTimer - dt
                if enemy.attackTimer <= 0 then
                    enemy.attackTimer = 1.15
                    self.wallHP = math.max(0, self.wallHP - enemy.attack)
                    self.wallFlash = 0.18
                    self.shake = math.min(8, self.shake + 3)
                    self:AddBurst(wallX + 32, enemy.y, Config.COLORS.danger, 6, 70)
                    self:AddFloatingText(wallX + 45, enemy.y - 20, "-" .. tostring(enemy.attack), Config.COLORS.danger, 16)
                    self:PushEvent("wall_hit")
                end
            end
        end
    end
end

function Battle:UpdateVFX(dt)
    self.wallFlash = math.max(0, self.wallFlash - dt)
    self.shake = math.max(0, self.shake - dt * 18)
    self.messageTimer = math.max(0, self.messageTimer - dt)
    for index = #self.particles, 1, -1 do
        local particle = self.particles[index]
        particle.life = particle.life - dt
        if particle.life <= 0 then
            table.remove(self.particles, index)
        else
            particle.x = particle.x + particle.vx * dt
            particle.y = particle.y + particle.vy * dt
            particle.vx = particle.vx * (1 - math.min(0.9, dt * 2.5))
            particle.vy = particle.vy * (1 - math.min(0.9, dt * 2.5)) + 55 * dt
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
            item.y = item.y - 24 * dt
        end
    end
end

function Battle:Update(timeStep)
    local dt = math.min(0.05, timeStep) * self.speed
    self:UpdateVFX(dt)
    if self.gameOver then
        return
    end

    for id, value in pairs(self.cooldowns) do
        self.cooldowns[id] = math.max(0, value - dt)
    end

    if self.waveState == "intermission" then
        self.intermission = self.intermission - dt
        if self.intermission <= 0 then
            self:StartNextNight()
        end
    else
        local total = self:GetWaveTotal()
        self.spawnTimer = self.spawnTimer - dt
        if self.spawned < total and self.spawnTimer <= 0 then
            self:SpawnEnemy()
            self.spawned = self.spawned + 1
            self.spawnTimer = math.max(0.38, 1.18 - self.night * 0.035)
        end
    end

    local stats = self:GetStats()
    for index = 1, #Config.HEROES do
        self.heroTimers[index] = self.heroTimers[index] - dt
        if self.heroTimers[index] <= 0 then
            self:HeroShoot(index)
            self.heroTimers[index] = Config.HEROES[index].cooldown / stats.heroAttackSpeed
        end
    end

    self:UpdateProjectiles(dt)
    self:UpdateEnemies(dt)

    if self.wallHP <= 0 then
        self.gameOver = true
        self.bestNight = math.max(self.bestNight, self.night)
        self.dirtySave = true
        self.message = "城门失守"
        self.messageTimer = 999
        self:PushEvent("defeat")
    elseif self.waveState == "running" and self.spawned >= self:GetWaveTotal() and #self.enemies == 0 then
        self.waveState = "intermission"
        self.intermission = 2.4
        self.message = "黎明将至 · 准备下一夜"
        self.messageTimer = 2.4
    end
end

return Battle
