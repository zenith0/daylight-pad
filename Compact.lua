-- Compact mode: one action-bar row in Daylight style (L1 L3, D-pad, face, R3 R1) that shows the
-- layer you hold (none / LT / RT / LT+RT).
--
-- Presses stay the game's: its four layer bars keep working, only made
-- invisible (alpha 0, which the client allows on protected frames in a fight).
-- Our cells are plain (non-secure) frames that mirror the game's buttons,
-- so Daylight's "bind from spellbook / bags" keeps working unchanged.
-- Vehicle / possess / override bar: compact steps aside, game bars return.
local _, ns = ...
local DP = ns.DP

local Compact = {}
DP.Compact = Compact

local LAYER_BARS = { [0] = "topBar", "leftBar", "rightBar", "bottomBar" }
local LAYER_KEYS = { [1] = { "PADLTRIGGER" }, [2] = { "PADRTRIGGER" }, [3] = { "PADLTRIGGER", "PADRTRIGGER" } }
-- Game button order per bar: D-pad left/up/right/down, then face X/Y/B/A.
local PAD_KEYS = { "PADDLEFT", "PADDUP", "PADDRIGHT", "PADDDOWN", "PAD3", "PAD4", "PAD2", "PAD1" }
local CELL, GAP = 36, 3
local GLYPH = 15
local RANGE_EVERY = 0.2
local STEP_ASIDE = { "shortcutsBar", "friendlyTargetingBar", "hostileTargetingBar" }

local holder, body, cells, label
local comboCells = {}         -- L1, R1, L3, R3, Create, Options (Combo.lua)
local lastMix = 0
local FULL_EVERY = 0.5
local sinceFull = 0
local layer = 0
local active = false
local dirty = true
local sinceRange = 0
local btnToCell = {}          -- game button -> our cell (for press flash)
local hiddenBars = {}         -- game bar -> alpha the game last wanted
local settingAlpha = false
local alphaHooked = {}

local function isSecret(v)
    return type(issecretvalue) == "function" and issecretvalue(v) == true
end
local function plain(v) return v ~= nil and not isSecret(v) end

local function unit()
    local main = _G.GamepadMainActionBarFrame
    local u = type(main) == "table" and main.PageUnit
    if type(u) == "table" and type(u.actionBars) == "table" then return u, main end
end

local function padUI()
    local pad = _G.DaylightUI and _G.DaylightUI.Pad
    if pad and type(pad.On) == "function" then return pad.On() == true end
    return type(InputUtil) == "table" and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() == true
end

---------------------------------------------------------------------------
-- Which layer is held, which game bar shows it.
---------------------------------------------------------------------------
local function modKey(side)
    if side == "LT" then return GetBindingKey("GAMEPADLEFTMOD", 1) or "PADLTRIGGER" end
    return GetBindingKey("GAMEPADRIGHTMOD", 1) or "PADRTRIGGER"
end

local function heldLayer()
    local lt = IsKeyDown(modKey("LT")) == true
    local rt = IsKeyDown(modKey("RT")) == true
    if lt and rt then return 3 elseif lt then return 1 elseif rt then return 2 end
    return 0
end

-- An override bar (e.g. stance bar laid over the RT bar) wins; possess = false.
local function shownBar(u, bar)
    for _, over in ipairs(type(u.overrideBars) == "table" and u.overrideBars or {}) do
        if type(over) == "table" and type(over.IsBarActivelyOverridingActionBar) == "function" then
            local ok, on = pcall(over.IsBarActivelyOverridingActionBar, over, bar)
            if ok and on then
                if over == u.actionBars.possessBar then return false end
                return over
            end
        end
    end
    return bar
end

local function gameButton(bar, i)
    if type(bar.GetActionButtonByIndex) == "function" then
        local ok, b = pcall(bar.GetActionButtonByIndex, bar, i)
        if ok and type(b) == "table" then return b end
    end
    return type(bar.actionButtons) == "table" and bar.actionButtons[i] or nil
end

local function slotOf(b)
    local slot = b.action
    if not plain(slot) and b.GetAttribute then slot = b:GetAttribute("action") end
    if plain(slot) and type(slot) == "number" and slot > 0 then return slot end
end

-- The action slot behind game bar button i of a layer (0 none, 1 LT, 2 RT, 3 both).
-- Same lookup the compact bar paints from. Base bar first, the shown override second.
local function slotOrCalc(b)
    local slot = slotOf(b)
    if slot then return slot end
    for _, m in ipairs({ "CalculateAction", "GetPagedID" }) do
        if type(b[m]) == "function" then
            local ok, v = pcall(b[m], b)
            if ok and plain(v) and type(v) == "number" and v > 0 then return v end
        end
    end
end

function DP.BarSlot(l, i)
    local u = unit()
    local bar = u and u.actionBars[LAYER_BARS[l]]
    if type(bar) ~= "table" then return nil, "nobar" end
    -- the bar you see first (Shadowform, stances... lay their own bar over it)
    local shown = shownBar(u, bar)
    local b = type(shown) == "table" and gameButton(shown, i)
    local slot = b and slotOrCalc(b)
    if slot then return slot end
    b = gameButton(bar, i)
    slot = b and slotOrCalc(b)
    if slot then return slot end
    return nil, (b and "noslot" or "nobutton") .. " layer " .. l .. " button " .. i
end

