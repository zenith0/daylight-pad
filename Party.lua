-- Party picker: a toggle turns the D-pad into a party member picker. Each
-- press targets the previous / next member in the order Daylight's party
-- frames show them. Secure, so it works in combat.
--
-- Up / Left = previous, Down / Right = next (wraps, skips empty slots).
-- While on, the D-pad does only this (its bar spells wait until you toggle off).
local _, ns = ...
local DP = ns.DP

local Party = {}
DP.Party = Party

local KEYS = { prev = { "PADDUP", "PADDLEFT" }, next = { "PADDDOWN", "PADDRIGHT" } }
local MAX = 5

-- The toggle: a secure click handler that sets / clears the D-pad bindings.
local toggle = CreateFrame("Button", "DaylightPadPartyToggle", UIParent, "SecureHandlerClickTemplate")
toggle:RegisterForClicks("AnyDown")
toggle:SetAttribute("_onclick", [[
    local on = not self:GetAttribute("dpad-on")
    self:SetAttribute("dpad-on", on)
    self:ClearBindings()
    if on then
        for i = 1, 2 do
            local k = self:GetAttribute("key-prev" .. i)
            if k then self:SetBindingClick(true, k, "DaylightPadPartyPrev") end
            k = self:GetAttribute("key-next" .. i)
            if k then self:SetBindingClick(true, k, "DaylightPadPartyNext") end
        end
    end
]])
for i, k in ipairs(KEYS.prev) do toggle:SetAttribute("key-prev" .. i, k) end
for i, k in ipairs(KEYS.next) do toggle:SetAttribute("key-next" .. i, k) end

-- Step buttons: secure "target" buttons whose unit is picked right before the click.
local STEP = [[
    local keyDown = self:GetAttribute("dpad-keydown") and true or false
    if (down and true or false) ~= keyDown then return end
    local count = owner:GetAttribute("count") or 0
    if count == 0 then return false end
    local dir = self:GetAttribute("dpad-dir")
    local i = owner:GetAttribute("index") or 0
    for n = 1, count do
        i = i + dir
        if i > count then i = 1 elseif i < 1 then i = count end
        local u = owner:GetAttribute("unit" .. i)
        if u and UnitExists(u) then
            owner:SetAttribute("index", i)
            self:SetAttribute("unit", u)
            return
        end
    end
    return false
]]

local function makeStep(name, dir)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetAttribute("type", "target")
    b:SetAttribute("dpad-dir", dir)
    toggle:WrapScript(b, "OnClick", STEP)
    return b
end
local prev = makeStep("DaylightPadPartyPrev", -1)
local next_ = makeStep("DaylightPadPartyNext", 1)

local function syncKeyDown()
    local v = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
    prev:SetAttribute("dpad-keydown", v)
    next_:SetAttribute("dpad-keydown", v)
end

