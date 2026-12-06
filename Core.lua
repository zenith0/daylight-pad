-- DaylightPad core: namespace, saved vars, combat queue, slash command.
local ADDON, ns = ...

local DP = {}
ns.DP = DP
_G.DaylightPad = DP

DP.commands = {}

-- DaylightUI plugin + module (settings live in Daylight's profile).
DP.DEFAULTS = { compact = true, squareAttack = true }
local DUI = _G.DaylightUI
DP.API = DUI and DUI.API
DP.me = DP.API and DP.API.For(ADDON)
if DUI and DUI.RegisterPlugin then
    DUI:RegisterPlugin(ADDON, {
        needs = { 1, 22 },
        short = "Pad",
        blurb = "Compact controller bar in Daylight style.",
    })
    DUI:RegisterModule(ADDON, {
        plugin = ADDON,
        label = "DaylightPad",
        defaults = DP.DEFAULTS,
        OnEnable = function(_, db)
            DP.db = db
            if DP.OnDaylightReady then DP.OnDaylightReady() end
        end,
    })
end

function DP.Setting(key)
    local v = DP.db and DP.db[key]
    if v == nil then return DP.DEFAULTS[key] end
    return v
end

function DP.SetSetting(key, value)
    if DP.db then DP.db[key] = value end
end

function DP.Print(msg)
    print("|cff4a9ff5DaylightPad|r: " .. tostring(msg))
end

-- Run fn now, or once combat ends (protected frames can't be touched in combat).
local queued, queueOrder = {}, {}
function DP.AfterCombat(key, fn)
    if not InCombatLockdown() then
        fn()
        return
    end
    if not queued[key] then table.insert(queueOrder, key) end
    queued[key] = fn
end

local events = CreateFrame("Frame")
local handlers = {}
function DP.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        events:RegisterEvent(event)
    end
    table.insert(handlers[event], fn)
end

events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_REGEN_ENABLED" then
        local order = queueOrder
        queueOrder = {}
        for _, key in ipairs(order) do
            local fn = queued[key]
            queued[key] = nil
            if fn then
                local ok, err = pcall(fn)
                if not ok then DP.Print(err) end
            end
        end
    end
    local list = handlers[event]
    if not list then return end
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then DP.Print(err) end
    end
end)
events:RegisterEvent("PLAYER_REGEN_ENABLED")

DP.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    DaylightPadCharDB = DaylightPadCharDB or {}
    DP.char = DaylightPadCharDB
    DP.char.bars = nil -- old bar mover data: the game's bars are no longer moved
end)

SLASH_DAYLIGHTPAD1 = "/dpad"
SlashCmdList.DAYLIGHTPAD = function(msg)
    local cmd, rest = string.match(msg or "", "^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd or "")
    local entry = DP.commands[cmd]
    if entry then
        entry.fn(rest)
        return
    end
    DP.Print("commands:")
    for name, e in pairs(DP.commands) do
        print("  /dpad " .. name .. " - " .. e.help)
    end
end

function DP.Command(name, help, fn)
    DP.commands[name] = { help = help, fn = fn }
end

-- /dpad fixbinds: put the controller's bar buttons and triggers back to the game's defaults.
DP.Command("fixbinds", "put D-pad, face buttons and L2/R2 back to normal", function()
    if InCombatLockdown() then DP.Print("not in combat.") return end
    local keys = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
    for i, key in ipairs(keys) do SetBinding(key, "GAMEPADACTIONBUTTON" .. i) end
    SetBinding("PADLTRIGGER", "GAMEPADLEFTMOD")
    SetBinding("PADRTRIGGER", "GAMEPADRIGHTMOD")
    SaveBindings(GetCurrentBindingSet())
    DP.Print("controller buttons are back to normal.")
end)

-- Record what the game blocks, so we know which action to change.
local function noteBlocked(kind)
    return function(addon, func)
        if addon ~= ADDON then return end
        DP.blocked = DP.blocked or {}
        local line = string.format("%s %s: %s", date("%H:%M:%S"), kind, tostring(func))
        table.insert(DP.blocked, line)
        if DP.char then
            DP.char.blocked = DP.char.blocked or {}
            table.insert(DP.char.blocked, line)
            while #DP.char.blocked > 20 do table.remove(DP.char.blocked, 1) end
        end
        DP.Print("blocked by the game: " .. tostring(func))
    end
end
DP.On("ADDON_ACTION_FORBIDDEN", noteBlocked("forbidden"))
DP.On("ADDON_ACTION_BLOCKED", noteBlocked("blocked"))
DP.Command("blocked", "show what the game blocked", function()
    local list = DP.char and DP.char.blocked
    if not list or #list == 0 then DP.Print("nothing blocked so far.") return end
    for _, l in ipairs(list) do print("  " .. l) end
end)

-- High-priority key layer: the game's controller mode lays its own priority
-- bindings over some buttons (R3 = markers...). Ours go on top, out of combat,
-- and are laid again whenever the game might have re-laid its own.
local overOwner = CreateFrame("Frame", "DaylightPadKeyOwner", UIParent)
DP.overKeys = {} -- key -> button name

local laid = {}
local function layOver()
    if InCombatLockdown() then return end
    -- Skip if everything is already on top (setting overrides fires UPDATE_BINDINGS -> no loop).
    local same = true
    for key, button in pairs(DP.overKeys) do
        if laid[key] ~= button or GetBindingAction(key, true) ~= "CLICK " .. button .. ":LeftButton" then same = false end
    end
    for key in pairs(laid) do if not DP.overKeys[key] then same = false end end
    if same then return end
    wipe(laid)
    for k, v in pairs(DP.overKeys) do laid[k] = v end
    ClearOverrideBindings(overOwner)
    for key, button in pairs(DP.overKeys) do
        SetOverrideBindingClick(overOwner, true, key, button, "LeftButton")
    end
end

function DP.OverKey(key, button)
    if DP.overKeys[key] == button and GetBindingAction(key, true) == "CLICK " .. button .. ":LeftButton" then return end
    DP.overKeys[key] = button
    DP.AfterCombat("overkeys", layOver)
    -- Did it win? Tell if something still sits on top.
    C_Timer.After(0.3, function()
        local now = GetBindingAction(key, true)
        local want = "CLICK " .. button .. ":LeftButton"
        if now ~= want then DP.Print(string.format("%s is still taken by the game (%s).", key, tostring(now))) end
    end)
end

function DP.FreeKey(key)
    DP.overKeys[key] = nil
    DP.AfterCombat("overkeys", layOver)
end

for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_BINDINGS", "INPUT_DEVICE_INTERFACE_TRANSITION",
    "GAME_PAD_ACTIVE_CHANGED", "PLAYER_REGEN_ENABLED" }) do
    DP.On(e, function() C_Timer.After(0.5, function() DP.AfterCombat("overkeys", layOver) end) end)
end
