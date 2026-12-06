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
-- What each window entry opens. First thing that exists wins.
---------------------------------------------------------------------------
local function click(name)
    local b = _G[name]
    if b and b.Click then b:Click() return true end
end
local function call(name, ...)
    local f = _G[name]
    if type(f) == "function" then f(...) return true end
end

local WINDOWS = {
    { key = "character", label = "Character", icon = "INV_Chest_Cloth_17",
      open = function() return click("CharacterMicroButton") or call("ToggleCharacter", "PaperDollFrame") end,
      has = function() return _G.CharacterMicroButton or _G.ToggleCharacter end },
    { key = "spellbook", label = "Spellbook", icon = "INV_Misc_Book_09",
      open = function() return click("SpellbookMicroButton") or click("PlayerSpellsMicroButton") or call("ToggleSpellBook", "spell") end,
      has = function() return _G.SpellbookMicroButton or _G.PlayerSpellsMicroButton or _G.ToggleSpellBook end },
    { key = "talents", label = "Talents", icon = "Ability_Marksmanship",
      open = function() return click("TalentMicroButton") or call("ToggleTalentFrame") end,
      has = function() return _G.TalentMicroButton or _G.ToggleTalentFrame end },
    { key = "bags", label = "Bags", icon = "INV_Misc_Bag_08",
      open = function() return call("ToggleAllBags") end,
      has = function() return _G.ToggleAllBags end },
    { key = "map", label = "World map", icon = "INV_Misc_Map_01",
      open = function() return call("ToggleWorldMap") or click("WorldMapMicroButton") end,
      has = function() return _G.ToggleWorldMap or _G.WorldMapMicroButton end },
    { key = "quests", label = "Quest log", icon = "INV_Misc_Note_01",
      open = function() return click("QuestLogMicroButton") or call("ToggleQuestLog") end,
      has = function() return _G.QuestLogMicroButton or _G.ToggleQuestLog end },
    { key = "social", label = "Friends", icon = "INV_Letter_15",
      open = function() return click("SocialsMicroButton") or click("FriendsMicroButton") or call("ToggleFriendsFrame") end,
      has = function() return _G.SocialsMicroButton or _G.FriendsMicroButton or _G.ToggleFriendsFrame end },
    { key = "guild", label = "Guild", icon = "INV_Shirt_GuildTabard_01",
      open = function() return click("GuildMicroButton") or call("ToggleGuildFrame") end,
      has = function() return _G.GuildMicroButton or _G.ToggleGuildFrame end },
    { key = "lfg", label = "Group finder", icon = "INV_Misc_GroupNeedMore",
      open = function() return click("LFGMicroButton") or click("LFDMicroButton") or call("PVEFrame_ToggleFrame") or call("ToggleLFGParentFrame") end,
      has = function() return _G.LFGMicroButton or _G.LFDMicroButton or _G.PVEFrame_ToggleFrame or _G.ToggleLFGParentFrame end },
    { key = "pvp", label = "PvP", icon = "Achievement_BG_winWSG",
      open = function() return click("PVPMicroButton") or call("TogglePVPUI") or call("TogglePVPFrame") end,
      has = function() return _G.PVPMicroButton or _G.TogglePVPUI or _G.TogglePVPFrame end },
    { key = "professions", label = "Professions", icon = "Trade_BlackSmithing",
      open = function() return click("ProfessionMicroButton") or call("ToggleProfessionsBook") end,
      has = function() return _G.ProfessionMicroButton or _G.ToggleProfessionsBook end },
    { key = "collections", label = "Collections", icon = "Ability_Mount_RidingHorse",
      open = function() return click("CollectionsMicroButton") or call("ToggleCollectionsJournal") end,
      has = function() return _G.CollectionsMicroButton or _G.ToggleCollectionsJournal end },
    { key = "achievements", label = "Achievements", icon = "Achievement_General",
      open = function() return click("AchievementMicroButton") or call("ToggleAchievementFrame") end,
      has = function() return _G.AchievementMicroButton or _G.ToggleAchievementFrame end },
    { key = "journal", label = "Dungeon journal", icon = "INV_Misc_Book_17",
      open = function() return click("EJMicroButton") or call("ToggleEncounterJournal") end,
      has = function() return _G.EJMicroButton or _G.ToggleEncounterJournal end },
    { key = "calendar", label = "Calendar", icon = "INV_Misc_PocketWatch_01",
      open = function() return call("ToggleCalendar") end,
      has = function() return _G.ToggleCalendar end },
    { key = "menu", label = "Game menu", icon = "INV_Misc_Gear_01",
      open = function() return call("ToggleGameMenu") end,
      has = function() return _G.ToggleGameMenu end },
    { key = "bindlist", label = "This bind list", icon = "INV_Misc_Note_05",
      open = function() Binds.Toggle() return true end,
      has = function() return true end },
}
local BY_KEY = {}
for _, w in ipairs(WINDOWS) do BY_KEY[w.key] = w end

function DP.Open(key)
    local w = BY_KEY[key]
    if not w then return end
    if not w.open() then DP.Print("can't open " .. w.label .. " here.") end
end

-- The macros press these hidden buttons with /click: this client won't run
-- /run from a macro (it lands in the chat box instead).
local function opener(key, fn)
    local b = CreateFrame("Button", "DPOpen_" .. key, UIParent)
    b:RegisterForClicks("AnyUp", "AnyDown")
    local last = 0
    b:SetScript("OnClick", function()
        local now = GetTime()
        if now - last < 0.2 then return end -- one press, one open
        last = now
        fn()
    end)
