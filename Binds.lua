-- Bind list: put windows and mounts on controller buttons, all by controller.
-- /dpad binds (or its key binding) opens a list. D-pad moves, Cross picks
-- (Daylight's own bind prompt follows: hold L2/R2 for the layer, press the
-- button), Circle goes back / closes. Each entry becomes a small macro
-- ("DP:<key>", account-wide) that Daylight puts on the controller bar.
local _, ns = ...
local DP = ns.DP

local Binds = {}
DP.Binds = Binds

---------------------------------------------------------------------------
-- Windows: each macro is a plain "/click <game button>", as a player would
-- write it. That runs as the game's own click, not as DaylightPad code:
-- opening game windows from addon code tainted the controller UI
-- (SetPreferredGamepadInteractTarget got blocked). First button that exists wins.
---------------------------------------------------------------------------
local WINDOWS = {
    { key = "character", label = "Character", icon = "INV_Chest_Cloth_17", buttons = { "CharacterMicroButton" } },
    { key = "spellbook", label = "Spellbook", icon = "INV_Misc_Book_09", buttons = { "SpellbookMicroButton", "PlayerSpellsMicroButton" } },
    { key = "talents", label = "Talents", icon = "Ability_Marksmanship", buttons = { "TalentMicroButton" } },
    { key = "bags", label = "Bags", icon = "INV_Misc_Bag_08", buttons = { "MainMenuBarBackpackButton" } },
    { key = "map", label = "World map", icon = "INV_Misc_Map_01", buttons = { "WorldMapMicroButton", "MiniMapWorldMapButton" } },
    { key = "quests", label = "Quest log", icon = "INV_Misc_Note_01", buttons = { "QuestLogMicroButton" } },
    { key = "social", label = "Friends", icon = "INV_Letter_15", buttons = { "SocialsMicroButton", "FriendsMicroButton" } },
    { key = "guild", label = "Guild", icon = "INV_Shirt_GuildTabard_01", buttons = { "GuildMicroButton" } },
    { key = "lfg", label = "Group finder", icon = "INV_Misc_GroupNeedMore", buttons = { "LFGMicroButton", "LFDMicroButton" } },
    { key = "pvp", label = "PvP", icon = "Achievement_BG_winWSG", buttons = { "PVPMicroButton" } },
    { key = "professions", label = "Professions", icon = "Trade_BlackSmithing", buttons = { "ProfessionMicroButton" } },
    { key = "collections", label = "Collections", icon = "Ability_Mount_RidingHorse", buttons = { "CollectionsMicroButton" } },
    { key = "achievements", label = "Achievements", icon = "Achievement_General", buttons = { "AchievementMicroButton" } },
    { key = "journal", label = "Dungeon journal", icon = "INV_Misc_Book_17", buttons = { "EJMicroButton" } },
    { key = "calendar", label = "Calendar", icon = "INV_Misc_PocketWatch_01", buttons = { "GameTimeFrame" } },
    { key = "menu", label = "Game menu", icon = "INV_Misc_Gear_01", buttons = { "MainMenuMicroButton" } },
    { key = "bindlist", label = "This bind list", icon = "INV_Misc_Note_05", buttons = { "DPOpen_bindlist" } },
}

local function buttonOf(w)
    for _, name in ipairs(w.buttons) do
        if _G[name] then return name end
    end
end

-- Our own hidden buttons (only our own code behind them, nothing of the game's).
local function opener(key, fn)
    local b = CreateFrame("Button", "DPOpen_" .. key, UIParent)
    b:RegisterForClicks("AnyUp", "AnyDown")
    local last = 0
    b:SetScript("OnClick", function()
        local now = GetTime()
        if now - last < 0.2 then return end -- one press, one action
        last = now
        fn()
    end)
end
opener("bindlist", function() Binds.Toggle() end)
opener("mount", function()
    if C_MountJournal and C_MountJournal.SummonByID then C_MountJournal.SummonByID(0) end
end)

local function windowBody(w)
    local name = buttonOf(w)
    return name and ("/click " .. name) or nil
end

-- Old macros (/run, or our openers for game windows) get the new body.
local function migrate()
    if InCombatLockdown() then return end
    for _, w in ipairs(WINDOWS) do
        local idx = GetMacroIndexByName("DP:" .. w.key)
        local body = windowBody(w)
        if idx and idx > 0 and body then
            local name, icon, old = GetMacroInfo(idx)
            if old ~= body then EditMacro(idx, name, icon, body) end
        end
    end
    local idx = GetMacroIndexByName("DP:mount")
    if idx and idx > 0 then
        local name, icon, old = GetMacroInfo(idx)
        if old ~= "/click DPOpen_mount" then EditMacro(idx, name, icon, "/click DPOpen_mount") end
    end
end
DP.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(1, migrate) end)

