-- Square = attack button, picked per character:
--   wand equipped        -> Shoot (wand)
--   hunter + ranged      -> Auto Shot
--   else                 -> melee Attack
-- Only while a living enemy is targeted (secure state driver, works in combat).
-- No enemy, out of combat: Square = the game's Interact with target (bobber,
-- herbs, NPCs). In combat with no enemy: the game's own button.
-- LT / RT / LT+RT + Square still press the game's layer buttons.
-- The rule is set out of combat (WoW rule); weapon swaps update after combat.
local _, ns = ...
local DP = ns.DP

local Square = {}
DP.Square = Square

local SPELL = { attack = 6603, shoot = 5019, autoshot = 75 }
local LAYER_REF = { lt = "leftBar", rt = "rightBar", both = "bottomBar" }

local header = CreateFrame("Frame", "DaylightPadSquareHeader", UIParent, "SecureHandlerStateTemplate")
local button = CreateFrame("Button", "DaylightPadSquare", UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")

-- Bind Square to our button only while an enemy is targeted.
header:SetAttribute("_onstate-sq", [[
    self:ClearBindings()
    local key = self:GetAttribute("key")
    if not key or not self:GetAttribute("enabled") then return end
    -- Daylight Fishing's Fishing Mode owns Square (cast / hook) out of a fight.
    if self:GetAttribute("fish") and SecureCmdOptionParse("[nocombat] 1") then return end
    if newstate == "atk" then
        self:SetBindingClick(true, key, "DaylightPadSquare")
    elseif newstate == "int" and not self:GetAttribute("trig") then
        self:SetBinding(true, key, "INTERACTTARGET")
    end
]])

-- Before each click: a held trigger sends it on to the game's layer button.
header:WrapScript(button, "OnClick", [[
    local s = GetGamePadState()
    local b = s and s.buttons
    local lt = b and b[self:GetAttribute("i-lt") or 0] and true or false
    local rt = b and b[self:GetAttribute("i-rt") or 0] and true or false
    if lt and rt then return "both" elseif lt then return "lt" elseif rt then return "rt" end
    return "atk"
]])

local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id)) or nil
end

-- What Square does on this character right now: "shoot", "autoshot" or "attack".
function Square.Kind()
    local id = GetInventoryItemID and GetInventoryItemID("player", 18)
    local classID, subID
    if id and C_Item and C_Item.GetItemInfoInstant then
        local _, _, _, _, _, c, s = C_Item.GetItemInfoInstant(id)
        classID, subID = c, s
    end
    if classID == 2 and subID == 19 then return "shoot" end -- wand
    local _, class = UnitClass("player")
    if class == "HUNTER" and classID == 2 and (subID == 2 or subID == 3 or subID == 18) then return "autoshot" end
    return "attack"
end

function Square.Icon()
    local id = SPELL[Square.Kind()]
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    return GetSpellTexture and GetSpellTexture(id)
end

-- True while Square is ours (enemy targeted), for the compact bar's icon.
function Square.Active()
    return DP.Setting("squareAttack") and UnitExists("target") and UnitCanAttack("player", "target")
        and not UnitIsDead("target") or false
end

local function triggerIndex(side)
    local key = side == "LT" and (GetBindingKey("GAMEPADLEFTMOD", 1) or "PADLTRIGGER")
        or (GetBindingKey("GAMEPADRIGHTMOD", 1) or "PADRTRIGGER")
    if C_GamePad and C_GamePad.ButtonBindingToIndex then
        local ok, i = pcall(C_GamePad.ButtonBindingToIndex, key)
        if ok and type(i) == "number" then return i + 1 end -- state.buttons is 1-based
    end
end

function Square.Sync()
    DP.AfterCombat("square:sync", function()
        local kind = Square.Kind()
        local name = spellName(SPELL[kind])
        if kind == "attack" or not name then
            button:SetAttribute("type-atk", "macro")
            button:SetAttribute("macrotext-atk", "/startattack")
        else
            button:SetAttribute("type-atk", "macro")
            button:SetAttribute("macrotext-atk", "/cast !" .. name)
        end
        -- Layer buttons (frames can only be set as click targets out of combat).
        local main = _G.GamepadMainActionBarFrame
        local bars = main and main.PageUnit and main.PageUnit.actionBars
        for layer, key in pairs(LAYER_REF) do
            local bar = bars and bars[key]
            local b = bar and (bar.GetActionButtonByIndex and bar:GetActionButtonByIndex(5) or bar.actionButtons and bar.actionButtons[5])
            button:SetAttribute("type-" .. layer, b and "click" or nil)
            button:SetAttribute("clickbutton-" .. layer, b)
        end
        button:SetAttribute("i-lt", triggerIndex("LT"))
        button:SetAttribute("i-rt", triggerIndex("RT"))
        header:SetAttribute("key", GetBindingKey("GAMEPADACTIONBUTTON5") or "PAD3")
        header:SetAttribute("enabled", DP.Setting("squareAttack") and true or nil)
        -- (Re)start the driver, then re-run the state so the binding follows the new settings.
        RegisterStateDriver(header, "sq", "[harm,nodead] atk; [combat] idle; int")
        header:Execute([[ self:RunAttribute("_onstate-sq", "sq", self:GetAttribute("state-sq")) ]])
    end)