-- /dpad probe [layer 0-3] [button 1-8]: what a game bar button knows about its slot.
DP.Command("probe", "show what a game bar button knows about its slot", function(rest)
    local l, i = string.match(rest or "", "(%d)%s+(%d)")
    l, i = tonumber(l) or 0, tonumber(i) or 1
    local u = unit()
    local bar = u and u.actionBars[LAYER_BARS[l]]
    if type(bar) ~= "table" then DP.Print("no bar") return end
    for tag, which in pairs({ base = bar, shown = shownBar(u, bar) }) do
        local b = type(which) == "table" and gameButton(which, i)
        if not b then DP.Print(tag .. ": no button") else
            local out = {}
            local function add(k, v)
                if isSecret(v) then v = "<secret>" end
                out[#out + 1] = k .. "=" .. tostring(v)
            end
            add("name", b.GetName and b:GetName())
            for k, v in pairs(b) do
                if type(k) == "string" and (type(v) == "number" or type(v) == "string" or type(v) == "boolean") then add(k, v) end
            end
            for _, a in ipairs({ "action", "actionpage", "type", "id", "index" }) do
                add("@" .. a, b.GetAttribute and b:GetAttribute(a))
            end
            for _, m in ipairs({ "CalculateAction", "GetPagedID", "GetActionID", "GetID", "GetAction" }) do
                if type(b[m]) == "function" then
                    local ok, v = pcall(b[m], b)
                    add(m .. "()", ok and v or "err")
                end
            end
            DP.Print(tag .. ": " .. table.concat(out, " "))
        end
    end
end)

local function vehicleLike()
    return (HasVehicleActionBar and HasVehicleActionBar() == true)
        or (HasOverrideActionBar and HasOverrideActionBar() == true)
end

---------------------------------------------------------------------------
-- Game bars: invisible while compact is on.
---------------------------------------------------------------------------
local function setBarAlpha(bar, a)
    settingAlpha = true
    pcall(bar.SetAlpha, bar, a)
    settingAlpha = false
end

-- The game's four layer bars, and its L1 / R1 target marks beside them.
local function gameParts(u)
    local list = {}
    for _, key in pairs(LAYER_BARS) do list[#list + 1] = u.actionBars[key] end
    list[#list + 1] = u.LeftClassAction
    list[#list + 1] = u.RightClassAction
    return list
end

-- The L1 / R1 target marks: the game animates their alpha, so hide them outright.
local MARKS = { "LeftShoulderIcon", "LeftShoulderBackground", "RightShoulderIcon", "RightShoulderBackground" }
local marksHidden, marksHooked = false, {}
local function hideMarks(u, on)
    marksHidden = on
    for _, k in ipairs(MARKS) do
        local t = u[k]
        if type(t) == "table" and t.Hide then
            if on and not marksHooked[t] then
                marksHooked[t] = true
                local function again(self) if marksHidden then self:Hide() end end
                hooksecurefunc(t, "Show", again)
                hooksecurefunc(t, "SetShown", again)
            end
            if on then t:Hide() else t:Show() end
        end
    end
end

local function hideGameBars(on)
    local u = unit()
    if not u then return end
    hideMarks(u, on)
    for _, bar in ipairs(gameParts(u)) do
        if type(bar) == "table" and bar.SetAlpha then
            if on then
                if hiddenBars[bar] == nil then
                    hiddenBars[bar] = bar:GetAlpha()
                    if not alphaHooked[bar] then
                        alphaHooked[bar] = true
                        hooksecurefunc(bar, "SetAlpha", function(self, a)
                            if settingAlpha then return end
                            if hiddenBars[self] ~= nil then
                                hiddenBars[self] = a
                                if a ~= 0 then setBarAlpha(self, 0) end
                            end
                        end)
                    end
                end
                setBarAlpha(bar, 0)
            elseif hiddenBars[bar] ~= nil then
                local a = hiddenBars[bar]
                hiddenBars[bar] = nil
                setBarAlpha(bar, plain(a) and a or 1)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Cells.
---------------------------------------------------------------------------
local function glyphAtlas(key)
    local U, V, S = InputIconTextureSetUtility, InputDeviceIconVariant, InputIconTextureState
    if type(U) ~= "table" or type(U.GetActiveInputIconButtonTextures) ~= "function" or type(S) ~= "table" then return nil end
    local ok, set = pcall(U.GetActiveInputIconButtonTextures, key, type(V) == "table" and V.NoShadow or nil)
    local atlas = ok and type(set) == "table" and set[S.Normal]
    if type(atlas) == "string" and atlas ~= "" then return atlas end
end

-- /dpad glyphs: what the game hands out for the button pictures (saved for a look).
local function setGlyph(tex, fs, key)
    local atlas = glyphAtlas(key)
    if DP.ARROW[key] then
        tex:SetTexture(DP.ARROW[key])
        tex:SetTexCoord(0, 1, 0, 1)
        tex:Show()
        fs:SetText("")
    elseif atlas then
        tex:SetAtlas(atlas)
        tex:Show()
        fs:SetText("")
    else
        tex:Hide()
        fs:SetText(GetBindingText(key, true) or key)
    end
end

---------------------------------------------------------------------------
-- The look of Daylight UI's own action buttons (its Action Bars look settings,
-- read live): a shell with the Daylight border around a cropped icon with a soft
-- inner shadow; face buttons round, the D-pad side square, as Daylight dresses the
-- game's controller bars; out of range / short of power fades the icon; a proc
-- lights the border in the accent; a press dips the icon. Own code, Daylight's media.
---------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\DaylightUI\\Media\\"
local SHADE, FADE, DIP, SWIPE_A = 0.55, 0.4, 1, 0.7

local function look()
    local API = DP.API
    if not (API and API.GetSetting) then return {} end
    local ok, L = pcall(API.GetSetting, "ActionBars", "look")
    return ok and type(L) == "table" and L or {}
end

local function px(frame, n)
    local _, h = GetPhysicalScreenSize()
    local sc = frame:GetEffectiveScale()
    if not h or h == 0 or not sc or sc == 0 then return n end
    return n * 768 / h / sc
end

local function cropOf()
    local S = _G.DaylightUI and _G.DaylightUI.Style
    local c = S and S.ICON_CROP
    if type(c) == "table" and #c == 4 then return c[1], c[2], c[3], c[4] end
    return 0.08, 0.92, 0.08, 0.92
end

local function rgb(c, fr, fg, fb)
    if type(c) == "table" then
        if type(c[1]) == "number" then return c[1], c[2], c[3] end
        if type(c.r) == "number" then return c.r, c.g, c.b end
    end
    return fr, fg, fb
end

local function restColors()
    local S = _G.DaylightUI and _G.DaylightUI.Style
    local b, n
    if S and S.RestColorsOf then
        local ok, x, y = pcall(S.RestColorsOf, nil, true)
        if ok then b, n = x, y end
    end
    b = b or (S and S.BORDER)
    n = n or (S and S.BAND)
    local br, bg, bb = rgb(b, 0, 0, 0)
    local nr, ng, nb = rgb(n, 0.72, 0.70, 0.66)
    return br, bg, bb, nr, ng, nb
end

local function borderPx(L)
    if L.borderStyle == "none" then return 0 end
    return type(L.border) == "number" and L.border or 3
end

-- (Re)dress a cell: after build, a resize or a scale change, and on StyleChanged.
local function dress(c)
    local L = look()
    local API = DP.API
    local T = px(c, borderPx(L))
    c.T = T
    if c.round then
        local file = MEDIA .. "shape-circle.png"
        c.mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        local br, bg, bb, nr, ng, nb = restColors()
        c.outer:SetTexture(file); c.outer:SetVertexColor(br, bg, bb, 1); c.outer:SetShown(T > 0)
        local band = px(c, 1)
        c.band:SetTexture(file); c.band:SetVertexColor(nr, ng, nb, 1)
        c.band:ClearAllPoints()
        c.band:SetPoint("TOPLEFT", band, -band); c.band:SetPoint("BOTTOMRIGHT", -band, band)
        c.band:SetShown((L.borderStyle == nil or L.borderStyle == "daylight") and T >= 3 * band)
        c.hole:SetTexture(MEDIA .. "shape-circle-hole.png", "CLAMPTOWHITE", "CLAMPTOWHITE")
        c.hole:ClearAllPoints()
        c.hole:SetPoint("TOPLEFT", T, -T); c.hole:SetPoint("BOTTOMRIGHT", -T, T)
        c.bg:SetTexture(file)
        local S = _G.DaylightUI and _G.DaylightUI.Style
        local r, g, b = rgb(S and S.BACKGROUND, 0.078, 0.078, 0.09)
        c.bg:SetVertexColor(r, g, b, S and S.BACKGROUND_ALPHA or 0.85)
        c.bg:ClearAllPoints()
        c.bg:SetPoint("TOPLEFT", T, -T); c.bg:SetPoint("BOTTOMRIGHT", -T, T)
        c.shadow:SetTexture(MEDIA .. "shape-circle-shadow.png")
        local e = (c:GetWidth() or CELL) * (128 / 96 - 1) / 2
        c.shadow:ClearAllPoints()
        c.shadow:SetPoint("TOPLEFT", -e, e); c.shadow:SetPoint("BOTTOMRIGHT", e, -e)
        c.shadow:SetShown(L.shadow ~= false)
        for _, cd in ipairs({ c.cd, c.chargeCd }) do
            cd:SetSwipeTexture(file)
            if cd.SetUseCircularEdge then cd:SetUseCircularEdge(true) end
        end
    elseif API and API.Skin then
        API.Skin(c, { borderPx = borderPx(L), noBevel = true, noBorder = L.borderStyle == "none" or nil,
            shadowAlpha = L.shadow == false and 0 or nil })
    end
    c.icon:ClearAllPoints()
    c.icon:SetPoint("TOPLEFT", T, -T)
    c.icon:SetPoint("BOTTOMRIGHT", -T, T)
    c.edge:ClearAllPoints()
    c.edge:SetPoint("TOPLEFT", -1, 1); c.edge:SetPoint("BOTTOMRIGHT", 1, -1)
end

local function setDip(c, on)
    local d = on and px(c, DIP) or 0
    local T = (c.T or 0) + d
    c.icon:ClearAllPoints()
    c.icon:SetPoint("TOPLEFT", T, -T)
    c.icon:SetPoint("BOTTOMRIGHT", -T, T)
    c.press:SetShown(on)
end

local function makeText(parent, size, justify)
    local API = DP.API
    if API and API.Text then return API.Text(parent, size, justify) end
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if justify then fs:SetJustifyH(justify) end
    return fs
end

local function makeCell(i, round)
    local c = CreateFrame("Frame", nil, body)
    c:SetSize(CELL, CELL)
    c.round = round
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetTexCoord(cropOf())
    if round then
        c.shadow = c:CreateTexture(nil, "BACKGROUND", nil, -8)
        c.shadow:SetVertexColor(0, 0, 0, 0.6)
        c.outer = c:CreateTexture(nil, "BORDER", nil, 0)
        c.outer:SetAllPoints()
        c.band = c:CreateTexture(nil, "BORDER", nil, 1)
        c.bg = c:CreateTexture(nil, "BORDER", nil, 2)
        c.hole = c:CreateMaskTexture()
        c.outer:AddMaskTexture(c.hole)
        c.band:AddMaskTexture(c.hole)
        c.mask = c:CreateMaskTexture()
        c.mask:SetAllPoints(c.icon)
        c.icon:AddMaskTexture(c.mask)
    end
    c.shade = c:CreateTexture(nil, "ARTWORK", nil, 2)
    c.shade:SetAllPoints(c.icon)
    c.shade:SetTexture(MEDIA .. "inner-shadow.png")
    c.shade:SetAlpha(SHADE)
    if round then c.shade:AddMaskTexture(c.mask) end
    c.cd = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
    c.cd:SetAllPoints(c.icon)
    c.cd:SetDrawEdge(false)
    c.cd:SetSwipeTexture("Interface\\Buttons\\WHITE8X8")
    c.cd:SetSwipeColor(0, 0, 0, SWIPE_A)
    c.cd:SetHideCountdownNumbers(false)
    c.chargeCd = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
    c.chargeCd:SetAllPoints(c.icon)
    c.chargeCd:SetDrawSwipe(false)
    local top = CreateFrame("Frame", nil, c)
    top:SetAllPoints()
    top:SetFrameLevel(c.cd:GetFrameLevel() + 2)
    local API = DP.API
    if API and API.Font and c.cd.GetCountdownFontString then
        local fs = c.cd:GetCountdownFontString()
        if fs then fs:SetFont(API.Font(), 14, "OUTLINE") end
    end
    c.count = makeText(top, "small", "RIGHT")
    c.count:SetPoint("BOTTOMRIGHT", -2, 3)
    c.glyph = top:CreateTexture(nil, "OVERLAY")
    c.glyph:SetSize(GLYPH, GLYPH)
    c.glyph:SetPoint("TOPRIGHT", 3, 3)
    c.glyphText = makeText(top, "tiny", "RIGHT")
    c.glyphText:SetPoint("TOPRIGHT", -2, -3)
    c.press = top:CreateTexture(nil, "OVERLAY")
    c.press:SetAllPoints(c.icon)
    c.press:SetColorTexture(0, 0, 0, 0.3)
    if round then c.press:AddMaskTexture(c.mask) end
    c.press:Hide()
    -- proc: the border in the accent
    c.edge = top:CreateTexture(nil, "OVERLAY", nil, -1)
    if round then
        c.edge:SetTexture(MEDIA .. "shape-circle.png")
        local hm = top:CreateMaskTexture()
        hm:SetTexture(MEDIA .. "shape-circle-hole.png", "CLAMPTOWHITE", "CLAMPTOWHITE")
        hm:SetPoint("TOPLEFT", c, "TOPLEFT", 3, -3); hm:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -3, 3)
        c.edge:AddMaskTexture(hm)
    else
        c.edgeSquare = true
    end
    c.edge:Hide()
    c.index = i
    dress(c)
    return c
end

-- The accent border of a proc. Square cells use four thin strips.
local function setEdge(c, on)
    local r, g, b = 1, 0.82, 0.25
    if DP.API and DP.API.Accent then r, g, b = DP.API.Accent() end
    if c.edgeSquare then
        if not c.strips then
            c.strips = {}
            local top = c.edge:GetParent()
            for k = 1, 4 do c.strips[k] = top:CreateTexture(nil, "OVERLAY", nil, -1) end
        end
        local w = math.max(c.T or 2, px(c, 2))
        local st = c.strips
        st[1]:ClearAllPoints(); st[1]:SetPoint("TOPLEFT"); st[1]:SetPoint("TOPRIGHT"); st[1]:SetHeight(w)
        st[2]:ClearAllPoints(); st[2]:SetPoint("BOTTOMLEFT"); st[2]:SetPoint("BOTTOMRIGHT"); st[2]:SetHeight(w)
        st[3]:ClearAllPoints(); st[3]:SetPoint("TOPLEFT"); st[3]:SetPoint("BOTTOMLEFT"); st[3]:SetWidth(w)
        st[4]:ClearAllPoints(); st[4]:SetPoint("TOPRIGHT"); st[4]:SetPoint("BOTTOMRIGHT"); st[4]:SetWidth(w)
        for _, t in ipairs(st) do t:SetColorTexture(r, g, b, 1); t:SetShown(on) end
    else
        c.edge:SetVertexColor(r, g, b, 1)
        c.edge:SetShown(on)
    end
end

-- Icon state: fades when out of range or short of power, gray when unusable.
local function setIconState(c, inRange, usable, noMana)
    if inRange == false or (not usable and noMana) then
        c.icon:SetVertexColor(1, 1, 1); c.icon:SetAlpha(FADE)
    elseif usable == false then
        c.icon:SetVertexColor(0.4, 0.4, 0.4); c.icon:SetAlpha(1)
    else
        c.icon:SetVertexColor(1, 1, 1); c.icon:SetAlpha(1)
    end
end

-- One row, like Daylight UI's action bars: L1 L3 | D-pad | face | R3 R1.
local ROW = { "PADLSHOULDER", "PADLSTICK", 1, 2, 3, 4, 5, 6, 7, 8, "PADRSTICK", "PADRSHOULDER" }
local function layout()
    local step = CELL + GAP
    holder:SetSize(#ROW * step - GAP, CELL)
    local byKey = {}
    for _, c in ipairs(comboCells) do byKey[c.comboKey] = c end
    for n, what in ipairs(ROW) do
        local c = type(what) == "number" and cells[what] or byKey[what]
        if c then
            c:ClearAllPoints()
            c:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", (n - 1) * step, 0)
        end
    end
end

local function refreshGlyphs()
    for i, c in ipairs(cells) do
        local key = GetBindingKey("GAMEPADACTIONBUTTON" .. i) or PAD_KEYS[i]
        setGlyph(c.glyph, c.glyphText, key)
    end
    for _, c in ipairs(comboCells) do setGlyph(c.glyph, c.glyphText, c.comboKey) end
end

local function build()
    if holder then return end
    holder = CreateFrame("Frame", "DaylightPadCompact", UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 120)
    holder:Hide()
    body = CreateFrame("Frame", nil, holder)
    body:SetAllPoints()
    cells = {}
    for i = 1, 8 do cells[i] = makeCell(i, false) end
    for _, key in ipairs({ "PADLSHOULDER", "PADRSHOULDER", "PADLSTICK", "PADRSTICK" }) do
        local c = makeCell(0, false)
        c.comboKey = key
        comboCells[#comboCells + 1] = c
    end
    layout()

    label = CreateFrame("Frame", nil, body)
    label:SetSize(80, 20)
    label:SetPoint("BOTTOM", holder, "TOP", 0, 4)
    label.a = label:CreateTexture(nil, "OVERLAY")
    label.a:SetSize(18, 18)
    label.b = label:CreateTexture(nil, "OVERLAY")
    label.b:SetSize(18, 18)
    label.plus = makeText(label, "small", "CENTER")
    label.plus:SetText("+")
    label.text = makeText(label, "small", "CENTER")
    label:Hide()

    refreshGlyphs()

    local me = DP.me
    -- Moved in /dui unlock like Daylight UI's own frames; its spot is saved in the profile.
    if me and me.RegisterMover then
        local ok, res = pcall(me.RegisterMover, holder, "compact", "Controller bar",
            { "BOTTOM", UIParent, "BOTTOM", 0, 120 })
        Compact.moved = ok and res == true
    end
    if me and me.RegisterFade then
        me.RegisterFade({ key = "compact", frames = function() return { holder } end })
    end
end

local function showLabel(l)
    if l == 0 then label:Hide() return end
    local keys = LAYER_KEYS[l]
    local a1, a2 = glyphAtlas(keys[1]), keys[2] and glyphAtlas(keys[2])
    label.a:ClearAllPoints(); label.b:ClearAllPoints(); label.plus:ClearAllPoints()
    label.text:SetText("")
    if a1 and (not keys[2] or a2) then
        label.a:SetAtlas(a1); label.a:Show()
        if keys[2] then
            label.plus:Show(); label.b:SetAtlas(a2); label.b:Show()
            label.plus:SetPoint("CENTER")
            label.a:SetPoint("RIGHT", label.plus, "LEFT", -2, 0)
            label.b:SetPoint("LEFT", label.plus, "RIGHT", 2, 0)
        else
            label.plus:Hide(); label.b:Hide()
            label.a:SetPoint("CENTER")
        end
    else
        label.a:Hide(); label.b:Hide(); label.plus:Hide()
        label.text:SetPoint("CENTER")
        label.text:SetText(({ "LT", "RT", "LT+RT" })[l])
    end
    label:Show()
end

---------------------------------------------------------------------------
-- Mirror one game button into one cell.
---------------------------------------------------------------------------
local function sweep(cd, on, start, length, modRate, getDuration, slot)
    if not on then cd:Clear() return end
    if plain(start) and plain(length) and (modRate == nil or plain(modRate)) then
        cd:SetCooldown(start, length, modRate)
    elseif getDuration and cd.SetCooldownFromDurationObject then
        local ok, d = pcall(getDuration, slot)
        if ok and d then cd:SetCooldownFromDurationObject(d) end
    end
end

local function spellOf(slot)
    local kind, id, sub = GetActionInfo(slot)
    if not plain(kind) or not plain(sub) and kind == "macro" then return nil end
    if kind == "spell" then return id end
    if kind == "macro" and sub == "spell" then return id end
end

local function paintCooldown(c, slot)
    local AB = C_ActionBar
    if not slot or type(GetActionTexture(slot)) == "nil" or type(AB) ~= "table" or not AB.GetActionCooldown then
        c.cd:Clear(); c.chargeCd:Clear()
        return
    end
    local info = AB.GetActionCooldown(slot)
    local on = type(info) == "table" and info.isActive == true
    sweep(c.cd, on, on and info.startTime, on and info.duration, on and info.modRate, AB.GetActionCooldownDuration, slot)
    local ch = AB.GetActionCharges and AB.GetActionCharges(slot)
    local chOn = type(ch) == "table" and ch.isActive == true
    sweep(c.chargeCd, chOn, chOn and ch.cooldownStartTime, chOn and ch.cooldownDuration, chOn and ch.chargeModRate,
        AB.GetActionChargeDuration, slot)
end

local function paintTint(c, slot)
    if not slot or type(GetActionTexture(slot)) == "nil" then return end
    local usable, noMana = IsUsableAction(slot)
    local inRange = IsActionInRange and IsActionInRange(slot)
    if isSecret(usable) or isSecret(noMana) or isSecret(inRange) then return end
    setIconState(c, inRange, usable, noMana)
end

local function paintProc(c, slot)
    local id = slot and spellOf(slot)
    local O = C_SpellActivationOverlay
    local on = plain(id) and type(O) == "table" and O.IsSpellOverlayed and O.IsSpellOverlayed(id) == true or false
    if c.proc ~= on then
        c.proc = on
        setEdge(c, on)
    end
end

-- Game actions with no slot (Jump, Interact, Back...): the game shows them on
-- the button's SpecialActionIcon. Copy that picture.
local function paintSpecial(c, b)
    local sp = b and b.SpecialActionIcon
    if type(sp) ~= "table" or not sp.IsShown or not sp:IsShown() then return false end
    local atlas = sp.GetAtlas and sp:GetAtlas()
    if plain(atlas) and type(atlas) == "string" and atlas ~= "" then
        c.icon:SetAtlas(atlas)
    else
        local tex = sp:GetTexture()
        if type(tex) == "nil" then return false end
        c.icon:SetTexture(tex)
        local ok, l, r, t, bt = pcall(sp.GetTexCoord, sp)
        if ok and plain(l) then c.icon:SetTexCoord(l, r, t, bt) end
    end
    c.icon:SetVertexColor(1, 1, 1); c.icon:SetAlpha(1)
    c.icon:Show()
    c.count:SetText("")
    c.cd:Clear(); c.chargeCd:Clear()
    if c.proc then c.proc = false; setEdge(c, false) end
    return true
end

local function paintCell(c, b)
    c.slot = b and slotOf(b) or nil
    if (not c.slot or type(GetActionTexture(c.slot)) == "nil") and paintSpecial(c, b) then
        c.slot = nil
        return
    end
    c.icon:SetTexCoord(cropOf())
    local slot = c.slot
    local tex = slot and GetActionTexture(slot)
    if type(tex) ~= "nil" then
        c.icon:SetTexture(tex)
        c.icon:Show()
        local AB = C_ActionBar
        local n = AB and AB.GetActionDisplayCount and AB.GetActionDisplayCount(slot)
        c.count:SetText(n or "")
    else
        c.icon:Hide()
        c.count:SetText("")
    end
    paintCooldown(c, slot)
    paintTint(c, slot)
    paintProc(c, slot)
end

-- What a combo key does for the mix held now: spell / item / macro / game command.
local function comboSpell(d)
    if d.spell then return d.spell end
    local name = d.macrotext and d.macrotext:match("^/cast%s+!?(.-)%s*$")
    if name and name ~= "" and not name:find("\n") then return name end
end

local function paintComboTint(c)
    local sp = c.spell
    if not sp or not C_Spell then return end
    local usable, noMana = C_Spell.IsSpellUsable and C_Spell.IsSpellUsable(sp)
    local inRange = C_Spell.IsSpellInRange and UnitExists("target") and C_Spell.IsSpellInRange(sp, "target")
    if isSecret(usable) or isSecret(noMana) or isSecret(inRange) then return end
    setIconState(c, inRange, usable, noMana)
end

local function paintCombo(c, Combo)
    local d = Combo.Get(c.comboKey, Combo.Held(c.comboKey))
    c.spell = d and not d.command and comboSpell(d) or nil
    c.icon:SetTexCoord(cropOf())
    c.icon:SetVertexColor(1, 1, 1); c.icon:SetAlpha(1)
    c.count:SetText("")
    c.cd:Clear(); c.chargeCd:Clear()
    if not d then c.icon:Hide() return end
    local tex = d.icon
    local itemID = d.item and tonumber(tostring(d.item):match("(%d+)"))
    if not tex and c.spell and C_Spell and C_Spell.GetSpellTexture then tex = C_Spell.GetSpellTexture(c.spell) end
    if not tex and itemID and C_Item and C_Item.GetItemIconByID then tex = C_Item.GetItemIconByID(itemID) end
    c.icon:SetTexture(tex or 134400)
    c.icon:Show()
    if c.spell and C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(c.spell)
        if type(info) == "table" then
            local on = info.isActive
            if on == nil or isSecret(on) then
                on = not plain(info.duration) or (type(info.duration) == "number" and info.duration > 0)
            end
            sweep(c.cd, on, info.startTime, info.duration, info.modRate, C_Spell.GetSpellCooldownDuration, c.spell)
        end
        local ch = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(c.spell)
        if type(ch) == "table" and plain(ch.maxCharges) and ch.maxCharges and ch.maxCharges > 1 and plain(ch.currentCharges) then
            c.count:SetText(ch.currentCharges)
        end
    elseif itemID and C_Item then
        local start, dur, enable = C_Item.GetItemCooldown and C_Item.GetItemCooldown(itemID)
        if plain(start) and plain(dur) then
            sweep(c.cd, enable and dur and dur > 0, start, dur)
        end
        local n = C_Item.GetItemCount and C_Item.GetItemCount(itemID)
        if plain(n) and n and n > 1 then c.count:SetText(n) end
    end
    paintComboTint(c)
end

local function refresh()
    dirty = false
    local u = unit()
    if not u then return end
    local bar = u.actionBars[LAYER_BARS[layer]]
    bar = type(bar) == "table" and shownBar(u, bar)
    wipe(btnToCell)
    for i, c in ipairs(cells) do
        local b = bar and gameButton(bar, i) or nil
        if b then btnToCell[b] = c end
        paintCell(c, b)
    end
    -- Square on the bare layer is ours while an enemy is targeted (Square.lua).
    local sq = DP.Square
    if layer == 0 and sq and sq.Active() then
        local c, icon = cells[5], sq.Icon()
        if icon then
            c.slot = nil
            c.icon:SetTexture(icon)
            c.icon:SetTexCoord(cropOf())
            c.icon:SetVertexColor(1, 1, 1)
            c.icon:Show()
            c.count:SetText("")
            c.cd:Clear(); c.chargeCd:Clear()
        end
    end
    local Combo = DP.Combo
    for _, c in ipairs(comboCells) do
        if Combo then paintCombo(c, Combo) else c.icon:Hide() end
    end
    showLabel(layer)
end

local function refreshRange()
    for _, c in ipairs(cells) do paintTint(c, c.slot) end
    for _, c in ipairs(comboCells) do paintComboTint(c) end
end

---------------------------------------------------------------------------
-- On / off.
---------------------------------------------------------------------------
local function wanted()
    if not DP.Setting("compact") or not padUI() then return false end
    local u, main = unit()
    if not (u and main:IsShown()) then return false end
    if vehicleLike() then return false end
    local top = u.actionBars.topBar
    if type(top) == "table" and shownBar(u, top) == false then return false end
    return true
end

---------------------------------------------------------------------------
-- One block: our bar sits exactly where the game draws its main cluster, at
-- its size. We only READ the game's frames: moving them from addon code
-- tainted the game's controller code (SetPreferredGamepadInteractTarget got
-- blocked). The game's shortcuts / target bars then show in the same spot.
---------------------------------------------------------------------------
local function uiCenter(f)
    local x, y = f:GetCenter()
    if not plain(x) or not plain(y) then return nil end
    local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return x * k - UIParent:GetWidth() / 2, y * k - UIParent:GetHeight() / 2
end

local function uiWidth(f)
    local w = f:GetWidth()
    if not plain(w) or w <= 0 then return nil end
    return w * f:GetEffectiveScale() / UIParent:GetEffectiveScale()
end

function Compact.ApplySize()
    if not holder then return end
    local sc = (tonumber(DP.Setting("compactSize")) or 115) / 100
    if math.abs(holder:GetScale() - sc) > 0.001 then
        holder:SetScale(sc)
        Compact.Redress()
    end
end

DP.Command("size", "controller bar size in percent, e.g. /dpad size 130", function(rest)
    local n = tonumber(rest)
    if not n then DP.Print("size is " .. tostring(DP.Setting("compactSize")) .. "%. /dpad size 130 to change.") return end
    DP.SetSetting("compactSize", math.max(50, math.min(250, n)))
    Compact.ApplySize()
end)

-- Border widths are in screen pixels: dress again after a scale or look change.
function Compact.Redress()
    if not cells then return end
    for _, c in ipairs(cells) do dress(c); if c.proc then setEdge(c, true) end end
    for _, c in ipairs(comboCells) do dress(c) end
end

function Compact.Follow()
    if Compact.moved then return end -- Daylight's mover places it
    if not active or layer ~= 0 then return end -- the top bar has its full size only with no trigger held
    local u = unit()
    local top = u and u.actionBars.topBar
    if type(top) ~= "table" then return end
    local tx, ty = uiCenter(top)
    if not tx then return end
    -- a row at the action bars' own size, where the game's controller bar sits
    local scale = holder:GetScale()
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", UIParent, "CENTER", tx / scale, ty / scale)
end

function Compact.AlignSoon()
    C_Timer.After(0.1, Compact.Follow)
end

function Compact.Update()
    if not DP.ready then return end
    if not holder then build() end
    local want = wanted()
    if want ~= active then
        active = want
        hideGameBars(want)
        holder:SetShown(want)
        if want then
            refreshGlyphs()
            C_Timer.After(0.5, function() dirty = true end)
            C_Timer.After(1.5, function() dirty = true end)
            Compact.AlignSoon()
        end
    end
    if active then dirty = true end
end

local function onUpdate(_, elapsed)
    if not active then return end
    local l = heldLayer()
    if l ~= layer then
        layer = l
        dirty = true
    end
    local mix = DP.Combo and DP.Combo.Held() or 0
    if mix ~= lastMix then
        lastMix = mix
        dirty = true
    end
    sinceFull = sinceFull + elapsed
    if sinceFull >= FULL_EVERY then
        sinceFull = 0
        dirty = true
        Compact.Follow()
    end
    if dirty then refresh() end
    -- L1 / R1: the game's shortcuts or target bars show in our spot, so our buttons step aside.
    local u = unit()
    local other = false
    for _, key in ipairs(STEP_ASIDE) do
        local bar = u and u.actionBars[key]
        if type(bar) == "table" and bar:IsVisible() and (bar:GetAlpha() or 0) > 0.05 then
            other = true
            break
        end
    end
    body:SetShown(not other)
    sinceRange = sinceRange + elapsed
    if sinceRange >= RANGE_EVERY then
        sinceRange = 0
        refreshRange()
    end
end

local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(self, elapsed)
    if not DP.perf then return onUpdate(self, elapsed) end
    local t0 = debugprofilestop()
    onUpdate(self, elapsed)
    DP.PerfAdd("compact frame update", debugprofilestop() - t0)
end)

local function markDirty() dirty = true end
for _, e in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_UPDATE_COOLDOWN", "ACTIONBAR_UPDATE_USABLE",
    "ACTIONBAR_UPDATE_STATE", "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED",
    "ACTIONBAR_PAGE_CHANGED", "UPDATE_SHAPESHIFT_FORM", "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",
    "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "PLAYER_TARGET_CHANGED", "UNIT_INVENTORY_CHANGED" }) do
    DP.On(e, markDirty)
end
-- State that can switch compact on/off.
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_BONUS_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR",
    "UPDATE_OVERRIDE_ACTIONBAR", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE",
    "INPUT_DEVICE_INTERFACE_TRANSITION", "UPDATE_BINDINGS", "GAME_PAD_ACTIVE_CHANGED" }) do
    DP.On(e, function() C_Timer.After(0, Compact.Update) end)
