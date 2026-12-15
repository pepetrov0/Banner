-- Banner: class + spec checkbox grid (side panel next to the main window)
Banner = Banner or {}
local B = Banner

local ROW_H        = 26
local CLASS_COL_W  = 88
local GRID_X       = 16
local GRID_Y       = -100

local counter = 0
local function UName(prefix)
    counter = counter + 1
    return "BannerSpec" .. prefix .. counter
end

local function MakeCheck(parent, x, y, label, colWidth, r, g, b)
    local cb = CreateFrame("CheckButton", UName("Chk"), parent, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    cb:SetWidth(20)
    cb:SetHeight(20)
    -- keep the clickable label area inside this cell so neighbours don't overlap
    cb:SetHitRectInsets(0, -(colWidth - 22), 0, 0)
    local text = _G[cb:GetName() .. "Text"]
    text:SetFontObject(GameFontHighlightSmall)
    text:SetText(label)
    if r then text:SetTextColor(r, g, b) end
    return cb
end

local function Tooltip(frame, title, line)
    frame:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        if line then GameTooltip:AddLine(line, 1, 1, 1) end
        GameTooltip:Show()
    end)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local WIDER = 150

-- Roster counts: class token -> n, spec key -> n (only players whose spec was inspected)
B.specSeen = {} -- [guid] = specKey

local function SpecOf(inspect)
    local best, points = nil, 0
    for i = 1, 3 do
        local _, _, p = GetTalentTabInfo(i, inspect)
        if p and p > points then best, points = i, p end
    end
    return best
end

local function SpecKey(token, tab)
    if token == "DRUID" then tab = (tab == 3 and 4) or (tab ~= 2 and tab) or nil end -- Bear/Cat share one tree
    local s = tab and B.SPECS_BY_CLASS[token][tab]
    return s and s.key
end

