-- Responsive 1920x1080 layout. Pure functions so self-tests can run without the
-- engine. Battle rendering and UI widgets must share the same snapshot.

local UIData = require("nightgate.OriginalUIData")

local Layout = {}

Layout.DESIGN_WIDTH = UIData.designWidth
Layout.DESIGN_HEIGHT = UIData.designHeight

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

function Layout.Compute(params)
    params = params or {}
    local width = math.max(0, tonumber(params.width) or Layout.DESIGN_WIDTH)
    local height = math.max(0, tonumber(params.height) or Layout.DESIGN_HEIGHT)
    local reportedDpr = math.max(1, tonumber(params.dpr) or 1)
    local safe = params.safeArea or {}

    -- Some runtimes already return logical pixels from GetWidth(). Dividing by
    -- DPR a second time is what produced the postage-stamp battlefield.
    local dpr = 1
    local logicalW, logicalH = width, height
    if reportedDpr > 1.01 then
        local looksPhysical = width >= Layout.DESIGN_WIDTH * 1.15 or height >= Layout.DESIGN_HEIGHT * 1.15
        if looksPhysical then
            dpr = reportedDpr
            logicalW, logicalH = width / reportedDpr, height / reportedDpr
        end
    end
    if logicalW < 64 or logicalH < 64 then
        logicalW, logicalH = Layout.DESIGN_WIDTH, Layout.DESIGN_HEIGHT
        dpr = 1
    end
    local safeDivisor = params.safeAreaLogical and 1 or math.max(1, dpr)
    local safeLeft = math.max(0, tonumber(safe.left) or 0) / safeDivisor
    local safeTop = math.max(0, tonumber(safe.top) or 0) / safeDivisor
    local safeRight = math.max(0, tonumber(safe.right) or 0) / safeDivisor
    local safeBottom = math.max(0, tonumber(safe.bottom) or 0) / safeDivisor

    local availX = safeLeft
    local availY = safeTop
    local availW = logicalW - safeLeft - safeRight
    local availH = logicalH - safeTop - safeBottom
    if availW < 96 then
        availX, availW = 0, logicalW
    end
    if availH < 96 then
        availY, availH = 0, logicalH
    end

    local portrait = availH > availW * 1.08
    local rotated = portrait
    local fitW, fitH = availW, availH
    if rotated then
        fitW, fitH = availH, availW
    end

    local contain = math.min(fitW / Layout.DESIGN_WIDTH, fitH / Layout.DESIGN_HEIGHT)
    if contain <= 0.01 then
        contain = 1
    end
    local scale = contain
    local contentW = Layout.DESIGN_WIDTH * scale
    local contentH = Layout.DESIGN_HEIGHT * scale

    local offsetX, offsetY
    if rotated then
        offsetX = availX + (availW - contentH) * 0.5
        offsetY = availY + (availH - contentW) * 0.5
    else
        offsetX = availX + (availW - contentW) * 0.5
        offsetY = availY + (availH - contentH) * 0.5
    end

    local readableScale = math.max(scale, math.min(availW / 1280, availH / 720, 1))
    if not portrait then
        readableScale = scale
    end

    return {
        logicalW = logicalW,
        logicalH = logicalH,
        dpr = dpr,
        availX = availX,
        availY = availY,
        availW = availW,
        availH = availH,
        scale = scale,
        uiScale = scale,
        readableScale = readableScale,
        offsetX = offsetX,
        offsetY = offsetY,
        contentW = contentW,
        contentH = contentH,
        portrait = portrait,
        rotated = rotated,
        designW = Layout.DESIGN_WIDTH,
        designH = Layout.DESIGN_HEIGHT,
        safeArea = {
            left = safeLeft, top = safeTop, right = safeRight, bottom = safeBottom,
        },
    }
end

function Layout.LogicalScreenToDesign(layout, logicalX, logicalY)
    layout = layout or Layout.Compute()
    if layout.rotated then
        -- Matches Renderer 90° CCW: sx = ox + dy*s, sy = oy + contentW - dx*s
        local designX = (layout.offsetY + layout.contentW - logicalY) / layout.scale
        local designY = (logicalX - layout.offsetX) / layout.scale
        return designX, designY
    end
    return (logicalX - layout.offsetX) / layout.scale,
        (logicalY - layout.offsetY) / layout.scale
end

function Layout.ScreenToDesign(layout, physicalX, physicalY)
    layout = layout or Layout.Compute()
    local logicalX = physicalX / math.max(1, layout.dpr)
    local logicalY = physicalY / math.max(1, layout.dpr)
    return Layout.LogicalScreenToDesign(layout, logicalX, logicalY)
end

function Layout.DesignToLogicalScreen(layout, designX, designY)
    layout = layout or Layout.Compute()
    if layout.rotated then
        local x = layout.offsetX + designY * layout.scale
        local y = layout.offsetY + layout.contentW - designX * layout.scale
        return x, y
    end
    return layout.offsetX + designX * layout.scale,
        layout.offsetY + designY * layout.scale
end

function Layout.DesignToScreen(layout, designX, designY)
    layout = layout or Layout.Compute()
    local logicalX, logicalY = Layout.DesignToLogicalScreen(layout, designX, designY)
    return logicalX * layout.dpr, logicalY * layout.dpr
end

function Layout.ReadSafeArea()
    local safe = { left = 0, top = 0, right = 0, bottom = 0 }
    if not graphics then
        return safe
    end
    pcall(function()
        if graphics.GetSafeAreaInsets then
            local insets = graphics:GetSafeAreaInsets()
            if type(insets) == "table" then
                safe.left = tonumber(insets.left or insets[1]) or 0
                safe.top = tonumber(insets.top or insets[2]) or 0
                safe.right = tonumber(insets.right or insets[3]) or 0
                safe.bottom = tonumber(insets.bottom or insets[4]) or 0
            end
        end
    end)
    return safe
end

function Layout.MeasureFromGraphics()
    local width, height, dpr = Layout.DESIGN_WIDTH, Layout.DESIGN_HEIGHT, 1
    if graphics then
        pcall(function()
            width = graphics:GetWidth()
            height = graphics:GetHeight()
            dpr = graphics:GetDPR() or 1
        end)
    end
    return Layout.Compute({
        width = width,
        height = height,
        dpr = dpr,
        safeArea = Layout.ReadSafeArea(),
    })
end

function Layout.Clamp(value, low, high)
    return clamp(value, low, high)
end

return Layout
