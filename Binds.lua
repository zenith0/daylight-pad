-- Bind window: spells, bag items, mounts and windows onto controller buttons,
-- all by controller. A map of the pad shows what each button does for what
-- you hold. Cross on an entry, then hold any mix of L1/R1/L2/R2 and press the
-- button. D-pad / face buttons go into the game's bar slots; L1, R1, sticks,
-- Create, Options, touchpad press go to Combo.lua. Windows and mounts are
-- small account macros ("DP:<key>").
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
-- Entries. Each has: label, icon, key (to find where it's bound), direct
-- (what a combo key does) and pickup (puts it on the cursor for a bar slot).
---------------------------------------------------------------------------
local function ensureMacro(name, icon, body)
    local idx = GetMacroIndexByName(name)
    if idx and idx > 0 then
        -- only rewrite a changed macro: right after an edit the game can't pick it up yet
        local _, _, old = GetMacroInfo(idx)
        if (old or ""):gsub("%s+$", "") ~= body then
            EditMacro(idx, name, icon, body)
            idx = GetMacroIndexByName(name) or idx
        end
        return idx
    end
    local ok, newIdx = pcall(CreateMacro, name, icon, body, false)
    if ok and newIdx and newIdx > 0 then return newIdx end
    DP.Print("no free macro slot (account macros full). Delete one and try again.")
end

local function plain(v) return not (issecretvalue and issecretvalue(v)) end
local function trim(s) return (s or ""):gsub("%s+$", "") end
local function spellName(id)
    local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    return (type(n) == "string" and plain(n)) and n or tostring(id)
end

local function macroEntry(name, label, icon, body)
    return {
        label = label, icon = icon, key = "m:" .. body, direct = { macrotext = body },
        pickup = function()
            local idx = ensureMacro(name, icon, body)
            idx = GetMacroIndexByName(name) or idx -- editing can re-sort the macros
            if not (idx and idx > 0) then return end
            local tries = {
                { "index", function() PickupMacro(idx) end },
                { "name", function() PickupMacro(name) end },
                { "C_Macro", function() if C_Macro and C_Macro.PickupMacro then C_Macro.PickupMacro(idx) end end },
            }
            local res = {}
            for _, t in ipairs(tries) do
                ClearCursor()
                local ok, err = pcall(t[2])
                local c = GetCursorInfo()
                res[#res + 1] = t[1] .. "=" .. (ok and tostring(c) or ("error " .. tostring(err)))
                if c then break end
            end
            local n, ic, bd = GetMacroInfo(idx)
            DP.Print("debug pickup: " .. table.concat(res, " ") .. " | macro " .. tostring(idx) .. " " .. tostring(n)
                .. " icon=" .. tostring(ic) .. " numAccount/char=" .. tostring(GetNumMacros()))
        end,
    }
end

-- Game commands: only as a plain key binding (a combo key pressed alone).
local COMMANDS = {
    { command = "TOGGLEAUTORUN", label = "Autorun", icon = "Interface\\Icons\\Ability_Rogue_Sprint" },
    { command = "TOGGLEGAMEMENU", label = "Game menu", icon = "Interface\\Icons\\INV_Misc_Gear_01" },
}
local function windowItems()
    local out = {}
    for _, c in ipairs(COMMANDS) do
        out[#out + 1] = { label = c.label, icon = c.icon, key = "c:" .. c.command, command = c.command }
    end
    for _, w in ipairs(WINDOWS) do
        local body = windowBody(w)
        if body then out[#out + 1] = macroEntry("DP:" .. w.key, w.label, "Interface\\Icons\\" .. w.icon, body) end
    end
    return out
end

local function mountItems()
    local out = {}
    if C_MountJournal and C_MountJournal.SummonByID then
        out[1] = macroEntry("DP:mount", "Random favorite mount", "Interface\\Icons\\Ability_Mount_RidingHorse",
            "/click DPOpen_mount")
    end
    for _, m in ipairs(mounts()) do
        local spell = spellName(m.spellID)
        out[#out + 1] = macroEntry("DP:m" .. m.id, (m.favorite and "* " or "") .. m.name, m.icon, "/cast " .. spell)
    end
    return out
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
                    local name = (C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or info.itemName or "?"
                    local count = C_Item.GetItemCount and C_Item.GetItemCount(id) or info.stackCount or 1
                    out[#out + 1] = {
                        label = count > 1 and (name .. " (" .. count .. ")") or name,
                        sortName = name, icon = info.iconFileID, key = "i:" .. id,
                        direct = { item = "item:" .. id },
                        pickup = function() C_Item.PickupItem(id) end,
                    }
                end
            end
        end
    end
    table.sort(out, function(a, b) return a.sortName < b.sortName end)
    return out
end

-- Spells from the spellbook (top rank only; no passives, no flyouts, none not yet learned).
local function spellItems()
    local out = {}
    local SB = C_SpellBook
    if type(SB) ~= "table" or not SB.GetNumSpellBookSkillLines then return out end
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
                        label = label, icon = info.iconID, key = "s:" .. spellName(info.spellID),
                        direct = { spell = info.spellID },
                        pickup = function() SB.PickupSpellBookItem(slot, bank) end,
                    }
                end
            end
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Where things sit: the game's bar slots (D-pad + face buttons, by L2 / R2
-- layer) and our combo keys (Combo.lua).
---------------------------------------------------------------------------
local Combo = DP.Combo
local LAYER_OF_MIX = { [0] = "n", [4] = "lt", [8] = "rt", [12] = "both" }
local LAYER_BAR = { n = "topBar", lt = "leftBar", rt = "rightBar", both = "bottomBar" }
-- game bar button order: D-pad left, up, right, down, then Square, Triangle, Circle, Cross
local BAR_KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local BAR_INDEX = {}
for i, k in ipairs(BAR_KEYS) do BAR_INDEX[k] = i end
local BTN_LABEL = { PADDLEFT = "Left", PADDUP = "Up", PADDRIGHT = "Right", PADDDOWN = "Down",
    PAD3 = "Square", PAD4 = "Triangle", PAD2 = "Circle", PAD1 = "Cross" }
for k, v in pairs(Combo.LABEL) do BTN_LABEL[k] = v end
-- group order: alone, the game's trigger layers, then L1 / R1 mixes
local MIX_ORDER = { 0, 4, 8, 12, 1, 2, 5, 6, 9, 10, 13, 14, 3, 7, 11, 15 }

local LAYER_NUM = { n = 0, lt = 1, rt = 2, both = 3 }
local function barSlot(layer, i)
    local slot, why = DP.BarSlot(LAYER_NUM[layer], i)
    if not slot and DP.debugBind then DP.Print("bar slot " .. layer .. " " .. i .. ": " .. tostring(why)) end
    return slot, why
end

local function slotKey(slot)
    local kind, id = GetActionInfo(slot)
    if not (plain(kind) and plain(id)) or not id then return nil end
    if kind == "spell" then return "s:" .. spellName(id) end
    if kind == "item" then return "i:" .. id end
    if kind == "macro" then
        local _, _, body = GetMacroInfo(id)
        if body then return "m:" .. trim(body) end
    end
end

local function comboKey(d)
    if d.command then return "c:" .. d.command end
    if d.spell then return "s:" .. spellName(d.spell) end
    if d.item then return "i:" .. (tostring(d.item):match("(%d+)") or d.item) end
    if d.macrotext then return "m:" .. trim(d.macrotext) end
end

local function comboIcon(d)
    if d.icon then return d.icon end
    if d.spell and C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(d.spell) end
    if d.item and C_Item and C_Item.GetItemIconByID then
        return C_Item.GetItemIconByID(tonumber(tostring(d.item):match("(%d+)")) or 0)
    end
    return 134400 -- question mark
end

-- entry key -> list of { mix, button }
local function whereBound()
    local out = {}
    local function add(k, m, btn)
        if not k then return end
        out[k] = out[k] or {}
        table.insert(out[k], { m = m, btn = btn })
    end
    for m, layer in pairs(LAYER_OF_MIX) do
        for i, key in ipairs(BAR_KEYS) do
            local slot = barSlot(layer, i)
            if slot then add(slotKey(slot), m, key) end
        end
    end
    for key, states in pairs(Combo.All()) do
        for m, d in pairs(states) do
            if not d.command then add(comboKey(d), m, key) end
        end
    end
    for _, c in ipairs(COMMANDS) do
        for _, key in ipairs({ GetBindingKey(c.command) }) do
            if Combo.Is(key) then add("c:" .. c.command, 0, key) end
        end
    end
    return out
end

-- Rows clustered by what's held: a header per mix, an entry under each mix it sits on.
local function grouped(entries)
    local where = whereBound()
    local groups, unbound = {}, {}
    for _, e in ipairs(entries) do
        local list = where[e.key]
        if list then
            for _, w in ipairs(list) do
                groups[w.m] = groups[w.m] or {}
                table.insert(groups[w.m], setmetatable({ btn = w.btn, order = BAR_INDEX[w.btn] or 20 }, { __index = e }))
            end
        else
            unbound[#unbound + 1] = e
        end
    end
    local out = {}
    for _, m in ipairs(MIX_ORDER) do
        local rows = groups[m]
        if rows then
            table.sort(rows, function(a, b) return a.order < b.order end)
            local name = Combo.ModName(m)
            out[#out + 1] = { header = true, label = m == 0 and "Alone" or (name .. " held") }
            for _, r in ipairs(rows) do out[#out + 1] = r end
        end
    end
    if #unbound > 0 then
        out[#out + 1] = { header = true, label = "Not bound" }
        for _, r in ipairs(unbound) do out[#out + 1] = r end
    end
    return out
end

---------------------------------------------------------------------------
-- The window: a controller map on top (what each button does for what you
-- hold now), tabs, and a list. Daylight's own window, text and colors.
---------------------------------------------------------------------------
local TABS = {
    { key = "spells", label = "Spells", list = spellItems },
    { key = "items", label = "Items", list = bagItems },
    { key = "mounts", label = "Mounts", list = mountItems },
    { key = "windows", label = "Windows", list = windowItems },
}
local WIDTH, MAP_H, ROWS, ROW_H, CELL = 520, 200, 9, 26, 34
-- map spots (center x, y from the map's top-left)
local SPOTS = {
    { key = "L2", x = 40, y = 26, mod = 4 }, { key = "PADLSHOULDER", x = 104, y = 26 },
    { key = "PADBACK", x = 260, y = 26 },
    { key = "PADRSHOULDER", x = 416, y = 26 }, { key = "R2", x = 480, y = 26, mod = 8 },
    { key = "PADDUP", x = 104, y = 76 }, { key = "PADDLEFT", x = 62, y = 116 },
    { key = "PADDRIGHT", x = 146, y = 116 }, { key = "PADDDOWN", x = 104, y = 156 },
    { key = "PAD4", x = 416, y = 76 }, { key = "PAD3", x = 374, y = 116 },
    { key = "PAD2", x = 458, y = 116 }, { key = "PAD1", x = 416, y = 156 },
    { key = "PADSOCIAL", x = 216, y = 96 }, { key = "PADFORWARD", x = 304, y = 96 },
    { key = "PADLSTICK", x = 216, y = 156 }, { key = "PADRSTICK", x = 304, y = 156 },
}

local win, cells, rows, items, sel, offset, tab
local nav -- override-binding owner while the window is open
local placing, placeUntil, placed, shoulderDown
local PLACE_SECONDS = 10

local API
local function text(parent, size, justify)
    if API and API.Text then return API.Text(parent, size, justify) end
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if justify then fs:SetJustifyH(justify) end
    return fs
end
local function color(name)
    local c = API and API.Colors and API.Colors()[name]
    if c then return c[1] or c.r, c[2] or c.g, c[3] or c.b end
    return 1, 1, 1
end
local function accent()
    if API and API.Accent then return API.Accent() end
    return 1, 0.8, 0.2
end

local function glyphAtlas(key)
    local U, V, S = InputIconTextureSetUtility, InputDeviceIconVariant, InputIconTextureState
    if type(U) ~= "table" or type(U.GetActiveInputIconButtonTextures) ~= "function" or type(S) ~= "table" then return nil end
    local ok, set = pcall(U.GetActiveInputIconButtonTextures, key, type(V) == "table" and V.NoShadow or nil)
    local atlas = ok and type(set) == "table" and set[S.Normal]
    if type(atlas) == "string" and atlas ~= "" then return atlas end
end
local function realKey(k)
    if k == "L2" then return (Combo.TriggerKeys()) end
    if k == "R2" then return select(2, Combo.TriggerKeys()) end
    return k
end
local function glyphText(k, size)
    if DP.ARROW[k] then return "|T" .. DP.ARROW[k] .. ":" .. (size or 16) .. ":" .. (size or 16) .. "|t" end
    local atlas = glyphAtlas(realKey(k))
    if atlas and CreateAtlasMarkup then return CreateAtlasMarkup(atlas, size or 16, size or 16) end
    return BTN_LABEL[k] or k
end
local function mixText(m)
    if m == 0 then return "" end
    local t = {}
    if Combo.Has(m, 4) then t[#t + 1] = glyphText("L2") end
    if Combo.Has(m, 8) then t[#t + 1] = glyphText("R2") end
    if Combo.Has(m, 1) then t[#t + 1] = glyphText("PADLSHOULDER") end
    if Combo.Has(m, 2) then t[#t + 1] = glyphText("PADRSHOULDER") end
    return table.concat(t, " ")
end

-- What a map button shows for mix m: texture, entry key, usable.
local function cellContent(key, m)
    if BAR_INDEX[key] then
        local layer = LAYER_OF_MIX[m]
        if not layer then return nil, nil, false end -- L1 / R1 held: the game's buttons don't mix with those
        local slot = barSlot(layer, BAR_INDEX[key])
        if not slot then return nil, nil, true end
        local tex = GetActionTexture(slot)
        return plain(tex) and tex or nil, slotKey(slot), true
    end
    local d = Combo.Get(key, m)
    if d then return comboIcon(d), comboKey(d), true end
    return nil, nil, true
end

local function paintMap()
    if not cells then return end
    local held = Combo.Held()
    local r, g, b = accent()
    local it = items and items[sel]
    local want = it and not it.header and it.key
    for _, c in ipairs(cells) do
        if c.mod then
            local on = Combo.Has(held, c.mod)
            c.glyph:SetAlpha(on and 1 or 0.45)
            c.ring:SetShown(on)
        else
            local m = held
            if c.key == "PADLSHOULDER" and Combo.Has(m, 1) then m = m - 1 end
            if c.key == "PADRSHOULDER" and Combo.Has(m, 2) then m = m - 2 end
            local tex, k, ok = cellContent(c.key, m)
            c.icon:SetTexture(tex)
            c.icon:SetShown(tex ~= nil)
            c:SetAlpha(ok and 1 or 0.3)
            c.ring:SetShown(want ~= nil and k == want)
            c.ring:SetColorTexture(r, g, b, 0.9)
        end
    end
    local name = Combo.ModName(held)
    if placing then
        win.chip:SetText(name ~= "" and ("Holding " .. mixText(held)) or "")
    else
        win.chip:SetText(name ~= "" and ("Showing " .. mixText(held)) or "Hold L1 / R1 / L2 / R2 to see more")
    end
end

local function paintList()
    local r, g, b = accent()
    for i = 1, ROWS do
        local row, it = rows[i], items[offset + i]
        if it then
            row:Show()
            if it.header then
                row.icon:Hide()
                row.text:SetPoint("LEFT", 6, 0)
                row.text:SetText(it.label)
                row.text:SetTextColor(r, g, b)
                row.right:SetText("")
                row.lit:Hide()
            else
                row.icon:Show()
                row.icon:SetTexture(it.icon or 134400)
                row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
                row.text:SetText(it.label)
                row.text:SetTextColor(color("TEXT"))
                row.right:SetText(it.btn and glyphText(it.btn, 18) or "")
                row.lit:SetShown(offset + i == sel)
                row.lit:SetColorTexture(r, g, b, 0.18)
            end
        else
            row:Hide()
        end
    end
    for i, t in ipairs(win.tabs) do
        local on = TABS[i].key == tab
        if on then t:SetTextColor(r, g, b) else t:SetTextColor(color("LABEL")) end
        t.line:SetShown(on)
        t.line:SetColorTexture(r, g, b, 1)
    end
    if win.scroll and win.scroll.Update then win.scroll.Update() end
end

local function hintText()
    if placing then
        local left = math.max(0, math.ceil((placeUntil or 0) - GetTime()))
        return "Hold any of " .. glyphText("PADLSHOULDER") .. glyphText("PADRSHOULDER") .. glyphText("L2") .. glyphText("R2")
            .. ", press a button.   Cancels in " .. left .. "s"
    end
    return glyphText("PAD1") .. " Place     " .. glyphText("PADLSHOULDER") .. glyphText("PADRSHOULDER") .. " Tabs     "
        .. glyphText("PADDLEFT") .. glyphText("PADDRIGHT") .. " Page     " .. glyphText("PAD2") .. " Close"
end

local function paint()
    if not win then return end
    win.title:SetText(placing and ("Place " .. placing.label) or "Bind")
    win.hint:SetText(hintText())
    paintList()
    paintMap()
end

local function move(d)
    if #items == 0 then return end
    local step = d > 0 and 1 or -1
    local n = sel
    if math.abs(d) > 1 then n = math.max(1, math.min(#items, sel + d)) else n = (sel - 1 + d) % #items + 1 end
    for _ = 1, #items do
        if not items[n].header then break end
        n = (n - 1 + step) % #items + 1
    end
    sel = n
    if sel <= offset then offset = sel - 1 end
    if sel > offset + ROWS then offset = sel - ROWS end
    paint()
end

local function load(focusKey)
    local t
    for _, x in ipairs(TABS) do if x.key == tab then t = x end end
    items = grouped(t.list())
    if #items == 0 then items = { { header = true, label = "(nothing here)" } } end
    sel, offset = 1, 0
    for i, it in ipairs(items) do
        if not it.header and (not focusKey or it.key == focusKey) then sel = i break end
    end
    if sel > ROWS then offset = sel - ROWS end
    paint()
end

local function switchTab(d)
    local i = 1
    for n, x in ipairs(TABS) do if x.key == tab then i = n end end
    tab = TABS[(i - 1 + d) % #TABS + 1].key
    load()
end

local function navKeys()
    if InCombatLockdown() then return end
    ClearOverrideBindings(nav)
    local map = {
        PADDUP = "DaylightPadBindsUp", PADDDOWN = "DaylightPadBindsDown",
        PADDLEFT = "DaylightPadBindsPgUp", PADDRIGHT = "DaylightPadBindsPgDn",
        PADLSHOULDER = "DaylightPadBindsTabL", PADRSHOULDER = "DaylightPadBindsTabR",
        PAD1 = "DaylightPadBindsPick", PAD2 = "DaylightPadBindsBack",
    }
    for key, target in pairs(map) do SetOverrideBindingClick(nav, true, key, target) end
end

local function stopPlace()
    placing, placeUntil, shoulderDown = nil, nil, nil
    navKeys()
    paint()
end

local function startPlace(it)
    if InCombatLockdown() or not it or it.header then return end
    placing, placeUntil, placed, shoulderDown = it, GetTime() + PLACE_SECONDS, false, nil
    ClearOverrideBindings(nav)
    for _, key in ipairs(BAR_KEYS) do SetOverrideBindingClick(nav, true, key, "DaylightPadPlace_" .. key) end
    for _, key in ipairs(Combo.KEYS) do SetOverrideBindingClick(nav, true, key, "DaylightPadPlace_" .. key) end
    paint()
end

local function placeOn(key, m)
    local it = placing
    if not it or InCombatLockdown() then return end
    if it.command and BAR_INDEX[key] then
        DP.Print(it.label .. " can't go on the D-pad or face buttons (those are the game's bar). Use L1, R1, L3, R3, Create, Options or the touchpad press.")
        return
    end
    if BAR_INDEX[key] then
        local layer = LAYER_OF_MIX[m]
        if not layer then
            DP.Print("D-pad and face buttons mix with L2 / R2 only (with L1 / R1 held they're the game's targeting).")
            return
        end
        local slot, why = barSlot(layer, BAR_INDEX[key])
        if not slot then
            -- a game action of its own there (jump, back...): nothing can go on it; take it as "cancel"
            DP.Print(BTN_LABEL[key] .. " is the game's own action there, it can't hold anything. Cancelled.")
            stopPlace()
            return
        end
        local mod = Combo.ModName(m)
        local where = (mod ~= "" and (mod .. "+") or "") .. BTN_LABEL[key]
        local function try(last)
            if InCombatLockdown() then return end
            ClearCursor()
            it.pickup()
            if not GetCursorInfo() then
                if last then DP.Print("couldn't pick up " .. it.label .. ". Nothing changed.") return end
                C_Timer.After(0.3, function() try(true) end) -- a fresh macro needs a moment
                return
            end
            PlaceAction(slot)
            ClearCursor()
            DP.Print(it.label .. " is on " .. where .. ".")
            if win and win:IsShown() then load(it.key) end
        end
        try(false)
    else
        Combo.Assign(key, m, it)
    end
    placed = true
    stopPlace()
    C_Timer.After(0.3, function() if win and win:IsShown() then load(it.key) end end)
end

-- A press while placing. L1 / R1 count on release (they may be held for a mix).
local function placePress(key, down)
    if not placing then return end
    if key == "PADLSHOULDER" or key == "PADRSHOULDER" then
        if down then
            shoulderDown = shoulderDown or {}
            shoulderDown[key] = true
            placed = false
        elseif shoulderDown and shoulderDown[key] then
            shoulderDown[key] = nil
            if not placed then placeOn(key, Combo.Held(key)) end
        end
        return
    end
    if down then
        -- any other press while L1 / R1 is held: their release must not place too
        placed = true
        placeOn(key, Combo.Held())
    end
end

local function navButton(name, fn, both)
    local b = CreateFrame("Button", name, UIParent)
    if both then b:RegisterForClicks("AnyDown", "AnyUp") else b:RegisterForClicks("AnyDown") end
    b:SetScript("OnClick", fn)
    return b
end

local function build()
    if win then return end
    API = DP.API
    win = CreateFrame("Frame", "DaylightPadBinds", UIParent, "BackdropTemplate")
    win:SetSize(WIDTH, 56 + MAP_H + 34 + ROWS * ROW_H + 34)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:EnableMouse(true)
    if API and API.Skin then API.Skin(win, { window = true })
    else
        win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        win:SetBackdropColor(0, 0, 0, 0.85)
    end
    win.title = text(win, "title", "LEFT")
    win.title:SetPoint("TOPLEFT", 16, -14)
    win.title:SetPoint("RIGHT", -150, 0)
    win.title:SetWordWrap(false)
    win.chip = text(win, "small", "RIGHT")
    win.chip:SetPoint("TOPRIGHT", -40, -18)
    if API and API.Close then
        local x = API.Close(win, function() Binds.Hide() end)
        x:SetPoint("TOPRIGHT", -10, -10)
    end

    -- controller map
    local map = CreateFrame("Frame", nil, win)
    map:SetSize(WIDTH - 20, MAP_H)
    map:SetPoint("TOP", 0, -48)
    cells = {}
    for _, s in ipairs(SPOTS) do
        local c = CreateFrame("Frame", nil, map)
        c.key, c.mod = s.key, s.mod
        c:SetSize(CELL, CELL)
        c:SetPoint("CENTER", map, "TOPLEFT", s.x, -s.y)
        c.ring = c:CreateTexture(nil, "BACKGROUND", nil, -1)
        c.ring:SetPoint("TOPLEFT", -2, 2)
        c.ring:SetPoint("BOTTOMRIGHT", 2, -2)
        c.ring:Hide()
        if s.mod then
            c.glyph = c:CreateTexture(nil, "ARTWORK")
            c.glyph:SetSize(CELL - 4, CELL - 4)
            c.glyph:SetPoint("CENTER")
            local a = glyphAtlas(realKey(s.key))
            if a then c.glyph:SetAtlas(a) end
            c.ring:SetColorTexture(accent())
            c.ring:SetAlpha(0.35)
        else
            if API and API.Skin then API.Skin(c, { borderPx = 1, noBevel = true }) end
            c.icon = c:CreateTexture(nil, "ARTWORK")
            c.icon:SetPoint("TOPLEFT", 2, -2)
            c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            c.glyph = c:CreateTexture(nil, "OVERLAY")
            c.glyph:SetSize(16, 16)
            c.glyph:SetPoint("TOPLEFT", -5, 5)
            local a = glyphAtlas(s.key)
            if DP.ARROW[s.key] then c.glyph:SetTexture(DP.ARROW[s.key])
            elseif a then c.glyph:SetAtlas(a) else
                local t = text(c, "tiny", "LEFT")
                t:SetPoint("TOPLEFT", 1, -1)
                t:SetText(BTN_LABEL[s.key] or s.key)
            end
        end
        cells[#cells + 1] = c
    end

    -- tabs
    win.tabs = {}
    local tx = 16
    for i, t in ipairs(TABS) do
        local fs = text(win, "head", "LEFT")
        fs:SetPoint("TOPLEFT", tx, -(52 + MAP_H))
        fs:SetText(t.label)
        fs.line = win:CreateTexture(nil, "ARTWORK")
        fs.line:SetHeight(2)
        fs.line:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
        fs.line:SetPoint("TOPRIGHT", fs, "BOTTOMRIGHT", 0, -3)
        local hit = CreateFrame("Button", nil, win)
        hit:SetAllPoints(fs)
        hit:SetScript("OnClick", function() tab = t.key; load() end)
        win.tabs[i] = fs
        tx = tx + (fs:GetStringWidth() or 60) + 22
    end

    -- list
    rows = {}
    local top = -(52 + MAP_H + 32)
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, win)
        r:SetSize(WIDTH - 24, ROW_H - 2)
        r:SetPoint("TOPLEFT", 12, top - (i - 1) * ROW_H)
        r.lit = r:CreateTexture(nil, "BACKGROUND")
        r.lit:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(ROW_H - 6, ROW_H - 6)
        r.icon:SetPoint("LEFT", 4, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.text = text(r, "body", "LEFT")
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.text:SetPoint("RIGHT", -60, 0)
        r.text:SetWordWrap(false)
        r.right = text(r, "body", "RIGHT")
        r.right:SetPoint("RIGHT", -6, 0)
        r:SetScript("OnClick", function()
            local it = items[offset + i]
            if it and not it.header then sel = offset + i; startPlace(it) end
        end)
        r:SetScript("OnEnter", function()
            local it = items[offset + i]
            if it and not it.header and not placing then sel = offset + i; paint() end
        end)
        rows[i] = r
    end
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta) if not placing then move(-delta) end end)

    win.hint = text(win, "small", "LEFT")
    win.hint:SetPoint("BOTTOMLEFT", 16, 12)
    win.hint:SetTextColor(color("LABEL"))

    nav = CreateFrame("Frame")
    navButton("DaylightPadBindsUp", function() move(-1) end)
    navButton("DaylightPadBindsDown", function() move(1) end)
    navButton("DaylightPadBindsPgUp", function() move(-ROWS) end)
    navButton("DaylightPadBindsPgDn", function() move(ROWS) end)
    navButton("DaylightPadBindsTabL", function() switchTab(-1) end)
    navButton("DaylightPadBindsTabR", function() switchTab(1) end)
    navButton("DaylightPadBindsPick", function() startPlace(items[sel]) end)
    navButton("DaylightPadBindsBack", function() Binds.Hide() end)
    for _, key in ipairs(BAR_KEYS) do
        navButton("DaylightPadPlace_" .. key, function(_, _, down) placePress(key, down) end)
    end
    for _, key in ipairs(Combo.KEYS) do
        navButton("DaylightPadPlace_" .. key, function(_, _, down) placePress(key, down) end, true)
    end

    -- live: map follows what's held; the place countdown
    local acc = 0
    win:SetScript("OnUpdate", function(_, e)
        acc = acc + e
        if acc < 0.08 then return end
        acc = 0
        if placing and GetTime() > (placeUntil or 0) then stopPlace() return end
        local t0 = DP.perf and debugprofilestop()
        paintMap()
        if t0 then DP.PerfAdd("bind window map", debugprofilestop() - t0) end
        if placing then win.hint:SetText(hintText()) end
    end)
    win:Hide()
    tinsert(UISpecialFrames, "DaylightPadBinds") -- Esc closes it
    win:SetScript("OnShow", function() DP.bindOpen = true end)
    win:SetScript("OnHide", function()
        DP.bindOpen = false
        placing = nil
        if not InCombatLockdown() then ClearOverrideBindings(nav) end
    end)
end

function Binds.Show(which)
    if InCombatLockdown() then DP.Print("not in combat.") return end
    build()
    tab = which or tab or "spells"
    placing = nil
    win:Show()
    navKeys()
    load()
end

function Binds.Hide()
    if win then win:Hide() end
end

function Binds.Toggle()
    if win and win:IsShown() then Binds.Hide() else Binds.Show() end
end

DP.On("PLAYER_REGEN_DISABLED", function() if win and win:IsShown() then Binds.Hide() end end)

DP.Command("binds", "open the bind window", function() Binds.Toggle() end)

-- The bind window sits on L2+R2+Triangle by itself (game's LT+RT bar, button 6).
function Binds.PlaceListKey(force)
    if InCombatLockdown() then return end
    local slot = barSlot("both", 6)
    if not slot then
        if force then DP.Print("controller bars not found (controller mode on?).") end
        return
    end
    local idx = ensureMacro("DP:bindlist", "INV_Misc_Note_05", "/click DPOpen_bindlist")
    if not idx then return end
    local kind, id = GetActionInfo(slot)
    if kind == "macro" and id == idx then
        if force then DP.Print("bind window is already on L2+R2+Triangle.") end
        return
    end
    if kind and not force then
        DP.Print("L2+R2+Triangle is taken. Type /dpad listkey to put the bind window there anyway.")
        return
    end
    ClearCursor()
    PickupMacro(idx)
    PlaceAction(slot)
    ClearCursor()
    DP.Print("bind window is on L2+R2+Triangle.")
end

DP.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, function() Binds.PlaceListKey(false) end) end)
DP.Command("listkey", "put the bind window on L2+R2+Triangle", function() Binds.PlaceListKey(true) end)
