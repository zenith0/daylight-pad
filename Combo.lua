-- Combo keys: L1, R1, L3, R3, Create, Options, touchpad press, paddles.
-- Each one does its own spell / item / macro for every mix of held
-- L1 / R1 / L2 / R2. Secure: works in combat.
-- L1 / R1 used as a hold button for another combo cast on release instead
-- (and not at all when another button was pressed while held).
local _, ns = ...
local DP = ns.DP

local Combo = {}
DP.Combo = Combo

Combo.KEYS = { "PADLSHOULDER", "PADRSHOULDER", "PADLSTICK", "PADRSTICK", "PADSOCIAL", "PADFORWARD",
    "PADBACK", "PADPADDLE1", "PADPADDLE2" }
Combo.LABEL = { PADLSHOULDER = "L1", PADRSHOULDER = "R1", PADLSTICK = "L3", PADRSTICK = "R3",
    PADSOCIAL = "Create", PADFORWARD = "Options", PADBACK = "Touchpad", PADPADDLE1 = "Paddle 1", PADPADDLE2 = "Paddle 2" }
local IS = {}
for _, k in ipairs(Combo.KEYS) do IS[k] = true end
function Combo.Is(key) return IS[key] == true end

-- Modifier mix as a number: L1 = 1, R1 = 2, L2 = 4, R2 = 8.
local OWN = { PADLSHOULDER = 1, PADRSHOULDER = 2 }
local function has(m, b) return math.floor(m / b) % 2 == 1 end
Combo.Has = has

