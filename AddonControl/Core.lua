local ADDON_NAME, ns = ...

-- Pull title, version, and author dynamically from the .toc file only
local ADDON_TITLE = GetAddOnMetadata(ADDON_NAME, "Title") or ADDON_NAME
local ADDON_VERSION = GetAddOnMetadata(ADDON_NAME, "Version") or ""
local ADDON_AUTHOR = GetAddOnMetadata(ADDON_NAME, "Author") or ""

local function BuildFooterText()
    local text = ADDON_TITLE
    if ADDON_VERSION ~= "" then
        text = text .. " v" .. ADDON_VERSION
    end
    if ADDON_AUTHOR ~= "" then
        text = text .. " by " .. ADDON_AUTHOR
    end
    return text
end

ns.ADDON_NAME = ADDON_NAME
ns.ADDON_TITLE = ADDON_TITLE
ns.ADDON_VERSION = ADDON_VERSION
ns.ADDON_AUTHOR = ADDON_AUTHOR
ns.FOOTER_TEXT = BuildFooterText()

-- Shared core event frame
ns.coreFrame = CreateFrame("Frame", "AddonControlCoreFrame")

-- UI panel registry populated by UI_*.lua modules
ns.panels = {}

-- Layout constants
ns.NUM_ROWS = 14
ns.ROW_HEIGHT = 25

-- Shared runtime state
ns.state = {
    enabledState = {},       -- [addonName] = true/false (desired state for next reload)
    loginSnapshot = {},      -- [addonName] = true/false (initial state at PLAYER_LOGIN for Revert)
    sortColumn = "name",     -- "name" or "memory"
    sortAscending = true,    -- Default A-Z
    searchText = "",
    statusFilter = "ALL",    -- "ALL", "ENABLED", "DISABLED", "LOCKED", "LOD", "PENDING"
    selectedProfile = nil,   -- Currently inspected profile in dropdown / Profile Options
    reportFormat = "DEFAULT", -- "DEFAULT", "DISCORD", or "TAB"
    reportScope = "ALL_LOADED", -- "ALL_LOADED" or "ACTIVE_PROFILE"
    activeSlashCommand = "/ac",
    loginGreetingPending = true,
    lockedMissingOnLogin = false,
}

-- Cached addon metadata (built once at login; mutable fields updated in-place)
ns.addonCache = {}
ns.addonByName = {}
ns.reverseDeps = {}

-- Fallback labels for 3.3.5a GetAddOnInfo() failure reasons if not present in _G["ADDON_"..reason]
local FALLBACK_REASONS = {
    MISSING = "Missing",
    DISABLED = "Disabled",
    DEMAND_LOADED = "Load on Demand",
    INTERFACE_VERSION = "Out of Date",
    INCOMPATIBLE = "Incompatible",
    CORRUPT = "Corrupt",
    BANNED = "Banned",
    INSECURE = "Insecure",
    DEP_MISSING = "Dependency Missing",
    DEP_DISABLED = "Dependency Disabled",
    DEP_CORRUPT = "Dependency Corrupt",
    DEP_INCOMPATIBLE = "Dependency Incompatible",
    DEP_INTERFACE_VERSION = "Dependency Out of Date",
    DEP_BANNED = "Dependency Banned",
    DEP_DEMAND_LOADED = "Dependency Load on Demand",
    DEP_NOT_DEMAND_LOADED = "Dependency Not Load on Demand",
}

-- Reasons that prevent an addon from loading even after ReloadUI
local UNLOADABLE_REASONS = {
    MISSING = true,
    INTERFACE_VERSION = true,
    INCOMPATIBLE = true,
    CORRUPT = true,
    BANNED = true,
    INSECURE = true,
    DEP_MISSING = true,
    DEP_CORRUPT = true,
    DEP_INCOMPATIBLE = true,
    DEP_INTERFACE_VERSION = true,
    DEP_BANNED = true,
}

-- ============================================================================
-- FORMATTING, CHAT & VALIDATION HELPERS
-- ============================================================================
function ns:Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99[" .. self.ADDON_TITLE .. "]:|r " .. tostring(msg))
    end
end

function ns:Trim(str)
    if type(str) ~= "string" then
        return ""
    end
    return (str:gsub("^%s*(.-)%s*$", "%1"))
end

