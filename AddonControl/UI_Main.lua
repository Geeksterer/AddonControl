local _, ns = ...

local filteredAddons = {}

local FILTER_DEFS = {
    { key = "ALL",      label = "All",      width = 50, tip = "Show all installed addons." },
    { key = "ENABLED",  label = "Enabled",  width = 74, tip = "Show checked and locked Always-Load addons." },
    { key = "DISABLED", label = "Disabled", width = 74, tip = "Show currently unchecked addons." },
    { key = "LOCKED",   label = "Locked",   width = 68, tip = "Show addons locked as Always Load." },
    { key = "LOD",      label = "LoD",      width = 52, tip = "Show Load-on-Demand addons." },
    { key = "PENDING",  label = "Pending",  width = 74, tip = "Show addons that will load or unload on Reload UI." },
}

-- ============================================================================
-- PROFILE HEADER HELPER
-- ============================================================================
function ns:GetDisplayedProfile()
    if self:IsValidProfile(self.state.selectedProfile) then
        return self.state.selectedProfile
    end
    local active = AddonControlCharDB and AddonControlCharDB.activeProfile
    if self:IsValidProfile(active) then
        self.state.selectedProfile = active
        return active
    end
    return nil
end

-- ============================================================================
-- FILTERING & SORTING (Reuses master addonCache with zero row allocations)
-- ============================================================================
local function MatchesStatusFilter(rec, filterKey)
    if filterKey == "ALL" then
        return true
    elseif filterKey == "ENABLED" then
        return rec.isChecked
    elseif filterKey == "DISABLED" then
        return not rec.isChecked
    elseif filterKey == "LOCKED" then
        return rec.isLocked
    elseif filterKey == "LOD" then
        return rec.isLOD
    elseif filterKey == "PENDING" then
        return rec.isPending
    end
    return true
end

local function MatchesSearchText(rec, needle)
    if not needle or needle == "" then
        return true
    end
    if rec.cleanTitleLower:find(needle, 1, true) then
        return true
    end
    if rec.nameLower:find(needle, 1, true) then
        return true
    end
    if rec.authorLower ~= "" and rec.authorLower:find(needle, 1, true) then
        return true
    end
    if rec.notesLower ~= "" and rec.notesLower:find(needle, 1, true) then
        return true
    end
    return false
end

local function RebuildFilteredList()
    wipe(filteredAddons)

    local filterKey = ns.state.statusFilter or "ALL"
    local needle = ns.state.searchText or ""
    local cache = ns.addonCache
    local loadedCount = 0

    for i = 1, #cache do
        local rec = cache[i]
        if rec.isLoaded then
            loadedCount = loadedCount + 1
        end
        if MatchesStatusFilter(rec, filterKey) and MatchesSearchText(rec, needle) then
            table.insert(filteredAddons, rec)
        end
    end

    local sortCol = ns.state.sortColumn
    local sortAsc = ns.state.sortAscending

    table.sort(filteredAddons, function(a, b)
        if sortCol == "name" then
            if a.cleanTitleLower == b.cleanTitleLower then
                return a.index < b.index
            end
            if sortAsc then
                return a.cleanTitleLower < b.cleanTitleLower
            else
                return a.cleanTitleLower > b.cleanTitleLower
            end
        else
            if a.isLoaded ~= b.isLoaded then
                return a.isLoaded
            end
            if a.memory == b.memory then
                if a.cleanTitleLower == b.cleanTitleLower then
                    return a.index < b.index
                end
                return a.cleanTitleLower < b.cleanTitleLower
            end
            if sortAsc then
                return a.memory < b.memory
            else
                return a.memory > b.memory
            end
        end
    end)

    return loadedCount
end

local function ResetScrollToTop(scrollFrame)
    if not scrollFrame then
        return
    end
    FauxScrollFrame_SetOffset(scrollFrame, 0)
    local scrollBar = _G[scrollFrame:GetName() .. "ScrollBar"]
    if scrollBar then
        scrollBar:SetValue(0)
    end
end

