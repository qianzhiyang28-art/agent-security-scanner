local Config = require("nightgate.Config")

local Renderer = {}
Renderer.__index = Renderer

local function colorWithAlpha(color, alpha)
    return nvgRGBA(color[1], color[2], color[3], math.floor((color[4] or 255) * alpha))
end

local function fillRect(ctx, x, y, w, h, color)
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    nvgFillColor(ctx, nvgRGBA(color[1], color[2], color[3], color[4] or 255))
    nvgFill(ctx)
end

local function strokeRect(ctx, x, y, w, h, color, lineWidth)
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    nvgStrokeColor(ctx, nvgRGBA(color[1], color[2], color[3], color[4] or 255))
    nvgStrokeWidth(ctx, lineWidth or 1)
    nvgStroke(ctx)
end

function Renderer.New(battle)
    local self = setmetatable({}, Renderer)
    self.battle = battle
    self.context = nvgCreate(1)
    if self.context == nil then
        error("Nightgate: failed to create NanoVG context")
    end
    nvgSetRenderOrder(self.context, 20)
    self.font = nvgCreateFont(self.context, "nightgate-pixel", "Fonts/FusionPixel-12px-Prop-zh_hans.ttf")
    self.fontBold = nvgCreateFont(self.context, "nightgate-pixel-bold", "Fonts/FusionPixel-12px-Prop-zh_hans-Bold.ttf")
    self.images = {}
    self.stars = {}
    for index = 1, 72 do
        self.stars[index] = {
            x = ((index * 73) % 997) / 997,
            y = ((index * 151) % 499) / 499,
            r = 0.6 + (index % 4) * 0.35,
            phase = index * 0.47,
        }
    end
    self:LoadImages()
    return self
end

function Renderer:LoadImage(key, path)
    local handle = nvgCreateImage(self.context, path, NVG_IMAGE_NEAREST)
    if handle and handle >= 0 then
        self.images[key] = handle
    else
        log:Write(LOG_WARNING, "Nightgate image failed: " .. path)
    end
end

function Renderer:LoadImages()
    for index = 1, #Config.HEROES do
        local hero = Config.HEROES[index]
        self:LoadImage("hero:" .. hero.id, hero.sprite)
    end
    for index = 1, #Config.ENEMIES do
        local enemy = Config.ENEMIES[index]
        self:LoadImage("enemy:" .. enemy.id, enemy.sprite)
    end
    self:LoadImage("portal", "image/nightgate/environment/obelisk1-animation1-activating-70x150.png")
    self:LoadImage("ground", "image/nightgate/environment/dark_structure_red_full.png")
    self:LoadImage("logo", "image/nightgate/branding/logo.png")
end

function Renderer:DrawImage(key, x, y, w, h, alpha, tint)
    local handle = self.images[key]
    if not handle then
        return false
    end
    nvgBeginPath(self.context)
    nvgRect(self.context, x, y, w, h)
    if tint then
        local tinted = { tint[1], tint[2], tint[3], math.floor((tint[4] or 255) * (alpha or 1)) }
        nvgFillPaint(self.context, nvgImagePatternTinted(self.context, x, y, w, h, 0, handle, nvgRGBA(tinted[1], tinted[2], tinted[3], tinted[4])))
    else
        nvgFillPaint(self.context, nvgImagePattern(self.context, x, y, w, h, 0, handle, alpha or 1))
    end
    nvgFill(self.context)
    return true
end

function Renderer:DrawBackground(width, height, topY, bottomY, elapsed)
    local ctx = self.context
    nvgBeginPath(ctx)
    nvgRect(ctx, 0, 0, width, height)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, 0, topY, 0, bottomY,
        nvgRGBA(24, 18, 52, 255), nvgRGBA(7, 9, 24, 255)))
    nvgFill(ctx)

    for index = 1, #self.stars do
        local star = self.stars[index]
        local alpha = 0.35 + math.sin(elapsed * 1.7 + star.phase) * 0.22
        nvgBeginPath(ctx)
        nvgCircle(ctx, star.x * width, topY + star.y * (bottomY - topY) * 0.72, star.r)
        nvgFillColor(ctx, nvgRGBA(215, 223, 255, math.floor(255 * alpha)))
        nvgFill(ctx)
    end

    self:DrawImage("ground", width * 0.15, bottomY - 210, width * 0.72, 215, 0.38, { 112, 80, 150, 190 })
    fillRect(ctx, 0, bottomY - 50, width, 50, { 16, 17, 33, 255 })
    fillRect(ctx, 0, bottomY - 50, width, 3, { 75, 59, 104, 255 })

    for index = 0, math.ceil(width / 48) do
        local x = index * 48
        fillRect(ctx, x, bottomY - 42 + (index % 2) * 3, 31, 3, { 40, 42, 64, 255 })
        fillRect(ctx, x + 14, bottomY - 22 - (index % 3) * 2, 28, 2, { 31, 34, 51, 255 })
    end
end