-- Strip WoW color codes and inline texture tags for clean sorting & export
function ns:StripColors(str)
    if not str then
        return ""
    end
    str = str:gsub("|c%x%x%x%x%x%x%x%x", "")
    str = str:gsub("|r", "")
    str = str:gsub("|T.-|t", "")
    return str
end

function ns:FormatMemory(kb)
    if not kb or kb <= 0 then
        return "0 KB"
    elseif kb >= 1024 then
        return string.format("%.2f MB", kb / 1024)
    else
        return string.format("%.0f KB", kb)
    end
end

function ns:FormatMemorySplit(kb)
    if not kb or kb <= 0 then
        return "0", "KB"
    elseif kb >= 1024 then
        return string.format("%.2f", kb / 1024), "MB"
    else
        return string.format("%.0f", kb), "KB"
    end
end

function ns:IsScriptProfileEnabled()
    return GetCVar and GetCVar("scriptProfile") == "1"
end

function ns:FormatCPU(ms)
    if not ms or ms <= 0 then
        return "0.0 ms"
    elseif ms >= 1000 then
        return string.format("%.2f s", ms / 1000)
    else
        return string.format("%.1f ms", ms)
    end
end

function ns:GetReasonText(reason)
    if not reason or reason == "" then
        return "Unable to Load"
    end
    local localized = _G["ADDON_" .. reason]
    if type(localized) == "string" and localized ~= "" then
        return localized
    end
    return FALLBACK_REASONS[reason] or reason
end

function ns:IsUnloadableReason(reason)
    return reason ~= nil and UNLOADABLE_REASONS[reason] == true
end

function ns:SanitizeProfileName(rawName)
    local name = self:Trim(rawName)
    if name == "" then
        return nil, "Profile name cannot be empty."
    end
    if #name > 32 then
        return nil, "Profile name must be 32 characters or fewer."
    end
    if name:find("|", 1, true) or name:find("%", 1, true) or name:find("[%c]") then
        return nil, "Profile name cannot contain '|', '%', or control characters."
    end
    return name, nil
end

-- WoW 3.3.5a-safe StaticPopup wrapper:
-- Stock 3.3.5a StaticPopup_Show(which, text_arg1, text_arg2) only accepts 3 arguments
-- and requires assigning dialog.data manually after creation.
function ns:ShowPopup(which, arg1, arg2, data, editText)
    local dialog = StaticPopup_Show(which, arg1, arg2)
    if dialog then
        dialog.data = data
        if editText ~= nil then
            local eb = dialog.editBox or _G[dialog:GetName() .. "EditBox"]
            if eb then
                eb:SetText(editText)
                eb:HighlightText()
                eb:SetFocus()
            end
        end
    end
    return dialog
end

-- ============================================================================
-- ADDON METADATA CACHE (One-time static build + zero-alloc in-place refresh)
-- ============================================================================
function ns:BuildAddonCache()
    wipe(self.addonCache)
    wipe(self.addonByName)
    wipe(self.reverseDeps)

    local numAddons = GetNumAddOns()
    for i = 1, numAddons do
        local name, title, notes, enabled, loadable, reason = GetAddOnInfo(i)
        if name then
            local rawTitle = (title and title ~= "") and title or name
            local cleanTitle = self:StripColors(rawTitle)
            local author = GetAddOnMetadata(i, "Author") or ""
            local version = GetAddOnMetadata(i, "Version") or ""
            local rawNotes = notes or ""
            local cleanNotes = self:StripColors(rawNotes)

            local deps = {}
            local rawDeps = { GetAddOnDependencies(i) }
            for _, dep in ipairs(rawDeps) do
                if dep and dep ~= "" then
                    table.insert(deps, dep)
                    if not self.reverseDeps[dep] then
                        self.reverseDeps[dep] = {}
                    end
                    table.insert(self.reverseDeps[dep], name)
                end
            end

            local optDeps = {}
            if GetAddOnOptionalDependencies then
                local rawOpt = { GetAddOnOptionalDependencies(i) }
                for _, dep in ipairs(rawOpt) do
                    if dep and dep ~= "" then
                        table.insert(optDeps, dep)
                    end
                end
            end

            local isLOD = (IsAddOnLoadOnDemand(i) == 1 or IsAddOnLoadOnDemand(i) == true)
            local isLoaded = (IsAddOnLoaded(i) == 1 or IsAddOnLoaded(i) == true)
            local isEnabled = (enabled == 1 or enabled == true)
            local isLoadable = (loadable == 1 or loadable == true)

            local rec = {
                index = i,
                name = name,
                nameLower = name:lower(),
                title = rawTitle,
                cleanTitle = cleanTitle,
                cleanTitleLower = cleanTitle:lower(),
                author = author,
                authorLower = self:StripColors(author):lower(),
                version = version,
                notes = rawNotes,
                notesLower = cleanNotes:lower(),
                deps = deps,
                optDeps = optDeps,
                isLOD = isLOD,
                -- Mutable runtime fields updated in-place
                enabledClient = isEnabled,
                loadable = isLoadable,
                reason = reason,
                isLoaded = isLoaded,
                isLocked = false,
                isChecked = isEnabled,
                isPending = false,
                memory = 0,
                cpu = 0,
            }

            table.insert(self.addonCache, rec)
            self.addonByName[name] = rec
        end
    end
