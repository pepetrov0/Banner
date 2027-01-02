-- Banner: configuration window (WotLK 3.3.5 API)
Banner = Banner or {}
local B = Banner

local counter = 0
local function UName(prefix)
    counter = counter + 1
    return "BannerUI" .. prefix .. counter
end

local function ClassColored(token, text)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
    if not c then return text end
    return format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, text)
end

-- 3.3.5 UIDropDownMenu helpers (argument orders differ between patches, so
-- width and text are set directly on the template's child regions)
local function SetDDWidth(dd, w)
    local n = dd:GetName()
    _G[n .. "Middle"]:SetWidth(w)
    dd:SetWidth(w + 50)
    _G[n .. "Text"]:SetWidth(w - 25)
    dd.noResize = 1
end

local function SetDDText(dd, text)
    _G[dd:GetName() .. "Text"]:SetText(text)
end

local function MenuLevel(a, b)
    if type(a) == "number" then return a end
    return b or UIDROPDOWNMENU_MENU_LEVEL or 1
end

local function Summarize(list, empty)
    if #list == 0 then return empty end
    local s = table.concat(list, ", ")
    if #s > 30 then s = #list .. " selected" end
    return s
end

------------------------------------------------------------------------
-- Dropdown menu builders
------------------------------------------------------------------------
local function InstanceInit(a, b)
    local level = MenuLevel(a, b)
    local db = B.db
    if level == 1 then
        UIDropDownMenu_AddButton({
            text = "Clear", notCheckable = 1,
            func = function() wipe(db.instances); CloseDropDownMenus(); B:RefreshAll() end,
        }, level)
        local exp
        for i, raid in ipairs(B.RAIDS) do
            if raid.exp and raid.exp ~= exp then
                exp = raid.exp
                UIDropDownMenu_AddButton({ text = exp, isTitle = 1, notCheckable = 1 }, level)
            end
            UIDropDownMenu_AddButton({
                text = raid.name, hasArrow = 1, notCheckable = 1, value = i,
            }, level)
        end
    else
        local raid = B.RAIDS[UIDROPDOWNMENU_MENU_VALUE]
        if not raid then return end
        for _, v in ipairs(raid.variants) do
            local key = v.key
            UIDropDownMenu_AddButton({
                text = v.label,
                checked = db.instances[key] and 1 or nil,
                func = function()
                    -- single selection: picking one replaces any other; picking it again clears it
                    local was = db.instances[key]
                    wipe(db.instances)
                    if not was then db.instances[key] = true end
                    CloseDropDownMenus()
                    B:UpdateTexts()
                end,
            }, level)
        end
    end
end

------------------------------------------------------------------------
-- Widget helpers
------------------------------------------------------------------------
local function MakeLabel(parent, text, x, y, font)
    local fs = parent:CreateFontString(nil, "ARTWORK", font or "GameFontNormal")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

local function MakeEdit(parent, x, y, w, numeric)
    local e = CreateFrame("EditBox", UName("Edit"), parent, "InputBoxTemplate")
    e:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    e:SetWidth(w)
    e:SetHeight(20)
    e:SetAutoFocus(false)
    if numeric then
        e:SetNumeric(true)
        e:SetMaxLetters(5)
    end
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return e
end

------------------------------------------------------------------------
-- Vanilla window shell (the art used by the Character / Skills windows)
------------------------------------------------------------------------
local WIN_W, WIN_H = 338, 425
-- ElvUI has no frame art to fit inside and uses a wider font, so it gets more room
local ROOMY_W, ROOMY_H = 30, 30
local DOC = "Interface\\PaperDollInfoFrame\\"

B.windows = {}

-- The frame covers only the visible window; the 384x512 art overhangs it, so
-- the ElvUI skin can template the frame itself. Widgets go on f.body.
function B:MakeWindow(name, parent, titleText, icon, bottom, wider)
    wider = wider or 0
    local f = CreateFrame("Frame", name, parent)
    self.roomy = self:GetSkinModule() ~= nil
    self.extraW = self.roomy and ROOMY_W or 0
    self.extraH = self.roomy and ROOMY_H or 0
    local width, height = WIN_W + self.extraW + wider, WIN_H + self.extraH
    f:SetWidth(width)
    f:SetHeight(height)
    f:EnableMouse(true)

    f.portrait = f:CreateTexture(nil, "BACKGROUND")
    f.portrait:SetWidth(60)
    f.portrait:SetHeight(60)
    f.portrait:SetPoint("TOPLEFT", f, "TOPLEFT", -5, 7)
    SetPortraitToTexture(f.portrait, icon)

    f.art = {}
    for _, a in ipairs({
        { DOC .. "UI-Character-General-TopLeft",  -10,   12, 256 },
        { DOC .. "UI-Character-General-TopRight", 246 + wider,   12, 128 },
        { DOC .. bottom .. "Left",                -10, -244, 256 },
        { DOC .. bottom .. "Right",               246 + wider, -244, 128 },
    }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetTexture(a[1])
        t:SetWidth(a[4])
        t:SetHeight(256)
        t:SetPoint("TOPLEFT", f, "TOPLEFT", a[2], a[3])
        f.art[#f.art + 1] = t
    end
    if wider > 0 then -- fill the gap with a plain strip of the left art (stretching it would squash the portrait)
        for _, a in ipairs({ { "UI-Character-General-TopLeft", 12 }, { bottom .. "Left", -244 } }) do
            local t = f:CreateTexture(nil, "BORDER")
            t:SetTexture(DOC .. a[1])
            t:SetTexCoord(0.78, 0.94, 0, 1)
            t:SetWidth(wider)
            t:SetHeight(256)
            t:SetPoint("TOPLEFT", f, "TOPLEFT", 246, a[2])
            f.art[#f.art + 1] = t
        end
    end

    f.title = f:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    f.title:SetPoint("CENTER", f, "TOPLEFT", 186 + wider / 2, -12)
    f.title:SetText(titleText)

    f.close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.close:SetPoint("CENTER", f, "TOPLEFT", 328 + wider, -12)

    f.body = CreateFrame("Frame", nil, f)
    f.body:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.body:SetWidth(width)
    f.body:SetHeight(height)

    self.windows[#self.windows + 1] = f
    return f
end

-- Open a side panel on the right of the main window, or on the left if there is no room
function B:DockPanel(p)
    local f = self.frame
    local gap = self.skinned and 2 or 10 -- the vanilla portrait overhangs the left edge
    local right, left, screen = f:GetRight(), f:GetLeft(), UIParent:GetRight()
    p:ClearAllPoints()
    if right and left and screen and right + f:GetWidth() + gap > screen and left - f:GetWidth() - gap > 0 then
        p:SetPoint("TOPRIGHT", f, "TOPLEFT", -gap, 0)
    else
        p:SetPoint("TOPLEFT", f, "TOPRIGHT", gap, 0)
    end
end

-- Horizontal room the main window (plus any open side panel) takes in the panel layout
function B:PanelWidth()
    local width = self.frame:GetWidth() + 34
    for _, p in ipairs({ self.specPanel, self.chanPanel, self.inboxPanel }) do
        if p:IsShown() then width = width + p:GetWidth() + (self.skinned and 2 or 10) end
    end
    return width
end

-- Make neighbouring windows move over when a side panel opens or closes
function B:UpdatePanelWidth()
    local f = self.frame
    if not f:IsShown() then return end -- main window is closing; fixed up on the next toggle
    local width = self:PanelWidth()
    if f:GetAttribute("UIPanelLayout-width") == width then return end
    f:SetAttribute("UIPanelLayout-width", width)
    UpdateUIPanelPositions(f)
end

-- 3.3.5 can leave children beneath their parent: take the leader's strata and level (one up
-- if it is the parent) and restack them all. leader == frame restacks in place.
local function Follow(frame, leader)
    local function Place(f, strata, level)
        local old, children, offsets = f:GetFrameLevel(), { f:GetChildren() }, {}
        for i, child in ipairs(children) do -- read before moving anything
            offsets[i] = child:GetFrameLevel() - old
            -- backdrops (ElvUI's, or marked .below) belong underneath
            if child ~= f.backdrop and not child.below then offsets[i] = math.max(offsets[i], 1) end
        end
        f:SetFrameStrata(strata)
        f:SetFrameLevel(level)
        for i, child in ipairs(children) do Place(child, strata, math.max(level + offsets[i], 0)) end
    end
    local strata, level = leader:GetFrameStrata(), leader:GetFrameLevel()
    if leader ~= frame then -- above everything in the leader's window, not only its panel
        local function Top(f)
            for _, child in ipairs({ f:GetChildren() }) do
                if child ~= frame and child:IsShown() and child:GetFrameStrata() == strata then
                    level = math.max(level, child:GetFrameLevel())
                    Top(child)
                end
            end
        end
        Top(leader)
        level = level + 1
    end
    Place(frame, strata, level)
end

------------------------------------------------------------------------
-- Main window
------------------------------------------------------------------------
function B:CreateUI()
    if self.frame then return end
    local db = self.db

    local icon = UnitFactionGroup("player") == "Horde" and "INV_BannerPVP_01" or "INV_BannerPVP_02"
    local f = self:MakeWindow("BannerFrame", UIParent, "Banner",
        "Interface\\Icons\\" .. icon, "SkillFrame-Bot")
    f:SetToplevel(true)
    f:Hide()
    self.frame = f
    -- Managed by Blizzard's panel layout, like the character and talent windows (Esc closes it too).
    -- The offsets and width mimic a 384px vanilla window, whose visible art starts at (11, -12).
    UIPanelWindows["BannerFrame"] = { area = "left", pushable = 5, whileDead = 1,
        xoffset = 11, yoffset = -12, width = self:PanelWidth() }
    local body = f.body
    local w = self.roomy and 24 or 0       -- extra width for stretching widgets
    local g = self.roomy and 3 or 0        -- extra gap per form row
    local low = self.extraH                -- extra offset of the bottom bar
    local function r(n) return self.roomy and n or 0 end

    local function MakeButton(x, y, w, h, onClick)
        local btn = CreateFrame("Button", UName("Btn"), body, "UIPanelButtonTemplate2")
        btn:SetPoint("TOPLEFT", body, "TOPLEFT", x, y)
        btn:SetWidth(w)
        btn:SetHeight(h)
        btn:SetScript("OnClick", onClick)
        return btn
    end
    local function Bind(box, key, numeric)
        box:SetScript("OnTextChanged", function(e)
            if B.refreshing then return end
            if numeric then db[key] = tonumber(e:GetText()) or 0 else db[key] = e:GetText() end
            B:UpdateTexts()
        end)
        return box
    end

    -- Who you need ------------------------------------------------------------
    MakeLabel(body, "Raid", 22, -74)
    self.ddInst = CreateFrame("Frame", UName("DD"), body, "UIDropDownMenuTemplate")
    self.ddInst:SetPoint("TOPLEFT", body, "TOPLEFT", 72, -68)
    SetDDWidth(self.ddInst, 110)
    UIDropDownMenu_Initialize(self.ddInst, InstanceInit, nil, 1)
    self.textBox = Bind(MakeEdit(body, 224, -70, 98 + w), "instanceText")
    self.textBox:SetMaxLetters(60)

    MakeLabel(body, "Specs", 22, -100 - g)
    self.specBtn = MakeButton(91, -95 - g, 232 + w, 22, function() B:ToggleSpecPanel() end)

    MakeLabel(body, "Min GS", 22, -124 - 2 * g)
    self.gsBox = Bind(MakeEdit(body, 96, -120 - 2 * g, 50, true), "minGS", true)

    MakeLabel(body, "Reserves", 22, -148 - 3 * g)
    self.resBox = Bind(MakeEdit(body, 96, -144 - 3 * g, 226 + w), "reserves")

    MakeLabel(body, "Note", 22, -172 - 4 * g)
    self.noteBox = Bind(MakeEdit(body, 96, -168 - 4 * g, 226 + w), "note")

    local rule = body:CreateTexture(nil, "ARTWORK")
    rule:SetTexture(1, 0.82, 0, 0.25)
    rule:SetPoint("TOPLEFT", body, "TOPLEFT", 22, -194 - r(14))
    rule:SetWidth(301 + w)
    rule:SetHeight(1)

    -- Where and how often -----------------------------------------------------
    MakeLabel(body, "Channels", 22, -207 - r(16))
    self.chanBtn = MakeButton(91, -202 - r(16), 232 + w, 22, function() B:ToggleChannelPanel() end)

    -- Result ------------------------------------------------------------------
    MakeLabel(body, "Message", 22, -238 - r(19))

    local pv = CreateFrame("Frame", nil, body)
    pv:SetPoint("TOPLEFT", body, "TOPLEFT", 20, -256 - r(19))
    pv:SetWidth(303 + w)
    pv:SetHeight(136 + r(9))
    pv:SetBackdrop({
        bgFile   = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    pv:SetBackdropColor(0, 0, 0, 0.6)
    self.previewFrame = pv
    local pt = pv:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    pt:SetPoint("TOPLEFT", pv, "TOPLEFT", 7, -7)
    pt:SetPoint("BOTTOMRIGHT", pv, "BOTTOMRIGHT", -7, 6)
    pt:SetJustifyH("LEFT")
    pt:SetJustifyV("TOP")
    self.preview = pt

    -- Bottom bar: status in the long strip, Start/Stop in the button slot -----
    self.status = MakeLabel(body, "", 22, -404 - low, "GameFontHighlightSmall")
    self.status:SetWidth(150 + w) -- leave room for the Inbox button
    self.status:SetHeight(12)
    self.status:SetJustifyH("LEFT")
    self.startBtn = MakeButton(253 + w, -398 - low, 78, 22, function()
        if B.running then B:Stop() else B:Start() end
    end)
    self.inboxBtn = MakeButton(177 + w, -398 - low, 72, 22, function() B:ToggleInboxPanel() end)

    f:SetScript("OnShow", function()
        PlaySound("igCharacterInfoOpen")
        BannerLFDTab:SetChecked(1)
        B:RefreshUI()
    end)
    f:SetScript("OnHide", function()
        PlaySound("igCharacterInfoClose")
        BannerLFDTab:SetChecked(nil)
    end)

    if self.CreateSpecPanel then self:CreateSpecPanel() end
    if self.CreateChannelPanel then self:CreateChannelPanel() end
    if self.CreateInboxPanel then self:CreateInboxPanel() end
    if self.SkinUI then self:SkinUI() end

    for _, p in ipairs({ self.specPanel, self.chanPanel, self.inboxPanel }) do
        p:HookScript("OnShow", function() B:UpdatePanelWidth() end)
        p:HookScript("OnHide", function() B:UpdatePanelWidth() end)
    end
    f:HookScript("OnShow", function(self) Follow(self, LFDParentFrame) end)
end

------------------------------------------------------------------------
-- Refresh
------------------------------------------------------------------------
function B:UpdateTexts()
    if not self.frame then return end
    local db = self.db

    SetDDText(self.ddInst, Summarize(self:GetSelectedInstances(), "None"))

    local specLabels = self:CountSelectedSpecs() > 0 and self:GetSelectedSpecLabels() or {}
    self.specBtn:SetText(Summarize(specLabels, "None selected"))

    local chans = {}
    for _, display in pairs(db.channels) do chans[#chans + 1] = display end
    table.sort(chans)
    for i = #self.CHAT_TYPES, 1, -1 do
        local c = self.CHAT_TYPES[i]
        if db.chat[c.type] then table.insert(chans, 1, c.name) end
    end
    self.chanBtn:SetText(Summarize(chans, "None selected"))

    local lines = self:BuildMessage()
    self.preview:SetText(table.concat(lines, "\n"))

    if self.RefreshSpecPanel then self:RefreshSpecPanel() end
    if self.RefreshInbox then self:RefreshInbox() end
    if self.chanPanel and self.chanPanel:IsShown() then self:RefreshChannelPanel() end
end

function B:RefreshUI()
    if not self.frame then return end
    local db = self.db

    self.refreshing = true
    self.gsBox:SetText(tostring(db.minGS or 0))
    self.resBox:SetText(db.reserves or "")
    self.noteBox:SetText(db.note or "")
    self.textBox:SetText(db.instanceText or "")
    self.refreshing = false

    self:UpdateTexts()
    self:UpdateStatus()
end

function B:UpdateStatus()
    local f = self.frame
    if not f or not f:IsShown() then return end

    local txt
    if self.running then
        if #self.queue > 0 then
            txt = format("|cff00ff00Broadcasting|r - sending (%d queued)", #self.queue)
        else
            local left = math.max(0, math.ceil(self.nextSend - GetTime()))
            txt = format("|cff00ff00Broadcasting|r - next post in %ds", left)
        end
    else
        txt = "|cffff4040Stopped|r"
    end
    self.status:SetText(txt)
    self.startBtn:SetText(self.running and "Stop" or "Start")
end

function B:ToggleUI()
    self:CreateUI()
    if self.frame:IsShown() then HideUIPanel(self.frame) else ShowUIPanel(self.frame) end
end

-- Side tab on the dungeon finder; only one of Banner / Group Gazette is docked at a time
local tab = CreateFrame("CheckButton", "BannerLFDTab", LFDParentFrame)
tab:SetWidth(32)
tab:SetHeight(32)
tab:SetPoint("TOPLEFT", LFDParentFrame, "TOPRIGHT", -2, -100)
local bg = tab:CreateTexture(nil, "BACKGROUND")
bg:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
bg:SetWidth(64)
bg:SetHeight(64)
bg:SetPoint("TOPLEFT", tab, "TOPLEFT", -3, 11)
tab:SetNormalTexture("Interface\\Icons\\INV_BannerPVP_02")
tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
tab:SetCheckedTexture("Interface\\Buttons\\CheckButtonHilight")
tab:GetCheckedTexture():SetBlendMode("ADD")
tab:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Banner")
end)
tab:SetScript("OnLeave", function() GameTooltip:Hide() end)
tab:SetScript("OnClick", function()
    PlaySound("igCharacterInfoTab")
    if B.frame and B.frame:IsShown() then return HideUIPanel(B.frame) end
    B:CreateUI()
    HideUIPanel(GroupGazetteFrame)
    B.switching = true -- closing the finder must not close Banner
    HideUIPanel(LFDParentFrame)
    B.switching = nil
    ShowUIPanel(B.frame)
    tab:SetChecked(B.frame:IsShown())
end)

LFDParentFrame:HookScript("OnShow", function(self)
    if not self.sideTabs then -- once, shared with the other addon: make docked panels clear the tabs
        self.sideTabs = true
        self:SetAttribute("UIPanelLayout-width", (self:GetAttribute("UIPanelLayout-width") or self:GetWidth()) + 34)
        UpdateUIPanelPositions(self)
    end
    if UnitFactionGroup("player") == "Horde" then tab:GetNormalTexture():SetTexture("Interface\\Icons\\INV_BannerPVP_01") end
    -- skinned late so ElvUI is ready
    if not tab.skinned and B:GetSkinModule() and tab.SetTemplate then
        tab.skinned = true
        bg:Hide()
        local p, rel, rp, x, y = tab:GetPoint()
        if rel == LFDParentFrame then tab:SetPoint(p, rel, rp, x - 1, y) end -- close the 1px gap to ElvUI's backdrop (Gazette follows Banner)
        tab:StyleButton(nil, true) -- flat hover/checked, like ElvUI's spellbook tabs
        tab:SetTemplate("Default", true)
        local t = tab:GetNormalTexture()
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t:SetInside() -- same inset as ElvUI's spellbook tabs
    end
end)

LFDParentFrame:HookScript("OnHide", function()
    if B.frame and not B.switching then HideUIPanel(B.frame) end
end)
