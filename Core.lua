-- DaylightPad core: namespace, saved vars, combat queue, slash command.
local ADDON, ns = ...

local DP = {}
ns.DP = DP
_G.DaylightPad = DP

DP.commands = {}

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