end

function ns:RefreshAddonCache(scanMemory)
    local trackCPU = self:IsScriptProfileEnabled()
    if scanMemory then
        UpdateAddOnMemoryUsage()
        if trackCPU and UpdateAddOnCPUUsage then
            UpdateAddOnCPUUsage()
        end
    end

    local totalMem = 0
    local totalCPU = 0
    local enabledState = self.state.enabledState
    local alwaysLoad = AddonControlDB and AddonControlDB.alwaysLoad or nil

    for i = 1, #self.addonCache do
        local rec = self.addonCache[i]
        local _, _, _, enabled, loadable, reason = GetAddOnInfo(rec.index)
        local isLoaded = (IsAddOnLoaded(rec.index) == 1 or IsAddOnLoaded(rec.index) == true)
        local isLocked = (alwaysLoad and alwaysLoad[rec.name]) and true or false
        local isChecked = isLocked or (enabledState[rec.name] and true or false)

        rec.enabledClient = (enabled == 1 or enabled == true)
        rec.loadable = (loadable == 1 or loadable == true)
        rec.reason = reason
        rec.isLoaded = isLoaded
        rec.isLocked = isLocked
        rec.isChecked = isChecked

        if isLoaded then
            local mem = GetAddOnMemoryUsage(rec.index) or 0
            rec.memory = mem
            totalMem = totalMem + mem
            if trackCPU and GetAddOnCPUUsage then
                local cpu = GetAddOnCPUUsage(rec.index) or 0
                rec.cpu = cpu
                totalCPU = totalCPU + cpu
            else
                rec.cpu = 0
            end
        else
            rec.memory = 0
            rec.cpu = 0
        end

        if self.IsAddonPending then
            rec.isPending = self:IsAddonPending(rec)
        else
            rec.isPending = false
        end
    end

    return totalMem, totalCPU
end

-- ============================================================================
-- SAVEDVARIABLES INITIALIZATION & LEGACY MIGRATION
-- ============================================================================
function ns:InitializeDatabase()
    if type(AddonControlDB) ~= "table" then
        AddonControlDB = {}
    end
    if type(AddonControlDB.profiles) ~= "table" then
        AddonControlDB.profiles = {}
    end
    if type(AddonControlDB.alwaysLoad) ~= "table" then
        AddonControlDB.alwaysLoad = {}
    end
    if type(AddonControlDB.minimapPos) ~= "number" then
        AddonControlDB.minimapPos = 225
    end
    if type(AddonControlDB.hideMinimap) ~= "boolean" then
        AddonControlDB.hideMinimap = false
    end
    if AddonControlDB.minimapShape ~= "ROUND" and AddonControlDB.minimapShape ~= "SQUARE" then
        AddonControlDB.minimapShape = "ROUND"
    end
    if type(AddonControlDB.showGameMenuButton) ~= "boolean" then
        AddonControlDB.showGameMenuButton = true
    end
    if type(AddonControlDB.windowPositions) ~= "table" then
        AddonControlDB.windowPositions = {}
    end

    if type(AddonControlCharDB) ~= "table" then
        AddonControlCharDB = {}
    end

    -- Legacy SavedVariables migration: replace leftover "Custom" magic string with nil
    if AddonControlCharDB.activeProfile == "Custom" and not AddonControlDB.profiles["Custom"] then
        AddonControlCharDB.activeProfile = nil
    end
    if AddonControlDB.defaultProfile == "Custom" and not AddonControlDB.profiles["Custom"] then
        AddonControlDB.defaultProfile = nil
    end
    AddonControlDB.dbVersion = 2

    -- Self-protection: Always keep this addon manager locked so user cannot lock themselves out
    AddonControlDB.alwaysLoad[self.ADDON_NAME] = true

    -- Build one-time static metadata cache
    self:BuildAddonCache()

    -- Populate initial enabledState and loginSnapshot from client state
    wipe(self.state.enabledState)
    wipe(self.state.loginSnapshot)
    for i = 1, #self.addonCache do
        local rec = self.addonCache[i]
        local isEnabled = rec.enabledClient or rec.isLoaded
        self.state.enabledState[rec.name] = isEnabled
        self.state.loginSnapshot[rec.name] = isEnabled
    end

    -- Ensure at least one valid account-wide profile and defaultProfile exist
    if not AddonControlDB.defaultProfile or not AddonControlDB.profiles[AddonControlDB.defaultProfile] then
        local firstProfile = next(AddonControlDB.profiles)
        if firstProfile then
            AddonControlDB.defaultProfile = firstProfile
        else
            AddonControlDB.defaultProfile = "Default"
            AddonControlDB.profiles["Default"] = self:GetCurrentCheckedAddonsTable()
        end
    end
