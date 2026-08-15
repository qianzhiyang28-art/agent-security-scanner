local UI = require("urhox-libs/UI")
local Config = require("nightgate.Config")
local Skills = require("nightgate.Skills")
local Equipment = require("nightgate.Equipment")

local AppUI = {}
AppUI.__index = AppUI

local QUALITY_COLORS = {
    [0] = { 150, 150, 150, 255 },
    [1] = { 68, 196, 84, 255 },
    [2] = { 77, 130, 235, 255 },
    [3] = { 164, 82, 219, 255 },
    [4] = { 232, 150, 48, 255 },
    [5] = { 238, 78, 84, 255 },
}

local NODE_COLORS = {
    locked = Config.COLORS.locked,
    available = Config.COLORS.gold,
    owned = Config.COLORS.unlocked,
    maxed = Config.COLORS.crystal,
}

local BRANCH_NAMES = { "指针", "城墙", "英雄", "弓箭手" }
local SLOT_NAMES = {
    captain = { "弓", "箭矢" },
    hero = { "法杖", "戒指" },
}

function AppUI.New(battle)
    local self = setmetatable({}, AppUI)
    self.battle = battle
    self.updateTimer = 0
    self.recycleConfirmTimer = 0
    self.selectedTab = "skills"
    self.selectedSkill = Skills.Definitions[1].id
    self.selectedBranch = 1
    self.selectedWall = 1
    self.selectedEquipRole = "captain"
    self.selectedEquipSlot = 1
    self.nodeButtons = {}
    self.nodeLabels = {}
    self.nodePanels = {}
    self.branchButtons = {}
    self.inventoryButtons = {}
    self.equipSlotButtons = { captain = {}, hero = {} }
    self.equipSlotLabels = { captain = {}, hero = {} }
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
        visible = false, position = "absolute", top = 0, right = 0, bottom = 0, left = 0, pointerEvents = "box-none",
        children = {
            UI.Panel {
                position = "absolute", top = 12, left = 12, width = 126, height = 135, padding = 8, gap = 2,
                backgroundColor = { 13, 12, 18, 155 }, borderColor = { 70, 65, 76, 180 }, borderWidth = 1, pointerEvents = "none",
                children = {
                    self.nightLabel, self.battleGoldLabel, self.battleCrystalLabel,
                    UI.Panel { width = 50, height = 38, backgroundImage = "image/nightgate/ui/hud_icon_inventory.png", backgroundFit = "contain" },
                },
            },
            UI.Button {
                text = "暂停", variant = "secondary", position = "absolute", top = 12, right = 12, width = 72, height = 40,
                onClick = function() self.battle:ReturnHome(); self:Refresh(true) end,
            },
            UI.Panel {
                position = "absolute", left = "29%", right = "23%", bottom = 2, height = 38, paddingHorizontal = 5, paddingTop = 2,
                backgroundColor = { 19, 17, 23, 225 }, borderColor = { 117, 105, 116, 255 }, borderWidth = 2, pointerEvents = "none",
                children = { self.wallLabel, self.wallBar },
            },
        },
    }
    return self.battleHUD
end

