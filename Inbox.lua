-- Banner: inbox of whispers received while broadcasting (side panel next to the main window)
Banner = Banner or {}
local B = Banner

local ROWS = 8 -- 7 with ElvUI, whose rows are taller
local MAX_ENTRIES = 100
local MAX_MSGS = 10 -- messages remembered per player
local MAX_AGE = 300 -- seconds an unanswered whisper stays in the inbox
local offset = 0 -- first visible entry (mouse wheel scrolls)

B.inbox   = {}   -- { {name=, text=}, ... } newest first
B.ignored = {}   -- [name] = true: dismissed, invited, or ever in the group. Only kept while broadcasting.

local function Drop(name)
    for i, e in ipairs(B.inbox) do
        if e.name == name then
            table.remove(B.inbox, i)
            return true
        end
    end
end

function B:RemoveInbox(name)
    Drop(name)
    self:RefreshInbox()
end

-- Dismissing and inviting both mean "don't show this player again"
function B:DismissInbox(name)
    self.ignored[name] = true
    self:RemoveInbox(name)
end

-- Everyone currently grouped is ignored from now on, even after they leave or are kicked
local function TrackRoster()
    local changed
    local function Ignore(name)
        if name then
            B.ignored[name] = true
            if Drop(name) then changed = true end
        end
    end
    B.ignored[UnitName("player")] = true
    for i = 1, GetNumRaidMembers() do Ignore((GetRaidRosterInfo(i))) end
    for i = 1, GetNumPartyMembers() do Ignore(UnitName("party" .. i)) end
    if changed then B:RefreshInbox() end -- once, not per member
end

-- Called from Start (clearList) and Stop. The messages stay readable after Stop.
function B:InboxReset(clearList)
    wipe(self.ignored)
    if clearList then wipe(self.inbox) end
    offset = 0
    if self.running then TrackRoster() end
end

