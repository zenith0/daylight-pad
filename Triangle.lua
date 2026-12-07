-- Triangle with a friendly player targeted (out of combat): open that player's
-- menu (Inspect, Trade, Invite...). The game's own Triangle action there did nothing.
-- Not while a trigger / shoulder is held.
local _, ns = ...
local DP = ns.DP

local header = CreateFrame("Frame", "DaylightPadTriangleHeader", UIParent, "SecureHandlerStateTemplate")
local button = CreateFrame("Button", "DaylightPadTriangle", UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown")
button:SetAttribute("type", "togglemenu")
button:SetAttribute("unit", "target")
local clicks = 0
button:HookScript("OnClick", function() clicks = clicks + 1 end)

header:SetAttribute("_onstate-tri", [[
    self:ClearBindings()
    local key = self:GetAttribute("key")
    if not key or self:GetAttribute("trig") or not self:GetAttribute("isplayer") then return end
    if newstate == "menu" then self:SetBindingClick(true, key, "DaylightPadTriangle") end
]])

local function rerun()
    header:Execute([[ self:RunAttribute("_onstate-tri", "tri", self:GetAttribute("state-tri")) ]])
end

local function sync()
    DP.AfterCombat("triangle:sync", function()
        header:SetAttribute("key", GetBindingKey("GAMEPADACTIONBUTTON6") or "PAD4")
        RegisterStateDriver(header, "tri", "[combat] none; [help] menu; none")
        rerun()
    end)
end

-- Is the target a player? (no [player] macro option in this game version)
local function checkTarget()
    if InCombatLockdown() then return end
    local p = UnitExists("target") and UnitIsPlayer("target") or false
    if (header:GetAttribute("isplayer") or false) == p then return end
    header:SetAttribute("isplayer", p or nil)
    rerun()
end
DP.On("PLAYER_TARGET_CHANGED", checkTarget)
DP.On("PLAYER_REGEN_ENABLED", checkTarget)

-- A held trigger / shoulder gives Triangle back to the game (layers, target bars).
do
    local was = false
    CreateFrame("Frame"):SetScript("OnUpdate", function()
        if InCombatLockdown() then return end
        local held = DP.Combo and DP.Combo.Held() ~= 0 or false
        if held == was then return end
        was = held
        header:SetAttribute("trig", held or nil)
        rerun()
    end)
end

local pending = false
local function syncLater()
    if pending then return end
    pending = true
    C_Timer.After(0.2, function() pending = false; sync() end)
end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED",
    "UPDATE_SHAPESHIFT_FORM", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
    DP.On(e, syncLater)
end
DP.On("UPDATE_BINDINGS", function()
    if (GetBindingKey("GAMEPADACTIONBUTTON6") or "PAD4") ~= header:GetAttribute("key") then syncLater() end
end)

DP.Command("triangle", "show Triangle's player-menu state", function()
    local key = header:GetAttribute("key")
    DP.Print(string.format("key=%s state=%s player=%s trig=%s clicks=%d", tostring(key), tostring(header:GetAttribute("state-tri")),
        tostring(header:GetAttribute("isplayer")),
        tostring(header:GetAttribute("trig")), clicks))
end)