-- ============================================================================
-- ROW TOOLTIP BUILDER
-- ============================================================================
local function ShowAddonRowTooltip(owner, data)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(data.title, 1, 1, 1)
    GameTooltip:AddLine("Folder: " .. tostring(data.name), 0.7, 0.7, 0.7)

    if data.author ~= "" then
        GameTooltip:AddLine("Author: " .. data.author, 0.7, 0.7, 0.7)
    end
    if data.version ~= "" then
        GameTooltip:AddLine("Version: " .. data.version, 0.7, 0.7, 0.7)
    end

    if data.isLoaded then
        if ns:IsScriptProfileEnabled() then
            GameTooltip:AddLine(
                string.format("Usage: %s  |  CPU: %s", ns:FormatMemory(data.memory), ns:FormatCPU(data.cpu)),
                0.6, 0.9, 1.0
            )
        else
            GameTooltip:AddLine("Memory: " .. ns:FormatMemory(data.memory), 0.6, 0.9, 1.0)
        end
    elseif data.reason and data.reason ~= "DISABLED" and data.reason ~= "DEMAND_LOADED" then
        GameTooltip:AddLine("Status: " .. ns:GetReasonText(data.reason), 1.0, 0.35, 0.35)
    end

    if data.notes ~= "" then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(data.notes, 1, 0.82, 0, true)
    end

    if #data.deps > 0 then
        local formatted = {}
        for _, depName in ipairs(data.deps) do
            local depRec = ns.addonByName[depName]
            if not depRec then
                table.insert(formatted, "|cffff3333" .. depName .. " (Missing)|r")
            elseif not depRec.isChecked then
                table.insert(formatted, "|cffff9933" .. depName .. " (Disabled)|r")
            else
                table.insert(formatted, "|cff33ff33" .. depName .. "|r")
            end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Required Dependencies: " .. table.concat(formatted, ", "), 1, 0.82, 0.4, true)
    end

    if #data.optDeps > 0 then
        GameTooltip:AddLine("Optional Dependencies: " .. table.concat(data.optDeps, ", "), 0.65, 0.75, 0.85, true)
    end

    local children = ns.reverseDeps[data.name]
    if children and #children > 0 then
        local preview = {}
        local limit = math.min(#children, 6)
        for i = 1, limit do
            local childRec = ns.addonByName[children[i]]
            table.insert(preview, childRec and childRec.cleanTitle or children[i])
        end
        if #children > limit then
            table.insert(preview, string.format("...+%d more", #children - limit))
        end
        GameTooltip:AddLine("Required By: " .. table.concat(preview, ", "), 0.75, 0.75, 0.75, true)
    end

    GameTooltip:AddLine(" ")
    if data.name == ns.ADDON_NAME then
        GameTooltip:AddLine("Protected: Cannot be disabled or unlocked.", 1, 0.82, 0)
    else
        GameTooltip:AddLine("Left-Click: Toggle Enable  |  Shift-Click: Toggle Lock", 0.55, 0.85, 0.55)
    end

    GameTooltip:Show()
end

-- ============================================================================
-- PANEL A: MAIN ADDON CONTROL WINDOW
-- ============================================================================
function ns:CreateMainPanel()
    local f = CreateFrame("Frame", "AddonControlMainFrame", UIParent)
    f.panelTitle = self.ADDON_TITLE
    f:SetSize(600, 576)
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 }
    })
    f:Hide()
    self:MakeFrameMovable(f, "main", 0, 0)
    tinsert(UISpecialFrames, f:GetName())

    -- Header Bar (No disabled Back button)
    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -5, -5)

    local refreshBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    refreshBtn:SetSize(72, 20)
    refreshBtn:SetPoint("TOPLEFT", 16, -14)
    refreshBtn:SetText("Refresh")
    refreshBtn:SetScript("OnClick", function()
        if IsShiftKeyDown() then
            collectgarbage("collect")
            ns:RefreshMainWindow(true)
            ns:Print("Ran Lua garbage collection and refreshed memory usage.")
        else
            ns:RefreshMainWindow(true)
        end
    end)
    refreshBtn:SetScript("OnEnter", function(selfBtn)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_BOTTOMRIGHT")
        GameTooltip:SetText("Refresh Usage Stats", 1, 0.82, 0)
        GameTooltip:AddLine("Left-Click: Rescan live addon memory" .. (ns:IsScriptProfileEnabled() and " and CPU" or "") .. " usage.", 1, 1, 1, true)
        GameTooltip:AddLine("Shift-Click: Run garbage collection and rescan.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    refreshBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -15)
    title:SetText(self.ADDON_TITLE)

    local totalMemText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    totalMemText:SetPoint("TOPRIGHT", -36, -18)
    totalMemText:SetJustifyH("RIGHT")
    totalMemText:SetText("Total Memory: 0 KB")
    f.totalMemText = totalMemText

    -- Profile Control Bar
    local profileLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    profileLabel:SetPoint("TOPLEFT", 20, -48)
    profileLabel:SetText("Profile:")

    local dropDown = CreateFrame("Frame", "AddonControlProfileDropDown", f, "UIDropDownMenuTemplate")
    dropDown:SetPoint("LEFT", profileLabel, "RIGHT", -8, -2)
    UIDropDownMenu_SetWidth(dropDown, 195)
    f.profileDropDown = dropDown

    -- Default Star Button (strictly bound to displayed profile)
    local starBtn = CreateFrame("Button", nil, f)
    starBtn:SetSize(22, 22)
    starBtn:SetPoint("LEFT", dropDown, "RIGHT", -8, 2)
    local starTex = starBtn:CreateTexture(nil, "ARTWORK")
    starTex:SetAllPoints()
    starTex:SetTexture("Interface\\COMMON\\ReputationStar")
    starTex:SetTexCoord(0, 0.5, 0, 0.5)
    starBtn.tex = starTex
    starBtn:SetScript("OnEnter", function(selfBtn)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
        local pName = ns:GetDisplayedProfile()
        if not pName then
            GameTooltip:SetText("No Profile Selected", 0.7, 0.7, 0.7)
            GameTooltip:AddLine("Select or create a saved profile to set an account-wide default.", 0.8, 0.8, 0.8, true)
        elseif AddonControlDB.defaultProfile == pName then
            GameTooltip:SetText("Default Profile", 1, 0.82, 0)
            GameTooltip:AddLine("'" .. pName .. "' is currently the account-wide fallback profile for unassigned characters.", 1, 1, 1, true)
        else
            GameTooltip:SetText("Set as Default Profile", 1, 1, 1)
            GameTooltip:AddLine("Click to set '" .. pName .. "' as the fallback profile for unassigned characters.", 0.8, 0.8, 0.8, true)
        end
        GameTooltip:Show()
    end)
    starBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    starBtn:SetScript("OnClick", function()
        local pName = ns:GetDisplayedProfile()
        if pName and AddonControlDB.defaultProfile ~= pName then
            ns:ShowPopup("ADDONCONTROL_CONFIRM_SETDEFAULT", pName, nil, pName)
        end
    end)
    f.starBtn = starBtn

    local profActionsBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    profActionsBtn:SetSize(124, 22)
    profActionsBtn:SetPoint("LEFT", starBtn, "RIGHT", 6, 0)
    profActionsBtn:SetText("Profile Actions...")
    profActionsBtn:SetScript("OnClick", function()
        ns:GetDisplayedProfile()
        ns:NavigateToPanel(ns.panels.profileOptions, f)
    end)
    f.profActionsBtn = profActionsBtn

    local newProfBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    newProfBtn:SetSize(98, 22)
    newProfBtn:SetPoint("LEFT", profActionsBtn, "RIGHT", 6, 0)
    newProfBtn:SetText("New Profile")
    newProfBtn:SetScript("OnClick", function()
        ns:ShowPopup("ADDONCONTROL_NEW_PROFILE")
    end)

    UIDropDownMenu_Initialize(dropDown, function(selfDD, level)
        local sortedNames = ns:GetSortedProfileNames()
        local displayed = ns:GetDisplayedProfile()
        local active = AddonControlCharDB and AddonControlCharDB.activeProfile

        for _, pName in ipairs(sortedNames) do
            local info = UIDropDownMenu_CreateInfo()
            local tags = {}
            if active == pName then
                table.insert(tags, "|cff33ff99[Active]|r")
            end
            if AddonControlDB.defaultProfile == pName then
                table.insert(tags, "|cffffd100[Default]|r")
            end
            info.text = pName .. (#tags > 0 and (" " .. table.concat(tags, " ")) or "")
            info.value = pName
            info.checked = (displayed == pName)
            info.func = function()
                ns.state.selectedProfile = pName
                CloseDropDownMenus()
                ns:UpdateProfileHeaderUI()
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    -- Search Bar (Native 3.3.5a InputBoxTemplate)
    local searchLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    searchLabel:SetPoint("TOPLEFT", 20, -79)
    searchLabel:SetText("Search:")

    local searchBox = CreateFrame("EditBox", "AddonControlSearchBox", f, "InputBoxTemplate")
    searchBox:SetSize(250, 20)
    searchBox:SetPoint("LEFT", searchLabel, "RIGHT", 10, 0)
    searchBox:SetAutoFocus(false)
    searchBox:SetMaxLetters(64)
    searchBox:SetTextInsets(4, 20, 0, 0)

    local searchPlaceholder = searchBox:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    searchPlaceholder:SetPoint("LEFT", 6, 0)
    searchPlaceholder:SetText("Name, folder, author, or notes...")

    local clearSearchBtn = CreateFrame("Button", nil, searchBox)
    clearSearchBtn:SetSize(16, 16)
    clearSearchBtn:SetPoint("RIGHT", -3, 0)
    clearSearchBtn:Hide()
    local clearTex = clearSearchBtn:CreateTexture(nil, "ARTWORK")
    clearTex:SetAllPoints()
    clearTex:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    clearTex:SetAlpha(0.75)
    clearSearchBtn:SetScript("OnEnter", function() clearTex:SetAlpha(1.0) end)
    clearSearchBtn:SetScript("OnLeave", function() clearTex:SetAlpha(0.75) end)
    clearSearchBtn:SetScript("OnClick", function()
        searchBox:SetText("")
        searchBox:ClearFocus()
    end)

    searchBox:SetScript("OnEditFocusGained", function()
        searchPlaceholder:Hide()
    end)
    searchBox:SetScript("OnEditFocusLost", function(selfEB)
        if selfEB:GetText() == "" then
            searchPlaceholder:Show()
        end
    end)
    searchBox:SetScript("OnTextChanged", function(selfEB)
        local raw = selfEB:GetText() or ""
        if raw ~= "" then
            searchPlaceholder:Hide()
            clearSearchBtn:Show()
        else
            if not selfEB:HasFocus() then
                searchPlaceholder:Show()
            end
            clearSearchBtn:Hide()
        end
        ns.state.searchText = ns:Trim(raw):lower()
        ResetScrollToTop(f.scrollFrame)
        ns:RefreshMainWindow(false)
    end)
    searchBox:SetScript("OnEnterPressed", function(selfEB)
        selfEB:ClearFocus()
    end)
    searchBox:SetScript("OnEscapePressed", function(selfEB)
        if selfEB:GetText() ~= "" then
            selfEB:SetText("")
        else
            selfEB:ClearFocus()
        end
    end)
    f.searchBox = searchBox

    local countText = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    countText:SetPoint("TOPRIGHT", -20, -79)
    countText:SetJustifyH("RIGHT")
    countText:SetText("Showing 0 / 0")
    f.countText = countText

    -- Status Filter Toggle Bar
    f.filterButtons = {}
    local prevFilterBtn = nil
    for _, def in ipairs(FILTER_DEFS) do
        local btn = CreateFrame("Button", "AddonControlFilterBtn_" .. def.key, f, "UIPanelButtonTemplate")
        btn:SetSize(def.width, 20)
        if not prevFilterBtn then
            btn:SetPoint("TOPLEFT", 18, -104)
        else
            btn:SetPoint("LEFT", prevFilterBtn, "RIGHT", 4, 0)
        end
        btn:SetText(def.label)
        btn.filterKey = def.key
        btn:SetScript("OnClick", function(selfBtn)
            ns.state.statusFilter = selfBtn.filterKey
            ResetScrollToTop(f.scrollFrame)
            ns:RefreshMainWindow(false)
        end)
        btn:SetScript("OnEnter", function(selfBtn)
            GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
            GameTooltip:SetText("Filter: " .. def.label, 1, 0.82, 0)
            GameTooltip:AddLine(def.tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

        f.filterButtons[def.key] = btn
        prevFilterBtn = btn
    end

    -- Sortable Column Headers
    local nameHeader = CreateFrame("Button", nil, f)
    nameHeader:SetSize(280, 18)
    nameHeader:SetPoint("TOPLEFT", 64, -128)
    local nameHeaderText = nameHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nameHeaderText:SetPoint("LEFT", 0, 0)
    nameHeaderText:SetText("Addon Name (A-Z)")
    nameHeader:SetScript("OnEnter", function(selfBtn)
        nameHeaderText:SetTextColor(1, 1, 1)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOPLEFT")
        GameTooltip:SetText("Sort by Addon Name", 1, 0.82, 0)
        GameTooltip:AddLine("Click to sort alphabetically (A-Z or Z-A).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    nameHeader:SetScript("OnLeave", function()
        nameHeaderText:SetTextColor(1, 0.82, 0)
        GameTooltip:Hide()
    end)
    nameHeader:SetScript("OnClick", function()
        if ns.state.sortColumn == "name" then
            ns.state.sortAscending = not ns.state.sortAscending
        else
            ns.state.sortColumn = "name"
            ns.state.sortAscending = true
        end
        ns:RefreshMainWindow(false)
    end)
    f.nameHeaderText = nameHeaderText

    local memHeader = CreateFrame("Button", nil, f)
    memHeader:SetSize(210, 18)
    memHeader:SetPoint("TOPRIGHT", -38, -128)
    local memHeaderText = memHeader:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    memHeaderText:SetPoint("RIGHT", 0, 0)
    memHeaderText:SetText("Memory / Status")
    memHeader:SetScript("OnEnter", function(selfBtn)
        memHeaderText:SetTextColor(1, 1, 1)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOPRIGHT")
        GameTooltip:SetText("Sort by Memory Usage", 1, 0.82, 0)
        GameTooltip:AddLine("Click to rescan live memory usage and sort (High-Low or Low-High).", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    memHeader:SetScript("OnLeave", function()
        memHeaderText:SetTextColor(1, 0.82, 0)
        GameTooltip:Hide()
    end)
    memHeader:SetScript("OnClick", function()
        if ns.state.sortColumn == "memory" then
            ns.state.sortAscending = not ns.state.sortAscending
        else
            ns.state.sortColumn = "memory"
            ns.state.sortAscending = false
        end
        -- Always refresh live usage when sorting by memory
        ns:RefreshMainWindow(true)
    end)
    f.memHeaderText = memHeaderText

    -- List Backdrop (362px tall -> 14 rows of 25px = 350px + 6px top/bottom padding)
    local listBg = CreateFrame("Frame", nil, f)
    listBg:SetPoint("TOPLEFT", 16, -148)
    listBg:SetPoint("BOTTOMRIGHT", -16, 66)
    listBg:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 }
    })
    listBg:SetBackdropColor(0.05, 0.05, 0.05, 0.85)

    local emptyText = listBg:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    emptyText:SetPoint("CENTER", 0, 0)
    emptyText:SetText("No addons match the current search or filter.")
    emptyText:Hide()
    f.emptyText = emptyText

    -- FauxScrollFrame
    local scrollFrame = CreateFrame("ScrollFrame", "AddonControlFauxScrollFrame", listBg, "FauxScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 4, -6)
    scrollFrame:SetPoint("BOTTOMRIGHT", -26, 6)
    scrollFrame:SetScript("OnVerticalScroll", function(selfSF, offset)
        FauxScrollFrame_OnVerticalScroll(selfSF, offset, ns.ROW_HEIGHT, function()
            ns:UpdateScrollRows()
        end)
    end)
    f.scrollFrame = scrollFrame

    -- Create Recycled Rows
    f.rows = {}
    for i = 1, self.NUM_ROWS do
        local row = CreateFrame("Button", "AddonControlRow" .. i, listBg)
        row:SetSize(530, self.ROW_HEIGHT)
        row:SetPoint("TOPLEFT", 8, -6 - (i - 1) * self.ROW_HEIGHT)

        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        highlight:SetBlendMode("ADD")
        highlight:SetAlpha(0.35)

        -- 1. Padlock ("Always Load") Button
        local lockBtn = CreateFrame("Button", nil, row)
        lockBtn:SetSize(20, 20)
        lockBtn:SetPoint("LEFT", 2, 0)
        lockBtn:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")

        local lockTex = lockBtn:CreateTexture(nil, "ARTWORK")
        lockTex:SetSize(18, 18)
        lockTex:SetPoint("CENTER", 0, 0)
        lockTex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-LOCK")
        lockBtn.tex = lockTex

        lockBtn:SetScript("OnEnter", function(selfBtn)
            local data = row.addonData
            if not data then return end
            GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
            if data.name == ns.ADDON_NAME then
                GameTooltip:SetText("Protected Addon Manager", 1, 0.82, 0)
                GameTooltip:AddLine(ns.ADDON_TITLE .. " stays locked so you never lock yourself out.", 1, 1, 1, true)
            elseif data.isLocked then
                GameTooltip:SetText("Locked: Always Load on All Characters", 1, 0.82, 0)
                GameTooltip:AddLine("Click the padlock to unlock this addon.", 0.8, 0.8, 0.8, true)
            else
                GameTooltip:SetText("Unlocked (Click to Lock as Always Load)", 1, 1, 1)
                GameTooltip:AddLine("Locked addons are protected across all profiles and automatically enabled on every character.", 0.8, 0.8, 0.8, true)
            end
            GameTooltip:Show()
        end)
        lockBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        lockBtn:SetScript("OnClick", function()
            local data = row.addonData
            if not data then return end
            ns:ToggleAddonLock(data.name)
        end)
        row.lockBtn = lockBtn

        -- 2. Enable Checkbox
        local checkBtn = CreateFrame("CheckButton", "AddonControlRowCheck" .. i, row, "UICheckButtonTemplate")
        checkBtn:SetSize(22, 22)
        checkBtn:SetPoint("LEFT", lockBtn, "RIGHT", 4, 0)
        checkBtn:SetScript("OnClick", function(selfCB)
            local data = row.addonData
            if not data then return end
            if data.isLocked then
                selfCB:SetChecked(true)
                return
            end
            local newState = selfCB:GetChecked() and true or false
            ns:ToggleAddon(data.name, newState)
        end)
        row.checkBtn = checkBtn

        -- 3. Addon Title
        local nameText = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        nameText:SetPoint("LEFT", checkBtn, "RIGHT", 4, 0)
        nameText:SetSize(268, 16)
        nameText:SetJustifyH("LEFT")
        row.nameText = nameText

        -- 4. Inline Load-on-Demand Button
        local loadBtn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        loadBtn:SetSize(46, 19)
        loadBtn:SetPoint("RIGHT", -4, 0)
        loadBtn:SetText("Load")
        loadBtn:Hide()
        loadBtn:SetScript("OnClick", function()
            local data = row.addonData
            if data then
                ns:LoadOnDemandNow(data.name)
            end
        end)
        loadBtn:SetScript("OnEnter", function(selfBtn)
            GameTooltip:SetOwner(selfBtn, "ANCHOR_RIGHT")
            GameTooltip:SetText("Load on Demand", 0.3, 0.85, 1.0)
            GameTooltip:AddLine("Click to load this addon into memory immediately without reloading your UI.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        loadBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.loadBtn = loadBtn

        -- 5. Status / Memory / CPU Text
        local statusText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        statusText:SetPoint("RIGHT", -6, 0)
        statusText:SetSize(202, 16)
        statusText:SetJustifyH("RIGHT")
        row.statusText = statusText

        -- Full-Row Click & Tooltip
        row:SetScript("OnClick", function(selfRow)
            local data = selfRow.addonData
            if not data then return end
            if IsShiftKeyDown() then
                ns:ToggleAddonLock(data.name)
            elseif not data.isLocked then
                ns:ToggleAddon(data.name, not data.isChecked)
            end
        end)
        row:SetScript("OnEnter", function(selfRow)
            if selfRow.addonData then
                ShowAddonRowTooltip(selfRow, selfRow.addonData)
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)

        f.rows[i] = row
    end

    -- Bottom Action Buttons
    local enableAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    enableAllBtn:SetSize(84, 24)
    enableAllBtn:SetPoint("BOTTOMLEFT", 16, 34)
    enableAllBtn:SetText("Enable All")
    enableAllBtn:SetScript("OnClick", function()
        ns:ShowPopup("ADDONCONTROL_CONFIRM_ENABLE_ALL")
    end)

    local disableAllBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    disableAllBtn:SetSize(84, 24)
    disableAllBtn:SetPoint("LEFT", enableAllBtn, "RIGHT", 5, 0)
    disableAllBtn:SetText("Disable All")
    disableAllBtn:SetScript("OnClick", function()
        ns:ShowPopup("ADDONCONTROL_CONFIRM_DISABLE_ALL")
    end)

    local revertBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    revertBtn:SetSize(72, 24)
    revertBtn:SetPoint("LEFT", disableAllBtn, "RIGHT", 5, 0)
    revertBtn:SetText("Revert")
    revertBtn:SetScript("OnClick", function()
        ns:RevertChanges()
    end)
    revertBtn:SetScript("OnEnter", function(selfBtn)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_TOP")
        GameTooltip:SetText("Revert Changes", 1, 0.82, 0)
        GameTooltip:AddLine("Restore all unlocked addons to their enabled/disabled state from when you logged in.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    revertBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.revertBtn = revertBtn

    local reportBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    reportBtn:SetSize(80, 24)
    reportBtn:SetPoint("LEFT", revertBtn, "RIGHT", 5, 0)
    reportBtn:SetText("Report...")
    reportBtn:SetScript("OnClick", function()
        ns:NavigateToPanel(ns.panels.report, f)
    end)

    local reloadBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    reloadBtn:SetSize(148, 24)
    reloadBtn:SetPoint("BOTTOMRIGHT", -16, 34)
    reloadBtn:SetText("Reload UI")
    reloadBtn:SetScript("OnClick", function()
        ns:RequestReloadUI()
    end)
    f.reloadBtn = reloadBtn

    -- Footer with Version and Author from .toc
    local footer = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOM", 0, 13)
    footer:SetText(self.FOOTER_TEXT)

    f:SetScript("OnShow", function()
        ns:RefreshMainWindow(true)
    end)
    f:SetScript("OnHide", function()
        CloseDropDownMenus()
        if f.searchBox and f.searchBox:HasFocus() then
            f.searchBox:ClearFocus()
        end
    end)

    self.panels.main = f
    return f
end

-- ============================================================================
-- UI REFRESH FUNCTIONS
-- ============================================================================
function ns:UpdateProfileHeaderUI()
    local f = self.panels.main
    if not f then
        return
    end

    local displayed = self:GetDisplayedProfile()
    local active = AddonControlCharDB and AddonControlCharDB.activeProfile

    if displayed then
        local displayLabel
        if displayed == active then
            displayLabel = displayed .. (self:IsActiveProfileModified() and " |cffff9900(Modified)|r" or "")
        else
            displayLabel = displayed .. " |cff88ccff(Selected)|r"
        end
        UIDropDownMenu_SetText(f.profileDropDown, displayLabel)

        if AddonControlDB.defaultProfile == displayed then
            f.starBtn.tex:SetVertexColor(1, 0.85, 0, 1)
        else
            f.starBtn.tex:SetVertexColor(0.45, 0.45, 0.45, 0.8)
        end
        f.starBtn:Enable()
    else
        UIDropDownMenu_SetText(f.profileDropDown, "|cff999999No Active Profile|r")
        f.starBtn.tex:SetVertexColor(0.3, 0.3, 0.3, 0.45)
        f.starBtn:Disable()
    end
end

function ns:UpdateFilterButtonsUI()
    local f = self.panels.main
    if not f or not f.filterButtons then
        return
    end

    local current = self.state.statusFilter or "ALL"
    for key, btn in pairs(f.filterButtons) do
        if key == current then
            btn:LockHighlight()
            btn:SetNormalFontObject(GameFontHighlightSmall)
        else
            btn:UnlockHighlight()
            btn:SetNormalFontObject(GameFontNormalSmall)
        end
    end
end

local function FormatUsageString(data, trackCPU)
    local memStr = ns:FormatMemory(data.memory)
    if trackCPU and data.cpu and data.cpu > 0 then
        return memStr .. " |cff99ccff(" .. ns:FormatCPU(data.cpu) .. ")|r"
    end
    return memStr
end

function ns:UpdateScrollRows()
    local f = self.panels.main
    if not f then
        return
    end

    local numAddons = #filteredAddons
    FauxScrollFrame_Update(f.scrollFrame, numAddons, self.NUM_ROWS, self.ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(f.scrollFrame)
    local trackCPU = self:IsScriptProfileEnabled()

    if numAddons == 0 then
        f.emptyText:Show()
    else
        f.emptyText:Hide()
    end

    for i = 1, self.NUM_ROWS do
        local row = f.rows[i]
        local data = filteredAddons[offset + i]

        if data then
            row.addonData = data
            row:Show()

            -- Padlock & Checkbox State
            if data.isLocked then
                row.lockBtn.tex:SetDesaturated(false)
                row.lockBtn.tex:SetVertexColor(1.0, 0.85, 0.0)
                row.lockBtn.tex:SetAlpha(1.0)
                row.checkBtn:SetChecked(true)
                row.checkBtn:Disable()
            else
                row.lockBtn.tex:SetDesaturated(true)
                row.lockBtn.tex:SetVertexColor(0.65, 0.65, 0.65)
                row.lockBtn.tex:SetAlpha(0.4)
                row.checkBtn:Enable()
                row.checkBtn:SetChecked(data.isChecked)
            end

            row.nameText:SetText(data.title)

            -- Determine whether inline LoD "Load" button should be displayed
            local canLoadNow = (
                data.isChecked
                and data.isLOD
                and not data.isLoaded
                and not self:IsUnloadableReason(data.reason)
                and (data.reason ~= "DEP_DISABLED" or self:AreRequiredDepsSatisfied(data))
            )

            if canLoadNow then
                row.loadBtn:Show()
                row.statusText:ClearAllPoints()
                row.statusText:SetPoint("RIGHT", row.loadBtn, "LEFT", -6, 0)
                row.statusText:SetWidth(150)
            else
                row.loadBtn:Hide()
                row.statusText:ClearAllPoints()
                row.statusText:SetPoint("RIGHT", -6, 0)
                row.statusText:SetWidth(202)
            end

            -- Row Color & Status Text
            if data.isLocked and not data.isLoaded then
                if self:IsUnloadableReason(data.reason) then
                    row.nameText:SetTextColor(1.0, 0.25, 0.25)
                    row.statusText:SetText("|cffff3333" .. self:GetReasonText(data.reason) .. "|r |cffffd100[Always]|r")
                elseif data.isLOD then
                    row.nameText:SetTextColor(0.3, 0.85, 1.0)
                    row.statusText:SetText("|cff4dd9ffLoD|r |cffffd100[Always]|r")
                else
                    row.nameText:SetTextColor(1.0, 0.6, 0.2)
                    row.statusText:SetText("|cffff9933Will Load on Reload|r |cffffd100[Always]|r")
                end
            elseif data.isLocked and data.isLoaded then
                row.nameText:SetTextColor(1.0, 0.9, 0.5)
                row.statusText:SetText(FormatUsageString(data, trackCPU) .. " |cffffd100[Always]|r")
            elseif data.isLoaded and data.isChecked then
                row.nameText:SetTextColor(1.0, 1.0, 1.0)
                row.statusText:SetText(FormatUsageString(data, trackCPU))
            elseif data.isLoaded and not data.isChecked then
                row.nameText:SetTextColor(1.0, 0.85, 0.2)
                row.statusText:SetText("|cffffff33" .. self:FormatMemory(data.memory) .. " (Will Unload)|r")
            elseif not data.isLoaded and data.isChecked then
                if self:IsUnloadableReason(data.reason) then
                    row.nameText:SetTextColor(1.0, 0.25, 0.25)
                    row.statusText:SetText("|cffff3333" .. self:GetReasonText(data.reason) .. "|r")
                elseif data.reason == "DEP_DISABLED" and not self:AreRequiredDepsSatisfied(data) then
                    row.nameText:SetTextColor(1.0, 0.45, 0.25)
                    row.statusText:SetText("|cffff6633" .. self:GetReasonText(data.reason) .. "|r")
                elseif data.isLOD then
                    row.nameText:SetTextColor(0.3, 0.85, 1.0)
                    row.statusText:SetText("|cff4dd9ffLoad on Demand|r")
                else
                    row.nameText:SetTextColor(0.25, 1.0, 0.25)
                    row.statusText:SetText("|cff33ff33Will Load on Reload|r")
                end
            else
                if self:IsUnloadableReason(data.reason) then
                    row.nameText:SetTextColor(0.7, 0.4, 0.4)
                    row.statusText:SetText("|cffb36666Disabled (" .. self:GetReasonText(data.reason) .. ")|r")
                else
                    row.nameText:SetTextColor(0.5, 0.5, 0.5)
                    row.statusText:SetText("|cff808080Disabled|r")
                end
            end
        else
            row.addonData = nil
            row:Hide()
        end
    end

    -- Dynamic Reload UI & Revert button state
    local hasPending, pendingCount = self:HasPendingChanges()
    if hasPending then
        f.reloadBtn:SetText(string.format("|cff33ff33Reload UI (%d)|r", pendingCount))
    else
        f.reloadBtn:SetText("Reload UI")
    end

    if f.revertBtn then
        if self:HasRevertableChanges() then
            f.revertBtn:Enable()
        else
            f.revertBtn:Disable()
        end
    end
end

function ns:RefreshMainWindow(scanMemory)
    local f = self.panels.main
    if not f then
        return
    end

    local totalMem, totalCPU = self:RefreshAddonCache(scanMemory)
    local loadedCount = RebuildFilteredList()

    if self:IsScriptProfileEnabled() then
        f.totalMemText:SetText(string.format(
            "Mem: |cffffd100%s|r  CPU: |cff99ccff%s|r",
            self:FormatMemory(totalMem),
            self:FormatCPU(totalCPU)
        ))
    else
        f.totalMemText:SetText("Total Memory: |cffffd100" .. self:FormatMemory(totalMem) .. "|r")
    end

    f.countText:SetText(string.format(
        "Showing |cffffd100%d|r / %d  (%d loaded)",
        #filteredAddons,
        #self.addonCache,
        loadedCount
    ))

    if self.state.sortColumn == "name" then
        f.nameHeaderText:SetText("Addon Name " .. (self.state.sortAscending and "(A-Z)" or "(Z-A)"))
        f.memHeaderText:SetText(self:IsScriptProfileEnabled() and "Memory / CPU / Status" or "Memory / Status")
    else
        f.nameHeaderText:SetText("Addon Name")
        f.memHeaderText:SetText("Memory / Status " .. (self.state.sortAscending and "(Low-High)" or "(High-Low)"))
    end

    self:UpdateProfileHeaderUI()
    self:UpdateFilterButtonsUI()
    self:UpdateScrollRows()
end
