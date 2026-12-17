local _, ns = ...

local function SanitizeTabField(str)
    if not str then
        return ""
    end
    return (tostring(str):gsub("[\t\r\n]+", " "))
end

local function PadRight(str, width)
    local len = #str
    if len >= width then
        return str
    end
    return str .. string.rep(" ", width - len)
end

local function PadLeft(str, width)
    local len = #str
    if len >= width then
        return str
    end
    return string.rep(" ", width - len) .. str
end

local function TruncateText(str, maxLen)
    if #str <= maxLen then
        return str
    end
    if maxLen <= 3 then
        return str:sub(1, maxLen)
    end
    return str:sub(1, maxLen - 3) .. "..."
end

-- ============================================================================
-- PANEL B: REPORT / COPY POPUP WINDOW
-- (Default Text, Fixed-Width Discord, Uniform-KB Tab-Delimited)
-- ============================================================================
function ns:CreateReportPanel()
    local f = CreateFrame("Frame", "AddonControlReportFrame", UIParent)
    f.panelTitle = "Addon Report"
    f:SetSize(560, 466)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 }
    })
    f:Hide()
    self:MakeFrameMovable(f, "report", 0, 0)
    tinsert(UISpecialFrames, f:GetName())

    local lastGeneratedText = ""
    local isUpdatingText = false

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -5, -5)

    local backBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    backBtn:SetSize(165, 22)
    backBtn:SetPoint("TOPLEFT", 16, -14)
    backBtn:SetText("<< Back")
    backBtn:SetScript("OnClick", function()
        ns:GoBackFromPanel(f)
    end)
    f.backBtn = backBtn

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 18, -16)
    title:SetText("Addon Report")

    -- Row 1: Format Selection
    local fmtLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fmtLabel:SetPoint("TOPLEFT", 20, -48)
    fmtLabel:SetText("Format:")

    local defaultCB = CreateFrame("CheckButton", "AddonControlReportDefaultCB", f, "UICheckButtonTemplate")
    defaultCB:SetSize(22, 22)
    defaultCB:SetPoint("LEFT", fmtLabel, "RIGHT", 10, 0)
    _G[defaultCB:GetName() .. "Text"]:SetText("Default Text")

    local discordCB = CreateFrame("CheckButton", "AddonControlReportDiscordCB", f, "UICheckButtonTemplate")
    discordCB:SetSize(22, 22)
    discordCB:SetPoint("LEFT", defaultCB, "RIGHT", 96, 0)
    _G[discordCB:GetName() .. "Text"]:SetText("Discord")

    local tabCB = CreateFrame("CheckButton", "AddonControlReportTabCB", f, "UICheckButtonTemplate")
    tabCB:SetSize(22, 22)
    tabCB:SetPoint("LEFT", discordCB, "RIGHT", 74, 0)
    _G[tabCB:GetName() .. "Text"]:SetText("Tab-Delimited (Excel KB)")

    -- Row 2: Scope Selection
    local scopeLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scopeLabel:SetPoint("TOPLEFT", 20, -74)
    scopeLabel:SetText("Scope:")

    local allLoadedCB = CreateFrame("CheckButton", "AddonControlReportAllLoadedCB", f, "UICheckButtonTemplate")
    allLoadedCB:SetSize(22, 22)
    allLoadedCB:SetPoint("LEFT", scopeLabel, "RIGHT", 14, 0)
    _G[allLoadedCB:GetName() .. "Text"]:SetText("All Loaded Addons")

    local activeProfileCB = CreateFrame("CheckButton", "AddonControlReportActiveProfileCB", f, "UICheckButtonTemplate")
    activeProfileCB:SetSize(22, 22)
    activeProfileCB:SetPoint("LEFT", allLoadedCB, "RIGHT", 132, 0)
    local activeProfileCBText = _G[activeProfileCB:GetName() .. "Text"]
    activeProfileCBText:SetText("Active Profile Only")

    -- Scrollable Read-Only Output Box
    local scrollBg = CreateFrame("Frame", nil, f)
    scrollBg:SetPoint("TOPLEFT", 18, -100)
    scrollBg:SetPoint("BOTTOMRIGHT", -18, 66)
    scrollBg:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 }
    })
    scrollBg:SetBackdropColor(0, 0, 0, 0.85)

    local scrollFrame = CreateFrame("ScrollFrame", "AddonControlReportScrollFrame", scrollBg, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 8, -8)
    scrollFrame:SetPoint("BOTTOMRIGHT", -28, 8)

    local editBox = CreateFrame("EditBox", "AddonControlReportEditBox", scrollFrame)
    editBox:SetMultiLine(true)
    editBox:SetFontObject(ChatFontNormal)
    editBox:SetWidth(480)
    editBox:SetAutoFocus(false)
    editBox:SetScript("OnEscapePressed", function(selfEB)
        selfEB:ClearFocus()
        ns:GoBackFromPanel(f)
    end)
    editBox:SetScript("OnTextChanged", function(selfEB, userInput)
        if userInput and not isUpdatingText then
            isUpdatingText = true
            selfEB:SetText(lastGeneratedText)
            selfEB:HighlightText()
            isUpdatingText = false
        end
    end)
    scrollFrame:SetScrollChild(editBox)
    f.editBox = editBox

    scrollBg:EnableMouse(true)
    scrollBg:SetScript("OnMouseDown", function()
        editBox:SetFocus()
    end)

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("BOTTOMLEFT", 20, 38)
    hint:SetText("|cffffd100Press Ctrl+C to copy|r")
    f.hintText = hint

    local closeFooterBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    closeFooterBtn:SetSize(82, 24)
    closeFooterBtn:SetPoint("BOTTOMRIGHT", -18, 34)
    closeFooterBtn:SetText("Close")
    closeFooterBtn:SetScript("OnClick", function()
        ns:GoBackFromPanel(f)
    end)

    local selectAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    selectAllBtn:SetSize(86, 24)
    selectAllBtn:SetPoint("RIGHT", closeFooterBtn, "LEFT", -6, 0)
    selectAllBtn:SetText("Select All")
    selectAllBtn:SetScript("OnClick", function()
        editBox:SetFocus()
        editBox:HighlightText()
    end)

    local refreshReportBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    refreshReportBtn:SetSize(78, 24)
    refreshReportBtn:SetPoint("RIGHT", selectAllBtn, "LEFT", -6, 0)
    refreshReportBtn:SetText("Refresh")
    refreshReportBtn:SetScript("OnClick", function()
        f:GenerateReportText()
    end)

    local footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOM", 0, 14)
    footer:SetText(self.FOOTER_TEXT)

    local function UpdateOptionControls()
        local activeName = AddonControlCharDB and AddonControlCharDB.activeProfile
        local hasValidActive = ns:IsValidProfile(activeName)

        if not hasValidActive and ns.state.reportScope == "ACTIVE_PROFILE" then
            ns.state.reportScope = "ALL_LOADED"
        end

        defaultCB:SetChecked(ns.state.reportFormat == "DEFAULT")
        discordCB:SetChecked(ns.state.reportFormat == "DISCORD")
        tabCB:SetChecked(ns.state.reportFormat == "TAB")

        allLoadedCB:SetChecked(ns.state.reportScope == "ALL_LOADED")
        activeProfileCB:SetChecked(ns.state.reportScope == "ACTIVE_PROFILE")

        if hasValidActive then
            activeProfileCB:Enable()
            activeProfileCBText:SetTextColor(1, 0.82, 0)
        else
            activeProfileCB:Disable()
            activeProfileCBText:SetTextColor(0.5, 0.5, 0.5)
        end
    end

    function f:GenerateReportText()
        UpdateOptionControls()
        ns:RefreshAddonCache(true)

        local activeProfileName = AddonControlCharDB and AddonControlCharDB.activeProfile
        local hasValidActive = ns:IsValidProfile(activeProfileName)
        local useProfileScope = (ns.state.reportScope == "ACTIVE_PROFILE" and hasValidActive)
        local profileTable = useProfileScope and AddonControlDB.profiles[activeProfileName] or nil

        local profileHeaderName
        if hasValidActive then
            profileHeaderName = activeProfileName .. (ns:IsActiveProfileModified() and " (Modified)" or "")
        else
            profileHeaderName = "None"
        end
        local scopeHeaderName = useProfileScope and "Active Profile Only" or "All Loaded Addons"

        local reportAddons = {}
        local totalMem = 0
        local trackCPU = ns:IsScriptProfileEnabled()
        local totalCPU = 0

        for i = 1, #ns.addonCache do
            local rec = ns.addonCache[i]
            if rec.isLoaded then
                if not useProfileScope or profileTable[rec.name] or rec.isLocked then
                    totalMem = totalMem + rec.memory
                    totalCPU = totalCPU + (rec.cpu or 0)
                    table.insert(reportAddons, {
                        name = rec.name,
                        title = rec.cleanTitle,
                        sortKey = rec.cleanTitleLower,
                        memory = rec.memory,
                        cpu = rec.cpu or 0,
                        isLocked = rec.isLocked,
                    })
                end
            end
        end

        table.sort(reportAddons, function(a, b)
            if a.sortKey == b.sortKey then
                return a.name:lower() < b.name:lower()
            end
            return a.sortKey < b.sortKey
        end)

        local lines = {}
        local count = #reportAddons
        local totalMemStr = ns:FormatMemory(totalMem)
        local fmt = ns.state.reportFormat

        if fmt == "DEFAULT" then
            table.insert(lines, "============================================================")
            table.insert(lines, string.format("%s - Addon Report", ns.FOOTER_TEXT))
            table.insert(lines, string.format("Profile: %s | Scope: %s", profileHeaderName, scopeHeaderName))
            if trackCPU then
                table.insert(lines, string.format(
                    "Loaded Addons: %d | Total Memory: %s | Total CPU: %s",
                    count, totalMemStr, ns:FormatCPU(totalCPU)
                ))
            else
                table.insert(lines, string.format("Loaded Addons: %d | Total Memory: %s", count, totalMemStr))
            end
            table.insert(lines, "------------------------------------------------------------")
            table.insert(lines, "# | Addon Title (Folder) | Size | Unit | Lock Status")
            table.insert(lines, "============================================================")

            for idx, item in ipairs(reportAddons) do
                local memVal, memUnit = ns:FormatMemorySplit(item.memory)
                local lockStr = item.isLocked and " | [Locked - Always Load]" or ""
                table.insert(lines, string.format(
                    "%d. %s (%s) | %s | %s%s",
                    idx, item.title, item.name, memVal, memUnit, lockStr
                ))
            end

        elseif fmt == "DISCORD" then
            table.insert(lines, string.format("**%s - Addon Report**", ns.FOOTER_TEXT))
            table.insert(lines, string.format(
                "**Profile:** `%s` | **Scope:** `%s` | **Loaded:** `%d` | **Total Memory:** `%s`",
                profileHeaderName, scopeHeaderName, count, totalMemStr
            ))
            table.insert(lines, "```text")

            -- Compute dynamic fixed widths for clean monospace alignment
            local idxWidth = math.max(2, #tostring(count))
            local labelWidth = 20
            local labels = {}
            local memStrings = {}
            local memWidth = 6

            for idx, item in ipairs(reportAddons) do
                local label
                if item.title:lower() == item.name:lower() then
                    label = item.title
                else
                    label = item.title .. " (" .. item.name .. ")"
                end
                label = TruncateText(label, 42)
                labels[idx] = label
                if #label > labelWidth then
                    labelWidth = #label
                end

                local mStr = ns:FormatMemory(item.memory)
                memStrings[idx] = mStr
                if #mStr > memWidth then
                    memWidth = #mStr
                end
            end

            local headerLine = string.format(
                "%s | %s | %s | %s",
                PadLeft("#", idxWidth),
                PadRight("Addon (Folder)", labelWidth),
                PadLeft("Memory", memWidth),
                "Status"
            )
            table.insert(lines, headerLine)
            table.insert(lines, string.rep("-", #headerLine + 2))

            for idx, item in ipairs(reportAddons) do
                local statusStr = item.isLocked and "[Always]" or ""
                table.insert(lines, string.format(
                    "%s | %s | %s | %s",
                    PadLeft(tostring(idx), idxWidth),
                    PadRight(labels[idx], labelWidth),
                    PadLeft(memStrings[idx], memWidth),
                    statusStr
                ))
            end
            table.insert(lines, "```")

        elseif fmt == "TAB" then
            table.insert(lines, string.format(
                "%s\tProfile: %s\tScope: %s\tLoaded Addons: %d\tTotal Memory (KB):\t%.1f",
                SanitizeTabField(ns.FOOTER_TEXT),
                SanitizeTabField(profileHeaderName),
                SanitizeTabField(scopeHeaderName),
                count,
                totalMem
            ))

            if trackCPU then
                table.insert(lines, "Index\tAddon Title\tFolder Name\tMemory (KB)\tCPU (ms)\tLocked (Always Load)")
                for idx, item in ipairs(reportAddons) do
                    local lockStr = item.isLocked and "Yes" or "No"
                    table.insert(lines, string.format(
                        "%d\t%s\t%s\t%.1f\t%.2f\t%s",
                        idx,
                        SanitizeTabField(item.title),
                        SanitizeTabField(item.name),
                        item.memory,
                        item.cpu,
                        lockStr
                    ))
                end
            else
                table.insert(lines, "Index\tAddon Title\tFolder Name\tMemory (KB)\tLocked (Always Load)")
                for idx, item in ipairs(reportAddons) do
                    local lockStr = item.isLocked and "Yes" or "No"
                    table.insert(lines, string.format(
                        "%d\t%s\t%s\t%.1f\t%s",
                        idx,
                        SanitizeTabField(item.title),
                        SanitizeTabField(item.name),
                        item.memory,
                        lockStr
                    ))
                end
            end
        end

        local fullText = table.concat(lines, "\n")
        lastGeneratedText = fullText

        isUpdatingText = true
        editBox:SetText(fullText)
        editBox:HighlightText()
        editBox:SetFocus()
        isUpdatingText = false

        local charCount = #fullText
        if fmt == "DISCORD" and charCount > 2000 then
            hint:SetText(string.format("|cffffd100Ctrl+C to copy|r |cffff9933(%d chars > 2000 Discord limit)|r", charCount))
        else
            hint:SetText(string.format("|cffffd100Press Ctrl+C to copy|r |cffaaaaaa(%d chars)|r", charCount))
        end
    end

    defaultCB:SetScript("OnClick", function()
        ns.state.reportFormat = "DEFAULT"
        f:GenerateReportText()
    end)
    discordCB:SetScript("OnClick", function()
        ns.state.reportFormat = "DISCORD"
        f:GenerateReportText()
    end)
    tabCB:SetScript("OnClick", function()
        ns.state.reportFormat = "TAB"
        f:GenerateReportText()
    end)
    allLoadedCB:SetScript("OnClick", function()
        ns.state.reportScope = "ALL_LOADED"
        f:GenerateReportText()
    end)
    activeProfileCB:SetScript("OnClick", function()
        ns.state.reportScope = "ACTIVE_PROFILE"
        f:GenerateReportText()
    end)

    f:SetScript("OnShow", function(selfFrame)
        selfFrame:GenerateReportText()
    end)

    self.panels.report = f
    return f
end
