-- Nightgate Defense mobile vertical slice.
-- Based on templates/scaffold-2d.lua: pure NanoVG battlefield + urhox-libs/UI HUD.

local UI = require("urhox-libs/UI")
local Battle = require("nightgate.Battle")
local Renderer = require("nightgate.Renderer")
local AppUI = require("nightgate.AppUI")
local Audio = require("nightgate.Audio")
local Save = require("nightgate.Save")
local NightgateTheme = require("nightgate.NightgateTheme")

---@type table|nil
local battle_ = nil
---@type table|nil
local battleRenderer_ = nil
---@type table|nil
local appUI_ = nil
---@type table|nil
local audioManager_ = nil
local saveTimer_ = 0

function Start()
    graphics.windowTitle = "Nightgate Defense"
    math.randomseed(os.time())

    UI.Init({
        theme = NightgateTheme,
        scale = UI.Scale.DEFAULT,
    })

    battle_ = Battle.New(Save.Load())
    battleRenderer_ = Renderer.New(battle_)
    appUI_ = AppUI.New(battle_)
    audioManager_ = Audio.New()

    SubscribeToEvent(battleRenderer_.context, "NanoVGRender", "HandleBattleRender")
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")

    print("=== Nightgate Defense · TapTap mobile vertical slice started ===")
end

function Stop()
    if battle_ and battle_.dirtySave then
        Save.Store(battle_)
    end
    UI.Shutdown()
    if battleRenderer_ then
        battleRenderer_:Destroy()
    end
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    audioManager_:Update(dt)
    appUI_:Update(dt)
    if not appUI_:IsBlocking() then
        battle_:Update(dt)
    end

    local events = battle_:DrainEvents()
    for index = 1, #events do
        audioManager_:Play(events[index])
    end

    if battle_.dirtySave then
        saveTimer_ = saveTimer_ + dt
        if saveTimer_ >= 0.8 then
            Save.Store(battle_)
            saveTimer_ = 0
        end
    else
        saveTimer_ = 0
    end
end

function HandleBattleRender(eventType, eventData)
    battleRenderer_:Render()
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()
    if key == KEY_1 or key == KEY_Q then
        battle_:CastSpell("volley")
    elseif key == KEY_2 or key == KEY_W then
        battle_:CastSpell("frost")
    elseif key == KEY_3 or key == KEY_E then
        battle_:CastSpell("ward")
    elseif key == KEY_B or key == KEY_TAB then
        appUI_:ToggleBook(not appUI_:IsBlocking())
    elseif key == KEY_R and battle_.gameOver then
        battle_:ResetRun()
    elseif key == KEY_ESCAPE and appUI_:IsBlocking() then
        appUI_:ToggleBook(false)
    end
end
