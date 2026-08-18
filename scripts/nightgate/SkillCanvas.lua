local Widget = require("urhox-libs/UI/Core/Widget")
local PointerEvent = require("urhox-libs/UI/Core/PointerEvent")

---@class NightgateSkillCanvas : Widget
local SkillCanvas = Widget:Extend("NightgateSkillCanvas")

local COLORS = {
    locked = { 36, 0, 106, 255 },
    available = { 255, 239, 42, 255 },
    owned = { 255, 239, 42, 255 },
    maxed = { 255, 239, 42, 255 },
    selected = { 255, 232, 145, 255 },
    demo = { 255, 87, 98, 255 },
}

local FRAME_BG = "image/nightgate/ui/equipment/equipment_add_bg.png"
local FRAME_BORDER = "image/nightgate/ui/equipment/equipment_cell_border.png"

local function color(value, alpha)
    return nvgRGBA(value[1], value[2], value[3], math.floor((value[4] or 255) * (alpha or 1)))
end

function SkillCanvas:Init(props)
    props = props or {}
    props.overflow = "hidden"
    props.backgroundColor = props.backgroundColor or { 13, 6, 19, 255 }
    self.nodes_ = props.nodes or {}
    self.nodeMap_ = {}
    self.images_ = {}
    self.panX_ = 0
    self.panY_ = 0
    self.dragging_ = false
    self.hoveredId_ = nil
    self.dragDistance_ = 0
    self.lastX_ = 0
    self.lastY_ = 0
    self.minPanX_ = props.minPanX or -80
    self.maxPanX_ = props.maxPanX or 80
    self.minPanY_ = props.minPanY or -560
    self.maxPanY_ = props.maxPanY or 0
    Widget.Init(self, props)
    self:SetNodes(self.nodes_)
end

function SkillCanvas:SetHovered(node)
    local nextId = node and node.id or nil
    if nextId == self.hoveredId_ then return end
    self.hoveredId_ = nextId
    if self.props.onNodeHover then
        self.props.onNodeHover(node)
    end
end

function SkillCanvas:SetNodes(nodes)
    self.nodes_ = nodes or {}
    self.nodeMap_ = {}
    for index = 1, #self.nodes_ do
        self.nodeMap_[self.nodes_[index].id] = self.nodes_[index]
    end
end

function SkillCanvas:SetSelected(id)
    self.props.selectedId = id
end

function SkillCanvas:SetPan(x, y)
    local nextX = math.max(self.minPanX_, math.min(self.maxPanX_, x or 0))
    local nextY = math.max(self.minPanY_, math.min(self.maxPanY_, y or 0))
    local changed = nextX ~= self.panX_ or nextY ~= self.panY_
    self.panX_ = nextX
    self.panY_ = nextY
    if changed and self.props.onPanChanged then
        self.props.onPanChanged(self.panX_, self.panY_)
    end
end

function SkillCanvas:EnsureImages(ctx)
    if self.frameBg_ == nil then
        local handle = nvgCreateImage(ctx, FRAME_BG, NVG_IMAGE_NEAREST)
        self.frameBg_ = handle and handle >= 0 and handle or false
    end
    if self.frameBorder_ == nil then
        local handle = nvgCreateImage(ctx, FRAME_BORDER, NVG_IMAGE_NEAREST)
        self.frameBorder_ = handle and handle >= 0 and handle or false
    end
    for index = 1, #self.nodes_ do
        local node = self.nodes_[index]
        if node.revealed and node.icon and self.images_[node.icon] == nil then
            local handle = nvgCreateImage(ctx, node.icon, NVG_IMAGE_NEAREST)
            self.images_[node.icon] = handle and handle >= 0 and handle or false
        end
    end
end

function SkillCanvas:PointerToLocal(pointerX, pointerY)
    if self.props.screenToLocal then
        return self.props.screenToLocal(pointerX, pointerY)
    end
    local layout = self:GetAbsoluteLayout()
    if not layout then return nil, nil end
    return pointerX - layout.x, pointerY - layout.y
end

function SkillCanvas:FindNode(pointerX, pointerY)
    -- UI pointer events use logical screen coordinates. screenToLocal also
    -- removes the responsive root's portrait rotation when present.
    local localX, localY = self:PointerToLocal(pointerX, pointerY)
    if not localX then return nil end
    local x = localX - self.panX_
    local y = localY - self.panY_
    for index = #self.nodes_, 1, -1 do
        local node = self.nodes_[index]
        if node.revealed and x >= node.x and x <= node.x + node.size and y >= node.y and y <= node.y + node.size then
            return node
        end
    end
    return nil
end

---@return boolean
function SkillCanvas:OnPointerDown(event)
    Widget.OnPointerDown(self, event)
    if event.button == PointerEvent.Button.Left or event.button == nil then
        local localX, localY = self:PointerToLocal(event.x, event.y)
        if not localX then return false end
        self.dragging_ = true
        self.dragDistance_ = 0
        self.lastX_ = localX
        self.lastY_ = localY
        return true
    end
    return false
end