-- Unit ids built once; Roster() fills `units` with the live ones (no per-tick strings or closures)
local RAID, PARTY = {}, {}
for i = 1, 40 do RAID[i] = "raid" .. i end
for i = 1, 4 do PARTY[i] = "party" .. i end
local units = {}
local function Roster()
    wipe(units)
    units[1] = "player"
    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do
            if not UnitIsUnit(RAID[i], "player") then units[#units + 1] = RAID[i] end
        end
    else
        for i = 1, GetNumPartyMembers() do units[#units + 1] = PARTY[i] end
    end
    return units
end

-- Inspect data belongs to whoever was inspected LAST, by us or by another addon (ElvUI tooltips do it
-- on hover), so every NotifyInspect is recorded and the result is credited to that player.
local pending, pendingAge
local lastGuid, lastToken
hooksecurefunc("NotifyInspect", function(u)
    lastGuid = UnitGUID(u)
    lastToken = select(2, UnitClass(u))
end)

local function InGroup(guid)
    for _, u in ipairs(Roster()) do
        if UnitGUID(u) == guid then return true end
    end
end

local function InspectNext()
    if pending or (InspectFrame and InspectFrame:IsShown()) then return end
    for _, u in ipairs(Roster()) do
        local guid = UnitGUID(u)
        -- nil = never inspected; false = inspected with no usable spec, not retried
        if guid and B.specSeen[guid] == nil and u ~= "player" and CanInspect(u) and CheckInteractDistance(u, 1) then
            pending, pendingAge = guid, 0
            NotifyInspect(u)
            return
        end
    end
end

local function SeeSelf()
    local _, token = UnitClass("player")
    B.specSeen[UnitGUID("player")] = SpecKey(token, SpecOf(false)) or false
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("INSPECT_TALENT_READY")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:RegisterEvent("PARTY_MEMBERS_CHANGED")
ev:SetScript("OnEvent", function(_, event)
    if event == "INSPECT_TALENT_READY" and lastGuid then
        if lastGuid == pending then pending = nil end
        if InGroup(lastGuid) then
            B.specSeen[lastGuid] = SpecKey(lastToken, SpecOf(true)) or false
        end
    end
    if B.specPanel and B.specPanel:IsShown() then B:RefreshSpecPanel() end
end)

-- Runs only while the panel is shown (set as the panel's own OnUpdate); results refresh via events
local acc = 0
local function PanelTick(_, elapsed)
    acc = acc + elapsed
    if acc < 1.5 then return end
    acc = 0
    if pending then
        pendingAge = pendingAge + 1.5
        if pendingAge > 4 then pending = nil end -- another addon's inspect overrode ours; try again
    end
    InspectNext()
end

function B:CreateSpecPanel()
    if self.specPanel or not self.frame then return end
    local db = self.db

    local p = self:MakeWindow("BannerSpecPanel", self.frame, "Classes & Specs",
        "Interface\\Icons\\INV_Misc_GroupLooking", "UI-Character-General-Bottom", WIDER)
    p:Hide()
    p:SetScript("OnShow", function() SeeSelf() acc = 1.5 B:RefreshSpecPanel() end) -- picks up a respec; first scan right away
    p:SetScript("OnUpdate", PanelTick)
    self.specPanel = p
    local body = p.body
    local roomy = self.roomy
    local rowH = roomy and 28 or ROW_H
    local classW, specW = roomy and 132 or 124, roomy and 92 or 84
    local gridX = roomy and 18 or GRID_X

    -- Quick-select buttons ----------------------------------------------------
    local quick = {
        { "All",  function() for _, s in ipairs(B.SPECS) do db.specs[s.key] = true end B:UpdateTexts() end },
        { "None", function() wipe(db.specs) B:UpdateTexts() end },
    }
    self.specPanelButtons = {}
    for i, q in ipairs(quick) do
        local btn = CreateFrame("Button", UName("Btn"), body, "UIPanelButtonTemplate2")
        btn:SetPoint("TOPLEFT", body, "TOPLEFT", gridX - 1 + (i - 1) * 62, -70)
        btn:SetWidth(60)
        btn:SetHeight(20)
        btn:SetText(q[1])
        btn:SetScript("OnClick", q[2])
        self.specPanelButtons[#self.specPanelButtons + 1] = btn
    end

    -- Grid: one row per class, one checkbox per spec ---------------------------
    self.classChecks = {}
    self.specChecks = {}
    for row, class in ipairs(B.CLASSES) do
        local y = GRID_Y - (row - 1) * rowH
        local token, className = class.token, class.name
        local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]

        local ccb = MakeCheck(body, gridX, y, className, classW, c and c.r, c and c.g, c and c.b)
        ccb:SetScript("OnClick", function(self)
            local on = self:GetChecked() and true or nil
            for _, s in ipairs(B.SPECS_BY_CLASS[token]) do db.specs[s.key] = on end
            B:UpdateTexts()
        end)
        Tooltip(ccb, className, "Toggle every " .. className .. " spec")
        self.classChecks[token] = ccb

        for col, s in ipairs(B.SPECS_BY_CLASS[token]) do
            local key, specName, role = s.key, s.name, s.role
            local scb = MakeCheck(body, gridX + classW + (col - 1) * specW, y, s.tag, specW)
            scb:SetScript("OnClick", function(self)
                db.specs[key] = self:GetChecked() and true or nil
                B:UpdateTexts()
            end)
            Tooltip(scb, specName .. " " .. className, B.ROLE_NAMES[role])
            self.specChecks[key] = scb
        end
    end

    local hint = body:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", body, "TOPLEFT", 22, -375 - self.extraH)
    hint:SetWidth(p:GetWidth() - 60) -- wraps instead of running past the window
    hint:SetJustifyH("LEFT")
    hint:SetText("Counts show your current group; spec counts need an inspect (stand close).")
end

-- Sync every checkbox with the saved selection, and the group counts
local classN, specN = {}, {}
local function SetCount(cb, label, n)
    if cb.shown == n then return end -- unchanged: skip the string build
    cb.shown = n
    _G[cb:GetName() .. "Text"]:SetText(n and format("%s (%d)", label, n) or label)
end

function B:RefreshSpecPanel()
    if not self.specPanel then return end
    local db = self.db
    wipe(classN) wipe(specN)
    for _, u in ipairs(Roster()) do
        local _, token = UnitClass(u)
        if token then
            classN[token] = (classN[token] or 0) + 1
            local key = self.specSeen[UnitGUID(u)]
            if key then specN[key] = (specN[key] or 0) + 1 end
        end
    end
    for _, class in ipairs(self.CLASSES) do
        local all = true
        for _, s in ipairs(self.SPECS_BY_CLASS[class.token]) do
            local on = db.specs[s.key] and true or false
            local cb = self.specChecks[s.key]
            cb:SetChecked(on and 1 or nil)
            SetCount(cb, s.tag, specN[s.key])
            if not on then all = false end
        end
        local ccb = self.classChecks[class.token]
        ccb:SetChecked(all and 1 or nil)
        SetCount(ccb, class.name, classN[class.token] or 0)
    end
end

function B:ToggleSpecPanel()
    local p = self.specPanel
    if not p then return end
    if p:IsShown() then
        p:Hide()
        return
    end
    if self.chanPanel then self.chanPanel:Hide() end
    if self.inboxPanel then self.inboxPanel:Hide() end
    self:DockPanel(p)
    self:RefreshSpecPanel()
    p:Show()
end
