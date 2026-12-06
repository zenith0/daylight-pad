-- L1 / R1 taken over: each shoulder has 4 slots (alone, +L2, +R2, +L2+R2),
-- each a spell, item, mount or window. Secure, works in combat.
-- A shoulder is only taken from the game once something is put on it.
-- Filled from the bind list: Triangle on an entry, hold the triggers, press L1 / R1.
local _, ns = ...
local DP = ns.DP

local Sh = {}
DP.Shoulders = Sh

local KEYS = { L = "PADLSHOULDER", R = "PADRSHOULDER" }
local LAYERS = { "n", "lt", "rt", "both" }
local LAYER_NAME = { n = "", lt = "L2+", rt = "R2+", both = "L2+R2+" }

local header = CreateFrame("Frame", "DPShoulderHeader", UIParent, "SecureHandlerBaseTemplate")
local PRE = [[
    local s = GetGamePadState()
    local b = s and s.buttons
    local lt = b and b[self:GetAttribute("i-lt") or 0] and true or false
    local rt = b and b[self:GetAttribute("i-rt") or 0] and true or false
    if lt and rt then return "both" elseif lt then return "lt" elseif rt then return "rt" end
    return "n"
]]

local buttons = {}
for side in pairs(KEYS) do
    local b = CreateFrame("Button", "DPShoulder_" .. side, UIParent, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyDown", "AnyUp")
    header:WrapScript(b, "OnClick", PRE)
    buttons[side] = b
end

local function triggerIndex(side)
    local key = side == "LT" and (GetBindingKey("GAMEPADLEFTMOD", 1) or "PADLTRIGGER")
        or (GetBindingKey("GAMEPADRIGHTMOD", 1) or "PADRTRIGGER")
    if C_GamePad and C_GamePad.ButtonBindingToIndex then
        local ok, i = pcall(C_GamePad.ButtonBindingToIndex, key)
        if ok and type(i) == "number" then return i + 1 end
    end
end

local function store()
    DP.char.shoulders = DP.char.shoulders or { L = {}, R = {} }
    return DP.char.shoulders
end

local function setLayer(b, layer, d)
    for _, k in ipairs({ "type", "spell", "item", "macrotext" }) do b:SetAttribute(k .. "-" .. layer, nil) end
    if not d then return end
    if d.spell then
        b:SetAttribute("type-" .. layer, "spell"); b:SetAttribute("spell-" .. layer, d.spell)
    elseif d.item then
        b:SetAttribute("type-" .. layer, "item"); b:SetAttribute("item-" .. layer, d.item)
    elseif d.macrotext then
        b:SetAttribute("type-" .. layer, "macro"); b:SetAttribute("macrotext-" .. layer, d.macrotext)
    end
end

function Sh.Sync()
    DP.AfterCombat("shoulders:sync", function()
        if not DP.char then return end
        local all = store()
        for side, b in pairs(buttons) do
            b:SetAttribute("i-lt", triggerIndex("LT"))
            b:SetAttribute("i-rt", triggerIndex("RT"))
            local any = false
            for _, layer in ipairs(LAYERS) do
                setLayer(b, layer, all[side][layer])
                if all[side][layer] then any = true end
            end
            if any then DP.OverKey(KEYS[side], "DPShoulder_" .. side) end
        end
    end)
end

-- layer: "n", "lt", "rt" or "both". it: a bind list entry with .direct.
function Sh.Assign(side, layer, it)
    if InCombatLockdown() then DP.Print("not in combat.") return end
    local all = store()
    all[side][layer] = { label = it.label, spell = it.direct.spell, item = it.direct.item, macrotext = it.direct.macrotext }
    setLayer(buttons[side], layer, all[side][layer])
    buttons[side]:SetAttribute("i-lt", triggerIndex("LT"))
    buttons[side]:SetAttribute("i-rt", triggerIndex("RT"))
    SetBinding(KEYS[side], "CLICK DPShoulder_" .. side .. ":LeftButton")
    SaveBindings(GetCurrentBindingSet())
    DP.OverKey(KEYS[side], "DPShoulder_" .. side)
    DP.Print(it.label .. " is on " .. LAYER_NAME[layer] .. (side == "L" and "L1" or "R1") .. ".")
end

-- /dpad shoulders: list what's on L1 / R1. /dpad shoulders clear: give them back to the game.
DP.Command("shoulders", "list L1/R1 slots, or 'clear' to give L1/R1 back to the game", function(rest)
    if not DP.char then return end
    if rest == "clear" then
        if InCombatLockdown() then DP.Print("not in combat.") return end
        DP.char.shoulders = nil
        for side, key in pairs(KEYS) do
            SetBinding(key)
            DP.FreeKey(key)
            for _, layer in ipairs(LAYERS) do setLayer(buttons[side], layer, nil) end
        end
        SaveBindings(GetCurrentBindingSet())
        DP.Print("L1 / R1 are the game's again (a /reload may be needed).")
        return
    end
    local all = store()
    for _, side in ipairs({ "L", "R" }) do
        for _, layer in ipairs(LAYERS) do
            local d = all[side][layer]
            print(string.format("  %s%s: %s", LAYER_NAME[layer], side == "L" and "L1" or "R1", d and d.label or "-"))
        end
    end
end)

DP.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(0.5, Sh.Sync) end)
DP.On("UPDATE_BINDINGS", function() C_Timer.After(0.2, Sh.Sync) end)
