-- Resolve Nightgate art paths against extracted TapTap files. Missing original
-- demo VFX sheets are mapped onto already-extracted skill-tree icons and combat
-- effects. Failures are never silent.

local Assets = {}

Assets.failures = {}

local ICON = {
    normal = "image/nightgate/skill_tree/asset_aa904f05.png",
    [2001] = "image/nightgate/skill_tree/asset_6e170bf2.png", -- 奥数飞弹
    [2002] = "image/nightgate/skill_tree/asset_176cfafc.png", -- 秘法斩击
    [2003] = "image/nightgate/skill_tree/asset_cca5afb4.png", -- 元素法球
    [2004] = "image/nightgate/skill_tree/asset_fc73a32b.png", -- 圣域
    [2005] = "image/nightgate/skill_tree/asset_c314f20d.png", -- 天罚大剑
    [2006] = "image/nightgate/skill_tree/asset_1931f7f6.png", -- 光辉之矛
    [2007] = "image/nightgate/skill_tree/asset_09197b8c.png", -- 古树突刺
    [2008] = "image/nightgate/skill_tree/asset_df330e97.png", -- 火爪
    [2009] = "image/nightgate/skill_tree/asset_47711094.png", -- 寄生花种
}

-- Original demo sheets lived under assets/gameres/entity/skill/res but were not
-- committed. Use extracted icons plus combat VFX that are already in the project.
Assets.SkillVfx = {
    [2001] = { "image/nightgate/skill_tree/asset_6e170bf2.png", "image/nightgate/effects/explosion.png" },
    [2002] = { "image/nightgate/skill_tree/asset_176cfafc.png", "image/nightgate/effects/slash.png", "image/nightgate/effects/blood_slash.png" },
    [2003] = { "image/nightgate/skill_tree/asset_cca5afb4.png", "image/nightgate/effects/explosion.png" },
    [2004] = { "image/nightgate/skill_tree/asset_fc73a32b.png", "image/nightgate/effects/polygradientmirrored.png" },
    [2005] = { "image/nightgate/skill_tree/asset_c314f20d.png", "image/nightgate/effects/slash.png" },
    [2006] = { "image/nightgate/skill_tree/asset_1931f7f6.png", "image/nightgate/effects/slash.png" },
    [2007] = { "image/nightgate/skill_tree/asset_09197b8c.png", "image/nightgate/effects/explosion.png" },
    [2008] = { "image/nightgate/skill_tree/asset_df330e97.png", "image/nightgate/effects/explosion.png" },
    [2009] = { "image/nightgate/skill_tree/asset_47711094.png", "image/nightgate/effects/explosion.png" },
}

local ALIASES = {
    ["image/nightgate/skills/spell_projectiles_sprite_sheet.png"] = ICON[2001],
    ["image/nightgate/skills/spell_11-sheet.png"] = ICON[2001],
    ["image/nightgate/skills/fire_spell_5-sheet.png"] = ICON[2008],
    ["image/nightgate/skills/holy_devotion_sword_48x48.png"] = ICON[2005],
    ["image/nightgate/skills/nature_forestry_80x176.png"] = ICON[2007],
    ["image/nightgate/skills/res_48.png"] = ICON[2009],
}

local function warn(message)
    if log and log.Write then
        log:Write(LOG_WARNING, message)
    else
        print(message)
    end
end

local function diskPath(runtimePath)
    if not runtimePath or runtimePath == "" then
        return nil
    end
    if runtimePath:find("^assets/") then
        return runtimePath
    end
    return "assets/" .. runtimePath
end

function Assets.FileExists(runtimePath)
    local path = diskPath(runtimePath)
    if not path then
        return false
    end
    local file = io.open(path, "rb")
    if file then
        file:close()
        return true
    end
    file = io.open(runtimePath, "rb")
    if file then
        file:close()
        return true
    end
    return false
end

function Assets.ResetFailures()
    Assets.failures = {}
end

function Assets.RecordFailure(context)
    Assets.failures[#Assets.failures + 1] = context
    local parts = {
        "Nightgate asset failed",
        context.hero and ("hero=" .. tostring(context.hero)) or nil,
        context.skill and ("skill=" .. tostring(context.skill)) or nil,
        context.path and ("path=" .. tostring(context.path)) or nil,
        context.reason and ("reason=" .. tostring(context.reason)) or nil,
    }
    local message = table.concat(parts, " | ")
    warn(message)
    return message
end

function Assets.Resolve(path, context)
    context = context or {}
    if type(path) ~= "string" or path == "" then
        Assets.RecordFailure({
            hero = context.hero, skill = context.skill, path = tostring(path),
            reason = "empty path",
        })
        return nil, "empty path"
    end
    local candidates = { path }
    if ALIASES[path] then
        candidates[#candidates + 1] = ALIASES[path]
    end
    local lower = path:lower()
    if lower ~= path then
        candidates[#candidates + 1] = lower
    end
    if not path:find("%.png$") then
        candidates[#candidates + 1] = path .. ".png"
    end
    for index = 1, #candidates do
        if Assets.FileExists(candidates[index]) then
            return candidates[index]
        end
    end
    Assets.RecordFailure({
        hero = context.hero, skill = context.skill, path = path,
        reason = "file not found. tried " .. table.concat(candidates, ", "),
    })
    return nil, "file not found"
end

function Assets.SkillIcon(skillId, fallback)
    return ICON[skillId] or fallback or ICON.normal
end

function Assets.NormalSkillIcon()
    return ICON.normal
end

function Assets.SkillVfxPaths(skillId)
    return Assets.SkillVfx[skillId] or { ICON[skillId] or ICON.normal, "image/nightgate/effects/explosion.png" }
end

function Assets.ResolveSkillArt(skillId, path, context)
    local resolved = Assets.Resolve(path, context)
    if resolved then
        return resolved
    end
    local fallback = Assets.SkillIcon(skillId)
    local fallbackResolved = Assets.Resolve(fallback, {
        hero = context and context.hero, skill = skillId, path = fallback,
    })
    if fallbackResolved then
        warn("Nightgate asset fallback | skill=" .. tostring(skillId) .. " | requested=" .. tostring(path) .. " | using=" .. fallbackResolved)
        return fallbackResolved
    end
    return nil
end

return Assets