---------------------------------------------------------------------------
-- Mounts (learned, from the mount journal).
---------------------------------------------------------------------------
local function mounts()
    local list = {}
    local J = C_MountJournal
    if type(J) ~= "table" or not J.GetMountIDs then return list end
    for _, id in ipairs(J.GetMountIDs() or {}) do
        local name, spellID, icon, _, _, _, favorite, _, _, hide, collected = J.GetMountInfoByID(id)
        if collected and not hide and name then
            list[#list + 1] = { name = name, spellID = spellID, icon = icon, favorite = favorite, id = id }
        end
    end
    table.sort(list, function(a, b)
        if a.favorite ~= b.favorite then return a.favorite end
        return a.name < b.name
    end)
    return list
end

---------------------------------------------------------------------------
-- Macro + Daylight's bind prompt.
---------------------------------------------------------------------------
local function ensureMacro(name, icon, body)
    local idx = GetMacroIndexByName(name)
    if idx and idx > 0 then
        EditMacro(idx, name, icon, body)
        return idx
    end
    local ok, newIdx = pcall(CreateMacro, name, icon, body, false)
    if ok and newIdx and newIdx > 0 then return newIdx end
    DP.Print("no free macro slot (account macros full). Delete one and try again.")
end

local function bind(name, icon, label, body)
    if InCombatLockdown() then DP.Print("not in combat.") return end
    local pad = _G.DaylightUI and _G.DaylightUI.Pad
    if not (pad and type(pad.BindAction) == "function") then
        DP.Print("Daylight's bind prompt is missing (needs the Gamepad profile).")
        return
    end
    local idx = ensureMacro(name, icon, body)
    if not idx then return end
    local tex = type(icon) == "string" and ("Interface\\Icons\\" .. icon) or icon
    local ok = pad.BindAction({ icon = tex, name = label, pickup = function() PickupMacro(idx) end })
    if not ok then DP.Print("bind prompt not available right now (controller mode on? Gamepad profile?).") end
end

-- Items: Daylight's own bag menu (Triangle) is broken here, so items bind from this list.
local function bindItem(itemID, icon, link)
    if InCombatLockdown() then DP.Print("not in combat.") return end
    local pad = _G.DaylightUI and _G.DaylightUI.Pad
    if not (pad and type(pad.BindAction) == "function") then
        DP.Print("Daylight's bind prompt is missing (needs the Gamepad profile).")
        return
    end
    local ok = pad.BindAction({ icon = icon, name = link, pickup = function() C_Item.PickupItem(itemID) end })
    if not ok then DP.Print("bind prompt not available right now (controller mode on? Gamepad profile?).") end
end

local function bagItems()
    local out, seen = {}, {}
    local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
    for bag = 0, last do
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = type(info) == "table" and info.itemID
            if id and not seen[id] then
                local usable = (C_Item.GetItemSpell and C_Item.GetItemSpell(id))
                    or (C_Item.IsUsableItem and C_Item.IsUsableItem(id))
                if usable then
                    seen[id] = true
                    local name = (C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or info.itemName or info.hyperlink or "?"
                    local count = C_Item.GetItemCount and C_Item.GetItemCount(id) or info.stackCount or 1
                    out[#out + 1] = {
                        label = count > 1 and (name .. " (" .. count .. ")") or name,
                        sortName = name, icon = info.iconFileID,
                        run = function() bindItem(id, info.iconFileID, info.hyperlink or name) end,
                        direct = { item = "item:" .. id },
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.sortName < b.sortName end)
    if #out == 0 then out[1] = { label = "(no usable items in your bags)", run = function() end } end
    return out
end

-- Spells from the spellbook (top rank only; no passives, no flyouts, none not yet learned).
local function spellItems()
    local out = {}
    local SB = C_SpellBook
    if type(SB) ~= "table" or not SB.GetNumSpellBookSkillLines then
        out[1] = { label = "(spellbook not readable)", run = function() end }
        return out
    end
    local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0
    for i = 1, SB.GetNumSpellBookSkillLines() or 0 do
        local line = SB.GetSpellBookSkillLineInfo(i)
        if type(line) == "table" and not line.shouldHide then
            local first = (line.itemIndexOffset or 0) + 1
            for slot = first, first + (line.numSpellBookItems or 0) - 1 do
                local info = SB.GetSpellBookItemInfo(slot, bank)
                local low = SB.IsSpellBookItemLowRank and SB.IsSpellBookItemLowRank(slot, bank)
                if type(info) == "table" and info.spellID and not info.isPassive and not low
                    and info.itemType ~= 2 and info.itemType ~= 4 then
                    local label = info.name or "?"
                    if info.subName and info.subName ~= "" then label = label .. " (" .. info.subName .. ")" end
                    out[#out + 1] = {
                        label = label, icon = info.iconID, place = true,
                        spellID = info.spellID, name = info.name,
                        pickup = function() SB.PickupSpellBookItem(slot, bank) end,
                        direct = { spell = info.spellID },
                    }
                end
            end
        end
    end
    if #out == 0 then out[1] = { label = "(no spells found)", run = function() end } end
    return out
end

---------------------------------------------------------------------------
-- Where things sit: game bar slot per layer/button, and spells grouped by binding.
---------------------------------------------------------------------------
local LAYERS = { "n", "lt", "rt", "both" }
local LAYER_BAR = { n = "topBar", lt = "leftBar", rt = "rightBar", both = "bottomBar" }
local LAYER_PREFIX = { n = "", lt = "L2+", rt = "R2+", both = "L2+R2+" }
local BAR_GROUP = { n = "Normal", lt = "L2", rt = "R2", both = "L2+R2" }
-- game bar button order: D-pad left, up, right, down, then Square, Triangle, Circle, Cross
local BTN_NAME = { "Left", "Up", "Right", "Down", "Square", "Triangle", "Circle", "Cross" }
local PLACE_KEYS = { PADDLEFT = 1, PADDUP = 2, PADDRIGHT = 3, PADDDOWN = 4, PAD3 = 5, PAD4 = 6, PAD2 = 7, PAD1 = 8 }
local GROUPS = { "Normal", "L2", "R2", "L2+R2",
    "L1", "L2+L1", "R2+L1", "L2+R2+L1", "R1", "L2+R1", "R2+R1", "L2+R2+R1", "Other buttons" }
local KEY_LABEL = { PADRSTICK = "R3", PADLSTICK = "L3", PADBACK = "Touchpad", PADFORWARD = "Options",
    PADSOCIAL = "Create", PADPADDLE1 = "Paddle 1", PADPADDLE2 = "Paddle 2" }

local function barSlot(layer, i)
    local main = _G.GamepadMainActionBarFrame
    local bars = main and main.PageUnit and main.PageUnit.actionBars
    local bar = bars and bars[LAYER_BAR[layer]]
    if not bar then return nil end
    local b = bar.GetActionButtonByIndex and bar:GetActionButtonByIndex(i) or (bar.actionButtons and bar.actionButtons[i])
    local slot = b and (b.action or (b.GetAttribute and b:GetAttribute("action")))
    if type(slot) == "number" and slot > 0 then return slot end
end

local function plain(v) return not (issecretvalue and issecretvalue(v)) end
local function spellKey(id)
    local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    return (type(n) == "string" and plain(n)) and n or id
end

-- spell name -> list of { group, button }
local function whereBound()
    local out = {}
    local function add(id, group, btn)
        if not (id and plain(id)) then return end
        local k = spellKey(id)
        out[k] = out[k] or {}
        table.insert(out[k], { group = group, btn = btn })
    end
    for _, layer in ipairs(LAYERS) do
        for i = 1, 8 do
            local slot = barSlot(layer, i)
            if slot then
                local kind, id = GetActionInfo(slot)
                if plain(kind) and kind == "spell" then add(id, BAR_GROUP[layer], { i = i, name = BTN_NAME[i] }) end
            end
        end
    end
    local sh = DP.char and DP.char.shoulders
    for _, side in ipairs({ "L", "R" }) do
        for _, layer in ipairs(LAYERS) do
            local d = sh and sh[side] and sh[side][layer]
            if d and d.spell then add(d.spell, LAYER_PREFIX[layer] .. side .. "1") end
        end
    end
    for key, d in pairs(DP.char and DP.char.keys or {}) do
        if d.spell then add(d.spell, "Other buttons", { i = 0, name = KEY_LABEL[key] or key }) end
    end
    return out
end

-- Spells clustered by binding; a spell on several buttons shows in each group. Unbound at the end.
local function groupedSpells()
    local spells = spellItems()
    if not spells[1] or not spells[1].place then return spells end
    local where = whereBound()
    local groups, unbound = {}, {}
    for _, sp in ipairs(spells) do
        local list = where[spellKey(sp.spellID)] or (sp.name and where[sp.name])
        if list then
            for _, w in ipairs(list) do
                groups[w.group] = groups[w.group] or {}
                local row = setmetatable({ label = w.btn and (sp.label .. "  -  " .. w.btn.name) or sp.label,
                    order = w.btn and w.btn.i or 0 }, { __index = sp })
                table.insert(groups[w.group], row)
            end
        else
            unbound[#unbound + 1] = sp
        end
    end
    local out = {}
    for _, g in ipairs(GROUPS) do
        local rows = groups[g]
        if rows then
            table.sort(rows, function(a, b) return a.order < b.order end)
            out[#out + 1] = { label = g, header = true }
            for _, r in ipairs(rows) do out[#out + 1] = r end
        end
    end
    if #unbound > 0 then
        out[#out + 1] = { label = "Not bound", header = true }
        for _, r in ipairs(unbound) do out[#out + 1] = r end
    end
    return out
end

---------------------------------------------------------------------------
-- Any other button (R3, L3, touchpad, paddles...): a secure button of ours
-- does the entry; the controller key is bound to it. Bar buttons (D-pad,
-- face buttons, L2/R2) stay the game's: those go through Cross.
---------------------------------------------------------------------------
local BAR_KEYS = { PAD1 = true, PAD2 = true, PAD3 = true, PAD4 = true, PADDUP = true, PADDDOWN = true,
                   PADDLEFT = true, PADDRIGHT = true, PADLTRIGGER = true, PADRTRIGGER = true }

local function keyButtonFor(key)
    local name = "DPKey_" .. key
    local b = _G[name]
    if not b then
        b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
        b:RegisterForClicks("AnyDown", "AnyUp")
    end
    return b, name
end

local function setDirect(key, d)
    local b, name = keyButtonFor(key)
    b:SetAttribute("spell", nil)
    if d.spell then
        b:SetAttribute("type", "spell")
        b:SetAttribute("spell", d.spell)
        b:SetAttribute("item", nil)
        b:SetAttribute("macrotext", nil)
    elseif d.item then
        b:SetAttribute("type", "item")
        b:SetAttribute("item", d.item)
        b:SetAttribute("macrotext", nil)
    else
        b:SetAttribute("type", "macro")
        b:SetAttribute("macrotext", d.macrotext)
        b:SetAttribute("item", nil)
    end
    return name
end

local function bindDirect(key, it)
    if InCombatLockdown() then DP.Print("not in combat.") return end
    local name = setDirect(key, it.direct)
    SetBinding(key, "CLICK " .. name .. ":LeftButton")
    SaveBindings(GetCurrentBindingSet())
    DP.OverKey(key, name)
    DP.char.keys = DP.char.keys or {}
    DP.char.keys[key] = { label = it.label, spell = it.direct.spell, item = it.direct.item, macrotext = it.direct.macrotext }
    DP.Print(it.label .. " is on " .. (GetBindingText(key) or key) .. ".")
end

-- Bindings are kept by the game; our buttons are made again each session.
DP.On("PLAYER_ENTERING_WORLD", function()
    DP.AfterCombat("binds:keys", function()
        for key, d in pairs(DP.char and DP.char.keys or {}) do
            DP.OverKey(key, setDirect(key, d))
        end
    end)
end)

-- Waits for the next controller button.
local capture = CreateFrame("Frame", nil, UIParent)
capture:Hide()
capture:SetScript("OnGamePadButtonDown", function(self, key)
    local it = self.item
    -- Triggers are held to pick a layer for L1 / R1: keep waiting.
    if key == "PADLTRIGGER" or key == "PADRTRIGGER" then return end
    self:Hide()
    self:EnableGamePadButton(false)
    if (key == "PADLSHOULDER" or key == "PADRSHOULDER") and it and DP.Shoulders then
        local lt = IsKeyDown(GetBindingKey("GAMEPADLEFTMOD", 1) or "PADLTRIGGER") == true
        local rt = IsKeyDown(GetBindingKey("GAMEPADRIGHTMOD", 1) or "PADRTRIGGER") == true
        local layer = (lt and rt) and "both" or lt and "lt" or rt and "rt" or "n"
        DP.Shoulders.Assign(key == "PADLSHOULDER" and "L" or "R", layer, it)
        Binds.Hide()
        return
    end
    if key == "PAD2" or not it then
        if Binds.Recapture then Binds.Recapture("cancelled") end
        return
    end
    if BAR_KEYS[key] then
        DP.Print("that's a bar button: use Cross for those.")
        if Binds.Recapture then Binds.Recapture() end
        return
    end
    bindDirect(key, it)
    Binds.Hide()
end)

function Binds.StartCapture(it)
    if not (it and it.direct) or InCombatLockdown() then return end
    capture.item = it
    capture:Show()
    capture:EnableGamePadButton(true)
end

---------------------------------------------------------------------------
-- The list window (controller first, mouse works too).
---------------------------------------------------------------------------
local ROWS, ROW_H, WIDTH = 12, 26, 340
local HINT = "Cross: bind   Triangle: other buttons (L1/R1, R3...)   Circle: back"
local PLACE_HINT = "Hold L2 / R2 (or none) and press a D-pad, face, L1 or R1 button.   Options: cancel"
local placing -- spell waiting for a button combo
local win, rows, items, sel, offset, page
local keys -- override-binding owner

local function topItems()
    local out = {}
    for _, w in ipairs(WINDOWS) do
        local body = windowBody(w)
        if body then
            out[#out + 1] = { label = w.label, icon = "Interface\\Icons\\" .. w.icon, run = function()
                bind("DP:" .. w.key, w.icon, w.label, body)
            end, direct = { macrotext = body } }
        end
    end
    out[#out + 1] = { label = "Spells...", icon = "Interface\\Icons\\INV_Misc_Book_11", sub = true, run = function()
        Binds.Show("spells")
    end }
    out[#out + 1] = { label = "Items in bags...", icon = "Interface\\Icons\\INV_Misc_Bag_10", sub = true, run = function()
        Binds.Show("items")
    end }
    if C_MountJournal and C_MountJournal.SummonByID then
        out[#out + 1] = { label = "Mount: random favorite", icon = "Interface\\Icons\\Ability_Mount_RidingHorse", run = function()
            bind("DP:mount", "Ability_Mount_RidingHorse", "Random favorite mount", "/click DPOpen_mount")
        end, direct = { macrotext = "/click DPOpen_mount" } }
        out[#out + 1] = { label = "Mounts...", icon = "Interface\\Icons\\Ability_Mount_WhiteTiger", sub = true, run = function()
            Binds.Show("mounts")
        end }
    end
    return out
end

local function mountItems()
    local out = {}
    for _, m in ipairs(mounts()) do
        local spell = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(m.spellID) or m.name
        out[#out + 1] = { label = (m.favorite and "* " or "") .. m.name, icon = m.icon, run = function()
            bind("DP:m" .. m.id, m.icon, m.name, "/cast " .. spell)
        end, direct = { macrotext = "/cast " .. spell } }
    end
    if #out == 0 then out[1] = { label = "(no learned mounts found)", run = function() end } end
    return out
end

-- Other buttons to put an entry on (Triangle). L1 / R1 with trigger layers go to Shoulders.lua.
local OTHER_KEYS = {
    { label = "R3 (right stick press)", key = "PADRSTICK" },
    { label = "L3 (left stick press)", key = "PADLSTICK" },
    { label = "Touchpad press", key = "PADBACK" },
    { label = "Options button", key = "PADFORWARD" },
    { label = "Create button", key = "PADSOCIAL" },
    { label = "Back paddle 1", key = "PADPADDLE1" },
    { label = "Back paddle 2", key = "PADPADDLE2" },
}
local SHOULDER_SLOTS = {}
for _, side in ipairs({ "L", "R" }) do
    for _, l in ipairs({ { "n", "" }, { "lt", "L2+" }, { "rt", "R2+" }, { "both", "L2+R2+" } }) do
        SHOULDER_SLOTS[#SHOULDER_SLOTS + 1] = { label = l[2] .. side .. "1", side = side, layer = l[1] }
    end
end

local pending -- the entry waiting for a button
local function keyItems()
    local out = {}
    for _, s in ipairs(SHOULDER_SLOTS) do
        out[#out + 1] = { label = s.label, run = function()
            if DP.Shoulders then DP.Shoulders.Assign(s.side, s.layer, pending) end
        end }
    end
    for _, k in ipairs(OTHER_KEYS) do
        out[#out + 1] = { label = k.label, run = function() bindDirect(k.key, pending) end }
    end
    return out
end

local function paint()
    for i = 1, ROWS do
        local r, it = rows[i], items[offset + i]
        if it then
            r.text:SetText(it.header and ("|cffffd100" .. it.label .. "|r") or it.label)
            r.text:SetPoint("LEFT", r.icon, "RIGHT", it.header and (-(ROW_H - 6)) or 8, 0)
            r.icon:SetTexture(it.icon)
            r.icon:SetShown(it.icon ~= nil and not it.header)
            r.lit:SetShown(offset + i == sel and not it.header)
            r:Show()
        else
            r:Hide()
        end
    end
    win.title:SetText(placing and ("Press the button for: " .. placing.label) or page == "keys" and ("Button for: " .. (pending and pending.label or "?"))
        or page == "mounts" and "Bind a mount" or page == "items" and "Bind an item"
        or page == "spells" and "Bind a spell" or "Bind to controller")
end

local function move(d)
    if #items == 0 then return end
    sel = (sel - 1 + d) % #items + 1
    local step = d > 0 and 1 or -1
    for _ = 1, #items do
        if not items[sel].header then break end
        sel = (sel - 1 + step) % #items + 1
    end
    if sel <= offset then offset = sel - 1 end
    if sel > offset + ROWS then offset = sel - ROWS end
    paint()
end

local function pick(i)
    local it = items[i or sel]
    if not it or it.header then return end
    if it.place then Binds.StartPlace(it) return end
    if it.sub then it.run() return end
    Binds.Hide()
    it.run()
end

local function back()
    if page == "keys" then Binds.Show(Binds.lastPage or "top")
    elseif page == "mounts" or page == "items" or page == "spells" then Binds.Show("top")
    else Binds.Hide() end
end

local function keyButton(name, fn)
    local b = CreateFrame("Button", name, UIParent)
    b:RegisterForClicks("AnyDown")
    b:SetScript("OnClick", fn)
    return b
end

local function build()
    if win then return end
    local API = DP.API
    win = CreateFrame("Frame", "DaylightPadBinds", UIParent, "BackdropTemplate")
    win:SetSize(WIDTH, ROWS * ROW_H + 70)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:EnableMouse(true)
    if API and API.Skin then API.Skin(win, { window = true })
    else
        win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        win:SetBackdropColor(0, 0, 0, 0.85)
    end
    local function text(parent, size)
        return (API and API.Text and API.Text(parent, size, "LEFT")) or parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    end
    win.title = text(win, "head")
    win.title:SetPoint("TOPLEFT", 14, -12)
    win.hint = text(win, "small")
    win.hint:SetPoint("BOTTOMLEFT", 14, 10)
    win.hint:SetText(HINT)
    rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(WIDTH - 20, ROW_H - 2)
        r:SetPoint("TOPLEFT", 10, -36 - (i - 1) * ROW_H)
        r.lit = r:CreateTexture(nil, "BACKGROUND")
        r.lit:SetAllPoints()
        local cr, cg, cb = 1, 0.8, 0.2
        if API and API.Accent then cr, cg, cb = API.Accent() end
        r.lit:SetColorTexture(cr, cg, cb, 0.25)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(ROW_H - 6, ROW_H - 6)
        r.icon:SetPoint("LEFT", 4, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.text = text(r, "body")
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r:SetScript("OnClick", function() pick(offset + i) end)
        r:SetScript("OnEnter", function() sel = offset + i; paint() end)
        rows[i] = r
    end
    keys = CreateFrame("Frame")
    keyButton("DaylightPadBindsUp", function() move(-1) end)
    keyButton("DaylightPadBindsDown", function() move(1) end)
    keyButton("DaylightPadBindsPgUp", function() move(-ROWS) end)
    keyButton("DaylightPadBindsPgDn", function() move(ROWS) end)
    keyButton("DaylightPadBindsPick", function() pick() end)
    keyButton("DaylightPadBindsBack", back)
    keyButton("DaylightPadBindsOther", function()
        local it = items[sel]
        if not (it and it.direct) then return end
        Binds.ShowKeys(it)
    end)
    for key in pairs(PLACE_KEYS) do keyButton("DaylightPadPlace_" .. key, function() Binds.PlaceOn(key) end) end
    keyButton("DaylightPadPlace_PADLSHOULDER", function() Binds.PlaceOn("PADLSHOULDER") end)
    keyButton("DaylightPadPlace_PADRSHOULDER", function() Binds.PlaceOn("PADRSHOULDER") end)
    keyButton("DaylightPadPlaceCancel", function() Binds.CancelPlace() end)
    win:Hide()
    tinsert(UISpecialFrames, "DaylightPadBinds") -- Esc closes it
    win:SetScript("OnHide", function() placing = nil; if not InCombatLockdown() then ClearOverrideBindings(keys) end end)
end

local function grabKeys()
    ClearOverrideBindings(keys)
    local map = {
        PADDUP = "DaylightPadBindsUp", PADDDOWN = "DaylightPadBindsDown",
        PADDLEFT = "DaylightPadBindsPgUp", PADDRIGHT = "DaylightPadBindsPgDn",
        PADLSHOULDER = "DaylightPadBindsPgUp", PADRSHOULDER = "DaylightPadBindsPgDn",
        PAD1 = "DaylightPadBindsPick", PAD2 = "DaylightPadBindsBack", PAD4 = "DaylightPadBindsOther",
    }
    for key, target in pairs(map) do SetOverrideBindingClick(keys, true, key, target) end
end

function Binds.ShowKeys(it)
    pending = it
    Binds.Show("keys")
end

local function heldLayer()
    local lt = IsKeyDown(GetBindingKey("GAMEPADLEFTMOD", 1) or "PADLTRIGGER") == true
    local rt = IsKeyDown(GetBindingKey("GAMEPADRIGHTMOD", 1) or "PADRTRIGGER") == true
    return (lt and rt) and "both" or lt and "lt" or rt and "rt" or "n"
end

function Binds.StartPlace(it)
    if InCombatLockdown() then return end
    placing = it
    ClearOverrideBindings(keys)
    for key in pairs(PLACE_KEYS) do SetOverrideBindingClick(keys, true, key, "DaylightPadPlace_" .. key) end
    SetOverrideBindingClick(keys, true, "PADLSHOULDER", "DaylightPadPlace_PADLSHOULDER")
    SetOverrideBindingClick(keys, true, "PADRSHOULDER", "DaylightPadPlace_PADRSHOULDER")
    SetOverrideBindingClick(keys, true, "PADFORWARD", "DaylightPadPlaceCancel")
    win.hint:SetText(PLACE_HINT)
    paint()
end

function Binds.CancelPlace()
    placing = nil
    if not (win and win:IsShown()) or InCombatLockdown() then return end
    win.hint:SetText(HINT)
    grabKeys()
    paint()
end

function Binds.PlaceOn(key)
    local it = placing
    if not it or InCombatLockdown() then return end
    placing = nil
    local layer = heldLayer()
    if key == "PADLSHOULDER" or key == "PADRSHOULDER" then
        if DP.Shoulders then DP.Shoulders.Assign(key == "PADLSHOULDER" and "L" or "R", layer, it) end
    else
        local i = PLACE_KEYS[key]
        local slot = barSlot(layer, i)
        if not slot then
            DP.Print("controller bars not found (controller mode on?).")
        else
            ClearCursor()
            it.pickup()
            PlaceAction(slot)
            ClearCursor()
            DP.Print(it.label .. " is on " .. LAYER_PREFIX[layer] .. BTN_NAME[i] .. ".")
        end
    end
    -- show the list again, regrouped, on the same spell
    C_Timer.After(0.3, function() Binds.Show("spells", it.spellID) end)
end

function Binds.Recapture()
    if not (win and win:IsShown()) or InCombatLockdown() then return end
    win.hint:SetText(HINT)
    grabKeys()
end

function Binds.Show(which, focusSpell)
    if InCombatLockdown() then DP.Print("not in combat.") return end
    build()
    page = which or "top"
    if page ~= "keys" then Binds.lastPage = page end
    items = page == "keys" and keyItems() or page == "mounts" and mountItems() or page == "items" and bagItems()
        or page == "spells" and groupedSpells() or topItems()
    placing = nil
    sel, offset = 1, 0
    for i, it in ipairs(items) do
        if not it.header and (not focusSpell or it.spellID == focusSpell) then sel = i break end
    end
    if sel > ROWS then offset = sel - ROWS end
    win.hint:SetText(page == "spells" and "Cross: place (then press the button)   Triangle: R3 / other   Circle: back" or HINT)
    paint()
    win:Show()
    grabKeys()
end

function Binds.Hide()
    capture:Hide()
    capture:EnableGamePadButton(false)
    if win then win:Hide() end
end

function Binds.Toggle()
    if win and win:IsShown() then Binds.Hide() else Binds.Show("top") end
end

DP.On("PLAYER_REGEN_DISABLED", function() if win and win:IsShown() then Binds.Hide() end end)

DP.Command("binds", "open the bind list (windows, mounts) for the controller", function() Binds.Toggle() end)

BINDING_NAME_DAYLIGHTPAD_BINDS = "Open bind list (windows, mounts)"

-- The bind list sits on L2+R2+Triangle by itself (game's LT+RT bar, button 6).
local function listKeySlot() return barSlot("both", 6) end

function Binds.PlaceListKey(force)
    if InCombatLockdown() then return end
    local slot = listKeySlot()
    if not slot then
        if force then DP.Print("controller bars not found (controller mode on?).") end
        return
    end
    local idx = ensureMacro("DP:bindlist", "INV_Misc_Note_05", "/click DPOpen_bindlist")
    if not idx then return end
    local kind, id = GetActionInfo(slot)
    if kind == "macro" and id == idx then
        if force then DP.Print("bind list is already on L2+R2+Triangle.") end
        return
    end
    if kind and not force then
        DP.Print("L2+R2+Triangle is taken. Type /dpad listkey to put the bind list there anyway.")
        return
    end
    ClearCursor()
    PickupMacro(idx)
    PlaceAction(slot)
    ClearCursor()
    DP.Print("bind list is on L2+R2+Triangle.")
end

DP.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, function() Binds.PlaceListKey(false) end) end)
DP.Command("listkey", "put the bind list on L2+R2+Triangle", function() Binds.PlaceListKey(true) end)