function Renderer:DrawPortal(width, topY, bottomY, elapsed)
    local ctx = self.context
    local portalX = width - 76
    local centerY = (topY + bottomY) * 0.5
    local pulse = 0.5 + math.sin(elapsed * 3.1) * 0.12

    nvgBeginPath(ctx)
    nvgEllipse(ctx, portalX, centerY + 8, 49 + pulse * 8, 105 + pulse * 14)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, portalX, centerY, 8, 75,
        nvgRGBA(225, 44, 104, 125), nvgRGBA(70, 20, 100, 0)))
    nvgFill(ctx)
    self:DrawImage("portal", portalX - 34, centerY - 78, 68, 146, 0.92)

    nvgBeginPath(ctx)
    nvgEllipse(ctx, portalX, bottomY - 37, 54, 13)
    nvgFillColor(ctx, nvgRGBA(202, 54, 121, 70))
    nvgFill(ctx)
end

function Renderer:DrawWall(wallX, topY, bottomY)
    local ctx = self.context
    local battle = self.battle
    local shakeX = battle.shake > 0 and math.sin(GetTime():GetElapsedTime() * 62) * battle.shake or 0
    wallX = wallX + shakeX
    local wallTop = topY + 42
    local wallBottom = bottomY - 48
    local wallColor = battle.wallFlash > 0 and { 255, 95, 95, 255 } or { 72, 70, 91, 255 }

    fillRect(ctx, wallX - 37, wallTop, 70, wallBottom - wallTop, { 20, 19, 36, 255 })
    strokeRect(ctx, wallX - 37, wallTop, 70, wallBottom - wallTop, wallColor, 4)
    for row = 0, math.floor((wallBottom - wallTop) / 22) do
        local offset = (row % 2) * 10
        for col = 0, 2 do
            strokeRect(ctx, wallX - 33 + col * 23 - offset, wallTop + row * 22, 21, 20, { 51, 48, 70, 255 }, 1)
        end
    end
    fillRect(ctx, wallX - 48, wallTop - 18, 92, 20, { 50, 45, 73, 255 })
    for index = 0, 3 do
        fillRect(ctx, wallX - 48 + index * 25, wallTop - 30, 17, 14, { 58, 53, 82, 255 })
    end

    nvgFontFace(ctx, "nightgate-pixel-bold")
    nvgFontSize(ctx, 13)
    nvgTextAlign(ctx, NVG_ALIGN_CENTER_VISUAL + NVG_ALIGN_MIDDLE)
    nvgFillColor(ctx, nvgRGBA(255, 198, 73, 255))
    nvgText(ctx, wallX - 2, wallTop + 20, "NG", nil)
end

function Renderer:DrawHeroes(wallX, bottomY, elapsed)
    local ctx = self.context
    for index = 1, #Config.HEROES do
        local hero = Config.HEROES[index]
        local x = wallX - 9 + (index % 2) * 18
        local y = bottomY + hero.yOffset + math.sin(elapsed * 3 + index) * 1.5
        nvgBeginPath(ctx)
        nvgEllipse(ctx, x, y + 18, 18, 6)
        nvgFillColor(ctx, nvgRGBA(0, 0, 0, 110))
        nvgFill(ctx)
        self:DrawImage("hero:" .. hero.id, x - 25, y - 30, 50, 50, 1)
    end
end

function Renderer:DrawEnemies(elapsed)
    local ctx = self.context
    local enemies = self.battle.enemies
    for index = 1, #enemies do
        local enemy = enemies[index]
        local bobY = math.sin(enemy.bob) * 2
        local size = enemy.size
        nvgBeginPath(ctx)
        nvgEllipse(ctx, enemy.x, enemy.y + size * 0.36, size * 0.42, size * 0.15)
        nvgFillColor(ctx, nvgRGBA(0, 0, 0, 110))
        nvgFill(ctx)
        local tint = nil
        if enemy.flash > 0 then
            tint = { 255, 180, 180, 255 }
        elseif enemy.slow > 0 then
            tint = { 125, 205, 255, 255 }
        end
        self:DrawImage("enemy:" .. enemy.id, enemy.x - size * 0.5, enemy.y - size * 0.65 + bobY, size, size, 1, tint)

        local barW = size * 0.86
        local ratio = math.max(0, enemy.hp / enemy.maxHP)
        fillRect(ctx, enemy.x - barW * 0.5, enemy.y - size * 0.72, barW, 5, { 20, 18, 31, 220 })
        fillRect(ctx, enemy.x - barW * 0.5 + 1, enemy.y - size * 0.72 + 1, (barW - 2) * ratio, 3,
            enemy.slow > 0 and Config.COLORS.frost or Config.COLORS.danger)
    end
end

