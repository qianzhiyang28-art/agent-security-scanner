local Button = require("urhox-libs/UI/Widgets/Button")

---@class NightgateAnimatedButton : Button
local AnimatedButton = Button:Extend("NightgateAnimatedButton")

function AnimatedButton:Init(props)
    props = props or {}
    self.motionHoverScale_ = tonumber(props.motionHoverScale) or 1.025
    self.motionPressedScale_ = tonumber(props.motionPressedScale) or 0.94
    props.scale = tonumber(props.scale) or 1
    props.transformOrigin = props.transformOrigin or "center"
    props.transition = props.transition or "scale 0.09s easeOut, backgroundColor 0.12s easeOut"

    -- Invisible click surfaces sit over the original pixel artwork. Give them a
    -- restrained tint so equipment cells and baked menu buttons still react.
    local color = props.backgroundColor
    if color and (color[4] or 255) == 0 and not props.backgroundImage and (props.backgroundImageOpacity or 0) == 0 then
        props.hoverBackgroundColor = props.hoverBackgroundColor or { 255, 255, 255, 18 }
        props.pressedBackgroundColor = props.pressedBackgroundColor or { 244, 171, 46, 38 }
    end
    if props.backgroundImage then
        props.hoverBackgroundImageOpacity = props.hoverBackgroundImageOpacity or 1
        props.pressedBackgroundImageOpacity = props.pressedBackgroundImageOpacity or 0.86
        props.disabledBackgroundImageOpacity = props.disabledBackgroundImageOpacity or 0.52
    end

    Button.Init(self, props)
end

function AnimatedButton:OnMouseEnter()
    Button.OnMouseEnter(self)
    if not self.props.disabled and not self.state.pressed then
        self:SetStyle({ scale = self.motionHoverScale_ })
    end
end

function AnimatedButton:OnMouseLeave()
    Button.OnMouseLeave(self)
    self:SetStyle({ scale = 1 })
end

function AnimatedButton:OnPointerDown(event)
    Button.OnPointerDown(self, event)
    if self.state.pressed then
        self:SetStyle({ scale = self.motionPressedScale_ })
    end
end

function AnimatedButton:OnPointerUp(event)
    Button.OnPointerUp(self, event)
    self:SetStyle({ scale = self.state.hovered and self.motionHoverScale_ or 1 })
end

function AnimatedButton:OnPointerCancel(event)
    Button.OnPointerCancel(self, event)
    self:SetStyle({ scale = 1 })
end

function AnimatedButton:SetDisabled(disabled)
    Button.SetDisabled(self, disabled)
    if disabled then
        self:SetStyle({ scale = 1 })
    end
    return self
end

return AnimatedButton