end
DP.On("UPDATE_BINDINGS", function() if holder then refreshGlyphs() end end)
-- The game picks the controller's picture set (PlayStation / Xbox) a few seconds after
-- login: take the pictures again then, and whenever the controller changes.
for _, e in ipairs({ "GAME_PAD_ACTIVE_CHANGED", "GAME_PAD_CONNECTED", "INPUT_DEVICE_INTERFACE_TRANSITION" }) do
    DP.On(e, function() C_Timer.After(0.5, function() if holder then refreshGlyphs() end end) end)
end
DP.On("PLAYER_ENTERING_WORLD", function()
    for _, t in ipairs({ 2, 5, 10, 20 }) do
        C_Timer.After(t, function() if holder then refreshGlyphs() end end)
    end
end)

-- Press flash, from the game's own restyle on each press.
local function hookPress()
    local util = _G.GamepadActionBarStyleUtil
    if Compact.pressHooked or type(util) ~= "table" or type(util.ApplyExtraButtonStyles) ~= "function" then return end
    Compact.pressHooked = true
    hooksecurefunc(util, "ApplyExtraButtonStyles", function(button, state)
        local c = btnToCell[button]
        if c then setDip(c, state == "PUSHED") end
    end)
end

-- Daylight finished loading this character (module OnEnable).
function DP.OnDaylightReady()
    DP.ready = true
    build()
    Compact.ApplySize()
    if DP.Party and DP.Party.OnDaylightReady then DP.Party.OnDaylightReady() end
    hookPress()
    local API = DP.API
    if API and API.On then
        API.On("SettingChanged", function(scope)
            if scope == "DaylightPad" then Compact.Update(); Compact.ApplySize() end
            if scope == "ActionBars" then C_Timer.After(0, Compact.Redress) end
        end, "DaylightPad")
        API.On("StyleChanged", function() C_Timer.After(0, Compact.Redress) end, "DaylightPad")
    end
    if DP.me and DP.me.AddOptionsGroup then
        DP.me.AddOptionsGroup("ActionBars.bars", {
            label = "Compact controller bar",
            items = {
                { type = "toggle", key = "compact", label = "Compact mode",
                  desc = "One action bar row that shows the layer you hold. Move it in /dui unlock.",
                  default = true },
                { type = "slider", key = "compactSize", label = "Size", min = 70, max = 200, step = 5, default = 115,
                  desc = "Size of the controller bar, in percent." },
            },
        })
    end
    Compact.Update()
