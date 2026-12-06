-- Move and scale the game's controller bars (GamepadMainActionBarFrame).
-- Edit Mode can't do it while controller mode is on (WoW Forever bug).
--
-- The frame is an Edit Mode system frame: its SetPoint/ClearAllPoints/SetScale
-- run Edit Mode code. The ...Base versions only move it, so those are used.
-- Saved per character in DaylightPadCharDB.bars = { x, y, scale }:
-- x/y = bar center offset from the screen center, in UIParent units.
-- Nothing saved = the game's own spot, untouched.
local _, ns = ...
local DP = ns.DP

local Mover = {}
DP.BarMover = Mover

local FRAME_NAME = "GamepadMainActionBarFrame"
local MIN_SCALE, MAX_SCALE, STEP = 0.5, 2.0, 0.05

local applying = false   -- our own calls, ignored by the hooks
local pending = false    -- an apply already scheduled for next frame
local hooked = false
local original           -- { scale, points } as the game had it, captured once per session

local function bars() return _G[FRAME_NAME] end
local function saved() return DP.char and DP.char.bars end

local function isSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v)
end

local function setters(f)
    return f.ClearAllPointsBase or f.ClearAllPoints,
           f.SetPointBase or f.SetPoint,
           f.SetScaleBase or f.SetScale
end

-- Frame units -> UIParent units factor.
local function ratio(f)
    return f:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

local function captureOriginal(f)
    if original then return end
    local points = {}
    for i = 1, f:GetNumPoints() do
        local p = { f:GetPoint(i) }
        for _, v in ipairs(p) do
            if isSecret(v) then return end -- try again next time
        end
        points[i] = p
    end
    original = { scale = f:GetScale(), points = points }
end

-- Current bar center, offset from screen center, in UIParent units.
local function currentCenter(f)
    local cx, cy = f:GetCenter()
    if not cx or isSecret(cx) or isSecret(cy) then return nil end
    local k = ratio(f)
    return cx * k - UIParent:GetWidth() / 2, cy * k - UIParent:GetHeight() / 2
end

local function tellDaylight()
    local movers = _G.DaylightUI and _G.DaylightUI.Movers
    if movers and type(movers.RefreshPadLift) == "function" then
        pcall(movers.RefreshPadLift)
    end
end

function Mover.Apply()
    local f, s = bars(), saved()
    if not (f and s) then return end
    if InCombatLockdown() and f:IsProtected() then
        DP.AfterCombat("bars", Mover.Apply)
        return
    end
    captureOriginal(f)
    local clear, setPoint, setScale = setters(f)
    applying = true
    local ok, err = pcall(function()
        if math.abs(f:GetScale() - s.scale) > 0.001 then setScale(f, s.scale) end
        local k = ratio(f)
        clear(f)
        setPoint(f, "CENTER", UIParent, "CENTER", s.x / k, s.y / k)
    end)
    applying = false
    if not ok then DP.Print("could not move the bars: " .. tostring(err)) end
end

local function applySoon()
    if pending or not saved() then return end
    pending = true
    C_Timer.After(0, function()
        pending = false
        Mover.Apply()
    end)
end

function Mover.Reset()
    if DP.char then DP.char.bars = nil end
    local f = bars()
    if not (f and original) then
        DP.Print("reset. /reload to get the game's spot back.")
        return
    end
    DP.AfterCombat("bars", function()
        local clear, setPoint, setScale = setters(f)
        applying = true
        pcall(function()
            setScale(f, original.scale)
            clear(f)
            for _, p in ipairs(original.points) do setPoint(f, unpack(p)) end
        end)
        applying = false
        tellDaylight()
    end)
end

-- The game puts the bars back on layout changes, vehicle swaps etc.: follow up.
local function hook()
    local f = bars()
    if hooked or not f then return end
    hooked = true
    local function moved()
        if not applying then applySoon() end
    end
    for _, method in ipairs({ "SetPoint", "SetPointBase", "SetScale", "SetScaleBase" }) do
        if type(f[method]) == "function" then hooksecurefunc(f, method, moved) end
    end
end

local function refresh()
    hook()
    applySoon()
end
DP.On("PLAYER_ENTERING_WORLD", refresh)
DP.On("EDIT_MODE_LAYOUTS_UPDATED", refresh)
DP.On("UI_SCALE_CHANGED", refresh)
DP.On("DISPLAY_SIZE_CHANGED", refresh)
DP.On("ADDON_LOADED", function() if not hooked then refresh() end end)

---------------------------------------------------------------------------
-- The mover box: drag with the mouse, slider for size.
---------------------------------------------------------------------------
local box

local function ensureSaved(f)
    if saved() then return saved() end
    local x, y = currentCenter(f)
    if not x then return nil end
    DP.char.bars = { x = x, y = y, scale = f:GetScale() }
    return DP.char.bars
end