---------------------------------------------------------------------------
-- Order: as Daylight's party frames sit on screen (top to bottom, left to right).
---------------------------------------------------------------------------
local function visibleOrder()
    local list = {}
    local API = DP.API
    if API and API.Frames then
        for frame, unit in API.Frames("party") do
            if type(unit) == "string" and frame:IsVisible() then
                local x, y = frame:GetCenter()
                if x and y then list[#list + 1] = { unit = unit, x = x, y = y } end
            end
        end
    end
    if #list == 0 then
        -- No Daylight party frames shown: plain order.
        for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
            if UnitExists(u) then list[#list + 1] = { unit = u, x = 0, y = -#list } end
        end
    end
    table.sort(list, function(a, b)
        if math.abs(a.y - b.y) > 4 then return a.y > b.y end
        return a.x < b.x
    end)
    return list
end

function Party.Sync()
    DP.AfterCombat("party:sync", function()
        local list = visibleOrder()
        local current = toggle:GetAttribute("index") or 0
        local target
        for i = 1, MAX do
            local u = list[i] and list[i].unit
            toggle:SetAttribute("unit" .. i, u)
            if u and UnitIsUnit("target", u) then target = i end
        end
        toggle:SetAttribute("count", math.min(#list, MAX))
        toggle:SetAttribute("index", target or math.min(current, #list))
        syncKeyDown()
    end)
end

---------------------------------------------------------------------------
-- Highlight on the targeted member's Daylight frame + "Party" label.
---------------------------------------------------------------------------
local marks = {}
local function markFor(frame)
    if marks[frame] then return marks[frame] end
    local API = DP.API
    local holder = API and API.Attach and API.Attach(frame)
    if not holder then return nil end
    local m = CreateFrame("Frame", nil, holder, "BackdropTemplate")
    m:SetPoint("TOPLEFT", -3, 3)
    m:SetPoint("BOTTOMRIGHT", 3, -3)
    m:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
    m:Hide()
    marks[frame] = m
    return m
end

local badge
local function showBadge(on)
    local compact = _G.DaylightPadCompact
    if not badge and compact then
        badge = (DP.API and DP.API.Text and DP.API.Text(compact, "small", "CENTER"))
            or compact:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        badge:SetPoint("TOP", compact, "BOTTOM", 0, -4)
        badge:SetText("Party")
    end
    if badge then badge:SetShown(on) end
end

---------------------------------------------------------------------------
-- Test mode (/dui test): Daylight's sample party frames can't be targeted,
-- so the D-pad only walks the outline over them.
---------------------------------------------------------------------------
local previews = {}   -- sample party frame -> unit
local testIndex = 0

local function testMode()
    return _G.DaylightUI and _G.DaylightUI.testMode == true
end

local function previewOrder()
    local list = {}
    for frame in pairs(previews) do
        if frame:IsVisible() then
            local x, y = frame:GetCenter()
            if x and y then list[#list + 1] = { frame = frame, x = x, y = y } end
        end
    end
    table.sort(list, function(a, b)
        if math.abs(a.y - b.y) > 4 then return a.y > b.y end
        return a.x < b.x
    end)
    return list
end

local function accent()
    local API = DP.API
    if API and API.Accent then return API.Accent() end
    return 0.3, 1, 0.4
end

function Party.Paint()
    local on = toggle:GetAttribute("dpad-on") == true
    for _, m in pairs(marks) do m:Hide() end
    showBadge(on)
    if not on then return end
    if testMode() then
        local list = previewOrder()
        local pick = list[testIndex]
        local m = pick and markFor(pick.frame)
        if m then
            m:SetBackdropBorderColor(accent())
            m:Show()
        end
        return
    end
    local API = DP.API
    if not (API and API.Frames) then return end
    local r, g, b = 0.3, 1, 0.4
    if API.Accent then r, g, b = API.Accent() end
    for frame, unit in API.Frames("party") do
        if type(unit) == "string" and UnitIsUnit("target", unit) then
            local m = markFor(frame)
            if m then
                m:SetBackdropBorderColor(r, g, b, 1)
                m:Show()
            end
        end
    end
end

local function testStep(dir)
    return function(_, _, down)
        if not down or not testMode() then return end
        local n = #previewOrder()
        if n == 0 then return end
        testIndex = testIndex + dir
        if testIndex > n then testIndex = 1 elseif testIndex < 1 then testIndex = n end
        Party.Paint()
    end
end
prev:HookScript("OnClick", testStep(-1))
next_:HookScript("OnClick", testStep(1))

toggle:HookScript("OnAttributeChanged", function(_, name)
    if name == "dpad-on" then
        Party.Paint()
        if toggle:GetAttribute("dpad-on") then Party.Sync() end
    end
end)

DP.On("PLAYER_TARGET_CHANGED", Party.Paint)
DP.On("GROUP_ROSTER_UPDATE", function() Party.Sync(); Party.Paint() end)
DP.On("PLAYER_ENTERING_WORLD", Party.Sync)
DP.On("CVAR_UPDATE", function(name)
    if name == "ActionButtonUseKeyDown" or name == "ACTION_BUTTON_USE_KEY_DOWN" then Party.Sync() end
end)
DP.On("PLAYER_REGEN_DISABLED", function()
    -- Lock in the latest order before the fight.
    if not InCombatLockdown() then Party.Sync() end
end)

function Party.OnDaylightReady()
    local API = DP.API
    if API and API.On then
        API.On("FrameUnitChanged", function(kind)
            if kind == "party" then Party.Sync(); Party.Paint() end
        end, "DaylightPad")
        API.On("FramePlaced", function() Party.Sync() end, "DaylightPad")
        local function note(kind, frame, unit, isPreview)
            if kind == "party" and isPreview then previews[frame] = unit end
        end
        API.On("FrameMade", note, "DaylightPad")
        API.On("FrameUnitChanged", note, "DaylightPad")
        API.On("FrameRemoved", function(kind, frame, _, isPreview)
            if kind == "party" and isPreview then previews[frame] = nil end
        end, "DaylightPad")
        API.On("TestModeChanged", function() testIndex = 0; Party.Paint() end, "DaylightPad")
    end
    Party.Sync()
end

DP.Command("party", "turn the D-pad party picker on/off", function()
    if InCombatLockdown() then
        DP.Print("in combat use the key binding (Key Bindings > DaylightPad).")
        return
    end
    toggle:Click("LeftButton", true)
    DP.Print("party picker " .. (toggle:GetAttribute("dpad-on") and "on" or "off"))
end)

BINDING_HEADER_DAYLIGHTPAD = "DaylightPad"
_G["BINDING_NAME_CLICK DaylightPadPartyToggle:LeftButton"] = "Party picker on/off"