function Combo.ModName(m)
    local t = {}
    if has(m, 4) then t[#t + 1] = "L2" end
    if has(m, 8) then t[#t + 1] = "R2" end
    if has(m, 1) then t[#t + 1] = "L1" end
    if has(m, 2) then t[#t + 1] = "R1" end
    return table.concat(t, "+")
end

function Combo.TriggerKeys()
    return GetBindingKey("GAMEPADLEFTMOD", 1) or "PADLTRIGGER", GetBindingKey("GAMEPADRIGHTMOD", 1) or "PADRTRIGGER"
end

-- What's held right now (not secure; for the bind window).
function Combo.Held(exceptKey)
    local lt, rt = Combo.TriggerKeys()
    local m = 0
    if exceptKey ~= "PADLSHOULDER" and IsKeyDown("PADLSHOULDER") == true then m = m + 1 end
    if exceptKey ~= "PADRSHOULDER" and IsKeyDown("PADRSHOULDER") == true then m = m + 2 end
    if IsKeyDown(lt) == true then m = m + 4 end
    if IsKeyDown(rt) == true then m = m + 8 end
    return m
end

local function index(key)
    if C_GamePad and C_GamePad.ButtonBindingToIndex then
        local ok, i = pcall(C_GamePad.ButtonBindingToIndex, key)
        if ok and type(i) == "number" then return i + 1 end
    end
end

---------------------------------------------------------------------------
-- Secure buttons. The pre-click reads the pad and picks "m<mix>", so the
-- attributes "type-m5", "spell-m5"... say what L1+L2+<key> does.
---------------------------------------------------------------------------
local header = CreateFrame("Frame", "DPComboHeader", UIParent, "SecureHandlerBaseTemplate")
local PRE = [[
    local own = self:GetAttribute("own") or 0
    local keyDown = self:GetAttribute("useOnKeyDown") ~= false
    if own > 0 and down then
        self:SetAttribute("used", nil)
        if not keyDown then return false end
    end
    if down ~= keyDown then return false end
    if own > 0 and self:GetAttribute("used") then
        self:SetAttribute("used", nil)
        return false
    end
    local s = GetGamePadState()
    local b = s and s.buttons
    local m = 0
    if b then
        if own ~= 1 and b[self:GetAttribute("i-l1") or 0] then
            m = m + 1
            local f = self:GetFrameRef("L1")
            if f then f:SetAttribute("used", true) end
        end
        if own ~= 2 and b[self:GetAttribute("i-r1") or 0] then
            m = m + 2
            local f = self:GetFrameRef("R1")
            if f then f:SetAttribute("used", true) end
        end
        if b[self:GetAttribute("i-l2") or 0] then m = m + 4 end
        if b[self:GetAttribute("i-r2") or 0] then m = m + 8 end
    end
    self:SetAttribute("last", m)
    return "m" .. m
]]

local buttons = {}
for _, key in ipairs(Combo.KEYS) do
    local b = CreateFrame("Button", "DPKey_" .. key, UIParent, "SecureActionButtonTemplate")
    -- Both presses; the pre-click acts on the one useOnKeyDown says.
    b:RegisterForClicks("AnyDown", "AnyUp")
    b:SetAttribute("own", OWN[key] or 0)
    b:SetAttribute("useOnKeyDown", true)
    header:WrapScript(b, "OnClick", PRE)
    buttons[key] = b
end
for _, b in pairs(buttons) do
    SecureHandlerSetFrameRef(b, "L1", buttons.PADLSHOULDER)
    SecureHandlerSetFrameRef(b, "R1", buttons.PADRSHOULDER)
end

local function store()
    DP.char.combo = DP.char.combo or {}
    return DP.char.combo
end

-- Old saves: Shoulders (n / lt / rt / both) and direct keys go into combo.
local OLD_LAYER = { n = 0, lt = 4, rt = 8, both = 12 }
local function migrate()
    local c = store()
    local sh = DP.char.shoulders
    if sh then
        for side, key in pairs({ L = "PADLSHOULDER", R = "PADRSHOULDER" }) do
            for layer, m in pairs(OLD_LAYER) do
                local d = sh[side] and sh[side][layer]
                if d then c[key] = c[key] or {}; c[key][m] = d end
            end
        end
        DP.char.shoulders = nil
    end
    if DP.char.keys then
        for key, d in pairs(DP.char.keys) do
            if IS[key] then c[key] = c[key] or {}; c[key][0] = d end
        end
        DP.char.keys = nil
    end
end

local function setState(b, m, d)
    local s = "-m" .. m
    for _, k in ipairs({ "type", "spell", "item", "macrotext" }) do b:SetAttribute(k .. s, nil) end
    if not d then return end
    if d.spell then
        b:SetAttribute("type" .. s, "spell"); b:SetAttribute("spell" .. s, d.spell)
    elseif d.item then
        b:SetAttribute("type" .. s, "item"); b:SetAttribute("item" .. s, d.item)
    elseif d.macrotext then
        b:SetAttribute("type" .. s, "macro"); b:SetAttribute("macrotext" .. s, d.macrotext)
    end
end

-- Is this shoulder used as a hold button by any other combo?
local function heldByOthers(c, bit)
    for _, states in pairs(c) do
        for m in pairs(states) do
            if has(m, bit) then return true end
        end
    end
    return false
end

local tried = {}

-- What a key did before DaylightPad: kept for "alone" when nothing of ours is there.
-- Options' controller default is the game menu (it was taken before this was saved).
local ORIG_DEFAULT = { PADFORWARD = "TOGGLEGAMEMENU" }
local function origCommand(key)
    local o = DP.char.orig and DP.char.orig[key] or ORIG_DEFAULT[key]
    if o and o ~= "" and not o:find("^CLICK ") then return o end
end
local function rememberOrig(key)
    local now = GetBindingAction(key)
    if now and now ~= "" and not now:find("^CLICK DPKey_") then
        DP.char.orig = DP.char.orig or {}
        if DP.char.orig[key] == nil then DP.char.orig[key] = now end
    end
end

-- L2 / R2 as the game's emulated Shift / Ctrl / Alt, so "CTRL-PADFORWARD" style
-- bindings see them. The cross-bar keeps working (it listens to the triggers too).
local EMU = { { "ALT", "GamePadEmulateAlt" }, { "CTRL", "GamePadEmulateCtrl" }, { "SHIFT", "GamePadEmulateShift" } }
local function modOf(trigger, claim)
    for _, e in ipairs(EMU) do
        if GetCVar(e[2]) == trigger then return e[1] end
    end
    if not claim then return nil end
    for _, pref in ipairs({ "SHIFT", "CTRL", "ALT" }) do
        for _, e in ipairs(EMU) do
            local v = GetCVar(e[2])
            if e[1] == pref and (v == nil or v == "" or v == "none") then
                SetCVar(e[2], trigger)
                DP.Print(trigger .. " now also counts as " .. pref .. " for key bindings (needed for mixes next to a game command).")
                return pref
            end
        end
    end
end
-- "CTRL-SHIFT-" style prefix for an L2 / R2 mix (nil if the game can't tell it).
local function prefixFor(m)
    local lt, rt = Combo.TriggerKeys()
    local mods = {}
    if has(m, 4) then local x = modOf(lt, true); if not x then return nil end; mods[x] = true end
    if has(m, 8) then local x = modOf(rt, true); if not x then return nil end; mods[x] = true end
    local p = ""
    for _, n in ipairs({ "ALT", "CTRL", "SHIFT" }) do if mods[n] then p = p .. n .. "-" end end
    return p
end

function Combo.Sync()
    DP.AfterCombat("combo:sync", function()
        if not DP.char then return end
        migrate()
        local c = store()
        local lt, rt = Combo.TriggerKeys()
        for key, b in pairs(buttons) do
            b:SetAttribute("i-l1", index("PADLSHOULDER"))
            b:SetAttribute("i-r1", index("PADRSHOULDER"))
            b:SetAttribute("i-l2", index(lt))
            b:SetAttribute("i-r2", index(rt))
            local own = OWN[key]
            b:SetAttribute("useOnKeyDown", not (own and heldByOthers(c, own)))
            local states = c[key] or {}
            local any = false
            local cmd = states[0] and states[0].command
            if not cmd and not states[0] and next(states) then cmd = origCommand(key) end
            if cmd then
                -- A game command alone (game menu, autorun): the key itself is bound to it.
                -- L2 / R2 mixes go on modifier bindings (CTRL-PADFORWARD...) to our button.
                local changed = false
                if GetBindingAction(key) ~= cmd then SetBinding(key, cmd); changed = true end
                for m = 1, 15 do
                    setState(b, m, states[m])
                    if states[m] and not has(m, 1) and not has(m, 2) then
                        local p = prefixFor(m)
                        local want = "CLICK DPKey_" .. key .. ":LeftButton"
                        if p and GetBindingAction(p .. key) ~= want then SetBinding(p .. key, want); changed = true end
                    end
                end
                setState(b, 0, nil)
                if changed then SaveBindings(GetCurrentBindingSet()) end
                DP.FreeKey(key)
            end
            for m = 0, cmd and -1 or 15 do
                setState(b, m, states[m])
                if states[m] then any = true end
            end
            local want = "CLICK DPKey_" .. key .. ":LeftButton"
            if any then
                rememberOrig(key)
                if GetBindingAction(key) ~= want and tried[key] ~= want then
                    tried[key] = want
                    SetBinding(key, want)
                    SaveBindings(GetCurrentBindingSet())
                end
                DP.OverKey(key, "DPKey_" .. key)
            end
        end
    end)
end

-- Put an entry (with .direct and .label) on key + mix m.
function Combo.Assign(key, m, it)
    if InCombatLockdown() then DP.Print("not in combat.") return end
    if OWN[key] and has(m, OWN[key]) then return end
    local c = store()
    tried[key] = nil
    if it.command then
        -- The game runs commands only from a plain key binding: the key alone, nothing mixed.
        if m ~= 0 then
            DP.Print(it.label .. " works only on a button pressed alone (the game allows it only as a plain key binding).")
            return
        end
        rememberOrig(key)
        c[key] = c[key] or {}
        local lost = false
        for mm in pairs(c[key]) do
            if has(mm, 1) or has(mm, 2) then c[key][mm] = nil; lost = true end
        end
        c[key][0] = { label = it.label, icon = it.icon, command = it.command }
        tried[key] = nil
        Combo.Sync()
        DP.Print(it.label .. " is on " .. Combo.LABEL[key] .. "." .. (lost and " Its L1 / R1 mixes are gone (they can't sit next to a game command)." or ""))
        return
    end
    c[key] = c[key] or {}
    local cmdAlone = (c[key][0] and c[key][0].command) or (not c[key][0] and next(c[key]) and origCommand(key))
    if m == 0 then
        if c[key][0] and c[key][0].command then c[key][0] = nil end
    elseif cmdAlone and (has(m, 1) or has(m, 2)) then
        DP.Print(Combo.LABEL[key] .. " alone is a game command: only L2 / R2 mixes work next to it.")
        return
    end
    c[key][m] = { label = it.label, icon = it.icon, spell = it.direct.spell, item = it.direct.item, macrotext = it.direct.macrotext }
    Combo.Sync()
    local mod = Combo.ModName(m)
    DP.Print(it.label .. " is on " .. (mod ~= "" and (mod .. "+") or "") .. Combo.LABEL[key] .. ".")
end

function Combo.Get(key, m)
    local c = DP.char and DP.char.combo
    return c and c[key] and c[key][m]
end

function Combo.All()
    return DP.char and DP.char.combo or {}
end

DP.Command("combo", "list combo keys, 'last' for the last mix read, or 'clear' to give them back", function(rest)
    if not DP.char then return end
    if rest == "clear" then
        if InCombatLockdown() then DP.Print("not in combat.") return end
        for key, b in pairs(buttons) do
            if DP.char.combo and DP.char.combo[key] then SetBinding(key) end
            DP.FreeKey(key)
            for m = 0, 15 do setState(b, m, nil) end
        end
        DP.char.combo = nil
        SaveBindings(GetCurrentBindingSet())
        DP.Print("combo keys are the game's again (a /reload may be needed).")
        return
    end
    if rest == "last" then
        for key, b in pairs(buttons) do
            local m = b:GetAttribute("last")
            if m then DP.Print(Combo.LABEL[key] .. ": last mix " .. Combo.ModName(m) .. " (" .. m .. ")") end
        end
        return
    end
    for key, states in pairs(Combo.All()) do
        for m, d in pairs(states) do
            local mod = Combo.ModName(m)
            print(string.format("  %s%s: %s", mod ~= "" and (mod .. "+") or "", Combo.LABEL[key] or key, d.label or "?"))
        end
    end
end)

-- Once at login. Not on UPDATE_BINDINGS: SetBinding fires it (loop).
DP.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(0.5, Combo.Sync) end)

-- /dpad mods: the trigger-as-modifier setup, then 6 s of watching what the game sees held.
DP.Command("mods", "check L2/R2 as Shift/Ctrl (hold triggers for 6 s after)", function()
    DP.char.diag = {}
    local function say(x) DP.Print(x); table.insert(DP.char.diag, x) end
    for _, e in ipairs(EMU) do say(e[2] .. " = " .. tostring(GetCVar(e[2]))) end
    for _, k in ipairs({ "PADFORWARD", "SHIFT-PADFORWARD", "CTRL-PADFORWARD", "ALT-PADFORWARD" }) do
        say(k .. " -> " .. tostring(GetBindingAction(k)))
    end
    say("now hold L2, then R2 ...")
    local f, t, last = CreateFrame("Frame"), 0, nil
    f:SetScript("OnUpdate", function(self, e)
        t = t + e
        local now = string.format("shift=%s ctrl=%s alt=%s", tostring(IsShiftKeyDown()), tostring(IsControlKeyDown()), tostring(IsAltKeyDown()))
        if now ~= last then last = now; say(now) end
        if t > 10 then self:SetScript("OnUpdate", nil) say("done.") end
    end)
end)
