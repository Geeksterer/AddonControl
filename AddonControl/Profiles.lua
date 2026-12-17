local _, ns = ...

-- ============================================================================
-- PROFILE LOOKUP & STATE QUERIES
-- ============================================================================
function ns:IsValidProfile(profileName)
    return type(profileName) == "string"
        and AddonControlDB ~= nil
        and AddonControlDB.profiles ~= nil
        and AddonControlDB.profiles[profileName] ~= nil
end

function ns:GetSortedProfileNames()
    local names = {}
    if AddonControlDB and AddonControlDB.profiles then
        for k in pairs(AddonControlDB.profiles) do
            table.insert(names, k)
        end
    end
    table.sort(names, function(a, b)
        local la, lb = a:lower(), b:lower()
        if la == lb then
            return a < b
        end
        return la < lb
    end)
    return names
end

function ns:GetCurrentCheckedAddonsTable()
    local tbl = {}
    local enabledState = self.state.enabledState
    local alwaysLoad = AddonControlDB and AddonControlDB.alwaysLoad or nil

    for i = 1, #self.addonCache do
        local name = self.addonCache[i].name
        if enabledState[name] or (alwaysLoad and alwaysLoad[name]) then
            tbl[name] = true
        end
    end
    return tbl
end

-- Checks if current enabledState differs from the active saved profile (ignoring Always Load)
function ns:IsActiveProfileModified()
    local activeName = AddonControlCharDB and AddonControlCharDB.activeProfile
    if not self:IsValidProfile(activeName) then
        return true
    end

    local savedProfile = AddonControlDB.profiles[activeName]
    local enabledState = self.state.enabledState
    local alwaysLoad = AddonControlDB.alwaysLoad

    for i = 1, #self.addonCache do
        local name = self.addonCache[i].name
        if not alwaysLoad[name] then
            local isChecked = enabledState[name] and true or false
            local inProfile = savedProfile[name] and true or false
            if isChecked ~= inProfile then
                return true
            end
        end
    end
    return false
end

-- Checks whether all required dependencies of an addon are installed and checked
function ns:AreRequiredDepsSatisfied(rec)
    if not rec or not rec.deps or #rec.deps == 0 then
        return true
    end
    local enabledState = self.state.enabledState
    local alwaysLoad = AddonControlDB and AddonControlDB.alwaysLoad or nil
    for _, depName in ipairs(rec.deps) do
        local depRec = self.addonByName[depName]
        if not depRec then
            return false
        end
        if not (enabledState[depName] or (alwaysLoad and alwaysLoad[depName])) then
            return false
        end
        if self:IsUnloadableReason(depRec.reason) then
            return false
        end
    end
    return true
end

-- Dynamically determines whether a single addon requires a ReloadUI to match desired state
function ns:IsAddonPending(rec)
    if not rec then
        return false
    end

    -- Loaded now, but user unchecked it -> will unload on reload
    if rec.isLoaded and not rec.isChecked then
        return true
    end

    -- Not loaded now, and user checked it -> pending only if it will actually load on reload
    if not rec.isLoaded and rec.isChecked then
        if rec.isLOD then
            return false
        end
        if self:IsUnloadableReason(rec.reason) then
            return false
        end
        if rec.reason == "DEP_DISABLED" then
            return self:AreRequiredDepsSatisfied(rec)
        end
        return true
    end

    return false
end

-- Dynamically scans cache for any addon requiring a reload (never gets stuck true)
function ns:HasPendingChanges()
    local count = 0
    for i = 1, #self.addonCache do
        local rec = self.addonCache[i]
        if self:IsAddonPending(rec) then
            count = count + 1
        end
    end
    return count > 0, count
end

-- Checks if any non-locked addon differs from its initial PLAYER_LOGIN state
function ns:HasRevertableChanges()
    local enabledState = self.state.enabledState
    local snapshot = self.state.loginSnapshot
    local alwaysLoad = AddonControlDB and AddonControlDB.alwaysLoad or nil

    for i = 1, #self.addonCache do
        local name = self.addonCache[i].name
        local desired = (alwaysLoad and alwaysLoad[name]) and true or (enabledState[name] and true or false)
        local initial = snapshot[name] and true or false
        if desired ~= initial and not (alwaysLoad and alwaysLoad[name]) then
            return true
        end
    end
    return false
