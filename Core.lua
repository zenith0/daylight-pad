-- DaylightPad core: namespace, saved vars, combat queue, slash command.
local ADDON, ns = ...

local DP = {}
ns.DP = DP
_G.DaylightPad = DP

DP.commands = {}

-- DaylightUI plugin + module (settings live in Daylight's profile).
DP.DEFAULTS = { compact = true, squareAttack = true, compactSize = 115 }
local DUI = _G.DaylightUI
DP.API = DUI and DUI.API
-- D-pad marks: plain white arrows (the game's PlayStation D-pad pictures are boxes).
DP.ARROW = {
    PADDLEFT = "Interface\\AddOns\\DaylightPad\\Media\\arrow-left.png",
    PADDUP = "Interface\\AddOns\\DaylightPad\\Media\\arrow-up.png",
    PADDRIGHT = "Interface\\AddOns\\DaylightPad\\Media\\arrow-right.png",
    PADDDOWN = "Interface\\AddOns\\DaylightPad\\Media\\arrow-down.png",
}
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
    local t0 = DP.perf and debugprofilestop()
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then DP.Print(err) end
    end
    if t0 then DP.PerfAdd("event " .. event, debugprofilestop() - t0) end
end)

-- /dpad perf: 5 seconds of counting, then the busiest parts, ours and the addons'.
function DP.PerfAdd(name, ms)
    local p = DP.perf
    if not p then return end
    local e = p[name] or { n = 0, ms = 0 }
    e.n, e.ms = e.n + 1, e.ms + ms
    p[name] = e
end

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
-- bindings over some buttons (R3 = markers...). Ours go on top, out of combat.
-- Laid only when our list changes, or at login / controller switch: never in
-- answer to UPDATE_BINDINGS (laying fires that event: that loop froze the game).
local overOwner = CreateFrame("Frame", "DaylightPadKeyOwner", UIParent)
DP.overKeys = {} -- key -> button name

local function layOver()
    if InCombatLockdown() then return end
    ClearOverrideBindings(overOwner)
    for key, button in pairs(DP.overKeys) do
        SetOverrideBindingClick(overOwner, true, key, button, "LeftButton")
    end
end

local layPending = false
local function layLater()
    if layPending then return end
    layPending = true
    C_Timer.After(0.3, function()
        layPending = false
        DP.AfterCombat("overkeys", layOver)
    end)
end

function DP.OverKey(key, button)
    if DP.overKeys[key] == button then return end
    DP.overKeys[key] = button
    layLater()
end

function DP.FreeKey(key)
    if DP.overKeys[key] == nil then return end
    DP.overKeys[key] = nil
    layLater()
end

-- Who has a key on top now (for /dpad keys).
DP.Command("keys", "show which action each controller key fires now", function()
    for key, button in pairs(DP.overKeys) do
        DP.Print(string.format("%s: want %s, now %s", key, button, tostring(GetBindingAction(key, true))))
    end
end)

for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "GAME_PAD_ACTIVE_CHANGED" }) do
    DP.On(e, layLater)
end

DP.Command("perf", "measure 5 seconds of DaylightPad work (and addon CPU, if the game tells)", function()
    DP.perf = {}
    DP.Print("measuring 5 s... keep playing as when it is slow.")
    C_Timer.After(5, function()
        local p = DP.perf
        DP.perf = nil
        local list = {}
        for name, e in pairs(p) do list[#list + 1] = { name = name, n = e.n, ms = e.ms } end
        table.sort(list, function(a, b) return a.ms > b.ms end)
        for i = 1, math.min(10, #list) do
            DP.Print(string.format("  %s: %d x, %.1f ms", list[i].name, list[i].n, list[i].ms))
        end
        if #list == 0 then DP.Print("  nothing ran.") end
        local P = C_AddOnProfiler
        local M = Enum and Enum.AddOnProfilerMetric
        if P and P.GetAddOnMetric and M and M.RecentAverageTime and C_AddOns then
            local all = {}
            for i = 1, C_AddOns.GetNumAddOns() do
                local name = C_AddOns.GetAddOnInfo(i)
                if name and C_AddOns.IsAddOnLoaded(name) then
                    local ok, v = pcall(P.GetAddOnMetric, name, M.RecentAverageTime)
                    if ok and type(v) == "number" then all[#all + 1] = { name = name, v = v } end
                end
            end
            table.sort(all, function(a, b) return a.v > b.v end)
            DP.Print("addons, ms per frame now:")
            for i = 1, math.min(6, #all) do DP.Print(string.format("  %s: %.2f", all[i].name, all[i].v)) end
        end
    end)
end)

-- Options pressed 3 times quickly: reload the UI. The game allows a reload only from a
-- press itself, so after 2 quick presses (watched, not taken) Options is ours for a
-- moment: the 3rd press is a click on our button, which reloads. Out of combat.
do
    local presses, WINDOW, wasDown = {}, 1.2, false
    local owner = CreateFrame("Frame")
    local btn = CreateFrame("Button", "DaylightPadReload", UIParent)
    btn:RegisterForClicks("AnyDown")
    btn:SetScript("OnClick", function() ReloadUI() end)
    local armedUntil
    local function disarm()
        armedUntil = nil
        if not InCombatLockdown() then ClearOverrideBindings(owner) end
    end
    owner:SetScript("OnUpdate", function()
        if armedUntil and GetTime() > armedUntil then disarm() end
        local down = IsKeyDown("PADFORWARD") == true
        -- only Options alone counts (R2+Options and other mixes are spells)
        if down and not wasDown and not armedUntil and not (DP.Combo and DP.Combo.Held() ~= 0) then
            local now = GetTime()
            presses[#presses + 1] = now
            while presses[1] and now - presses[1] > WINDOW do table.remove(presses, 1) end
            if #presses >= 2 and not InCombatLockdown() then
                wipe(presses)
                armedUntil = now + WINDOW
                SetOverrideBindingClick(owner, true, "PADFORWARD", "DaylightPadReload", "LeftButton")
            end
        end
        wasDown = down
    end)
end
