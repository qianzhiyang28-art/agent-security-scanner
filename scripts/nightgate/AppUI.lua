local UI = require("urhox-libs/UI")
local Config = require("nightgate.Config")
local Skills = require("nightgate.Skills")

local AppUI = {}
AppUI.__index = AppUI

local QUALITY_COLORS = {
    ["普通"] = { 150, 150, 150, 255 },
    ["精良"] = { 68, 196, 84, 255 },
    ["稀有"] = { 77, 130, 235, 255 },
    ["史诗"] = { 164, 82, 219, 255 },
    ["传说"] = { 232, 150, 48, 255 },
}

function AppUI.New(battle)
    local self = setmetatable({}, AppUI)
    self.battle = battle
    self.updateTimer = 0
    self.selectedTab = "skills"
    self.selectedSkill = Skills.Definitions[1].id
    self.selectedWall = 1
    self.selectedRole = "captain"
    self.nodeButtons = {}
    self.nodeLabels = {}
    self.inventoryButtons = {}
    self:Build()
    return self
end

function AppUI:BuildBattleHUD()
    self.nightLabel = UI.Label { text = "第 1 晚", width = "100%", height = 34, fontSize = 22, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "left" }
    self.battleGoldLabel = UI.Label { text = "金币 0", width = "100%", height = 28, fontSize = 18, fontColor = Config.COLORS.text, textAlign = "left" }
    self.battleCrystalLabel = UI.Label { text = "晶石 0", width = "100%", height = 28, fontSize = 18, fontColor = Config.COLORS.text, textAlign = "left" }
    self.wallLabel = UI.Label { text = "110 / 110", width = "100%", height = 18, fontSize = 13, fontColor = Config.COLORS.text, textAlign = "center" }
    self.wallBar = UI.ProgressBar { value = 110, max = 110, width = "100%", height = 14, variant = "error" }

    self.battleHUD = UI.Panel {
        visible = false,
        position = "absolute",
        top = 0, right = 0, bottom = 0, left = 0,
        pointerEvents = "box-none",
        children = {
            UI.Panel {
                position = "absolute", top = 12, left = 12, width = 126, height = 135,
                padding = 8, gap = 2,
                backgroundColor = { 13, 12, 18, 155 },
                borderColor = { 70, 65, 76, 180 }, borderWidth = 1,
                pointerEvents = "none",
                children = {
                    self.nightLabel,
                    self.battleGoldLabel,
                    self.battleCrystalLabel,
                    UI.Panel {
                        width = 50, height = 38,
                        backgroundImage = "image/nightgate/ui/hud_icon_inventory.png",
                        backgroundFit = "contain",
                    },
                },
            },
            UI.Button {
                text = "暂停",
                variant = "secondary",
                position = "absolute", top = 12, right = 12,
                width = 72, height = 40,
                onClick = function()
                    self.battle:ReturnHome()
                    self:Refresh(true)
                end,
            },
            UI.Panel {
                position = "absolute", left = "29%", right = "23%", bottom = 2, height = 38,
                paddingHorizontal = 5, paddingTop = 2,
                backgroundColor = { 19, 17, 23, 225 }, borderColor = { 117, 105, 116, 255 }, borderWidth = 2,
                pointerEvents = "none",
                children = { self.wallLabel, self.wallBar },
            },
        },
    }
    return self.battleHUD
end