end

-- ============================================================================
-- FRAME POSITIONING, CLAMPING & PANEL NAVIGATION
-- ============================================================================
function ns:RestoreWindowPosition(frame, posKey, defaultX, defaultY)
    frame:ClearAllPoints()
    local saved = AddonControlDB and AddonControlDB.windowPositions and AddonControlDB.windowPositions[posKey]
    if type(saved) == "table" and saved.point and saved.relPoint and saved.x and saved.y then
        frame:SetPoint(saved.point, UIParent, saved.relPoint, saved.x, saved.y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", defaultX or 0, defaultY or 0)
    end
end

function ns:MakeFrameMovable(frame, posKey, defaultX, defaultY)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")

    self:RestoreWindowPosition(frame, posKey, defaultX, defaultY)

    frame:SetScript("OnDragStart", function(selfFrame)
        selfFrame:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(selfFrame)
        selfFrame:StopMovingOrSizing()
        if posKey and AddonControlDB and AddonControlDB.windowPositions then
            local point, _, relPoint, x, y = selfFrame:GetPoint(1)
            if point and relPoint then
                AddonControlDB.windowPositions[posKey] = {
                    point = point,
                    relPoint = relPoint,
                    x = math.floor(x + 0.5),
                    y = math.floor(y + 0.5),
                }
            end
        end
    end)
end

function ns:ResetWindowPositions()
    if AddonControlDB then
        AddonControlDB.windowPositions = {}
    end
    if self.panels.main then
        self:RestoreWindowPosition(self.panels.main, "main", 0, 0)
    end
    if self.panels.report then
        self:RestoreWindowPosition(self.panels.report, "report", 0, 0)
    end
    if self.panels.profileOptions then
        self:RestoreWindowPosition(self.panels.profileOptions, "profileOptions", 0, 20)
    end
    self:Print("Window positions reset to center.")
end

function ns:NavigateToPanel(targetPanel, sourcePanel)
    if not targetPanel then
        return
    end
    targetPanel.parentPanel = sourcePanel

    if targetPanel.backBtn then
        if sourcePanel and sourcePanel.panelTitle then
            targetPanel.backBtn:SetText("<< Back (" .. sourcePanel.panelTitle .. ")")
            targetPanel.backBtn:Show()
            targetPanel.backBtn:Enable()
        else
            targetPanel.backBtn:Hide()
        end
    end

    targetPanel:Show()
    targetPanel:Raise()
end

function ns:GoBackFromPanel(currentPanel)
    if not currentPanel then
        return
    end
    local parent = currentPanel.parentPanel
    currentPanel.parentPanel = nil
    currentPanel:Hide()

    if parent then
        parent:Show()
        parent:Raise()
    end
end

function ns:RefreshAllUI(scanMemory)
    if self.panels.main and self.panels.main:IsShown() and self.RefreshMainWindow then
        self:RefreshMainWindow(scanMemory and true or false)
    end
    if self.panels.profileOptions and self.panels.profileOptions:IsShown() and self.panels.profileOptions.UpdateDisplay then
        self.panels.profileOptions:UpdateDisplay()
    end
    if self.panels.report and self.panels.report:IsShown() and self.panels.report.GenerateReportText then
        self.panels.report:GenerateReportText()
    end
end