function Renderer:DrawProjectiles()
    local ctx = self.context
    local projectiles = self.battle.projectiles
    for index = 1, #projectiles do
        local projectile = projectiles[index]
        local target = projectile.target
        local dx = target and target.x - projectile.x or 1
        local dy = target and target.y - projectile.y or 0
        local d = math.max(1, math.sqrt(dx * dx + dy * dy))
        local tailX = projectile.x - dx / d * 14
        local tailY = projectile.y - dy / d * 14
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, tailX, tailY)
        nvgLineTo(ctx, projectile.x, projectile.y)
        nvgStrokeColor(ctx, nvgRGBA(projectile.color[1], projectile.color[2], projectile.color[3], 245))
        nvgStrokeWidth(ctx, 2.2)
        nvgStroke(ctx)
        nvgBeginPath(ctx)
        nvgCircle(ctx, projectile.x, projectile.y, 2.5)
        nvgFillColor(ctx, nvgRGBA(255, 250, 220, 255))
        nvgFill(ctx)
    end
end

function Renderer:DrawVFX()
    local ctx = self.context
    for index = 1, #self.battle.particles do
        local particle = self.battle.particles[index]
        local alpha = particle.life / particle.maxLife
        nvgBeginPath(ctx)
        nvgRect(ctx, particle.x - particle.size * 0.5, particle.y - particle.size * 0.5, particle.size, particle.size)
        nvgFillColor(ctx, colorWithAlpha(particle.color, alpha))
        nvgFill(ctx)
    end
    for index = 1, #self.battle.rings do
        local ring = self.battle.rings[index]
        local alpha = ring.life / ring.maxLife
        nvgBeginPath(ctx)
        nvgCircle(ctx, ring.x, ring.y, ring.radius)
        nvgStrokeColor(ctx, colorWithAlpha(ring.color, alpha))
        nvgStrokeWidth(ctx, 2 + alpha * 4)
        nvgStroke(ctx)
    end
    nvgFontFace(ctx, "nightgate-pixel-bold")
    nvgTextAlign(ctx, NVG_ALIGN_CENTER_VISUAL + NVG_ALIGN_MIDDLE)
    for index = 1, #self.battle.floatingText do
        local item = self.battle.floatingText[index]
        local alpha = item.life / item.maxLife
        nvgFontSize(ctx, item.size)
        nvgFillColor(ctx, nvgRGBA(5, 5, 16, math.floor(190 * alpha)))
        nvgText(ctx, item.x + 2, item.y + 2, item.text, nil)
        nvgFillColor(ctx, colorWithAlpha(item.color, alpha))
        nvgText(ctx, item.x, item.y, item.text, nil)
    end
end

function Renderer:DrawMessage(width, topY, bottomY)
    local battle = self.battle
    if battle.messageTimer <= 0 then
        return
    end
    local ctx = self.context
    local y = topY + 32
    local boxW = math.min(420, width - 36)
    fillRect(ctx, (width - boxW) * 0.5, y - 18, boxW, 36, { 15, 15, 35, 205 })
    strokeRect(ctx, (width - boxW) * 0.5, y - 18, boxW, 36, Config.COLORS.purple, 2)
    nvgFontFace(ctx, "nightgate-pixel-bold")
    nvgFontSize(ctx, 16)
    nvgTextAlign(ctx, NVG_ALIGN_CENTER_VISUAL + NVG_ALIGN_MIDDLE)
    nvgFillColor(ctx, nvgRGBA(244, 239, 222, 255))
    nvgText(ctx, width * 0.5, y, battle.message, nil)

    if battle.gameOver then
        fillRect(ctx, 0, topY, width, bottomY - topY, { 8, 5, 16, 170 })
        nvgFontSize(ctx, 34)
        nvgFillColor(ctx, nvgRGBA(255, 71, 87, 255))
        nvgText(ctx, width * 0.5, (topY + bottomY) * 0.5 - 18, "城门失守", nil)
        nvgFontSize(ctx, 15)
        nvgFillColor(ctx, nvgRGBA(244, 239, 222, 255))
        nvgText(ctx, width * 0.5, (topY + bottomY) * 0.5 + 24, "点击右上角「重开」再守一夜", nil)
    end
end

function Renderer:Render()
    local physicalW = graphics:GetWidth()
    local physicalH = graphics:GetHeight()
    local dpr = math.max(1, graphics:GetDPR())
    local width = physicalW / dpr
    local height = physicalH / dpr
    local topY = 72
    local bottomY = math.max(topY + 150, height - 86)
    local elapsed = GetTime():GetElapsedTime()
    self.battle:SetViewport(width, height, topY, bottomY)

    nvgBeginFrame(self.context, width, height, dpr)
    self:DrawBackground(width, height, topY, bottomY, elapsed)
    self:DrawPortal(width, topY, bottomY, elapsed)
    local wallX = self.battle:GetWallX()
    self:DrawWall(wallX, topY, bottomY)
    self:DrawHeroes(wallX, bottomY, elapsed)
    self:DrawEnemies(elapsed)
    self:DrawProjectiles()
    self:DrawVFX()
    self:DrawMessage(width, topY, bottomY)
    nvgEndFrame(self.context)
end

function Renderer:Destroy()
    if self.context then
        nvgDelete(self.context)
        self.context = nil
    end
end

return Renderer
