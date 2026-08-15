local UI = require("urhox-libs/UI")
local Config = require("nightgate.Config")
local Skills = require("nightgate.Skills")

local AppUI = {}
AppUI.__index = AppUI

local function setButtonText(button, text)
    button:SetStyle({ text = text })
end

local function cooldownText(name, value)
    if value > 0 then
        return name .. "  " .. string.format("%.1f", value)
    end
    return name
end

function AppUI.New(battle)
    local self = setmetatable({}, AppUI)
    self.battle = battle
    self.bookOpen = false
    self.updateTimer = 0
    self.skillLevelLabels = {}
    self.skillUpgradeButtons = {}
    self:Build()
    return self
end

function AppUI:CreateSkillCard(definition)
    local id = definition.id
    local levelLabel = UI.Label {
        text = "Lv.0 / 5",
        width = "100%",
        height = 22,
        fontSize = 12,
        fontColor = definition.color,
        fontWeight = "bold",
    }
    local upgradeButton = UI.Button {
        text = "升级",
        variant = id == "holy_ward" and "success" or (id == "soul_harvest" and "secondary" or "primary"),
        width = "100%",
        height = 38,
        onClick = function()
            self.battle:TryUpgrade(id)
            self:Refresh(true)
        end,
    }
    self.skillLevelLabels[id] = levelLabel
    self.skillUpgradeButtons[id] = upgradeButton

    return UI.Panel {
        flexGrow = 1,
        flexBasis = "48%",
        minWidth = 150,
        height = "100%",
        padding = 8,
        gap = 4,
        backgroundColor = { 27, 27, 58, 248 },
        borderColor = definition.color,
        borderWidth = 2,
        children = {
            UI.Panel {
                flexDirection = "row",
                alignItems = "center",
                gap = 8,
                height = 50,
                children = {
                    UI.Panel {
                        width = 44,
                        height = 44,
                        flexShrink = 0,
                        backgroundImage = definition.icon,
                        backgroundFit = "contain",
                        borderColor = definition.color,
                        borderWidth = 2,
                    },
                    UI.Panel {
                        flexGrow = 1,
                        height = 48,
                        children = {
                            UI.Label {
                                text = definition.name,
                                width = "100%",
                                height = 24,
                                fontSize = 14,
                                fontWeight = "bold",
                                fontColor = Config.COLORS.text,
                            },
                            levelLabel,
                        },
                    },
                },
            },
            UI.Label {
                text = definition.description,
                width = "100%",
                height = 23,
                fontSize = 10,
                fontColor = { 194, 188, 205, 255 },
                textAlign = "center",
            },
            upgradeButton,
        },
    }
end

function AppUI:BuildSkillBook()
    local cards = {}
    for index = 1, #Skills.Definitions do
        cards[index] = self:CreateSkillCard(Skills.Definitions[index])
    end

    self.bookOverlay = UI.Panel {
        visible = false,
        position = "absolute",
        top = 0,
        right = 0,
        bottom = 0,
        left = 0,
        padding = 12,
        justifyContent = "center",
        alignItems = "center",
        backgroundColor = { 5, 5, 16, 225 },
        children = {
            UI.Panel {
                width = "96%",
                maxWidth = 820,
                height = "88%",
                maxHeight = 420,
                minHeight = 278,
                padding = 12,
                gap = 8,
                backgroundColor = { 15, 15, 35, 255 },
                borderColor = { 169, 149, 202, 255 },
                borderWidth = 3,
                children = {
                    UI.Panel {
                        height = 48,
                        flexDirection = "row",
                        alignItems = "center",
                        justifyContent = "space-between",
                        children = {
                            UI.Panel {
                                flexGrow = 1,
                                children = {
                                    UI.Label {
                                        text = "技能之书",
                                        width = "100%",
                                        height = 28,
                                        fontSize = 20,
                                        fontWeight = "bold",
                                        fontColor = Config.COLORS.gold,
                                    },
                                    UI.Label {
                                        text = "每条分支最高 5 级 · 战斗已暂停",
                                        width = "100%",
                                        height = 18,
                                        fontSize = 10,
                                        fontColor = { 194, 188, 205, 255 },
                                    },
                                },
                            },
                            UI.Button {
                                text = "返回战场",
                                variant = "danger",
                                width = 110,
                                height = 42,
                                onClick = function()
                                    self:ToggleBook(false)
                                end,
                            },
                        },
                    },
                    UI.Panel {
                        height = 3,
                        backgroundColor = { 108, 92, 231, 255 },
                    },
                    UI.Panel {
                        flexGrow = 1,
                        gap = 8,
                        children = {
                            UI.Panel {
                                flexGrow = 1,
                                flexDirection = "row",
                                gap = 8,
                                children = { cards[1], cards[2] },
                            },
                            UI.Panel {
                                flexGrow = 1,
                                flexDirection = "row",
                                gap = 8,
                                children = { cards[3], cards[4] },
                            },
                        },
                    },
                },
            },
        },
    }
    return self.bookOverlay
end

