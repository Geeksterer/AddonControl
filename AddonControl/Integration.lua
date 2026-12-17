local _, ns = ...

local minimapButton = nil
local gameMenuButton = nil
local gameMenuHooked = false

-- ============================================================================
-- MINIMAP BUTTON (Round & Square Clamping, Toggleable, Standalone Report Click)
-- ============================================================================
local function IsMinimapSquare()
    if AddonControlDB and AddonControlDB.minimapShape == "SQUARE" then
        return true
    end
    if type(GetMinimapShape) == "function" then
        local shape = GetMinimapShape()
        if shape == "SQUARE" then
            return true
        end
    end
    return false
end

function ns:UpdateMinimapPosition()
    if not minimapButton then
        return
    end
    local angle = AddonControlDB and AddonControlDB.minimapPos or 225
    local rad = math.rad(angle)
    local cosA = math.cos(rad)
    local sinA = math.sin(rad)
    local radius = 80
    local x, y

    if IsMinimapSquare() then
        local maxComp = math.max(math.abs(cosA), math.abs(sinA))
        if maxComp == 0 then
            maxComp = 1
        end
        x = (cosA / maxComp) * radius
        y = (sinA / maxComp) * radius
    else
        x = cosA * radius
        y = sinA * radius
    end

    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

function ns:SetMinimapButtonShown(show)
    if AddonControlDB then
        AddonControlDB.hideMinimap = not show
    end
    if minimapButton then
        if show then
            self:UpdateMinimapPosition()
            minimapButton:Show()
        else
            minimapButton:Hide()
        end
    end
end

local function PopulateLauncherTooltip(tooltip)
    tooltip:SetText(ns.ADDON_TITLE, 1, 0.82, 0)
    tooltip:AddLine(ns.FOOTER_TEXT, 0.7, 0.7, 0.7)

    local active = AddonControlCharDB and AddonControlCharDB.activeProfile
    if ns:IsValidProfile(active) then
        local modStr = ns:IsActiveProfileModified() and " |cffff9900(Modified)|r" or ""
        tooltip:AddLine("Profile: |cffffffff" .. active .. "|r" .. modStr, 0.8, 0.8, 0.8)
    else
        tooltip:AddLine("Profile: |cff999999None|r", 0.8, 0.8, 0.8)
    end

    local hasPending, pendingCount = ns:HasPendingChanges()
    if hasPending then
        tooltip:AddLine(string.format("Pending Reload: |cff33ff33%d change(s)|r", pendingCount), 0.8, 0.8, 0.8)
    end

    tooltip:AddLine(" ")
    tooltip:AddLine("Left-Click: Toggle Addon Control Panel", 1, 1, 1)
    tooltip:AddLine("Right-Click: Toggle Addon Report", 1, 1, 1)
    tooltip:AddLine("Drag: Move Minimap Button", 0.7, 0.7, 0.7)
end

local function HandleLauncherClick(button)
    if button == "RightButton" then
        local report = ns.panels.report
        if report then
            if report:IsShown() then
                report:Hide()
            else
                -- Open Report standalone without spawning MainFrame behind it
                ns:NavigateToPanel(report, nil)
            end
        end
    else
        local main = ns.panels.main
        if main then
            if main:IsShown() then
                main:Hide()
            else
                ns:NavigateToPanel(main, nil)
            end
        end
    end
end