local function fitBox()
    local f = bars()
    if not (box and f) then return end
    local x, y = currentCenter(f)
    if not x then return end
    local k = ratio(f)
    box:SetSize(f:GetWidth() * k, f:GetHeight() * k)
    box:ClearAllPoints()
    box:SetPoint("CENTER", UIParent, "CENTER", x, y)
end

local function boxCenter()
    local cx, cy = box:GetCenter()
    return cx - UIParent:GetWidth() / 2, cy - UIParent:GetHeight() / 2
end

local function makeSlider(parent)
    local s = CreateFrame("Slider", nil, parent, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(200, 16)
    s:SetMinMaxValues(MIN_SCALE, MAX_SCALE)
    s:SetValueStep(STEP)
    s:SetObeyStepOnDrag(true)
    s:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1,
    })
    s:SetBackdropColor(0, 0, 0, 0.6)
    s:SetBackdropBorderColor(0.3, 0.6, 1, 0.8)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(0.3, 0.6, 1, 1)
    thumb:SetSize(10, 16)
    s:SetThumbTexture(thumb)
    s.label = s:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    s.label:SetPoint("BOTTOM", s, "TOP", 0, 2)
    return s
end

local function makeBox()
    box = CreateFrame("Frame", "DaylightPadBarMover", UIParent, "BackdropTemplate")
    box:SetFrameStrata("DIALOG")
    box:SetClampedToScreen(true)
    box:SetMovable(true)
    if box.SetDontSavePosition then box:SetDontSavePosition(true) end
    box:EnableMouse(true)
    box:RegisterForDrag("LeftButton")
    box:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2,
    })
    box:SetBackdropColor(0.1, 0.4, 0.9, 0.25)
    box:SetBackdropBorderColor(0.3, 0.6, 1, 1)
    box:Hide()

    local title = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    title:SetPoint("CENTER")
    title:SetText("Controller bars - drag me")

    box:SetScript("OnDragStart", function(self) self.dragging = true; self:StartMoving() end)
    box:SetScript("OnDragStop", function(self)
        self.dragging = false
        self:StopMovingOrSizing()
        local s = saved()
        if s then s.x, s.y = boxCenter() end
        Mover.Apply()
        fitBox()
        tellDaylight()
    end)
    -- Live follow while dragging.
    box:SetScript("OnUpdate", function(self)
        if not self.dragging then return end
        local s = saved()
        if not s then return end
        s.x, s.y = boxCenter()
        Mover.Apply()
    end)

    -- Controls panel below the box.
    local panel = CreateFrame("Frame", nil, box, "BackdropTemplate")
    panel:SetSize(240, 70)
    panel:SetPoint("BOTTOM", box, "TOP", 0, 8)
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
    panel:SetBackdropColor(0, 0, 0, 0.8)
    panel:EnableMouse(true)

    local slider = makeSlider(panel)
    slider:SetPoint("TOP", panel, "TOP", 0, -20)
    slider:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / STEP + 0.5) * STEP
        self.label:SetText(string.format("Size: %d%%", value * 100 + 0.5))
        local s = saved()
        if not s or math.abs(s.scale - value) < 0.001 then return end
        s.scale = value
        Mover.Apply()
        fitBox()
    end)
    box.slider = slider

    local done = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    done:SetSize(80, 22)
    done:SetPoint("BOTTOMRIGHT", panel, "BOTTOM", -4, 6)
    done:SetText("Done")
    done:SetScript("OnClick", function() Mover.Close() end)

    local reset = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    reset:SetSize(80, 22)
    reset:SetPoint("BOTTOMLEFT", panel, "BOTTOM", 4, 6)
    reset:SetText("Reset")
    reset:SetScript("OnClick", function()
        Mover.Close()
        Mover.Reset()
    end)
end

function Mover.Open()
    if DP.Setting("compact") then
        DP.Print("compact mode is on: the controller bars follow the compact bar. Move it with /dui unlock.")
        return
    end
    if InCombatLockdown() then
        DP.Print("not in combat.")
        return
    end
    local f = bars()
    if not (f and f:IsShown()) then
        DP.Print("controller bars not shown. Turn on controller mode first.")
        return
    end
    local s = ensureSaved(f)
    if not s then
        DP.Print("could not read the bars' position, try again in a moment.")
        return
    end
    hook()
    if not box then makeBox() end
    box.slider:SetValue(s.scale)
    box.slider.label:SetText(string.format("Size: %d%%", s.scale * 100 + 0.5))
    fitBox()
    box:Show()
end

function Mover.Close()
    if not box or not box:IsShown() then return end
    if box.dragging then
        box.dragging = false
        box:StopMovingOrSizing()
    end
    box:Hide()
    tellDaylight()
end

DP.On("PLAYER_REGEN_DISABLED", function()
    if box and box:IsShown() then
        Mover.Close()
        DP.Print("combat: mover closed.")
    end
end)

DP.Command("move", "move/scale the controller bars", Mover.Open)
DP.Command("reset", "put the controller bars back where the game had them", Mover.Reset)