function AppUI:Build()
    self.nightLabel = UI.Label {
        text = "第 1 夜",
        width = 82,
        height = 34,
        fontSize = 15,
        fontWeight = "bold",
        fontColor = Config.COLORS.gold,
        textAlign = "center",
    }
    self.goldLabel = UI.Label {
        text = "金币 120",
        width = 92,
        height = 34,
        fontSize = 13,
        fontColor = Config.COLORS.text,
        textAlign = "center",
    }
    self.wallLabel = UI.Label {
        text = "城墙 260 / 260",
        width = "100%",
        height = 22,
        fontSize = 11,
        fontColor = Config.COLORS.text,
        textAlign = "center",
    }
    self.wallBar = UI.ProgressBar {
        value = 260,
        max = 260,
        width = "100%",
        height = 12,
        variant = "error",
    }
    self.bookButton = UI.Button {
        text = "技能书",
        variant = "secondary",
        width = 84,
        height = 44,
        onClick = function()
            self:ToggleBook(true)
        end,
    }
    self.speedButton = UI.Button {
        text = "x1",
        variant = "primary",
        width = 64,
        height = 44,
        onClick = function()
            if self.battle.gameOver then
                self.battle:ResetRun()
            else
                self.battle.speed = self.battle.speed == 1 and 2 or 1
            end
            self:Refresh(true)
        end,
    }

    self.spellButtons = {
        volley = UI.Button {
            text = "箭雨",
            variant = "primary",
            width = "32%",
            height = 54,
            onClick = function() self.battle:CastSpell("volley") end,
        },
        frost = UI.Button {
            text = "霜爆",
            variant = "secondary",
            width = "32%",
            height = 54,
            onClick = function() self.battle:CastSpell("frost") end,
        },
        ward = UI.Button {
            text = "圣盾",
            variant = "success",
            width = "32%",
            height = 54,
            onClick = function() self.battle:CastSpell("ward") end,
        },
    }

    local root = UI.SafeAreaView {
        id = "nightgateRoot",
        width = "100%",
        height = "100%",
        nativeMenuInset = true,
        pointerEvents = "box-none",
        children = {
            UI.Panel {
                position = "absolute",
                top = 0,
                left = 0,
                right = 0,
                height = 72,
                flexDirection = "row",
                alignItems = "center",
                gap = 7,
                paddingHorizontal = 8,
                backgroundColor = { 15, 15, 35, 235 },
                borderBottomColor = { 108, 92, 231, 255 },
                borderBottomWidth = 2,
                children = {
                    self.nightLabel,
                    self.goldLabel,
                    UI.Panel {
                        flexGrow = 1,
                        maxWidth = 300,
                        height = 44,
                        justifyContent = "center",
                        children = { self.wallLabel, self.wallBar },
                    },
                    self.bookButton,
                    self.speedButton,
                },
            },
            UI.Panel {
                position = "absolute",
                left = 0,
                right = 0,
                bottom = 0,
                height = 86,
                flexDirection = "row",
                alignItems = "center",
                justifyContent = "space-between",
                gap = 8,
                paddingHorizontal = 10,
                backgroundColor = { 15, 15, 35, 242 },
                borderTopColor = { 33, 189, 174, 255 },
                borderTopWidth = 2,
                children = {
                    self.spellButtons.volley,
                    self.spellButtons.frost,
                    self.spellButtons.ward,
                },
            },
            self:BuildSkillBook(),
        },
    }
    self.root = root
    UI.SetRoot(root)
    self:Refresh(true)
end

function AppUI:ToggleBook(open)
    self.bookOpen = open == true
    self.bookOverlay:SetVisible(self.bookOpen)
    self:Refresh(true)
end

function AppUI:IsBlocking()
    return self.bookOpen
end

function AppUI:Refresh(force)
    if not force and self.updateTimer > 0 then
        return
    end
    local battle = self.battle
    local stats = battle:GetStats()
    self.nightLabel:SetText("第 " .. tostring(battle.night) .. " 夜")
    self.goldLabel:SetText("金币 " .. tostring(math.floor(battle.gold)))
    self.wallLabel:SetText("城墙 " .. tostring(math.floor(battle.wallHP)) .. " / " .. tostring(stats.wallMax))
    self.wallBar:SetMax(stats.wallMax)
    self.wallBar:SetValue(battle.wallHP)

    if battle.gameOver then
        setButtonText(self.speedButton, "重开")
    else
        setButtonText(self.speedButton, "x" .. tostring(battle.speed))
    end

    for id, button in pairs(self.spellButtons) do
        setButtonText(button, cooldownText(Config.SPELLS[id].name, battle.cooldowns[id]))
        button:SetDisabled(battle.gameOver or battle.cooldowns[id] > 0)
    end

    for index = 1, #Skills.Definitions do
        local definition = Skills.Definitions[index]
        local id = definition.id
        local level = Skills.GetLevel(battle.skillLevels, id)
        local cost = Skills.GetCost(battle.skillLevels, id)
        self.skillLevelLabels[id]:SetText("Lv." .. tostring(level) .. " / " .. tostring(Skills.MAX_LEVEL))
        if level >= Skills.MAX_LEVEL then
            setButtonText(self.skillUpgradeButtons[id], "已满级")
            self.skillUpgradeButtons[id]:SetDisabled(true)
        else
            setButtonText(self.skillUpgradeButtons[id], "升级 · " .. tostring(cost) .. " 金币")
            self.skillUpgradeButtons[id]:SetDisabled(battle.gold < cost)
        end
    end
    self.updateTimer = 0.08
end

function AppUI:Update(dt)
    self.updateTimer = math.max(0, self.updateTimer - dt)
    self:Refresh(false)
end

return AppUI