end

DP.Command("compact", "turn compact mode on/off", function()
    DP.SetSetting("compact", not DP.Setting("compact"))
    DP.Print("compact mode " .. (DP.Setting("compact") and "on" or "off"))
    Compact.Update()
end)

DP.Command("debug", "print compact mode state", function()
    local u, main = unit()
    DP.Print(string.format("setting=%s padUI=%s bars=%s shown=%s vehicle=%s active=%s layer=%d",
        tostring(DP.Setting("compact")), tostring(padUI()), tostring(u ~= nil),
        tostring(main and main:IsShown()), tostring(vehicleLike()), tostring(active), heldLayer()))
    if not u then return end
    for l = 0, 3 do
        local bar = u.actionBars[LAYER_BARS[l]]
        local shown = type(bar) == "table" and shownBar(u, bar)
        local slots = {}
        for i = 1, 8 do
            local b = shown and gameButton(shown, i)
            slots[i] = tostring(b and slotOf(b) or "-")
        end
        DP.Print(string.format("  %s%s: %s", LAYER_BARS[l], (shown and shown ~= bar) and " (override)" or "",
            table.concat(slots, " ")))
    end
end)

-- /dpad watch: print every game controller bar / single button that shows or hides.
local watching, watchHooked = false, {}
DP.Command("watch", "print game controller bars as they show/hide (toggle)", function()
    local u = unit()
    if not u then DP.Print("no controller bars (controller mode off?)") return end
    watching = not watching
    DP.Print("watch " .. (watching and "on - now press L1 / R1 / both" or "off"))
    if not watching then return end
    local function watch(name, f)
        if type(f) ~= "table" or not f.HookScript or watchHooked[f] then return end
        watchHooked[f] = true
        local function say(what)
            if not watching then return end
            local n = type(f.actionButtons) == "table" and #f.actionButtons or 0
            DP.Print(string.format("%s %s (buttons: %d)", name, what, n))
        end
        f:HookScript("OnShow", function() say("SHOWN") end)
        f:HookScript("OnHide", function() say("hidden") end)
    end
    for key, bar in pairs(u.actionBars) do watch("actionBars." .. tostring(key), bar) end
    for key, v in pairs(u) do
        if type(v) == "table" and v.GetObjectType and key ~= "actionBars" then watch("PageUnit." .. tostring(key), v) end
    end
end)

