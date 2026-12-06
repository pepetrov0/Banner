-- Banner: inbox of whispers received while broadcasting (side panel next to the main window)
Banner = Banner or {}
local B = Banner

local ROWS = 8
local MAX_ENTRIES = 100
local MAX_AGE = 300 -- seconds an unanswered whisper stays in the inbox
local offset = 0 -- first visible entry (mouse wheel scrolls)

B.inbox   = {}   -- { {name=, text=}, ... } newest first
B.ignored = {}   -- [name] = true: dismissed, invited, or ever in the group. Only kept while broadcasting.

function B:RemoveInbox(name)
    for i, e in ipairs(self.inbox) do
        if e.name == name then
            table.remove(self.inbox, i)
            break
        end
    end
    self:RefreshInbox()
end

-- Dismissing and inviting both mean "don't show this player again"
function B:DismissInbox(name)
    self.ignored[name] = true
    self:RemoveInbox(name)
end

-- Everyone currently grouped is ignored from now on, even after they leave or are kicked
local function TrackRoster()
    B.ignored[UnitName("player")] = true
    for i = 1, GetNumRaidMembers() do
        local name = GetRaidRosterInfo(i)
        if name then B.ignored[name] = true; B:RemoveInbox(name) end
    end
    for i = 1, GetNumPartyMembers() do
        local name = UnitName("party" .. i)
        if name then B.ignored[name] = true; B:RemoveInbox(name) end
    end
end

-- Called from Start (clearList) and Stop. The messages stay readable after Stop.
function B:InboxReset(clearList)
    wipe(self.ignored)
    if clearList then wipe(self.inbox) end
    offset = 0
    if self.running then TrackRoster() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_WHISPER")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:RegisterEvent("PARTY_MEMBERS_CHANGED")
ev:SetScript("OnEvent", function(_, event, text, sender)
    if not B.running then return end
    if event ~= "CHAT_MSG_WHISPER" then return TrackRoster() end
    if not sender or B.ignored[sender] then return end
    for i, e in ipairs(B.inbox) do -- one row per player: newest message, moved to the top
        if e.name == sender then table.remove(B.inbox, i) break end
    end
    table.insert(B.inbox, 1, { name = sender, text = text, time = GetTime() })
    if #B.inbox > MAX_ENTRIES then table.remove(B.inbox) end
    B:RefreshInbox()
end)

-- Whispers left unanswered for MAX_AGE are removed and their senders ignored (while broadcasting)
local acc = 0
ev:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 1 or not B.running then return end
    acc = 0
    local now = GetTime()
    for i = #B.inbox, 1, -1 do
        local e = B.inbox[i]
        if now - e.time >= MAX_AGE then B:DismissInbox(e.name) end
    end
end)

------------------------------------------------------------------------
-- Panel
------------------------------------------------------------------------
local function ShowMenu(e)
    B.inboxMenu = B.inboxMenu or CreateFrame("Frame", "BannerInboxMenu", UIParent, "UIDropDownMenuTemplate")
    local name = e.name
    EasyMenu({
        { text = name, isTitle = 1, notCheckable = 1 },
        { text = "Whisper", notCheckable = 1, func = function() ChatFrame_SendTell(name) end },
        { text = "Invite",  notCheckable = 1, func = function() InviteUnit(name); B:DismissInbox(name) end },
        { text = "Dismiss", notCheckable = 1, func = function() B:DismissInbox(name) end },
    }, B.inboxMenu, "cursor", 0, 0, "MENU")
end

function B:CreateInboxPanel()
    if self.inboxPanel or not self.frame then return end

    local p = self:MakeWindow("BannerInboxPanel", self.frame, "Inbox",
        "Interface\\Icons\\INV_Letter_15", "UI-Character-General-Bottom")
    p:Hide()
    self.inboxPanel = p
    local body = p.body
    local rowH = self.roomy and 38 or 36

    self.inboxRows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, body)
        row:SetPoint("TOPLEFT", body, "TOPLEFT", 20, -74 - (i - 1) * rowH)
        row:SetWidth(298 + self.extraW)
        row:SetHeight(rowH - 2)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

        -- Banner-green edge marks a whisper nobody has answered yet
        local mark = row:CreateTexture(nil, "ARTWORK")
        mark:SetTexture(0.2, 1, 0.6, 0.9)
        mark:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
        mark:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
        mark:SetWidth(2)

        local rule = row:CreateTexture(nil, "ARTWORK")
        rule:SetTexture(1, 0.82, 0, 0.18)
        rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        rule:SetHeight(1)

        row.name = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 9, -4)

        row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.text:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
        row.text:SetWidth(284 + self.extraW)
        row.text:SetHeight(11) -- one line; the tooltip shows the whole message
        row.text:SetJustifyH("LEFT")
        row.text:SetTextColor(0.75, 0.75, 0.75)

        row:SetScript("OnClick", function(self, button)
            local e = self.entry
            if not e then return end
            if button == "RightButton" then ShowMenu(e) else ChatFrame_SendTell(e.name) end
        end)
        row:SetScript("OnEnter", function(self)
            if not self.entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.entry.name)
            GameTooltip:AddLine(self.entry.text, 1, 1, 1, 1)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:Hide()
        self.inboxRows[i] = row
    end

    self.inboxEmpty = body:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.inboxEmpty:SetPoint("TOP", body, "TOP", 0, -130)
    self.inboxEmpty:SetWidth(240)

    local hint = body:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", body, "TOPLEFT", 22, -375 - self.extraH)
    hint:SetText("Click to whisper. Right-click for Invite or Dismiss.")

    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, delta)
        offset = max(0, min(offset - delta, #B.inbox - ROWS))
        B:RefreshInbox()
    end)
    p:SetScript("OnShow", function() B:RefreshInbox() end)
end

function B:RefreshInbox()
    local n = #self.inbox
    if self.inboxBtn then
        self.inboxBtn:SetText(n > 0 and format("Inbox (%d)", n) or "Inbox")
    end
    local p = self.inboxPanel
    if not p or not p:IsShown() then return end

    offset = max(0, min(offset, n - ROWS))
    for i, row in ipairs(self.inboxRows) do
        local e = self.inbox[offset + i]
        row.entry = e
        if e then
            row.name:SetText(e.name)
            row.text:SetText(e.text)
            row:Show()
        else
            row:Hide()
        end
    end
    if n > 0 then
        self.inboxEmpty:SetText("")
    elseif self.running then
        self.inboxEmpty:SetText("No whispers yet. Players who whisper you while you broadcast appear here.")
    else
        self.inboxEmpty:SetText("Start broadcasting to collect whispers.")
    end
end

function B:ToggleInboxPanel()
    local p = self.inboxPanel
    if not p then return end
    if p:IsShown() then
        p:Hide()
        return
    end
    if self.specPanel then self.specPanel:Hide() end
    if self.chanPanel then self.chanPanel:Hide() end
    self:DockPanel(p)
    p:Show()
end