---@return boolean
function SkillCanvas:OnPointerMove(event)
    Widget.OnPointerMove(self, event)
    if self.dragging_ then
        local localX, localY = self:PointerToLocal(event.x, event.y)
        if not localX then return false end
        local dx = localX - self.lastX_
        local dy = localY - self.lastY_
        self.dragDistance_ = self.dragDistance_ + math.abs(dx) + math.abs(dy)
        if self.dragDistance_ >= 8 then self:SetHovered(nil) end
        self:SetPan(self.panX_ + dx, self.panY_ + dy)
        self.lastX_ = localX
        self.lastY_ = localY
        return true
    end
    self:SetHovered(self:FindNode(event.x, event.y))
    return false
end

---@return boolean
function SkillCanvas:OnPointerUp(event)
    Widget.OnPointerUp(self, event)
    if self.dragging_ then
        self.dragging_ = false
        if self.dragDistance_ < 8 then
            local node = self:FindNode(event.x, event.y)
            if node and self.props.onNodeClick then
                self.props.onNodeClick(node)
            end
        end
        return true
    end
    return false
end

function SkillCanvas:OnPointerLeave(event)
    Widget.OnPointerLeave(self, event)
    self.dragging_ = false
    self:SetHovered(nil)
end

function SkillCanvas:DrawImage(ctx, handle, x, y, w, h, alpha, tint)
    if not handle then return end
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    if tint then
        nvgFillPaint(ctx, nvgImagePatternTinted(ctx, x, y, w, h, 0, handle, color(tint, alpha)))
    else
        nvgFillPaint(ctx, nvgImagePattern(ctx, x, y, w, h, 0, handle, alpha or 1))
    end
    nvgFill(ctx)
end

function SkillCanvas:Render(ctx)
    local layout = self:GetAbsoluteLayout()
    if not layout or layout.w <= 0 or layout.h <= 0 then return end
    self:EnsureImages(ctx)

    nvgSave(ctx)
    nvgIntersectScissor(ctx, layout.x, layout.y, layout.w, layout.h)
    nvgBeginPath(ctx)
    nvgRect(ctx, layout.x, layout.y, layout.w, layout.h)
    local bg = nvgLinearGradient(ctx, layout.x, layout.y, layout.x, layout.y + layout.h,
        nvgRGBA(7, 4, 6, 255), nvgRGBA(57, 51, 76, 255))
    nvgFillPaint(ctx, bg)
    nvgFill(ctx)

    nvgTranslate(ctx, layout.x + self.panX_, layout.y + self.panY_)

    for index = 1, #self.nodes_ do
        local node = self.nodes_[index]
        if node.revealed then
            for parentIndex = 1, #(node.parents or {}) do
                local parent = self.nodeMap_[node.parents[parentIndex]]
                if parent and parent.revealed then
                    local active = node.state ~= "locked" and (parent.level or 0) > 0
                    local parentX = parent.x + parent.size * 0.5
                    local parentY = parent.y + parent.size * 0.5
                    local nodeX = node.x + node.size * 0.5
                    local nodeY = node.y + node.size * 0.5
                    local shadowOffset = node.size * 0.0375
                    nvgBeginPath(ctx)
                    nvgMoveTo(ctx, parentX + shadowOffset, parentY + shadowOffset)
                    nvgLineTo(ctx, nodeX + shadowOffset, nodeY + shadowOffset)
                    nvgStrokeColor(ctx, nvgRGBA(0, 0, 0, 102))
                    nvgStrokeWidth(ctx, math.max(2, node.size * 0.075))
                    nvgStroke(ctx)
                    nvgBeginPath(ctx)
                    nvgMoveTo(ctx, parentX, parentY)
                    nvgLineTo(ctx, nodeX, nodeY)
                    nvgStrokeColor(ctx, active and nvgRGBA(193, 140, 25, 255) or nvgRGBA(40, 19, 47, 255))
                    nvgStrokeWidth(ctx, math.max(2, node.size * 0.075))
                    nvgStroke(ctx)
                end
            end
        end
    end

    for index = 1, #self.nodes_ do
        local node = self.nodes_[index]
        if node.revealed then
            local selected = node.id == self.props.selectedId
            local border = selected and COLORS.selected or (node.demoLimit and node.state == "locked" and COLORS.demo or (COLORS[node.state] or COLORS.locked))
            local shadowOffset = node.size * 0.052
            nvgBeginPath(ctx)
            nvgRect(ctx, node.x + shadowOffset, node.y + shadowOffset, node.size, node.size)
            nvgFillColor(ctx, nvgRGBA(0, 0, 0, 102))
            nvgFill(ctx)
            self:DrawImage(ctx, self.frameBg_, node.x, node.y, node.size, node.size, 1)
            self:DrawImage(ctx, self.frameBorder_, node.x, node.y, node.size, node.size, 1, border)

            local inset = node.size * 0.1875
            local iconTint = node.state == "locked" and { 100, 100, 110, 255 }
                or (node.state == "available" and { 225, 220, 190, 255 } or nil)
            self:DrawImage(ctx, self.images_[node.icon], node.x + inset, node.y + inset,
                node.size - inset * 2, node.size - inset * 2, 1, iconTint)
        end
    end
    nvgRestore(ctx)
end

return SkillCanvas