function AppUI:CreateNode(definition)
    local levelLabel = UI.Label { text = "0/" .. tostring(#definition.costs), width = 64, height = 18, fontSize = 10, fontColor = Config.COLORS.text, textAlign = "center" }
    local button = UI.Button {
        text = "",
        width = 58, height = 58,
        backgroundImage = definition.icon,
        backgroundFit = "contain",
        backgroundImageOpacity = 1,
        borderWidth = 2,
        borderColor = Config.COLORS.locked,
        onClick = function()
            self.selectedSkill = definition.id
            self:Refresh(true)
        end,
    }
    self.nodeButtons[definition.id] = button
    self.nodeLabels[definition.id] = levelLabel
    return UI.Panel {
        width = 72, height = 84,
        alignItems = "center", gap = 2,
        children = { button, levelLabel },
    }
end

function AppUI:BuildSkillTree()
    local nodes = {}
    for index = 1, #Skills.Definitions do
        nodes[index] = self:CreateNode(Skills.Definitions[index])
    end
    self.skillTitle = UI.Label { text = "指针精通", width = "100%", height = 28, fontSize = 17, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" }
    self.skillDescription = UI.Label { text = "指针基础攻击 +3", width = "100%", height = 25, fontSize = 12, fontColor = Config.COLORS.muted, textAlign = "center" }
    self.skillUpgradeButton = UI.Button {
        text = "升级 · 3 金币", variant = "primary", width = 170, height = 38,
        onClick = function()
            self.battle:TryUpgrade(self.selectedSkill)
            self:Refresh(true)
        end,
    }

    self.skillPage = UI.Panel {
        flexGrow = 1, height = "100%", padding = 12, gap = 8,
        backgroundColor = { 19, 17, 24, 238 },
        children = {
            UI.Label { text = "技能树", width = "100%", height = 28, fontSize = 20, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" },
            UI.Panel {
                flexGrow = 1,
                flexDirection = "row", flexWrap = "wrap", alignContent = "center", justifyContent = "center",
                gap = 10,
                children = nodes,
            },
            UI.Panel {
                height = 96, padding = 8, alignItems = "center", gap = 3,
                backgroundColor = Config.COLORS.panel, borderColor = Config.COLORS.border, borderWidth = 2,
                children = { self.skillTitle, self.skillDescription, self.skillUpgradeButton },
            },
        },
    }
    return self.skillPage
end

function AppUI:BuildEquipment()
    local wallTabs = {}
    self.wallTabButtons = {}
    for index = 1, #Config.SIDES do
        local wallIndex = index
        local button = UI.Button {
            text = Config.SIDES[index].name,
            variant = index == 1 and "primary" or "secondary",
            flexGrow = 1, height = 36,
            onClick = function()
                self.selectedWall = wallIndex
                self:Refresh(true)
            end,
        }
        self.wallTabButtons[index] = button
        wallTabs[index] = button
    end
    self.captainEquipLabel = UI.Label { text = "空", width = "100%", height = 24, fontSize = 12, fontColor = Config.COLORS.muted, textAlign = "center" }
    self.heroEquipLabel = UI.Label { text = "空", width = "100%", height = 24, fontSize = 12, fontColor = Config.COLORS.muted, textAlign = "center" }
    self.captainRoleButton = UI.Button {
        text = "弓箭手队长", variant = "primary", width = "48%", height = 40,
        onClick = function() self.selectedRole = "captain"; self:Refresh(true) end,
    }
    self.heroRoleButton = UI.Button {
        text = "英雄", variant = "secondary", width = "48%", height = 40,
        onClick = function() self.selectedRole = "hero"; self:Refresh(true) end,
    }
    local bagButtons = {}
    for index = 1, 12 do
        local inventoryIndex = index
        local button = UI.Button {
            text = "+", width = 54, height = 54,
            variant = "secondary", backgroundFit = "contain", backgroundImageOpacity = 0,
            onClick = function()
                self.battle:EquipInventoryItem(inventoryIndex, self.selectedWall, self.selectedRole)
                self:Refresh(true)
            end,
        }
        self.inventoryButtons[index] = button
        bagButtons[index] = button
    end

    self.equipmentPage = UI.Panel {
        visible = false, flexGrow = 1, height = "100%", padding = 12, gap = 10,
        backgroundColor = { 19, 17, 24, 238 },
        children = {
            UI.Panel { height = 40, flexDirection = "row", gap = 6, children = wallTabs },
            UI.Panel {
                height = 116, flexDirection = "row", gap = 10,
                children = {
                    UI.Panel { flexGrow = 1, padding = 8, alignItems = "center", backgroundColor = Config.COLORS.panel, borderColor = Config.COLORS.border, borderWidth = 2, children = { UI.Label { text = "弓箭手队长", width = "100%", height = 26, fontSize = 16, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" }, UI.Label { text = "装备槽 ×2", width = "100%", height = 22, fontSize = 11, fontColor = Config.COLORS.muted, textAlign = "center" }, self.captainEquipLabel } },
                    UI.Panel { flexGrow = 1, padding = 8, alignItems = "center", backgroundColor = Config.COLORS.panel, borderColor = Config.COLORS.border, borderWidth = 2, children = { UI.Label { text = "英雄", width = "100%", height = 26, fontSize = 16, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" }, UI.Label { text = "装备槽 ×2", width = "100%", height = 22, fontSize = 11, fontColor = Config.COLORS.muted, textAlign = "center" }, self.heroEquipLabel } },
                },
            },
            UI.Panel { height = 42, flexDirection = "row", justifyContent = "center", gap = 8, children = { self.captainRoleButton, self.heroRoleButton } },
            UI.Label { text = "背包 · 点击装备到当前角色", width = "100%", height = 24, fontSize = 14, fontWeight = "bold", fontColor = Config.COLORS.text },
            UI.Panel { flexGrow = 1, flexDirection = "row", flexWrap = "wrap", alignContent = "flex-start", gap = 8, padding = 8, backgroundColor = { 29, 26, 33, 245 }, borderColor = Config.COLORS.border, borderWidth = 2, children = bagButtons },
            UI.Panel { height = 40, flexDirection = "row", justifyContent = "space-between", children = { UI.Button { text = "批量分解", variant = "danger", width = "31%", height = 36 }, UI.Button { text = "排序", variant = "secondary", width = "31%", height = 36 }, UI.Button { text = "一键合成", variant = "primary", width = "31%", height = 36 } } },
        },
    }
    return self.equipmentPage
end

function AppUI:BuildQuickPanel()
    self.homeGoldLabel = UI.Label { text = "金币 3", width = 118, height = 36, fontSize = 17, fontColor = Config.COLORS.text, textAlign = "center" }
    self.homeCrystalLabel = UI.Label { text = "晶石 0", width = 118, height = 36, fontSize = 17, fontColor = Config.COLORS.text, textAlign = "center" }
    self.quickDamageButton = UI.Button {
        text = "所有伤害\n0% → 5% · 1", variant = "secondary", width = "100%", height = 62,
        onClick = function() self.battle:TryQuickUpgrade("damage"); self:Refresh(true) end,
    }
    self.quickWallButton = UI.Button {
        text = "城墙血量加成\n0% → 10% · 3", variant = "secondary", width = "100%", height = 62,
        onClick = function() self.battle:TryQuickUpgrade("wall"); self:Refresh(true) end,
    }
    self.runNightLabel = UI.Label { text = "第 1 晚", width = "100%", height = 30, fontSize = 19, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" }
    self.startButton = UI.Button {
        text = "新轮次", variant = "primary", width = "100%", height = 54,
        onClick = function()
            self.battle:StartNight()
            self:Refresh(true)
        end,
    }
    return UI.Panel {
        width = 225, height = "100%", padding = 10, gap = 9,
        backgroundColor = { 31, 29, 34, 252 }, borderColor = Config.COLORS.border, borderLeftWidth = 2,
        children = {
            UI.Label { text = "快速强化", width = "100%", height = 28, fontSize = 18, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" },
            self.quickDamageButton,
            self.quickWallButton,
            UI.Panel { flexGrow = 1 },
            UI.Panel { width = "100%", height = 105, backgroundImage = "image/nightgate/environment/summon_gate.png", backgroundFit = "contain" },
            self.runNightLabel,
            self.startButton,
        },
    }
end

function AppUI:BuildHome()
    self.resultLabel = UI.Label { text = "", flexGrow = 1, height = 36, fontSize = 14, fontColor = Config.COLORS.gold, textAlign = "center" }
    self.skillTabButton = UI.Button { text = "技能树", variant = "primary", width = 132, height = 42, onClick = function() self.selectedTab = "skills"; self:Refresh(true) end }
    self.equipTabButton = UI.Button { text = "装备", variant = "secondary", width = 132, height = 42, onClick = function() self.selectedTab = "equipment"; self:Refresh(true) end }
    self.homeOverlay = UI.Panel {
        position = "absolute", top = 0, right = 0, bottom = 0, left = 0,
        backgroundColor = { 11, 10, 15, 248 },
        children = {
            UI.Panel {
                height = 58, flexDirection = "row", alignItems = "center", gap = 8, paddingHorizontal = 10,
                backgroundColor = { 18, 17, 22, 255 }, borderBottomColor = Config.COLORS.border, borderBottomWidth = 2,
                children = { self.skillTabButton, self.equipTabButton, UI.Button { text = "🔒", variant = "secondary", width = 86, height = 42, disabled = true }, UI.Button { text = "🔒", variant = "secondary", width = 86, height = 42, disabled = true }, self.resultLabel, self.homeGoldLabel, self.homeCrystalLabel },
            },
            UI.Panel {
                position = "absolute", top = 58, right = 0, bottom = 0, left = 0,
                flexDirection = "row",
                children = {
                    UI.Panel { flexGrow = 1, height = "100%", children = { self.skillPage, self.equipmentPage } },
                    self:BuildQuickPanel(),
                },
            },
        },
    }
    return self.homeOverlay
end

function AppUI:Build()
    -- Build currency labels before BuildHome consumes them in the top bar.
    self.homeGoldLabel = UI.Label { text = "金币 3", width = 110, height = 36, fontSize = 16, fontColor = Config.COLORS.text, textAlign = "center" }
    self.homeCrystalLabel = UI.Label { text = "晶石 0", width = 110, height = 36, fontSize = 16, fontColor = Config.COLORS.text, textAlign = "center" }
    local skillPage = self:BuildSkillTree()
    local equipmentPage = self:BuildEquipment()
    -- BuildQuickPanel creates its own labels; retain the top-bar instances.
    local topGold, topCrystal = self.homeGoldLabel, self.homeCrystalLabel
    local quickPanel = self:BuildQuickPanel()
    self.homeGoldLabel, self.homeCrystalLabel = topGold, topCrystal

    self.resultLabel = UI.Label { text = "", flexGrow = 1, height = 36, fontSize = 14, fontColor = Config.COLORS.gold, textAlign = "center" }
    self.skillTabButton = UI.Button { text = "技能树", variant = "primary", width = 128, height = 42, onClick = function() self.selectedTab = "skills"; self:Refresh(true) end }
    self.equipTabButton = UI.Button { text = "装备", variant = "secondary", width = 128, height = 42, onClick = function() self.selectedTab = "equipment"; self:Refresh(true) end }
    self.homeOverlay = UI.Panel {
        position = "absolute", top = 0, right = 0, bottom = 0, left = 0,
        backgroundColor = { 11, 10, 15, 248 },
        children = {
            UI.Panel { height = 58, flexDirection = "row", alignItems = "center", gap = 7, paddingHorizontal = 9, backgroundColor = { 18, 17, 22, 255 }, borderBottomColor = Config.COLORS.border, borderBottomWidth = 2, children = { self.skillTabButton, self.equipTabButton, UI.Button { text = "🔒", variant = "secondary", width = 72, height = 42, disabled = true }, UI.Button { text = "🔒", variant = "secondary", width = 72, height = 42, disabled = true }, self.resultLabel, self.homeGoldLabel, self.homeCrystalLabel } },
            UI.Panel { position = "absolute", top = 58, right = 0, bottom = 0, left = 0, flexDirection = "row", children = { UI.Panel { flexGrow = 1, height = "100%", children = { skillPage, equipmentPage } }, quickPanel } },
        },
    }

    self.root = UI.SafeAreaView {
        width = "100%", height = "100%", nativeMenuInset = true, pointerEvents = "box-none",
        children = { self:BuildBattleHUD(), self.homeOverlay },
    }
    UI.SetRoot(self.root)
    self:Refresh(true)
end

function AppUI:IsBlocking()
    return self.battle.state ~= "running"
end

function AppUI:RefreshEquipment()
    for index = 1, #self.wallTabButtons do
        self.wallTabButtons[index]:SetStyle({ backgroundColor = index == self.selectedWall and { 67, 86, 154, 255 } or { 54, 50, 59, 255 } })
    end
    self.captainRoleButton:SetStyle({ backgroundColor = self.selectedRole == "captain" and { 67, 86, 154, 255 } or { 54, 50, 59, 255 } })
    self.heroRoleButton:SetStyle({ backgroundColor = self.selectedRole == "hero" and { 67, 86, 154, 255 } or { 54, 50, 59, 255 } })
    local wall = self.battle.equipment[self.selectedWall] or {}
    local captain = wall.captain and Config.EQUIPMENT[wall.captain] or nil
    local hero = wall.hero and Config.EQUIPMENT[wall.hero] or nil
    self.captainEquipLabel:SetText(captain and (captain.quality .. " · " .. captain.name) or "空装备槽")
    self.heroEquipLabel:SetText(hero and (hero.quality .. " · " .. hero.name) or "空装备槽")
    for index = 1, #self.inventoryButtons do
        local item = self.battle.inventory[index] and Config.EQUIPMENT[self.battle.inventory[index]] or nil
        local button = self.inventoryButtons[index]
        if item then
            button:SetText("")
            button:SetDisabled(false)
            button:SetStyle({ backgroundImage = item.icon, backgroundImageOpacity = 1, borderColor = QUALITY_COLORS[item.quality] or Config.COLORS.border })
        else
            button:SetText("+")
            button:SetDisabled(true)
            button:SetStyle({ backgroundImageOpacity = 0, borderColor = { 78, 73, 82, 255 } })
        end
    end
end

function AppUI:Refresh(force)
    if not force and self.updateTimer > 0 then
        return
    end
    local battle = self.battle
    local stats = battle:GetStats()
    local running = battle.state == "running"
    self.battleHUD:SetVisible(running)
    self.homeOverlay:SetVisible(not running)

    self.nightLabel:SetText("第 " .. tostring(battle.night or battle.nextNight) .. " 晚")
    self.battleGoldLabel:SetText("金币 " .. tostring(math.floor(battle.gold)))
    self.battleCrystalLabel:SetText("晶石 " .. tostring(math.floor(battle.crystals)))
    self.wallBar:SetMax(battle.wallMax or stats.wallMax)
    self.wallBar:SetValue(battle.wallHP or stats.wallMax)
    self.wallLabel:SetText(tostring(math.floor(battle.wallHP or stats.wallMax)) .. " / " .. tostring(math.floor(battle.wallMax or stats.wallMax)))

    self.homeGoldLabel:SetText("金币 " .. tostring(math.floor(battle.gold)))
    self.homeCrystalLabel:SetText("晶石 " .. tostring(math.floor(battle.crystals)))
    self.resultLabel:SetText(battle.resultMessage or "")
    self.runNightLabel:SetText("第 " .. tostring(battle.nextNight) .. " 晚")
    self.startButton:SetText(battle.state == "defeat" and "重新挑战" or "新轮次")

    self.skillPage:SetVisible(self.selectedTab == "skills")
    self.equipmentPage:SetVisible(self.selectedTab == "equipment")
    self.skillTabButton:SetStyle({ backgroundColor = self.selectedTab == "skills" and { 67, 86, 154, 255 } or { 54, 50, 59, 255 } })
    self.equipTabButton:SetStyle({ backgroundColor = self.selectedTab == "equipment" and { 67, 86, 154, 255 } or { 54, 50, 59, 255 } })

    for index = 1, #Skills.Definitions do
        local definition = Skills.Definitions[index]
        local level = Skills.GetLevel(battle.skillLevels, definition.id)
        local unlocked = Skills.IsUnlocked(battle.skillLevels, definition)
        self.nodeLabels[definition.id]:SetText(tostring(level) .. "/" .. tostring(#definition.costs))
        self.nodeButtons[definition.id]:SetStyle({
            backgroundImageOpacity = unlocked and 1 or 0.34,
            borderColor = level > 0 and Config.COLORS.unlocked or Config.COLORS.locked,
        })
    end
    local selected = Skills.GetDefinition(self.selectedSkill) or Skills.Definitions[1]
    local level = Skills.GetLevel(battle.skillLevels, selected.id)
    local cost = Skills.GetCost(battle.skillLevels, selected.id)
    local unlocked = Skills.IsUnlocked(battle.skillLevels, selected)
    self.skillTitle:SetText(selected.name .. "（" .. tostring(level) .. "/" .. tostring(#selected.costs) .. "）")
    self.skillDescription:SetText(selected.description)
    if not unlocked then
        self.skillUpgradeButton:SetText("前置节点尚未解锁")
        self.skillUpgradeButton:SetDisabled(true)
    elseif not cost then
        self.skillUpgradeButton:SetText("已满级")
        self.skillUpgradeButton:SetDisabled(true)
    else
        self.skillUpgradeButton:SetText("升级 · " .. tostring(cost) .. " 金币")
        self.skillUpgradeButton:SetDisabled(battle.gold < cost)
    end

    local damageCost = Skills.GetQuickCost("damage", battle.quickDamageLevel)
    local wallCost = Skills.GetQuickCost("wall", battle.quickWallLevel)
    self.quickDamageButton:SetText("所有伤害\n" .. tostring(battle.quickDamageLevel * 5) .. "% → " .. tostring((battle.quickDamageLevel + 1) * 5) .. "% · " .. tostring(damageCost))
    self.quickDamageButton:SetDisabled(battle.crystals < damageCost)
    self.quickWallButton:SetText("城墙血量加成\n" .. tostring(battle.quickWallLevel * 10) .. "% → " .. tostring((battle.quickWallLevel + 1) * 10) .. "% · " .. tostring(wallCost))
    self.quickWallButton:SetDisabled(battle.crystals < wallCost)

    self:RefreshEquipment()
    self.updateTimer = 0.08
end

function AppUI:Update(dt)
    self.updateTimer = math.max(0, self.updateTimer - dt)
    self:Refresh(false)
end

return AppUI