function B:AddWhisper(sender, text, class)
    local entry
    for i, e in ipairs(self.inbox) do -- one row per player: moved to the top, earlier messages kept for the tooltip
        if e.name == sender then entry = table.remove(self.inbox, i) break end
    end
    if entry then
        entry.class = class or entry.class
    else
        entry = { name = sender, msgs = {}, class = class }
    end
    local msgs = entry.msgs
    msgs[#msgs + 1] = text
    if #msgs > MAX_MSGS then table.remove(msgs, 1) end
    entry.text, entry.time = text, GetTime()
    table.insert(self.inbox, 1, entry)
    if #self.inbox > MAX_ENTRIES then table.remove(self.inbox) end
    self:RefreshInbox()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_WHISPER")
ev:RegisterEvent("RAID_ROSTER_UPDATE")
ev:RegisterEvent("PARTY_MEMBERS_CHANGED")
ev:SetScript("OnEvent", function(_, event, text, sender, _, _, _, _, _, _, _, _, _, guid)
    if not B.running then return end
    if event ~= "CHAT_MSG_WHISPER" then return TrackRoster() end
    if not sender or B.ignored[sender] then return end
    local class = guid and guid ~= "" and select(2, GetPlayerInfoByGUID(guid)) or nil -- class color; unknown = gold
    B:AddWhisper(sender, text, class)
end)

-- /banner debug: fake whispers (bypass the running / ignored checks); run it again for more
local FAKE_NAMES = { "Arthasfan", "Lightbringer", "Stabbypete", "Frostmourne", "Healzforu", "Deathknite", "Moonkinlol", "Shamwow" }
local FAKE_CLASSES = { "HUNTER", "PALADIN", "PRIEST", "WARLOCK", "DEATHKNIGHT", "MAGE" }
local FAKE_TEXT = { "inv", "LF raid, 6100 gs hunter", "still got a spot?", "can I join? mm hunter 6100", "invite pls", "hello? :)" }
function B:DebugInbox()
    for _ = 1, 3 do
        local name = FAKE_NAMES[random(#FAKE_NAMES)]
        local class = random(3) > 1 and FAKE_CLASSES[random(#FAKE_CLASSES)] or nil -- some unknown
        for _ = 1, random(1, 3) do self:AddWhisper(name, FAKE_TEXT[random(#FAKE_TEXT)], class) end
    end
    self:Print(format("Added fake whispers (%d in the inbox).", #self.inbox))
end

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
    if B.inboxPanel and B.inboxPanel:IsShown() then B:RefreshInbox() end -- keeps the countdowns moving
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
    -- ElvUI numbers from its mail skin: Blizzard's 45px mail row, backdrop inset 2 from the top and 9 from the bottom
    local rowH = self.roomy and 45 or 36
    if self.roomy then ROWS = 7 end

    -- Vanilla look: the mail window's own parchment art (from Blizzard's MailFrame.xml);
    -- ElvUI keeps its template.
    local vanilla = not self.roomy
    if vanilla then
        for i, tex in ipairs({
            "Interface\\ItemTextFrame\\UI-ItemText-TopLeft",
            "Interface\\Spellbook\\UI-SpellbookPanel-TopRight",
            "Interface\\ItemTextFrame\\UI-ItemText-BotLeft",
            "Interface\\Spellbook\\UI-SpellbookPanel-BotRight",
        }) do p.art[i]:SetTexture(tex) end
    end

    self.inboxRows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, body)
        row:SetPoint("TOPLEFT", body, "TOPLEFT", 20, -74 - (i - 1) * rowH)
        row:SetWidth(298 + self.extraW)
        row:SetHeight(self.roomy and rowH - 11 or rowH - 2)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

        local rule = row:CreateTexture(nil, "ARTWORK")
        if vanilla then rule:SetTexture(0.35, 0.2, 0.05, 0.4) else rule:SetTexture(1, 0.82, 0, 0.18) end
        rule:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
        rule:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
        rule:SetHeight(1)

        row.rule = rule
        row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.name:SetPoint("TOPLEFT", row, "TOPLEFT", self.roomy and 3 or 9, self.roomy and -2 or -4)

        -- time left before the whisper expires, like the mail window's days left
        row.time = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        row.time:SetPoint("TOPRIGHT", row, "TOPRIGHT", self.roomy and -7 or -8, self.roomy and -2 or -5)

        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, self.roomy and 0 or -2)
        row.text:SetWidth(284 + self.extraW)
        row.text:SetHeight(11) -- one line; the tooltip shows the whole message
        row.text:SetJustifyH("LEFT")

        row:SetScript("OnClick", function(self, button)
            local e = self.entry
            if not e then return end
            if button == "RightButton" then ShowMenu(e) else ChatFrame_SendTell(e.name) end
        end)
        row:SetScript("OnEnter", function(self)
            if not self.entry then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.entry.name)
            for _, m in ipairs(self.entry.msgs) do GameTooltip:AddLine(m, 1, 1, 1, 1) end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:Hide()
        self.inboxRows[i] = row
    end

    self.inboxEmpty = body:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    self.inboxEmpty:SetPoint("TOP", body, "TOP", 0, -130)
    self.inboxEmpty:SetWidth(240)
    self.inboxEmpty:SetTextColor(GRAY_FONT_COLOR.r, GRAY_FONT_COLOR.g, GRAY_FONT_COLOR.b)
    self.inboxVanilla = vanilla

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
            local c = e.class and RAID_CLASS_COLORS[e.class]
            if c then
                row.name:SetTextColor(c.r, c.g, c.b)
            elseif self.inboxVanilla then
                row.name:SetTextColor(0.8, 0.55, 0) -- darker gold, readable on parchment
            else
                row.name:SetTextColor(1, 0.82, 0)
            end
            row.text:SetText(e.text)
            local left = max(0, MAX_AGE - (GetTime() - e.time))
            if left >= 60 then
                row.time:SetText(format("%d min", ceil(left / 60)))
                row.time:SetTextColor(GREEN_FONT_COLOR.r, GREEN_FONT_COLOR.g, GREEN_FONT_COLOR.b) -- the mailbox's own colors
            else
                row.time:SetText(format("%d sec", ceil(left)))
                row.time:SetTextColor(RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b)
            end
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