end

-- ============================================================================
-- RECURSIVE DEPENDENCY ENABLE / DISABLE & REVERSE DEPENDENCY CHECKS
-- ============================================================================
function ns:SetAddonEnabledWithDeps(addonNameOrIndex, shouldEnable, alsoLockDeps, visited)
    local rec
    if type(addonNameOrIndex) == "number" then
        rec = self.addonCache[addonNameOrIndex]
    elseif type(addonNameOrIndex) == "string" then
        rec = self.addonByName[addonNameOrIndex]
    end
    if not rec then
        return 0
    end

    visited = visited or {}
    if visited[rec.name] then
        return 0
    end
    visited[rec.name] = true

    if not shouldEnable and AddonControlDB.alwaysLoad[rec.name] then
        return 0 -- Cannot disable a locked addon
    end

    local desired = shouldEnable and true or false
    local prev = self.state.enabledState[rec.name] and true or false
    local changes = (prev ~= desired) and 1 or 0

    self.state.enabledState[rec.name] = desired
    if desired then
        EnableAddOn(rec.name)
        if alsoLockDeps then
            AddonControlDB.alwaysLoad[rec.name] = true
        end
        for _, depName in ipairs(rec.deps) do
            if self.addonByName[depName] then
                changes = changes + self:SetAddonEnabledWithDeps(depName, true, alsoLockDeps, visited)
            end
        end
    else
        DisableAddOn(rec.name)
    end

    return changes
end

-- Collects currently enabled child addons that depend on parentName (recursively)
function ns:GetEnabledDependents(parentName, visited, unlockedList, lockedList)
    visited = visited or { [parentName] = true }
    unlockedList = unlockedList or {}
    lockedList = lockedList or {}

    local children = self.reverseDeps[parentName]
    if not children then
        return unlockedList, lockedList
    end

    local enabledState = self.state.enabledState
    local alwaysLoad = AddonControlDB.alwaysLoad

    for _, childName in ipairs(children) do
        if not visited[childName] then
            visited[childName] = true
            local isLocked = alwaysLoad[childName] and true or false
            local isChecked = isLocked or (enabledState[childName] and true or false)
            if isChecked then
                if isLocked then
                    table.insert(lockedList, childName)
                else
                    table.insert(unlockedList, childName)
                end
                self:GetEnabledDependents(childName, visited, unlockedList, lockedList)
            end
        end
    end

    return unlockedList, lockedList
end

function ns:DisableAddonWithDependents(parentName)
    local unlockedDeps = self:GetEnabledDependents(parentName)
    self:SetAddonEnabledWithDeps(parentName, false, false)
    for _, childName in ipairs(unlockedDeps) do
        self:SetAddonEnabledWithDeps(childName, false, false)
    end
    self:RefreshAddonCache(false)
    self:RefreshAllUI(false)
end