end
for _, w in ipairs(WINDOWS) do opener(w.key, function() DP.Open(w.key) end) end
opener("mount", function()
    if C_MountJournal and C_MountJournal.SummonByID then C_MountJournal.SummonByID(0) end
end)

local function body(key) return "/click DPOpen_" .. key end

-- Old macros (with /run) get the new body.
local function migrate()
    if InCombatLockdown() then return end
    local function fix(key)
        local idx = GetMacroIndexByName("DP:" .. key)
        if not (idx and idx > 0) then return end
        local name, icon, old = GetMacroInfo(idx)
        if old and old:find("/run", 1, true) then EditMacro(idx, name, icon, body(key)) end
    end
    for _, w in ipairs(WINDOWS) do fix(w.key) end
    fix("mount")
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
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.sortName < b.sortName end)
    if #out == 0 then out[1] = { label = "(no usable items in your bags)", run = function() end } end
    return out
end

---------------------------------------------------------------------------
-- The list window (controller first, mouse works too).
---------------------------------------------------------------------------
local ROWS, ROW_H, WIDTH = 12, 26, 300
local win, rows, items, sel, offset, page
local keys -- override-binding owner

local function topItems()
    local out = {}
    for _, w in ipairs(WINDOWS) do
        if w.has() then
            out[#out + 1] = { label = w.label, icon = "Interface\\Icons\\" .. w.icon, run = function()
                bind("DP:" .. w.key, w.icon, w.label, body(w.key))
            end }
        end
    end
    out[#out + 1] = { label = "Items in bags...", icon = "Interface\\Icons\\INV_Misc_Bag_10", sub = true, run = function()
        Binds.Show("items")
    end }
    if C_MountJournal and C_MountJournal.SummonByID then
        out[#out + 1] = { label = "Mount: random favorite", icon = "Interface\\Icons\\Ability_Mount_RidingHorse", run = function()
            bind("DP:mount", "Ability_Mount_RidingHorse", "Random favorite mount", body("mount"))
        end }
        out[#out + 1] = { label = "Mounts...", icon = "Interface\\Icons\\Ability_Mount_WhiteTiger", sub = true, run = function()
            Binds.Show("mounts")
        end }
    end
    return out
end

local function mountItems()
    local out = {}
    for _, m in ipairs(mounts()) do
        out[#out + 1] = { label = (m.favorite and "* " or "") .. m.name, icon = m.icon, run = function()
            local spell = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(m.spellID) or m.name
            bind("DP:m" .. m.id, m.icon, m.name, "/cast " .. spell)
        end }
    end
    if #out == 0 then out[1] = { label = "(no learned mounts found)", run = function() end } end
    return out
end

local function paint()
    for i = 1, ROWS do
        local r, it = rows[i], items[offset + i]
        if it then
            r.text:SetText(it.label)
            r.icon:SetTexture(it.icon)
            r.icon:SetShown(it.icon ~= nil)
            r.lit:SetShown(offset + i == sel)
            r:Show()
        else
            r:Hide()
        end
    end
    win.title:SetText(page == "mounts" and "Bind a mount" or page == "items" and "Bind an item" or "Bind to controller")
end

local function move(d)
    if #items == 0 then return end
    sel = (sel - 1 + d) % #items + 1
    if sel <= offset then offset = sel - 1 end
    if sel > offset + ROWS then offset = sel - ROWS end
    paint()
end

local function pick(i)
    local it = items[i or sel]
    if not it then return end
    if it.sub then it.run() return end
    Binds.Hide()
    it.run()
end

local function back()
    if page == "mounts" or page == "items" then Binds.Show("top") else Binds.Hide() end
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
    win.hint:SetText("D-pad: move   Cross: bind   Circle: back")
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
    win:Hide()
    tinsert(UISpecialFrames, "DaylightPadBinds") -- Esc closes it
    win:SetScript("OnHide", function() if not InCombatLockdown() then ClearOverrideBindings(keys) end end)
end

local function grabKeys()
    ClearOverrideBindings(keys)
    local map = {
        PADDUP = "DaylightPadBindsUp", PADDDOWN = "DaylightPadBindsDown",
        PADDLEFT = "DaylightPadBindsPgUp", PADDRIGHT = "DaylightPadBindsPgDn",
        PADLSHOULDER = "DaylightPadBindsPgUp", PADRSHOULDER = "DaylightPadBindsPgDn",
        PAD1 = "DaylightPadBindsPick", PAD2 = "DaylightPadBindsBack",
    }
    for key, target in pairs(map) do SetOverrideBindingClick(keys, true, key, target) end
end

function Binds.Show(which)
    if InCombatLockdown() then DP.Print("not in combat.") return end
    build()
    page = which or "top"
    items = page == "mounts" and mountItems() or page == "items" and bagItems() or topItems()
    sel, offset = 1, 0
    paint()
    win:Show()
    grabKeys()
end

function Binds.Hide()
    if win then win:Hide() end
end

function Binds.Toggle()
    if win and win:IsShown() then Binds.Hide() else Binds.Show("top") end
end

DP.On("PLAYER_REGEN_DISABLED", function() if win and win:IsShown() then Binds.Hide() end end)

DP.Command("binds", "open the bind list (windows, mounts) for the controller", function() Binds.Toggle() end)

BINDING_NAME_DAYLIGHTPAD_BINDS = "Open bind list (windows, mounts)"