-- /dpad dump <1-8> [layer 0-3]: list what the game draws on one of its controller buttons.
DP.Command("dump", "list the pictures on a game button: /dpad dump <1-8> [layer 0-3]", function(rest)
    local i, l = string.match(rest or "", "^(%d)%s*(%d?)")
    i, l = tonumber(i), tonumber(l) or 0
    local u = unit()
    local bar = u and u.actionBars[LAYER_BARS[l] or "topBar"]
    local b = bar and i and gameButton(shownBar(u, bar) or bar, i)
    if not b then DP.Print("usage: /dpad dump <1-8> [layer 0-3]") return end
    DP.Print(string.format("%s button %d: name=%s slot=%s", LAYER_BARS[l], i, tostring(b:GetName()), tostring(slotOf(b))))
    local seen = {}
    local function say(tag, r)
        if seen[r] then return end
        seen[r] = true
        local atlas = r.GetAtlas and r:GetAtlas()
        local tex = r.GetTexture and r:GetTexture()
        DP.Print(string.format("  %s shown=%s alpha=%.2f atlas=%s tex=%s", tag, tostring(r:IsShown()),
            r:GetAlpha() or 0, tostring(atlas), tostring(tex)))
    end
    for key, v in pairs(b) do
        if type(v) == "table" and v.GetObjectType and v:GetObjectType() == "Texture" then say("." .. tostring(key), v) end
    end
    for _, r in ipairs({ b:GetRegions() }) do
        if r:GetObjectType() == "Texture" then say("region " .. tostring(r:GetDebugName() or "?"), r) end
    end
    for _, child in ipairs({ b:GetChildren() }) do
        for key, v in pairs(child) do
            if type(v) == "table" and v.GetObjectType and v:GetObjectType() == "Texture" then
                say("child." .. tostring(key), v)
            end
        end
    end
end)



