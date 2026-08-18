-- Resolve Nightgate art paths against extracted TapTap files. Missing original
-- demo VFX sheets are mapped onto already-extracted skill-tree icons and combat
-- effects. Failures are never silent.

local Assets = {}

Assets.failures = {}
Assets.suppressWarnings = false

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
    [2001] = { ICON[2001], "image/nightgate/effects/xplosion_6.png" },
    [2002] = { ICON[2002] }, -- rendered as NanoVG slash lines
    [2003] = { ICON[2003] },
    [2004] = { ICON[2004] }, -- rendered as a radial sanctuary
    [2005] = { ICON[2005] },
    [2006] = { ICON[2006] },
    [2007] = { ICON[2007], "image/nightgate/effects/xplosion_7.png" },
    [2008] = { ICON[2008], "image/nightgate/effects/xplosion_6.png" },
    [2009] = { ICON[2009] },
}

local ALIASES = {
    ["image/nightgate/skills/spell_projectiles_sprite_sheet.png"] = ICON[2001],
    ["image/nightgate/skills/spell_11-sheet.png"] = ICON[2001],
    ["image/nightgate/skills/fire_spell_5-sheet.png"] = ICON[2008],
    ["image/nightgate/skills/holy_devotion_sword_48x48.png"] = ICON[2005],
    ["image/nightgate/skills/nature_forestry_80x176.png"] = ICON[2007],
    ["image/nightgate/skills/res_48.png"] = ICON[2009],
}
Assets.Aliases = ALIASES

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
    -- Packaged builds expose resources through the engine VFS even when Lua's
    -- io.open cannot see the bundle. Prefer those services, then use disk I/O
    -- for the standalone SelfTest runner.
    local serviceNames = { "resourceCache", "cache" }
    for index = 1, #serviceNames do
        local service = rawget(_G, serviceNames[index])
        if service and service.Exists then
            local ok, exists = pcall(function() return service:Exists(runtimePath) end)
            if ok and exists then return true end
        end
    end
    local fs = rawget(_G, "fileSystem")
    if fs and fs.FileExists then
        local okRuntime, runtimeExists = pcall(function() return fs:FileExists(runtimePath) end)
        if okRuntime and runtimeExists then return true end
        local okDisk, diskExists = pcall(function() return fs:FileExists(path) end)
        if okDisk and diskExists then return true end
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
    context = type(context) == "table" and context or { reason = tostring(context) }
    Assets.failures[#Assets.failures + 1] = context
    local parts = { "Nightgate asset failed" }
    if context.hero ~= nil then parts[#parts + 1] = "hero=" .. tostring(context.hero) end
    if context.skill ~= nil then parts[#parts + 1] = "skill=" .. tostring(context.skill) end
    if context.path ~= nil then parts[#parts + 1] = "path=" .. tostring(context.path) end
    if context.reason ~= nil then parts[#parts + 1] = "reason=" .. tostring(context.reason) end
    local message = table.concat(parts, " | ")
    if not Assets.suppressWarnings then warn(message) end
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
    local candidates, seen = {}, {}
    local function addCandidate(candidate)
        if type(candidate) ~= "string" or candidate == "" or seen[candidate] then return end
        seen[candidate] = true
        candidates[#candidates + 1] = candidate
        local alias = ALIASES[candidate]
        if alias and not seen[alias] then
            seen[alias] = true
            candidates[#candidates + 1] = alias
        end
    end
    addCandidate(path)
    local lower = path:lower()
    if lower ~= path then
        addCandidate(lower)
    end
    if not path:find("%.png$") then
        addCandidate(path .. ".png")
        if lower ~= path then addCandidate(lower .. ".png") end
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
    return Assets.SkillVfx[skillId]
        or { ICON[skillId] or ICON.normal, "image/nightgate/effects/xplosion_6.png" }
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
