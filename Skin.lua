-- Banner: optional ElvUI skin. Does nothing if ElvUI is not loaded.
-- Disable with /banner skin (then /reload).
Banner = Banner or {}
local B = Banner

-- The ElvUI Skins module, or nil when ElvUI is missing or the skin is disabled
function B:GetSkinModule()
    if self.db.skin == false then return end

    local E = ElvUI and ElvUI[1]
    if not E or type(E.GetModule) ~= "function" then return end
    return E:GetModule("Skins", true)
end

function B:SkinUI()
    if self.skinned or not self.frame then return end
    local S = self:GetSkinModule()
    if not S then return end

    -- Every call is guarded: ElvUI builds differ slightly and a missing
    -- helper must never break the Banner window.
    local function Skin(name, ...)
        local fn = S[name]
        if type(fn) == "function" then pcall(fn, S, ...) end
    end
    local function Template(frame, kind)
        if frame and type(frame.SetTemplate) == "function" then
            pcall(frame.SetTemplate, frame, kind or "Transparent")
        end
    end

    -- Swap the vanilla art for the ElvUI template, and close the gap that the
    -- portrait header would otherwise leave above the widgets.
    for _, w in ipairs(self.windows) do
        Template(w, "Transparent")
        for _, t in ipairs(w.art) do t:Hide() end
        w.portrait:Hide()
        w:SetHeight(w:GetHeight() - 18)
        w.body:SetPoint("TOPLEFT", w, "TOPLEFT", 0, 26)
        w.title:SetFontObject(GameFontNormal)
        w.title:ClearAllPoints()
        w.title:SetPoint("TOP", w, "TOP", 0, -10)
        w.close:ClearAllPoints()
        w.close:SetPoint("TOPRIGHT", w, "TOPRIGHT", -5, -5)
        Skin("HandleCloseButton", w.close)
    end

    for _, btn in ipairs({ self.startBtn, self.onceBtn, self.specBtn, self.chanBtn }) do
        Skin("HandleButton", btn)
    end
    for _, box in ipairs({ self.textBox, self.gsBox, self.stopBox, self.resBox, self.noteBox }) do
        Skin("HandleEditBox", box)
    end
    for _, dd in ipairs({ self.ddInst }) do
        Skin("HandleDropDownBox", dd, 150)
    end
    Skin("HandleSliderFrame", self.slider)
    Template(self.previewFrame, "Transparent")

    local panel = self.specPanel
    if panel then
        for _, btn in ipairs(self.specPanelButtons or {}) do Skin("HandleButton", btn) end
        for _, cb in pairs(self.classChecks or {}) do Skin("HandleCheckBox", cb) end
        for _, cb in pairs(self.specChecks or {}) do Skin("HandleCheckBox", cb) end
    end

    local chan = self.chanPanel
    if chan then
        for _, cb in ipairs(self.chanChecks or {}) do Skin("HandleCheckBox", cb) end
    end

    self.skinned = true
end