-- (diag, temporary) the game's L1 / R1 targeting bars, read while the shoulder is held.
do
    local done = {}
    local function dumpBar(tag, bar)
        local out = DP.char.diag2 or {}
        local function add(s) out[#out + 1] = s end
        add(string.format("%s %s vis=%s a=%.2f", tag, tostring(bar.GetObjectType and bar:GetObjectType()), tostring(bar:IsVisible()), bar:GetAlpha()))
        for k, v in pairs(bar) do
            if type(k) == "string" then
                if type(v) == "table" and type(v.GetObjectType) == "function" then
                    local x, y = v:GetCenter()
                    add(string.format("  .%s %s vis=%s at=%s,%s", k, v:GetObjectType(), tostring(v:IsVisible()), tostring(x and math.floor(x)), tostring(y and math.floor(y))))
                elseif type(v) ~= "function" and type(v) ~= "table" then
                    add("  ." .. k .. "=" .. tostring(v))
                elseif type(v) == "table" then
                    add("  ." .. k .. " table n=" .. #v)
                end
            end
        end
        local btns = bar.actionButtons or (bar.GetActionButtons and bar:GetActionButtons())
        if type(btns) == "table" then
            for i, b in pairs(btns) do
                local tex = b.icon and b.icon.GetTexture and b.icon:GetTexture()
                local atlas = b.icon and b.icon.GetAtlas and b.icon:GetAtlas()
                add(string.format("  btn%s action=%s type=%s cmd=%s binding=%s icon=%s atlas=%s vis=%s", tostring(i),
                    tostring(b.action or (b.GetAttribute and b:GetAttribute("action"))), tostring(b.GetAttribute and b:GetAttribute("type")),
                    tostring(b.commandName or b.bindingAction), tostring(b.buttonBinding or b.keyBinding), tostring(tex), tostring(atlas), tostring(b:IsVisible())))
            end
        end
        DP.char.diag2 = out
    end
    CreateFrame("Frame"):SetScript("OnUpdate", function()
        local u = unit()
        if not u or not DP.char then return end
        for key, name in pairs({ PADLSHOULDER = "FriendlyTargetingActionBar", PADRSHOULDER = "HostileTargetingActionBar" }) do
            if not done[key] and IsKeyDown(key) == true then
                done[key] = true
                C_Timer.After(0.4, function() if u[name] then dumpBar(name, u[name]) end end)
            end
        end
    end)
end