end

-- Out of combat a held trigger / shoulder gives Square back to the game's layer buttons,
-- and Daylight Fishing's Fishing Mode gets Square for its cast / hook.
do
    local was, wasFish = false, false
    CreateFrame("Frame"):SetScript("OnUpdate", function()
        if InCombatLockdown() then return end
        local held = DP.Combo and DP.Combo.Held() ~= 0 or false
        local DF = _G.DaylightFishing
        local fish = type(DF) == "table" and type(DF.IsActive) == "function" and DF.IsActive() == true or false
        if held == was and fish == wasFish then return end
        was, wasFish = held, fish
        header:SetAttribute("trig", held or nil)
        header:SetAttribute("fish", fish or nil)
        header:Execute([[ self:RunAttribute("_onstate-sq", "sq", self:GetAttribute("state-sq")) ]])
    end)
end

local pending = false
local function syncLater()
    if pending then return end
    pending = true
    C_Timer.After(0.2, function() pending = false; Square.Sync() end)
end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED",
    "SPELLS_CHANGED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
    DP.On(e, syncLater)
end
-- Our own binding change fires UPDATE_BINDINGS: only follow a real move of Square's key.
DP.On("UPDATE_BINDINGS", function()
    if (GetBindingKey("GAMEPADACTIONBUTTON5") or "PAD3") ~= header:GetAttribute("key") then syncLater() end
end)

DP.Command("square", "Square as attack/wand/auto shot on/off", function()
    DP.SetSetting("squareAttack", not DP.Setting("squareAttack"))
    DP.Print("Square attack " .. (DP.Setting("squareAttack") and "on" or "off") .. " (" .. Square.Kind() .. ")")
    Square.Sync()
end)


-- (diag, temporary) what R2+L1 / R2+R3 / Square really do.
do
    local KEYS = { "PADLSHOULDER", "PADRSHOULDER", "PADLSTICK", "PADRSTICK", "PAD3" }
    local was = {}
    local function note(s)
        if not DP.char then return end
        local d = DP.char.diag or {}
        d[#d + 1] = date("%H:%M:%S ") .. s
        while #d > 40 do table.remove(d, 1) end
        DP.char.diag = d
    end
    CreateFrame("Frame"):SetScript("OnUpdate", function()
        for _, k in ipairs(KEYS) do
            local down = IsKeyDown(k) == true
            if down ~= (was[k] or false) then
                was[k] = down
                note(string.format("%s %s act=%s mix=%s combat=%s state=%s target=%s harm=%s soft=%s",
                    k, down and "down" or "up", tostring(GetBindingAction(k, true)),
                    tostring(DP.Combo and DP.Combo.Held(k)), tostring(InCombatLockdown()),
                    tostring(header:GetAttribute("state-sq")), tostring(UnitName("target")),
                    tostring(UnitCanAttack("player", "target")), tostring(UnitName("softenemy"))))
            end
        end
    end)
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("UI_ERROR_MESSAGE")
    ev:RegisterUnitEvent("UNIT_SPELLCAST_SENT", "player")
    ev:RegisterUnitEvent("UNIT_SPELLCAST_FAILED", "player")
    ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    ev:RegisterEvent("PLAYER_ENTER_COMBAT")
    ev:SetScript("OnEvent", function(_, e, a, b, c, d)
        note(string.format("  %s %s %s %s %s", e, tostring(a), tostring(b), tostring(c), tostring(d)))
    end)
end

-- (diag, temporary) which game bars show / hide while L2 / R2 are held.
do
    local last
    CreateFrame("Frame"):SetScript("OnUpdate", function()
        local main = _G.GamepadMainActionBarFrame
        local u = main and main.PageUnit
        if not u or not DP.char then return end
        local m = DP.Combo and DP.Combo.Held() or 0
        local parts = {}
        local bars = type(u.actionBars) == "table" and u.actionBars or {}
        local list = {}
        for k, bar in pairs(bars) do list[k] = bar end
        list.FRIENDLY, list.HOSTILE = u.FriendlyTargetingActionBar, u.HostileTargetingActionBar
        for k, bar in pairs(list) do
            local ok, sh, vi = pcall(function() return bar:IsShown(), bar:IsVisible() end)
            parts[#parts + 1] = tostring(k) .. "=" .. (ok and ((sh and "S" or "-") .. (vi and "V" or "-")) or "?")
        end
        table.sort(parts)
        local s = "mix=" .. m .. " " .. table.concat(parts, " ")
        if s ~= last then
            last = s
            local d = DP.char.diag3 or {}
            d[#d + 1] = s
            while #d > 20 do table.remove(d, 1) end
            DP.char.diag3 = d
        end
    end)
end