-- User-facing toggle called by UI rows / checkboxes (handles reverse-dep prompt)
function ns:ToggleAddon(addonName, shouldEnable)
    local rec = self.addonByName[addonName]
    if not rec then
        return
    end

    if not shouldEnable and AddonControlDB.alwaysLoad[addonName] then
        return
    end

    if shouldEnable then
        self:SetAddonEnabledWithDeps(addonName, true, false)
        self:RefreshAddonCache(false)
        self:RefreshAllUI(false)
        return
    end

    -- Check if disabling this addon affects any enabled dependent addons
    local unlockedDeps, lockedDeps = self:GetEnabledDependents(addonName)
    if #lockedDeps > 0 then
        self:Print(string.format(
            "Warning: Locked Always-Load addon(s) depend on '%s': %s. Unlock them if you intend to disable this dependency.",
            rec.cleanTitle,
            table.concat(lockedDeps, ", ")
        ))
    end

    if #unlockedDeps > 0 then
        local preview = {}
        local limit = math.min(#unlockedDeps, 6)
        for i = 1, limit do
            local depRec = self.addonByName[unlockedDeps[i]]
            table.insert(preview, depRec and depRec.cleanTitle or unlockedDeps[i])
        end
        if #unlockedDeps > limit then
            table.insert(preview, string.format("...and %d more", #unlockedDeps - limit))
        end

        self:ShowPopup(
            "ADDONCONTROL_CONFIRM_DISABLE_DEPS",
            rec.cleanTitle,
            string.format("%d dependent addon(s):\n|cffffd100%s|r", #unlockedDeps, table.concat(preview, ", ")),
            addonName
        )
        -- Refresh UI to keep checkbox accurate until popup is resolved
        self:RefreshAllUI(false)
        return
    end

    self:SetAddonEnabledWithDeps(addonName, false, false)
    self:RefreshAddonCache(false)
    self:RefreshAllUI(false)
end

function ns:ToggleAddonLock(addonName)
    local rec = self.addonByName[addonName]
    if not rec or addonName == self.ADDON_NAME then
        return
    end

    if AddonControlDB.alwaysLoad[addonName] then
        AddonControlDB.alwaysLoad[addonName] = nil
    else
        AddonControlDB.alwaysLoad[addonName] = true
        self:SetAddonEnabledWithDeps(addonName, true, true)
    end
    self:RefreshAddonCache(false)
    self:RefreshAllUI(false)
end

-- Load a Load-on-Demand addon immediately without reloading UI
function ns:LoadOnDemandNow(addonNameOrIndex)
    local rec
    if type(addonNameOrIndex) == "number" then
        rec = self.addonCache[addonNameOrIndex]
    elseif type(addonNameOrIndex) == "string" then
        rec = self.addonByName[addonNameOrIndex]
    end
    if not rec then
        return false
    end

    if rec.isLoaded then
        self:Print(rec.cleanTitle .. " is already loaded.")
        return true
    end

    -- Ensure the addon and its required deps are enabled before calling LoadAddOn
    self:SetAddonEnabledWithDeps(rec.name, true, false)

    local loaded, reason = LoadAddOn(rec.index)
    self:RefreshAddonCache(true)
    self:RefreshAllUI(false)

    if loaded then
        self:Print("Loaded |cffffd100" .. rec.cleanTitle .. "|r into memory.")
        return true
    else
        self:Print(string.format("Could not load %s: |cffff3333%s|r", rec.cleanTitle, self:GetReasonText(reason)))
        return false
    end
end

-- ============================================================================
-- PROFILE CRUD & BULK OPERATIONS
-- ============================================================================
-- Applies a saved profile. Returns (stateChanged, needsReload).
function ns:ApplyProfile(profileName)
    if not self:IsValidProfile(profileName) then
        return false, false
    end

    local profileData = AddonControlDB.profiles[profileName]
    local alwaysLoad = AddonControlDB.alwaysLoad
    local enabledState = self.state.enabledState

    AddonControlCharDB.activeProfile = profileName
    self.state.selectedProfile = profileName

    -- Compute desired target set (including recursive required deps of enabled addons)
    local desiredSet = {}
    local function markWithDeps(addonName, visited)
        local rec = self.addonByName[addonName]
        if not rec or visited[addonName] then
            return
        end
        visited[addonName] = true
        desiredSet[addonName] = true
        for _, depName in ipairs(rec.deps) do
            if self.addonByName[depName] then
                markWithDeps(depName, visited)
            end
        end
    end

    local visited = {}
    for i = 1, #self.addonCache do
        local name = self.addonCache[i].name
        if alwaysLoad[name] or profileData[name] then
            markWithDeps(name, visited)
        end
    end

    local stateChanged = false
    for i = 1, #self.addonCache do
        local name = self.addonCache[i].name
        local shouldEnable = desiredSet[name] and true or false
        local wasEnabled = enabledState[name] and true or false
        if wasEnabled ~= shouldEnable then
            stateChanged = true
        end
        enabledState[name] = shouldEnable
        if shouldEnable then
            EnableAddOn(name)
        else
            DisableAddOn(name)
        end
    end

    self:RefreshAddonCache(false)
    local needsReload = self:HasPendingChanges()
    self:RefreshAllUI(false)

    return stateChanged, needsReload
end

function ns:SaveProfile(profileName)
    if not self:IsValidProfile(profileName) then
        return false
    end
    AddonControlDB.profiles[profileName] = self:GetCurrentCheckedAddonsTable()
    AddonControlCharDB.activeProfile = profileName
    self.state.selectedProfile = profileName
    self:RefreshAllUI(false)
    return true
end

function ns:CreateProfile(rawName, forceOverwrite)
    local name, err = self:SanitizeProfileName(rawName)
    if not name then
        self:Print(err)
        return false
    end

    if AddonControlDB.profiles[name] and not forceOverwrite then
        self:ShowPopup("ADDONCONTROL_CONFIRM_OVERWRITE_NEW", name, nil, name)
        return false
    end

    AddonControlDB.profiles[name] = self:GetCurrentCheckedAddonsTable()
    AddonControlCharDB.activeProfile = name
    self.state.selectedProfile = name
    self:RefreshAllUI(false)
    self:Print("Created and saved profile '" .. name .. "'.")
    return true
end

function ns:RenameProfile(oldName, rawNewName)
    if not self:IsValidProfile(oldName) then
        self:Print("Cannot rename: source profile does not exist.")
        return false
    end

    local newName, err = self:SanitizeProfileName(rawNewName)
    if not newName then
        self:Print(err)
        return false
    end

    if newName == oldName then
        self:Print("Profile name is unchanged.")
        return false
    end

    if AddonControlDB.profiles[newName] then
        self:Print("A profile named '" .. newName .. "' already exists.")
        return false
    end

    AddonControlDB.profiles[newName] = AddonControlDB.profiles[oldName]
    AddonControlDB.profiles[oldName] = nil

    if AddonControlDB.defaultProfile == oldName then
        AddonControlDB.defaultProfile = newName
    end
    if AddonControlCharDB.activeProfile == oldName then
        AddonControlCharDB.activeProfile = newName
    end
    if self.state.selectedProfile == oldName then
        self.state.selectedProfile = newName
    end

    self:RefreshAllUI(false)
    self:Print(string.format("Renamed profile '%s' to '%s'.", oldName, newName))
    return true
end

function ns:CloneProfile(sourceName, rawNewName)
    if not self:IsValidProfile(sourceName) then
        self:Print("Cannot clone: source profile does not exist.")
        return false
    end

    local newName, err = self:SanitizeProfileName(rawNewName)
    if not newName then
        self:Print(err)
        return false
    end

    if AddonControlDB.profiles[newName] then
        self:Print("A profile named '" .. newName .. "' already exists.")
        return false
    end

    local copy = {}
    for addonName, val in pairs(AddonControlDB.profiles[sourceName]) do
        if val then
            copy[addonName] = true
        end
    end

    AddonControlDB.profiles[newName] = copy
    self.state.selectedProfile = newName
    self:RefreshAllUI(false)
    self:Print(string.format("Cloned profile '%s' to '%s'.", sourceName, newName))
    return true
end

function ns:DeleteProfile(profileName)
    if not self:IsValidProfile(profileName) then
        return false
    end

    AddonControlDB.profiles[profileName] = nil

    local sorted = self:GetSortedProfileNames()
    local nextAvailable = sorted[1]
    if not nextAvailable then
        AddonControlDB.profiles["Default"] = self:GetCurrentCheckedAddonsTable()
        nextAvailable = "Default"
    end

    if AddonControlDB.defaultProfile == profileName then
        AddonControlDB.defaultProfile = nextAvailable
    end
    if AddonControlCharDB.activeProfile == profileName then
        AddonControlCharDB.activeProfile = nil
    end

    self.state.selectedProfile = nextAvailable
    self:RefreshAllUI(false)
    return true
end

function ns:SetDefaultProfile(profileName)
    if not self:IsValidProfile(profileName) then
        return false
    end
    AddonControlDB.defaultProfile = profileName
    self:RefreshAllUI(false)
    return true
end

function ns:EnableAllAddons()
    for i = 1, #self.addonCache do
        local name = self.addonCache[i].name
        self.state.enabledState[name] = true
        EnableAddOn(name)
    end
    self:RefreshAddonCache(false)
    self:RefreshAllUI(false)
    self:Print("All installed addons enabled. Click Reload UI to apply.")
end

function ns:DisableAllAddons()
    local alwaysLoad = AddonControlDB.alwaysLoad
    for i = 1, #self.addonCache do
        local name = self.addonCache[i].name
        if alwaysLoad[name] then
            self.state.enabledState[name] = true
            EnableAddOn(name)
        else
            self.state.enabledState[name] = false
            DisableAddOn(name)
        end
    end
    self:RefreshAddonCache(false)
    self:RefreshAllUI(false)
    self:Print("All unlocked addons disabled (Always-Load addons preserved). Click Reload UI to apply.")
end

function ns:RevertChanges()
    local snapshot = self.state.loginSnapshot
    local alwaysLoad = AddonControlDB.alwaysLoad

    for i = 1, #self.addonCache do
        local name = self.addonCache[i].name
        local restoreEnabled = (alwaysLoad[name] or snapshot[name]) and true or false
        self.state.enabledState[name] = restoreEnabled
        if restoreEnabled then
            EnableAddOn(name)
        else
            DisableAddOn(name)
        end
    end

    self:RefreshAddonCache(false)
    self:RefreshAllUI(false)
    self:Print("Reverted addon selections to login state.")
end

function ns:RequestReloadUI()
    if InCombatLockdown() then
        self:ShowPopup("ADDONCONTROL_CONFIRM_RELOAD_COMBAT")
    else
        ReloadUI()
    end
end

-- ============================================================================
-- STATIC POPUP DIALOGS
-- ============================================================================
local function GetPopupEditText(dialogOrEditBox)
    local eb = dialogOrEditBox.editBox
    if not eb and dialogOrEditBox.GetText then
        eb = dialogOrEditBox
    elseif not eb and dialogOrEditBox.GetName then
        eb = _G[dialogOrEditBox:GetName() .. "EditBox"]
    end
    return eb and eb:GetText() or ""
end

StaticPopupDialogs["ADDONCONTROL_CONFIRM_LOAD"] = {
    text = "Load profile '%s'?\n\nThis will update your selected addons (keeping locked Always-Load addons active).",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, profileName)
        local target = profileName or self.data
        local _, needsReload = ns:ApplyProfile(target)
        if ns.panels.profileOptions and ns.panels.profileOptions:IsShown() then
            ns:GoBackFromPanel(ns.panels.profileOptions)
        end
        if needsReload then
            ns:Print("Loaded profile '" .. tostring(target) .. "'. Click Reload UI to apply.")
        else
            ns:Print("Loaded profile '" .. tostring(target) .. "' (all addons already match).")
        end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CONFIRM_SAVE"] = {
    text = "Save your currently checked addons to profile '%s'?\n\nThis will overwrite the existing settings for '%s'.",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, profileName)
        local target = profileName or self.data
        if ns:SaveProfile(target) then
            if ns.panels.profileOptions and ns.panels.profileOptions:IsShown() then
                ns:GoBackFromPanel(ns.panels.profileOptions)
            end
            ns:Print("Saved current addon selection to profile '" .. tostring(target) .. "'.")
        end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CONFIRM_DELETE"] = {
    text = "Are you sure you want to permanently delete profile '%s'?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, profileName)
        local target = profileName or self.data
        if ns:DeleteProfile(target) then
            if ns.panels.profileOptions and ns.panels.profileOptions:IsShown() then
                ns:GoBackFromPanel(ns.panels.profileOptions)
            end
            ns:Print("Deleted profile '" .. tostring(target) .. "'.")
        end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CONFIRM_SETDEFAULT"] = {
    text = "Set '%s' as the account-wide default fallback profile for unassigned characters?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, profileName)
        local target = profileName or self.data
        if ns:SetDefaultProfile(target) then
            ns:Print("'" .. tostring(target) .. "' is now the default account-wide profile.")
        end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_NEW_PROFILE"] = {
    text = "Enter a name for the new profile and save your currently checked addons:",
    button1 = SAVE,
    button2 = CANCEL,
    hasEditBox = 1,
    maxLetters = 32,
    OnShow = function(self)
        local eb = self.editBox or _G[self:GetName() .. "EditBox"]
        if eb then
            eb:SetText("")
            eb:SetFocus()
        end
    end,
    OnAccept = function(self)
        ns:CreateProfile(GetPopupEditText(self), false)
    end,
    EditBoxOnEnterPressed = function(self)
        ns:CreateProfile(GetPopupEditText(self), false)
        self:GetParent():Hide()
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CONFIRM_OVERWRITE_NEW"] = {
    text = "A profile named '%s' already exists.\n\nOverwrite it with your currently checked addons?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, profileName)
        local target = profileName or self.data
        ns:CreateProfile(target, true)
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_RENAME_PROFILE"] = {
    text = "Enter a new name for profile '%s':",
    button1 = ACCEPT,
    button2 = CANCEL,
    hasEditBox = 1,
    maxLetters = 32,
    OnAccept = function(self, oldName)
        local source = oldName or self.data
        ns:RenameProfile(source, GetPopupEditText(self))
    end,
    EditBoxOnEnterPressed = function(self, oldName)
        local parent = self:GetParent()
        local source = oldName or (parent and parent.data)
        ns:RenameProfile(source, GetPopupEditText(self))
        if parent then
            parent:Hide()
        end
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CLONE_PROFILE"] = {
    text = "Enter a name for the cloned copy of profile '%s':",
    button1 = ACCEPT,
    button2 = CANCEL,
    hasEditBox = 1,
    maxLetters = 32,
    OnAccept = function(self, sourceName)
        local source = sourceName or self.data
        ns:CloneProfile(source, GetPopupEditText(self))
    end,
    EditBoxOnEnterPressed = function(self, sourceName)
        local parent = self:GetParent()
        local source = sourceName or (parent and parent.data)
        ns:CloneProfile(source, GetPopupEditText(self))
        if parent then
            parent:Hide()
        end
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_DEFAULT_ASSIGNED"] = {
    text = "No valid addon profile was set for this character.\n\nDefault profile '%s' has been assigned. Reload UI now to apply its addons?",
    button1 = "Reload UI",
    button2 = "Later",
    OnAccept = function()
        ns:RequestReloadUI()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CONFIRM_ENABLE_ALL"] = {
    text = "Enable ALL installed addons on this character?",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        ns:EnableAllAddons()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CONFIRM_DISABLE_ALL"] = {
    text = "Disable all unlocked addons on this character?\n\n(Locked Always-Load addons will remain enabled.)",
    button1 = YES,
    button2 = NO,
    OnAccept = function()
        ns:DisableAllAddons()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CONFIRM_DISABLE_DEPS"] = {
    text = "Disabling '%s' affects %s\n\nDisable the dependent addons as well?",
    button1 = "Disable All",
    button2 = "Only This",
    OnAccept = function(self, addonName)
        local target = addonName or self.data
        if target then
            ns:DisableAddonWithDependents(target)
        end
    end,
    OnCancel = function(self, addonName, reason)
        if reason == "clicked" then
            local target = addonName or self.data
            if target then
                ns:SetAddonEnabledWithDeps(target, false, false)
                ns:RefreshAddonCache(false)
                ns:RefreshAllUI(false)
            end
        end
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}

StaticPopupDialogs["ADDONCONTROL_CONFIRM_RELOAD_COMBAT"] = {
    text = "|cffff3333You are currently in combat!|r\n\nReloading your UI now will temporarily freeze your client. Reload anyway?",
    button1 = "Reload UI",
    button2 = CANCEL,
    OnAccept = function()
        ReloadUI()
    end,
    timeout = 0,
    whileDead = 1,
    hideOnEscape = 1,
}