function AppUI:CreateNode(definition)
    local levelLabel = UI.Label { text = "0/" .. tostring(#definition.costs), width = 54, height = 14, fontSize = 9, fontColor = Config.COLORS.text, textAlign = "center" }
    local button = UI.Button {
        text = "", width = 48, height = 48, backgroundImage = definition.icon, backgroundFit = "contain",
        backgroundImageOpacity = 1, borderWidth = 2, borderColor = Config.COLORS.locked,
        onClick = function() self.selectedSkill = definition.id; self:Refresh(true) end,
    }
    local panel = UI.Panel { width = 56, height = 68, alignItems = "center", gap = 2, children = { button, levelLabel } }
    self.nodeButtons[definition.id] = button
    self.nodeLabels[definition.id] = levelLabel
    self.nodePanels[definition.id] = panel
    return panel
end

function AppUI:BuildSkillTree()
    local branchButtons = {}
    for branch = 1, 4 do
        local branchIndex = branch
        local button = UI.Button {
            text = BRANCH_NAMES[branch], variant = branch == 1 and "primary" or "secondary", flexGrow = 1, height = 32,
            onClick = function()
                self.selectedBranch = branchIndex
                for index = 1, #Skills.Definitions do
                    if Skills.Definitions[index].branch == branchIndex then
                        self.selectedSkill = Skills.Definitions[index].id
                        break
                    end
                end
                self:Refresh(true)
            end,
        }
        self.branchButtons[branch] = button
        branchButtons[branch] = button
    end
    local nodes = {}
    for index = 1, #Skills.Definitions do
        nodes[index] = self:CreateNode(Skills.Definitions[index])
    end
    self.skillTitle = UI.Label { text = "指针攻击基础攻击", width = "100%", height = 24, fontSize = 16, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" }
    self.skillDescription = UI.Label { text = "下一级：指针攻击基础攻击 +3", width = "100%", height = 28, fontSize = 11, fontColor = Config.COLORS.muted, textAlign = "center" }
    self.skillUpgradeButton = UI.Button {
        text = "点亮 · 3 金币", variant = "primary", width = 190, height = 34,
        onClick = function() self.battle:TryUpgrade(self.selectedSkill); self:Refresh(true) end,
    }
    self.skillPage = UI.Panel {
        flexGrow = 1, height = "100%", padding = 8, gap = 5, backgroundColor = { 19, 17, 24, 238 },
        children = {
            UI.Panel {
                height = 34, flexDirection = "row", alignItems = "center", gap = 6,
                children = { UI.Label { text = "技能树 · 78节点", width = 150, height = 28, fontSize = 18, fontWeight = "bold", fontColor = Config.COLORS.text }, UI.Panel { flexGrow = 1, height = 32, flexDirection = "row", gap = 5, children = branchButtons } },
            },
            UI.Panel { flexGrow = 1, flexDirection = "row", flexWrap = "wrap", alignContent = "flex-start", justifyContent = "center", gap = 6, padding = 5, children = nodes },
            UI.Panel {
                height = 96, padding = 6, alignItems = "center", gap = 2, backgroundColor = Config.COLORS.panel, borderColor = Config.COLORS.border, borderWidth = 2,
                children = { self.skillTitle, self.skillDescription, self.skillUpgradeButton },
            },
        },
    }
    return self.skillPage
end

function AppUI:CreateEquipSlot(role, slot)
    local roleName = role
    local slotIndex = slot
    local label = UI.Label { text = SLOT_NAMES[role][slot], width = 60, height = 16, fontSize = 10, fontColor = Config.COLORS.muted, textAlign = "center" }
    local button = UI.Button {
        text = SLOT_NAMES[role][slot], variant = "secondary", width = 52, height = 52, backgroundFit = "contain", backgroundImageOpacity = 0,
        onClick = function() self.selectedEquipRole = roleName; self.selectedEquipSlot = slotIndex; self:Refresh(true) end,
    }
    self.equipSlotButtons[role][slot] = button
    self.equipSlotLabels[role][slot] = label
    return UI.Panel { width = 64, height = 72, alignItems = "center", gap = 2, children = { button, label } }
end

function AppUI:BuildEquipment()
    local wallTabs = {}
    self.wallTabButtons = {}
    for index = 1, #Config.SIDES do
        local wallIndex = index
        local button = UI.Button {
            text = Config.SIDES[index].name, variant = index == 1 and "primary" or "secondary", flexGrow = 1, height = 32,
            onClick = function() self.selectedWall = wallIndex; self:Refresh(true) end,
        }
        self.wallTabButtons[index] = button
        wallTabs[index] = button
    end

    self.equipmentShardsLabel = UI.Label { text = "装备碎片 0", width = 135, height = 24, fontSize = 13, fontColor = Config.COLORS.crystal, textAlign = "right" }
    self.equipmentDetailLabel = UI.Label { text = "空装备槽", flexGrow = 1, height = 28, fontSize = 11, fontColor = Config.COLORS.muted, textAlign = "left" }
    self.inventoryTitleLabel = UI.Label { text = "背包 0/20 · 点击自动装配到对应槽位", flexGrow = 1, height = 20, fontSize = 12, fontWeight = "bold", fontColor = Config.COLORS.text }

    local bagButtons = {}
    for index = 1, Config.EQUIPMENT_CAPACITY do
        local inventoryIndex = index
        local button = UI.Button {
            text = "+", width = 44, height = 44, variant = "secondary", backgroundFit = "contain", backgroundImageOpacity = 0,
            onClick = function()
                local item = Equipment.GetItem(self.battle.inventory[inventoryIndex])
                if item then
                    self.selectedEquipRole = item.role
                    self.selectedEquipSlot = item.slot
                    self.battle:EquipInventoryItem(inventoryIndex, self.selectedWall)
                end
                self:Refresh(true)
            end,
        }
        self.inventoryButtons[index] = button
        bagButtons[index] = button
    end

    self.recycleButton = UI.Button {
        text = "批量分解", variant = "danger", flexGrow = 1, height = 32,
        onClick = function()
            if self.recycleConfirmTimer > 0 then
                self.battle:RecycleInventory()
                self.recycleConfirmTimer = 0
            else
                local count, shards = Equipment.GetRecyclePreview(self.battle)
                if count > 0 then
                    self.recycleConfirmTimer = 3
                    self.battle.message = "再次点击确认：分解 " .. tostring(count) .. " 件，获得 " .. tostring(shards) .. " 碎片"
                    self.battle.messageTimer = 3
                end
            end
            self:Refresh(true)
        end,
    }
    self.sortButton = UI.Button { text = "排序", variant = "secondary", flexGrow = 1, height = 32, onClick = function() self.battle:SortInventory(); self:Refresh(true) end }
    self.mergeButton = UI.Button { text = "一键合成", variant = "primary", flexGrow = 1, height = 32, onClick = function() self.battle:QuickMergeEquipment(); self:Refresh(true) end }
    self.unequipButton = UI.Button {
        text = "卸下所选", variant = "secondary", width = 118, height = 32,
        onClick = function() self.battle:UnequipItem(self.selectedWall, self.selectedEquipRole, self.selectedEquipSlot); self:Refresh(true) end,
    }
    self.strengthenButton = UI.Button {
        text = "强化 · 1", variant = "primary", width = 118, height = 32,
        onClick = function() self.battle:StrengthenEquipment(self.selectedWall, self.selectedEquipRole, self.selectedEquipSlot); self:Refresh(true) end,
    }

    self.equipmentPage = UI.Panel {
        visible = false, flexGrow = 1, height = "100%", padding = 7, gap = 5, backgroundColor = { 19, 17, 24, 238 },
        children = {
            UI.Panel { height = 34, flexDirection = "row", gap = 5, children = wallTabs },
            UI.Panel {
                height = 108, flexDirection = "row", gap = 7,
                children = {
                    UI.Panel {
                        flexGrow = 1, padding = 6, alignItems = "center", backgroundColor = Config.COLORS.panel, borderColor = Config.COLORS.border, borderWidth = 2,
                        children = { UI.Label { text = "弓箭手队长", width = "100%", height = 23, fontSize = 15, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" }, UI.Panel { flexGrow = 1, flexDirection = "row", justifyContent = "center", gap = 12, children = { self:CreateEquipSlot("captain", 1), self:CreateEquipSlot("captain", 2) } } },
                    },
                    UI.Panel {
                        flexGrow = 1, padding = 6, alignItems = "center", backgroundColor = Config.COLORS.panel, borderColor = Config.COLORS.border, borderWidth = 2,
                        children = { UI.Label { text = "英雄", width = "100%", height = 23, fontSize = 15, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" }, UI.Panel { flexGrow = 1, flexDirection = "row", justifyContent = "center", gap = 12, children = { self:CreateEquipSlot("hero", 1), self:CreateEquipSlot("hero", 2) } } },
                    },
                },
            },
            UI.Panel { height = 30, flexDirection = "row", alignItems = "center", gap = 6, children = { self.equipmentDetailLabel, self.equipmentShardsLabel, self.unequipButton, self.strengthenButton } },
            UI.Panel { height = 22, flexDirection = "row", children = { self.inventoryTitleLabel } },
            UI.Panel { flexGrow = 1, flexDirection = "row", flexWrap = "wrap", alignContent = "flex-start", justifyContent = "center", gap = 6, padding = 6, backgroundColor = { 29, 26, 33, 245 }, borderColor = Config.COLORS.border, borderWidth = 2, children = bagButtons },
            UI.Panel { height = 34, flexDirection = "row", gap = 7, children = { self.recycleButton, self.sortButton, self.mergeButton } },
        },
    }
    return self.equipmentPage
end

function AppUI:BuildQuickPanel()
    self.quickDamageButton = UI.Button { text = "所有伤害\n0% → 5% · 1", variant = "secondary", width = "100%", height = 62, onClick = function() self.battle:TryQuickUpgrade("damage"); self:Refresh(true) end }
    self.quickWallButton = UI.Button { text = "城墙血量加成\n0% → 10% · 3", variant = "secondary", width = "100%", height = 62, onClick = function() self.battle:TryQuickUpgrade("wall"); self:Refresh(true) end }
    self.runNightLabel = UI.Label { text = "第 1 晚", width = "100%", height = 30, fontSize = 19, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" }
    self.startButton = UI.Button {
        text = "新轮次", variant = "primary", width = "100%", height = 54,
        onClick = function() self.battle:StartNight(); self:Refresh(true) end,
    }
    return UI.Panel {
        width = 215, height = "100%", padding = 9, gap = 8, backgroundColor = { 31, 29, 34, 252 }, borderColor = Config.COLORS.border, borderLeftWidth = 2,
        children = {
            UI.Label { text = "快速强化", width = "100%", height = 28, fontSize = 18, fontWeight = "bold", fontColor = Config.COLORS.text, textAlign = "center" },
            self.quickDamageButton, self.quickWallButton, UI.Panel { flexGrow = 1 },
            UI.Panel { width = "100%", height = 100, backgroundImage = "image/nightgate/environment/summon_gate.png", backgroundFit = "contain" },
            self.runNightLabel, self.startButton,
        },
    }
end

function AppUI:Build()
    self.homeGoldLabel = UI.Label { text = "金币 3", width = 108, height = 36, fontSize = 15, fontColor = Config.COLORS.text, textAlign = "center" }
    self.homeCrystalLabel = UI.Label { text = "晶石 0", width = 108, height = 36, fontSize = 15, fontColor = Config.COLORS.text, textAlign = "center" }
    local skillPage = self:BuildSkillTree()
    local equipmentPage = self:BuildEquipment()
    local quickPanel = self:BuildQuickPanel()
    self.resultLabel = UI.Label { text = "", flexGrow = 1, height = 36, fontSize = 13, fontColor = Config.COLORS.gold, textAlign = "center" }
    self.skillTabButton = UI.Button { text = "技能树", variant = "primary", width = 120, height = 40, onClick = function() self.selectedTab = "skills"; self:Refresh(true) end }
    self.equipTabButton = UI.Button { text = "装备", variant = "secondary", width = 120, height = 40, onClick = function() self.selectedTab = "equipment"; self:Refresh(true) end }
    self.homeOverlay = UI.Panel {
        position = "absolute", top = 0, right = 0, bottom = 0, left = 0, backgroundColor = { 11, 10, 15, 248 },
        children = {
            UI.Panel {
                height = 56, flexDirection = "row", alignItems = "center", gap = 6, paddingHorizontal = 8, backgroundColor = { 18, 17, 22, 255 }, borderBottomColor = Config.COLORS.border, borderBottomWidth = 2,
                children = { self.skillTabButton, self.equipTabButton, UI.Button { text = "🔒", variant = "secondary", width = 58, height = 40, disabled = true }, UI.Button { text = "🔒", variant = "secondary", width = 58, height = 40, disabled = true }, self.resultLabel, self.homeGoldLabel, self.homeCrystalLabel },
            },
            UI.Panel { position = "absolute", top = 56, right = 0, bottom = 0, left = 0, flexDirection = "row", children = { UI.Panel { flexGrow = 1, height = "100%", children = { skillPage, equipmentPage } }, quickPanel } },
        },
    }
    self.root = UI.SafeAreaView { width = "100%", height = "100%", nativeMenuInset = true, pointerEvents = "box-none", children = { self:BuildBattleHUD(), self.homeOverlay } }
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
    for _, role in ipairs({ "captain", "hero" }) do
        for slot = 1, 2 do
            local instance = Equipment.GetEquipped(self.battle, self.selectedWall, role, slot)
            local item = Equipment.GetItem(instance)
            local selected = role == self.selectedEquipRole and slot == self.selectedEquipSlot
            local button = self.equipSlotButtons[role][slot]
            if item then
                button:SetText("Lv." .. tostring(instance.level or 0))
                button:SetDisabled(false)
                button:SetStyle({ backgroundImage = item.icon, backgroundImageOpacity = 1, borderWidth = selected and 4 or 2, borderColor = selected and Config.COLORS.text or QUALITY_COLORS[item.quality] })
                self.equipSlotLabels[role][slot]:SetText(item.qualityName .. " " .. SLOT_NAMES[role][slot])
            else
                button:SetText(SLOT_NAMES[role][slot])
                button:SetDisabled(false)
                button:SetStyle({ backgroundImageOpacity = 0, borderWidth = selected and 4 or 2, borderColor = selected and Config.COLORS.text or Config.COLORS.border })
                self.equipSlotLabels[role][slot]:SetText("空 " .. SLOT_NAMES[role][slot])
            end
        end
    end

    local selectedInstance = Equipment.GetEquipped(self.battle, self.selectedWall, self.selectedEquipRole, self.selectedEquipSlot)
    self.equipmentDetailLabel:SetText(Equipment.Describe(selectedInstance))
    self.equipmentShardsLabel:SetText("装备碎片 " .. tostring(self.battle.equipmentShards))
    self.unequipButton:SetDisabled(selectedInstance == nil or #self.battle.inventory >= Config.EQUIPMENT_CAPACITY)
    local strengthenCost = Equipment.GetStrengthenCost(selectedInstance)
    self.strengthenButton:SetText(strengthenCost and ("强化 · " .. tostring(strengthenCost)) or "已满级")
    self.strengthenButton:SetDisabled(not strengthenCost or self.battle.equipmentShards < strengthenCost)
    self.inventoryTitleLabel:SetText("背包 " .. tostring(#self.battle.inventory) .. "/" .. tostring(Config.EQUIPMENT_CAPACITY) .. " · 点击自动装配")

    for index = 1, #self.inventoryButtons do
        local instance = self.battle.inventory[index]
        local item = Equipment.GetItem(instance)
        local button = self.inventoryButtons[index]
        if item then
            button:SetText(instance.level and instance.level > 0 and ("Lv." .. tostring(instance.level)) or "")
            button:SetDisabled(false)
            button:SetStyle({ backgroundImage = item.icon, backgroundImageOpacity = 1, borderColor = QUALITY_COLORS[item.quality] or Config.COLORS.border })
        else
            button:SetText("+")
            button:SetDisabled(true)
            button:SetStyle({ backgroundImageOpacity = 0, borderColor = { 78, 73, 82, 255 } })
        end
    end
    local recycleCount = Equipment.GetRecyclePreview(self.battle)
    self.recycleButton:SetText(self.recycleConfirmTimer > 0 and "再次确认分解" or "批量分解")
    self.recycleButton:SetDisabled(recycleCount == 0)
    self.sortButton:SetDisabled(#self.battle.inventory < 2)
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
    self.resultLabel:SetText(battle.messageTimer > 0 and battle.message or battle.resultMessage or "")
    self.runNightLabel:SetText("第 " .. tostring(battle.nextNight) .. " 晚")
    self.startButton:SetText(battle.state == "defeat" and "重新挑战" or "新轮次")
    self.skillPage:SetVisible(self.selectedTab == "skills")
    self.equipmentPage:SetVisible(self.selectedTab == "equipment")
    self.skillTabButton:SetStyle({ backgroundColor = self.selectedTab == "skills" and { 67, 86, 154, 255 } or { 54, 50, 59, 255 } })
    self.equipTabButton:SetStyle({ backgroundColor = self.selectedTab == "equipment" and { 67, 86, 154, 255 } or { 54, 50, 59, 255 } })

    for branch = 1, 4 do
        self.branchButtons[branch]:SetStyle({ backgroundColor = branch == self.selectedBranch and { 67, 86, 154, 255 } or { 54, 50, 59, 255 } })
    end
    for index = 1, #Skills.Definitions do
        local definition = Skills.Definitions[index]
        local visible = definition.branch == 0 or definition.branch == self.selectedBranch
        self.nodePanels[definition.id]:SetVisible(visible)
        local level = Skills.GetLevel(battle.skillLevels, definition.id)
        local state = Skills.GetNodeState(battle.skillLevels, definition, battle.bestNight)
        self.nodeLabels[definition.id]:SetText(tostring(level) .. "/" .. tostring(#definition.costs))
        self.nodeButtons[definition.id]:SetStyle({
            backgroundImageOpacity = state == "locked" and 0.26 or (state == "available" and 0.78 or 1),
            borderColor = NODE_COLORS[state], borderWidth = definition.id == self.selectedSkill and 4 or 2,
        })
    end
    local selected = Skills.GetDefinition(self.selectedSkill) or Skills.Definitions[1]
    local level = Skills.GetLevel(battle.skillLevels, selected.id)
    local cost = Skills.GetCost(battle.skillLevels, selected.id)
    local reason = Skills.GetUnlockReason(battle.skillLevels, selected, battle.bestNight)
    self.skillTitle:SetText(selected.name .. " · " .. selected.id .. "（" .. tostring(level) .. "/" .. tostring(#selected.costs) .. "）")
    self.skillDescription:SetText(reason or (cost and ("下一级：" .. Skills.GetEffectText(selected, level + 1)) or ("已满级：" .. Skills.GetEffectText(selected, level))))
    if reason then
        self.skillUpgradeButton:SetText(reason)
        self.skillUpgradeButton:SetDisabled(true)
    elseif not cost then
        self.skillUpgradeButton:SetText("已满级 · 节点持续点亮")
        self.skillUpgradeButton:SetDisabled(true)
    else
        self.skillUpgradeButton:SetText((level == 0 and "点亮" or "升级") .. " · " .. tostring(cost) .. " 金币")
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
    self.recycleConfirmTimer = math.max(0, self.recycleConfirmTimer - dt)
    self:Refresh(false)
end

return AppUI
