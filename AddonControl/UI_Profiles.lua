local _, ns = ...

-- ============================================================================
-- PANEL C: PROFILE OPTIONS PANEL
-- (Load / Save / Rename / Clone / Set Default / Delete + Back)
-- ============================================================================
function ns:CreateProfileOptionsPanel()
    local f = CreateFrame("Frame", "AddonControlProfileOptionsFrame", UIParent)
    f.panelTitle = "Profile Options"
    f:SetSize(340, 344)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 }
    })
    f:Hide()
    self:MakeFrameMovable(f, "profileOptions", 0, 20)
    tinsert(UISpecialFrames, f:GetName())

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -5, -5)

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(165, 22)
    backBtn:SetPoint("TOPLEFT", 15, -14)
    backBtn:SetText("<< Back")
    backBtn:SetScript("OnClick", function()
        ns:GoBackFromPanel(f)
    end)
    f.backBtn = backBtn

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -44)
    title:SetWidth(300)
    f.titleText = title

    local subTitle = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    subTitle:SetPoint("TOP", title, "BOTTOM", 0, -4)
    subTitle:SetWidth(300)
    f.subTitleText = subTitle

    local function GetTargetProfile()
        local pName = ns:GetDisplayedProfile()
        if pName and ns:IsValidProfile(pName) then
            return pName
        end
        return nil
    end

    local loadBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    loadBtn:SetSize(256, 26)
    loadBtn:SetPoint("TOP", subTitle, "BOTTOM", 0, -14)
    loadBtn:SetText("Load Profile")
    loadBtn:SetScript("OnClick", function()
        local pName = GetTargetProfile()
        if pName then
            ns:ShowPopup("ADDONCONTROL_CONFIRM_LOAD", pName, nil, pName)
        end
    end)
    f.loadBtn = loadBtn

    local saveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    saveBtn:SetSize(256, 26)
    saveBtn:SetPoint("TOP", loadBtn, "BOTTOM", 0, -7)
    saveBtn:SetText("Save Current Addons to Profile")
    saveBtn:SetScript("OnClick", function()
        local pName = GetTargetProfile()
        if pName then
            ns:ShowPopup("ADDONCONTROL_CONFIRM_SAVE", pName, pName, pName)
        end
    end)
    f.saveBtn = saveBtn

    local renameBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    renameBtn:SetSize(256, 26)
    renameBtn:SetPoint("TOP", saveBtn, "BOTTOM", 0, -7)
    renameBtn:SetText("Rename Profile...")
    renameBtn:SetScript("OnClick", function()
        local pName = GetTargetProfile()
        if pName then
            ns:ShowPopup("ADDONCONTROL_RENAME_PROFILE", pName, nil, pName, pName)
        end
    end)
    f.renameBtn = renameBtn

    local cloneBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    cloneBtn:SetSize(256, 26)
    cloneBtn:SetPoint("TOP", renameBtn, "BOTTOM", 0, -7)
    cloneBtn:SetText("Clone Profile...")
    cloneBtn:SetScript("OnClick", function()
        local pName = GetTargetProfile()
        if pName then
            local suggested = pName .. " Copy"
            if #suggested > 32 then
                suggested = pName:sub(1, 27) .. " Copy"
            end
            ns:ShowPopup("ADDONCONTROL_CLONE_PROFILE", pName, nil, pName, suggested)
        end
    end)
    f.cloneBtn = cloneBtn

    local defaultBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    defaultBtn:SetSize(256, 26)
    defaultBtn:SetPoint("TOP", cloneBtn, "BOTTOM", 0, -7)
    defaultBtn:SetText("Set as Default Profile")
    defaultBtn:SetScript("OnClick", function()
        local pName = GetTargetProfile()
        if pName and AddonControlDB.defaultProfile ~= pName then
            ns:ShowPopup("ADDONCONTROL_CONFIRM_SETDEFAULT", pName, nil, pName)
        end
    end)
    f.defaultBtn = defaultBtn

    local deleteBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    deleteBtn:SetSize(256, 26)
    deleteBtn:SetPoint("TOP", defaultBtn, "BOTTOM", 0, -7)
    deleteBtn:SetText("Delete Profile")
    deleteBtn:SetScript("OnClick", function()
        local pName = GetTargetProfile()
        if pName then
            ns:ShowPopup("ADDONCONTROL_CONFIRM_DELETE", pName, nil, pName)
        end
    end)
    f.deleteBtn = deleteBtn

    local footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOM", 0, 14)
    footer:SetText(self.FOOTER_TEXT)

    function f:UpdateDisplay()
        local pName = GetTargetProfile()

        if not pName then
            self.titleText:SetText("|cff999999No Saved Profile Selected|r")
            self.subTitleText:SetText("Use 'New Profile' on the main window to save one.")
            self.loadBtn:Disable()
            self.saveBtn:Disable()
            self.renameBtn:Disable()
            self.cloneBtn:Disable()
            self.defaultBtn:Disable()
            self.defaultBtn:SetText("Set as Default Profile")
            self.deleteBtn:Disable()
            return
        end

        self.titleText:SetText("Profile: |cffffd100" .. pName .. "|r")

        local count = 0
        local profileData = AddonControlDB.profiles[pName]
        if profileData then
            for _, enabled in pairs(profileData) do
                if enabled then
                    count = count + 1
                end
            end
        end

        local isDefault = (AddonControlDB.defaultProfile == pName)
        local isActive = (AddonControlCharDB and AddonControlCharDB.activeProfile == pName)
        local tags = { string.format("%d addons", count) }
        if isActive then
            table.insert(tags, "|cff33ff99Active|r")
        end
        if isDefault then
            table.insert(tags, "|cffffd100Default|r")
        end
        self.subTitleText:SetText(table.concat(tags, "  |  "))

        self.loadBtn:Enable()
        self.saveBtn:Enable()
        self.renameBtn:Enable()
        self.cloneBtn:Enable()
        self.deleteBtn:Enable()

        if isDefault then
            self.defaultBtn:Disable()
            self.defaultBtn:SetText("Already Default Profile")
        else
            self.defaultBtn:Enable()
            self.defaultBtn:SetText("Set as Default Profile")
        end
    end

    f:SetScript("OnShow", function(selfFrame)
        selfFrame:UpdateDisplay()
    end)

    self.panels.profileOptions = f
    return f
end