function ns:CreateMinimapButton()
    local btn = CreateFrame("Button", "AddonControlMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = btn:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture("Interface\\Icons\\Trade_Engineering")

    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT", 0, 0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    btn:SetScript("OnDragStart", function(selfBtn)
        selfBtn:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            if mx and my and scale and scale > 0 then
                cx, cy = cx / scale, cy / scale
                AddonControlDB.minimapPos = math.deg(math.atan2(cy - my, cx - mx)) % 360
                ns:UpdateMinimapPosition()
            end
        end)
    end)

    btn:SetScript("OnDragStop", function(selfBtn)
        selfBtn:SetScript("OnUpdate", nil)
    end)

    btn:SetScript("OnClick", function(selfBtn, button)
        HandleLauncherClick(button)
    end)

    btn:SetScript("OnEnter", function(selfBtn)
        GameTooltip:SetOwner(selfBtn, "ANCHOR_LEFT")
        PopulateLauncherTooltip(GameTooltip)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    minimapButton = btn
    self:SetMinimapButtonShown(not (AddonControlDB and AddonControlDB.hideMinimap))
end

-- ============================================================================
-- OPTIONAL LIBDATABROKER-1.1 SUPPORT (Zero Hard Dependencies)
-- ============================================================================
function ns:RegisterDataBroker()
    if type(LibStub) ~= "table" and type(LibStub) ~= "function" then
        return
    end
    local ldb = LibStub("LibDataBroker-1.1", true)
    if not ldb then
        return
    end

    ldb:NewDataObject(self.ADDON_NAME, {
        type = "launcher",
        text = self.ADDON_TITLE,
        icon = "Interface\\Icons\\Trade_Engineering",
        OnClick = function(_, button)
            HandleLauncherClick(button)
        end,
        OnTooltipShow = function(tooltip)
            if tooltip then
                PopulateLauncherTooltip(tooltip)
            end
        end,
    })
end

-- ============================================================================
-- ESC GAME MENU BUTTON INJECTION (3.3.5a GameMenuFrame_UpdateVisibleButtons)
-- ============================================================================
local function UpdateGameMenuLayout()
    if not gameMenuButton or not GameMenuFrame or not GameMenuButtonMacros then
        return
    end

    if not (AddonControlDB and AddonControlDB.showGameMenuButton) then
        gameMenuButton:Hide()
        return
    end

    -- Find whichever button currently anchors its TOP to GameMenuButtonMacros's BOTTOM
    local downstreamBtn = nil
    local downstreamOffset = -16
    local children = { GameMenuFrame:GetChildren() }
    for _, child in ipairs(children) do
        if child ~= gameMenuButton and child:IsShown() and child.GetPoint then
            local point, relTo, relPoint, _, yOfs = child:GetPoint(1)
            if point == "TOP" and relTo == GameMenuButtonMacros and relPoint == "BOTTOM" then
                downstreamBtn = child
                downstreamOffset = yOfs or -16
                break
            end
        end
    end

    gameMenuButton:ClearAllPoints()
    gameMenuButton:SetPoint("TOP", GameMenuButtonMacros, "BOTTOM", 0, -1)
    gameMenuButton:Show()

    if downstreamBtn then
        downstreamBtn:ClearAllPoints()
        downstreamBtn:SetPoint("TOP", gameMenuButton, "BOTTOM", 0, downstreamOffset)
    elseif GameMenuButtonLogout then
        GameMenuButtonLogout:ClearAllPoints()
        GameMenuButtonLogout:SetPoint("TOP", gameMenuButton, "BOTTOM", 0, -16)
    end

    GameMenuFrame:SetHeight(GameMenuFrame:GetHeight() + gameMenuButton:GetHeight() + 1)
end

function ns:SetupGameMenuButton()
    if not GameMenuFrame or not GameMenuButtonMacros then
        return
    end

    if not gameMenuButton then
        local btn = CreateFrame("Button", "GameMenuButtonAddonControl", GameMenuFrame, "GameMenuButtonTemplate")
        btn:SetSize(GameMenuButtonMacros:GetWidth() or 144, GameMenuButtonMacros:GetHeight() or 21)
        btn:SetText(self.ADDON_TITLE)
        btn:SetScript("OnClick", function()
            PlaySound("igMainMenuOption")
            HideUIPanel(GameMenuFrame)
            ns:NavigateToPanel(ns.panels.main, nil)
        end)
        gameMenuButton = btn
    end

    if not gameMenuHooked and type(GameMenuFrame_UpdateVisibleButtons) == "function" then
        hooksecurefunc("GameMenuFrame_UpdateVisibleButtons", UpdateGameMenuLayout)
        gameMenuHooked = true
    end
end

-- ============================================================================
-- SLASH COMMAND ROUTER (/ac and /addoncontrol)
-- ============================================================================
local function FindProfileCaseInsensitive(inputName)
    if ns:IsValidProfile(inputName) then
        return inputName
    end
    local needle = inputName:lower()
    for pName in pairs(AddonControlDB.profiles) do
        if pName:lower() == needle then
            return pName
        end
    end
    return nil
end

local function PrintSlashHelp()
    local cmd = ns.state.activeSlashCommand
    ns:Print(ns.FOOTER_TEXT .. " - Slash Commands (" .. cmd .. "):")
    ns:Print("  |cffffd100" .. cmd .. "|r - Toggle Addon Control window")
    ns:Print("  |cffffd100" .. cmd .. " load <profile>|r - Load a saved profile")
    ns:Print("  |cffffd100" .. cmd .. " save <profile>|r - Save checked addons to a profile")
    ns:Print("  |cffffd100" .. cmd .. " profiles|r - List saved profiles")
    ns:Print("  |cffffd100" .. cmd .. " report|r - Open the Addon Report window")
    ns:Print("  |cffffd100" .. cmd .. " minimap [show|hide|round|square]|r - Configure minimap button")
    ns:Print("  |cffffd100" .. cmd .. " gamemenu|r - Toggle ESC Game Menu button")
    ns:Print("  |cffffd100" .. cmd .. " resetpos|r - Reset saved window positions")
    ns:Print("  |cffffd100" .. cmd .. " reload|r - Reload UI (with combat check)")
end

local function HandleSlashCommand(msg)
    local trimmed = ns:Trim(msg or "")
    if trimmed == "" then
        HandleLauncherClick("LeftButton")
        return
    end

    local sub, rest = trimmed:match("^(%S+)%s*(.-)$")
    sub = sub and sub:lower() or ""
    rest = ns:Trim(rest or "")

    if sub == "load" then
        if rest == "" then
            ns:Print("Usage: /addoncontrol load <profile name>")
            return
        end
        local matched = FindProfileCaseInsensitive(rest)
        if not matched then
            ns:Print("Profile '" .. rest .. "' not found.")
            return
        end
        local _, needsReload = ns:ApplyProfile(matched)
        if needsReload then
            ns:Print("Loaded profile '" .. matched .. "'. Type |cffffd100/ac reload|r or click Reload UI to apply.")
        else
            ns:Print("Loaded profile '" .. matched .. "' (all addons already match).")
        end

    elseif sub == "save" then
        if rest == "" then
            local active = AddonControlCharDB and AddonControlCharDB.activeProfile
            if ns:IsValidProfile(active) then
                ns:SaveProfile(active)
                ns:Print("Saved current addon selection to active profile '" .. active .. "'.")
            else
                ns:Print("Usage: /addoncontrol save <profile name>")
            end
            return
        end
        local matched = FindProfileCaseInsensitive(rest)
        if matched then
            ns:SaveProfile(matched)
            ns:Print("Saved current addon selection to profile '" .. matched .. "'.")
        else
            ns:CreateProfile(rest, false)
        end

    elseif sub == "profiles" or sub == "list" then
        local names = ns:GetSortedProfileNames()
        local active = AddonControlCharDB and AddonControlCharDB.activeProfile
        local entries = {}
        for _, pName in ipairs(names) do
            local label = pName
            if pName == active then
                label = label .. " |cff33ff99[Active]|r"
            end
            if pName == AddonControlDB.defaultProfile then
                label = label .. " |cffffd100[Default]|r"
            end
            table.insert(entries, label)
        end
        ns:Print("Saved profiles (" .. #entries .. "): " .. table.concat(entries, ", "))

    elseif sub == "report" then
        if ns.panels.report then
            ns:NavigateToPanel(ns.panels.report, nil)
        end

    elseif sub == "minimap" then
        local arg = rest:lower()
        if arg == "show" then
            ns:SetMinimapButtonShown(true)
            ns:Print("Minimap button shown.")
        elseif arg == "hide" then
            ns:SetMinimapButtonShown(false)
            ns:Print("Minimap button hidden. Use '/addoncontrol minimap show' to restore it.")
        elseif arg == "round" then
            AddonControlDB.minimapShape = "ROUND"
            ns:UpdateMinimapPosition()
            ns:Print("Minimap button clamping set to ROUND.")
        elseif arg == "square" then
            AddonControlDB.minimapShape = "SQUARE"
            ns:UpdateMinimapPosition()
            ns:Print("Minimap button clamping set to SQUARE.")
        else
            local shouldShow = AddonControlDB.hideMinimap and true or false
            ns:SetMinimapButtonShown(shouldShow)
            ns:Print("Minimap button " .. (shouldShow and "shown." or "hidden."))
        end

    elseif sub == "gamemenu" then
        AddonControlDB.showGameMenuButton = not AddonControlDB.showGameMenuButton
        if GameMenuFrame and GameMenuFrame:IsShown() and type(GameMenuFrame_UpdateVisibleButtons) == "function" then
            GameMenuFrame_UpdateVisibleButtons(GameMenuFrame)
        elseif gameMenuButton and not AddonControlDB.showGameMenuButton then
            gameMenuButton:Hide()
        end
        ns:Print("ESC Game Menu button " .. (AddonControlDB.showGameMenuButton and "enabled." or "disabled."))

    elseif sub == "resetpos" then
        ns:ResetWindowPositions()

    elseif sub == "reload" or sub == "rl" then
        ns:RequestReloadUI()

    elseif sub == "help" or sub == "?" then
        PrintSlashHelp()

    else
        ns:Print("Unknown command '" .. sub .. "'. Type |cffffd100/addoncontrol help|r for usage.")
    end
end

function ns:SetupSlashCommands()
    local acConflict = false
    for k, v in pairs(_G) do
        if type(k) == "string" and k:match("^SLASH_") and type(v) == "string" and v:lower() == "/ac" then
            acConflict = true
            break
        end
    end

    SLASH_ADDONCONTROL1 = "/addoncontrol"
    if not acConflict then
        SLASH_ADDONCONTROL2 = "/ac"
        self.state.activeSlashCommand = "/ac"
    else
        self.state.activeSlashCommand = "/addoncontrol"
    end

    SlashCmdList["ADDONCONTROL"] = HandleSlashCommand
end

-- ============================================================================
-- DELAYED CHAT GREETING AFTER PLAYER IS FULLY IN WORLD
-- ============================================================================
local function ScheduleDelayedGreeting(lockedMissingFromMemory)
    local delayElapsed = 0
    ns.coreFrame:SetScript("OnUpdate", function(selfFrame, elapsed)
        delayElapsed = delayElapsed + elapsed
        if delayElapsed >= 3.0 then
            selfFrame:SetScript("OnUpdate", nil)
            local slashHint = (ns.state.activeSlashCommand == "/ac") and "/ac or /addoncontrol" or "/addoncontrol"
            ns:Print(string.format(
                "%s loaded. Type |cffffd100%s|r or click the Minimap gear icon to manage your addons.",
                ns.FOOTER_TEXT,
                slashHint
            ))
            if lockedMissingFromMemory then
                ns:Print("One or more locked 'Always Load' addons are not in memory yet. Open Addon Control and click Reload UI to load them.")
            end
        end
    end)
end

-- ============================================================================
-- INITIALIZATION & AUTO-SYNC (PLAYER_LOGIN / PLAYER_ENTERING_WORLD)
-- ============================================================================
ns.coreFrame:RegisterEvent("PLAYER_LOGIN")
ns.coreFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
ns.coreFrame:SetScript("OnEvent", function(selfFrame, event)
    if event == "PLAYER_LOGIN" then
        ns:InitializeDatabase()

        -- Enforce locked Always-Load addons (without overriding user-disabled non-locked addons)
        local lockedMissing = false
        for i = 1, #ns.addonCache do
            local rec = ns.addonCache[i]
            if AddonControlDB.alwaysLoad[rec.name] then
                ns:SetAddonEnabledWithDeps(rec.name, true, false)
                if not rec.isLoaded and not rec.isLOD and not ns:IsUnloadableReason(rec.reason) then
                    lockedMissing = true
                end
            end
        end
        ns.state.lockedMissingOnLogin = lockedMissing

        -- Assign account-wide default profile to unassigned characters;
        -- only prompt to Reload UI if applying it actually requires a reload.
        local charProfile = AddonControlCharDB.activeProfile
        local notifyFallback = false
        if not ns:IsValidProfile(charProfile) then
            local fallback = AddonControlDB.defaultProfile
            if ns:IsValidProfile(fallback) then
                local _, needsReload = ns:ApplyProfile(fallback)
                if needsReload then
                    notifyFallback = true
                end
            end
        end

        ns.state.selectedProfile = ns:IsValidProfile(AddonControlCharDB.activeProfile)
            and AddonControlCharDB.activeProfile
            or AddonControlDB.defaultProfile

        ns:RefreshAddonCache(false)

        ns:CreateProfileOptionsPanel()
        ns:CreateReportPanel()
        ns:CreateMainPanel()
        ns:CreateMinimapButton()
        ns:RegisterDataBroker()
        ns:SetupGameMenuButton()
        ns:SetupSlashCommands()

        if notifyFallback then
            ns:ShowPopup("ADDONCONTROL_DEFAULT_ASSIGNED", AddonControlCharDB.activeProfile)
        end

    elseif event == "PLAYER_ENTERING_WORLD" then
        if ns.state.loginGreetingPending then
            ns.state.loginGreetingPending = false
            selfFrame:UnregisterEvent("PLAYER_ENTERING_WORLD")
            ScheduleDelayedGreeting(ns.state.lockedMissingOnLogin)
        end
    end
end)
