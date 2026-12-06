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

function B:CreateSpecPanel()
    if self.specPanel or not self.frame then return end
    local db = self.db

    local p = self:MakeWindow("BannerSpecPanel", self.frame, "Classes & Specs",
        "Interface\\Icons\\INV_Misc_GroupLooking", "UI-Character-General-Bottom")
    p:Hide()
    self.specPanel = p
    local body = p.body
    local roomy = self.roomy
    local rowH = roomy and 28 or ROW_H
    -- spec column offsets, sized to the widest tag in each (only Druid has a 4th, after "Cat")
    local specX = roomy and { 0, 68, 136, 194, 248 } or { 0, 61, 122, 174, 226 }
    local gridX = roomy and 18 or GRID_X
    local quickStep = roomy and 56 or 52

    -- Quick-select buttons ----------------------------------------------------
    local function ToggleRole(role)
        local all = true
        for _, s in ipairs(B.SPECS) do
            if s.role == role and not db.specs[s.key] then all = false break end
        end
        for _, s in ipairs(B.SPECS) do
            if s.role == role then db.specs[s.key] = (not all) or nil end
        end
        B:UpdateTexts()
    end

    local quick = {
        { "All",    function() for _, s in ipairs(B.SPECS) do db.specs[s.key] = true end B:UpdateTexts() end },
        { "None",   function() wipe(db.specs) B:UpdateTexts() end },
        { "Tanks",  function() ToggleRole("T") end },
        { "Healers", function() ToggleRole("H") end },
        { "Melee",  function() ToggleRole("M") end },
        { "Ranged", function() ToggleRole("R") end },
    }
    self.specPanelButtons = {}
    for i, q in ipairs(quick) do
        local btn = CreateFrame("Button", UName("Btn"), body, "UIPanelButtonTemplate2")
        btn:SetPoint("TOPLEFT", body, "TOPLEFT", (roomy and 16 or 15) + (i - 1) * quickStep, -70)
        btn:SetWidth(quickStep - (roomy and 3 or 1))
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

        local ccb = MakeCheck(body, gridX, y, className, CLASS_COL_W, c and c.r, c and c.g, c and c.b)
        ccb:SetScript("OnClick", function(self)
            local on = self:GetChecked() and true or nil
            for _, s in ipairs(B.SPECS_BY_CLASS[token]) do db.specs[s.key] = on end
            B:UpdateTexts()
        end)
        Tooltip(ccb, className, "Toggle every " .. className .. " spec")
        self.classChecks[token] = ccb

        for col, s in ipairs(B.SPECS_BY_CLASS[token]) do
            local key, specName, role = s.key, s.name, s.role
            local scb = MakeCheck(body, gridX + CLASS_COL_W + specX[col], y, s.tag, specX[col + 1] - specX[col])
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
    hint:SetText("Tick a class to select all of its specs.")
end

-- Sync every checkbox with the saved selection
function B:RefreshSpecPanel()
    if not self.specPanel then return end
    local db = self.db
    for _, class in ipairs(self.CLASSES) do
        local all = true
        for _, s in ipairs(self.SPECS_BY_CLASS[class.token]) do
            local on = db.specs[s.key] and true or false
            self.specChecks[s.key]:SetChecked(on and 1 or nil)
            if not on then all = false end
        end
        self.classChecks[class.token]:SetChecked(all and 1 or nil)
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
