local CC, L = unpack(select(2, ...))
local MODNAME = "talents"
local TLTM = CC:NewModule(MODNAME, "AceEvent-3.0")

CC:RegisterModule(MODNAME)

local PANEL_WIDTH = 270
local SLIDE_DURATION = 0.18
local ROW_HEIGHT = 32

local talentFrame
local panel
local tabButton
local selectedBuild
local selectedTalentButton
local eventFrame = CreateFrame("Frame")
local RefreshBuildRows

CC.options.args.talents = {
    type = "group",
    name = L["Talent Build Guide"],
    args = {
        enable = {
            order = 0,
            type = "toggle",
            name = L["Enable Talent Build Guide"],
            get = function()
                return CC.db.profile.talents.enable
            end,
            set = function(_, value)
                CC.db.profile.talents.enable = value
                if value then
                    CC:EnableModule(MODNAME)
                else
                    CC:DisableModule(MODNAME)
                end
            end
        }
    }
}

local function NormalizeName(name)
    return (name or ""):match("^%s*(.-)%s*$"):lower()
end

local function AddTalent(talentsByName, name, icon, talentInfo)
    if not name or name == "" then return end

    local key = NormalizeName(name)
    talentsByName[key] = talentsByName[key] or {}
    talentsByName[key][#talentsByName[key] + 1] = {
        name = name,
        icon = icon,
        tabName = talentInfo.tabName,
        tab = talentInfo.tab,
        index = talentInfo.index,
        nodeID = talentInfo.nodeID,
        entryID = talentInfo.entryID,
        rank = talentInfo.rank or 0,
        maxRank = talentInfo.maxRank or 0
    }
end

local function GetTraitSpellInfo(spellID)
    if not spellID then return nil end

    local name, icon
    if C_Spell and C_Spell.GetSpellInfo then
        local spellInfo = C_Spell.GetSpellInfo(spellID)
        if type(spellInfo) == "table" then
            name = spellInfo.name
            icon = spellInfo.iconID or spellInfo.originalIconID or spellInfo.icon
        end
    end

    if not name and C_Spell.GetSpellInfo then
        local spellName, _, spellIcon = C_Spell.GetSpellInfo(spellID)
        name = spellName
        icon = icon or spellIcon
    end

    return name, icon
end

local function GetTalentMap()
    local talentsByName = {}
    local traits = C_Traits
    local classTalents = C_ClassTalents

    if traits and classTalents and classTalents.GetActiveConfigID and
        traits.GetConfigInfo and traits.GetTreeNodes and
        traits.GetNodeInfo and traits.GetEntryInfo and
        traits.GetDefinitionInfo then
        local configID = classTalents.GetActiveConfigID()
        local configInfo = configID and traits.GetConfigInfo(configID)
        for _, treeID in ipairs(configInfo and configInfo.treeIDs or {}) do
            for _, nodeID in ipairs(traits.GetTreeNodes(treeID) or {}) do
                local nodeInfo = traits.GetNodeInfo(configID, nodeID)
                local entryIDs = nodeInfo and nodeInfo.entryIDs or {}
                local activeEntry = nodeInfo and nodeInfo.activeEntry
                local activeEntryID
                if type(activeEntry) == "table" then
                    activeEntryID = activeEntry.entryID or activeEntry.ID
                elseif type(activeEntry) == "number" then
                    activeEntryID = activeEntry
                end
                local rank = type(activeEntry) == "table" and activeEntry.rank
                if rank == nil and nodeInfo then
                    rank = nodeInfo.activeRank
                end
                if rank == nil and nodeInfo then
                    rank = nodeInfo.currentRank
                end
                if rank == nil and nodeInfo then
                    rank = nodeInfo.ranksPurchased
                end
                rank = rank or 0

                for _, entryID in ipairs(entryIDs) do
                    local entryInfo = traits.GetEntryInfo(configID, entryID)
                    local definitionInfo = entryInfo and entryInfo.definitionID and
                        traits.GetDefinitionInfo(entryInfo.definitionID)
                    if definitionInfo then
                        local spellName, spellIcon =
                            GetTraitSpellInfo(definitionInfo.overriddenSpellID or
                                definitionInfo.spellID)
                        local name = definitionInfo.overrideName
                        if not name or name == "" then name = spellName end
                        local icon = definitionInfo.overrideIcon or spellIcon
                        local entryRank = 0
                        if activeEntryID == entryID or
                            (not activeEntryID and #entryIDs == 1) then
                            entryRank = rank
                        end

                        AddTalent(talentsByName, name, icon, {
                            nodeID = nodeID,
                            entryID = entryID,
                            rank = entryRank,
                            maxRank = entryInfo.maxRanks or nodeInfo.maxRanks or
                                nodeInfo.maxRank
                        })
                    end
                end
            end
        end

        if next(talentsByName) then return talentsByName end
    end

    local specializationInfo = C_SpecializationInfo
    local activeTalentGroup = talentFrame and talentFrame.talentGroup
    if not activeTalentGroup and specializationInfo and
        specializationInfo.GetActiveSpecGroup then
        activeTalentGroup = specializationInfo.GetActiveSpecGroup(false, false)
    end

    local tabCount = GetNumTalentTabs and GetNumTalentTabs()
    if not tabCount or tabCount == 0 then
        tabCount = talentFrame and talentFrame.numTabs or MAX_TALENT_TABS or 0
    end
    if not GetNumTalents or tabCount == 0 then return talentsByName end

    for tab = 1, tabCount do
        local tabName = ""
        if specializationInfo and specializationInfo.GetSpecializationInfo then
            local _, name = specializationInfo.GetSpecializationInfo(
                tab, false, false, nil, nil, activeTalentGroup)
            tabName = name or ""
        elseif GetTalentTabInfo then
            tabName = GetTalentTabInfo(tab) or ""
        end

        for index = 1, GetNumTalents(tab, false, false) do
            local name, icon, rank, maxRank
            if specializationInfo and specializationInfo.GetTalentInfo then
                local talentInfo = specializationInfo.GetTalentInfo({
                    specializationIndex = tab,
                    talentIndex = index,
                    isInspect = false,
                    isPet = false,
                    groupIndex = activeTalentGroup
                })
                if talentInfo then
                    name = talentInfo.name
                    icon = talentInfo.icon
                    rank = talentInfo.rank
                    maxRank = talentInfo.maxRank
                end
            end

            if not name and GetTalentInfo then
                local legacyName, legacyIcon, _, _, legacyRank,
                legacyMaxRank = GetTalentInfo(tab, index)
                name = legacyName
                icon = legacyIcon
                rank = legacyRank
                maxRank = legacyMaxRank
            end

            AddTalent(talentsByName, name, icon, {
                tabName = tabName,
                tab = tab,
                index = index,
                rank = rank,
                maxRank = maxRank
            })
        end
    end

    return talentsByName
end

local function FindTalent(name, build, talentsByName)
    local candidates = talentsByName[NormalizeName(name)]
    if not candidates or #candidates == 0 then return nil end
    if #candidates == 1 then return candidates[1] end

    local buildName = NormalizeName(build.name)
    for _, candidate in ipairs(candidates) do
        local tabName = NormalizeName(candidate.tabName)
        if tabName == buildName or tabName:find(buildName, 1, true) then
            return candidate
        end
    end

    local highestRank = -1
    local bestMatch
    for _, candidate in ipairs(candidates) do
        if candidate.rank > highestRank then
            highestRank = candidate.rank
            bestMatch = candidate
        end
    end
    return bestMatch or candidates[1]
end

local function SetPanelPosition(frame, offset)
    frame:ClearAllPoints()
    frame:SetPoint("TOPRIGHT", talentFrame, "TOPLEFT", offset, -30)
    frame:SetPoint("BOTTOMRIGHT", talentFrame, "BOTTOMLEFT", offset, -3)
    frame.currentOffset = offset
end

local function SetPanelOpen(open)
    if not panel or panel.isOpen == open then return end

    local startOffset = panel.currentOffset or -PANEL_WIDTH
    local targetOffset = open and 0 or -PANEL_WIDTH
    local elapsed = 0

    panel.isOpen = open
    if open then
        panel:Show()
        CC:RunAfterCombat(RefreshBuildRows)
    end

    panel:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        local progress = math.min(elapsed / SLIDE_DURATION, 1)
        local eased = progress * progress * (3 - 2 * progress)
        SetPanelPosition(self, startOffset +
            (targetOffset - startOffset) * eased)

        if progress >= 1 then
            self:SetScript("OnUpdate", nil)
            if not open then self:Hide() end
        end
    end)
end

local function ClearSelectedTalent()
    if not selectedTalentButton then return end
    if selectedTalentButton.CalCoreBuildHighlight then
        selectedTalentButton.CalCoreBuildHighlight:Hide()
    end
    if selectedTalentButton.UnlockHighlight then
        selectedTalentButton:UnlockHighlight()
    end
    selectedTalentButton = nil
end

local function SelectTalentInTree(talent)
    if not talentFrame or not talentFrame:IsShown() then return false end

    ClearSelectedTalent()

    local button
    if talent.nodeID then
        if not talentFrame.GetTalentButtonByNodeID then return false end
        button = talentFrame:GetTalentButtonByNodeID(talent.nodeID)
    else
        if not talent.tab or not talent.index then return false end
        if PanelTemplates_SetTab then
            PanelTemplates_SetTab(talentFrame, talent.tab)
        end
        if TalentFrame_Update then TalentFrame_Update(talentFrame) end

        local frameName = talentFrame:GetName() or "PlayerTalentFrame"
        button = _G[frameName .. "Talent" .. talent.index]
    end
    if not button then return false end

    if not button.CalCoreBuildHighlight then
        local highlight = button:CreateTexture(nil, "OVERLAY")
        highlight:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        highlight:SetBlendMode("ADD")
        highlight:SetSize(58, 58)
        highlight:SetPoint("CENTER")
        button.CalCoreBuildHighlight = highlight
    end
    button.CalCoreBuildHighlight:Show()
    if button.LockHighlight then button:LockHighlight() end
    selectedTalentButton = button
    return true
end

local function CreateRow(parent)
    local row = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    row:SetHeight(ROW_HEIGHT)
    row:RegisterForClicks("LeftButtonUp")
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight",
        "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)

    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.text:SetJustifyH("LEFT")

    row:SetScript("OnClick", function(self)
        if not self.talent or self.learned then return end

        local button = self.talent.nodeID and talentFrame and
            talentFrame.GetTalentButtonByNodeID and
            talentFrame:GetTalentButtonByNodeID(self.talent.nodeID)

        if button then
            if not button.CanPurchaseRank or button:CanPurchaseRank() then
                button:Click("LeftButton", false)
            end
            SelectTalentInTree(self.talent)
            C_Timer.After(0, function()
                CC:RunAfterCombat(RefreshBuildRows)
            end)
        elseif not SelectTalentInTree(self.talent) then
            CC:Print(L["Unable to select that talent in the talent tree."])
        end
    end)

    return row
end

RefreshBuildRows = function()
    if not panel then return end

    local builds = CC.Builds and CC.Builds[CC.playerClass] or {}
    if not selectedBuild or not CC:CheckTable(builds, selectedBuild) then
        selectedBuild = nil
        for _, build in ipairs(builds) do
            if build.suggested then
                selectedBuild = build
                break
            end
        end
        selectedBuild = selectedBuild or builds[1]
    end

    if selectedBuild then
        UIDropDownMenu_SetText(panel.dropdown, selectedBuild.name)
    else
        UIDropDownMenu_SetText(panel.dropdown, "")
    end

    local steps = {}
    local talentMap = GetTalentMap()
    local ranksSeen = {}
    if selectedBuild and type(selectedBuild.talents) == "string" then
        for line in selectedBuild.talents:gmatch("[^\r\n]+") do
            local name = line:match("^%s*(.-)%s*$")
            if name ~= "" then
                local key = NormalizeName(name)
                ranksSeen[key] = (ranksSeen[key] or 0) + 1
                local talent = FindTalent(name, selectedBuild, talentMap)
                steps[#steps + 1] = {
                    name = name,
                    rank = ranksSeen[key],
                    talent = talent
                }
            end
        end
    end

    panel.emptyText:SetShown(#steps == 0)
    if #steps == 0 then
        panel.emptyText:SetText(L["No builds available for this class."])
    end
    panel.content:SetHeight(math.max(1, #steps * ROW_HEIGHT))

    for index, step in ipairs(steps) do
        local row = panel.rows[index]
        if not row then
            row = CreateRow(panel.content)
            panel.rows[index] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 2,
            -((index - 1) * ROW_HEIGHT))
        row:SetWidth(math.max(1, panel.content:GetWidth() - 4))

        local talent = step.talent
        local learned = talent and step.rank <= talent.rank
        local withinMaxRank = talent and step.rank <= talent.maxRank
        local canClick = talent ~= nil and not learned and withinMaxRank

        row.talent = talent
        row.learned = learned
        row.icon:SetTexture(talent and talent.icon or
            "Interface\\Icons\\INV_Misc_QuestionMark")
        row.icon:SetDesaturated(not talent or learned)
        row.text:SetText(step.name)
        row.text:SetTextColor(learned and 0.5 or 1, learned and 0.5 or 0.82,
            learned and 0.5 or 0)

        if not InCombatLockdown() then
            local targetButton = (canClick and talent.nodeID and talentFrame and talentFrame.GetTalentButtonByNodeID)
                and talentFrame:GetTalentButtonByNodeID(talent.nodeID) or nil

            if targetButton then
                row:SetAttribute("type", "click")
                row:SetAttribute("type1", "click")
                row:SetAttribute("clickbutton", targetButton)
                row:SetAttribute("clickbutton1", targetButton)
            else
                row:SetAttribute("type", nil)
                row:SetAttribute("type1", nil)
                row:SetAttribute("clickbutton", nil)
                row:SetAttribute("clickbutton1", nil)
            end
            row:SetEnabled(canClick)
        end
        row:Show()
    end

    for index = #steps + 1, #panel.rows do
        panel.rows[index]:Hide()
    end
end

local function UpdateBG(panel_input, build)
    local className = strlower(strtrim(CC.playerClass)):gsub("%s+", "")
    local specName = strlower(strtrim(build.name)):gsub("%s+", "")
    local atlasName = "talent-background-" .. className
    local info = C_Texture.GetAtlasInfo(atlasName)

    if not info then
        CC:Print(L["Could not find talent background atlas: "] .. atlasName)
        return
    end

    local sectionBySpec = {
        beastmastery = 1,
        marksmanship = 2,
        survival = 3,
    }

    local left = info.leftTexCoord
    local right = info.rightTexCoord
    local section = sectionBySpec[specName]

    if section then
        local sectionWidth = (right - left) / 3
        left = left + (section - 1) * sectionWidth
        right = left + sectionWidth * 0.25
    end

    panel_input.Bg:SetTexture(info.file or info.filename)
    panel_input.Bg:SetTexCoord(
        left, right, info.topTexCoord, info.bottomTexCoord)
    panel_input.Bg:SetHorizTile(false)
    panel_input.Bg:SetVertTile(false)
end

local function InitializeTalentWindow()
    if not talentFrame then
        talentFrame = PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame
    end
    if not talentFrame then return false end
    if talentFrame.CalCoreBuildGuide then return true end

    talentFrame.CalCoreBuildGuide = true
    tabButton = CreateFrame("Button", nil, talentFrame,
        "PanelTabButtonTemplate")
    tabButton:SetID(0)
    tabButton:SetSize(34, 34)
    tabButton:SetText("")
    tabButton:SetPoint("TOPLEFT", talentFrame, "BOTTOMLEFT", 0, 0)
    tabButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square",
        "ADD")
    tabButton.icon = tabButton:CreateTexture(nil, "ARTWORK")
    tabButton.icon:SetSize(32, 32)
    tabButton.icon:SetPoint("CENTER", tabButton, "CENTER", 0, -1)
    tabButton.icon:SetTexture(CC.icon)
    tabButton:SetScript("OnClick", function()
        if TLTM:IsEnabled() then SetPanelOpen(not panel.isOpen) end
    end)

    panel = CreateFrame("Frame", nil, talentFrame, "PortraitFrameTemplate")
    --"BasicFrameTemplateWithInset")
    panel:SetWidth(PANEL_WIDTH)
    panel:SetFrameStrata("DIALOG")
    local struct = { category = "CLASS" }
    panel.PortraitContainer.portrait:SetTexture(CC:GetTaskIcon(struct))
    panel.TitleContainer.TitleText:SetText(L["Talent Build Guide"])
    panel.CloseButton:SetScript("OnClick", function()
        SetPanelOpen(false)
    end)
    panel.currentOffset = -PANEL_WIDTH
    SetPanelPosition(panel, panel.currentOffset)
    panel:Hide()

    local buildLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    buildLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", 18, -60)
    buildLabel:SetText(L["Build"])

    panel.dropdown = CreateFrame("Frame", nil, panel,
        "UIDropDownMenuTemplate")
    panel.dropdown:SetPoint("TOPLEFT", buildLabel, "BOTTOMLEFT", -16, -2)
    UIDropDownMenu_SetWidth(panel.dropdown, PANEL_WIDTH - 56)
    UIDropDownMenu_Initialize(panel.dropdown, function(_, level)
        if level ~= 1 then return end
        local builds = CC.Builds and CC.Builds[CC.playerClass] or {}
        for _, build in ipairs(builds) do
            local selected = build
            local info = UIDropDownMenu_CreateInfo()
            info.text = selected.name
            info.checked = selected == selectedBuild
            info.func = function()
                selectedBuild = selected
                UIDropDownMenu_SetText(panel.dropdown, selected.name)
                UpdateBG(panel, selectedBuild)
                CC:RunAfterCombat(RefreshBuildRows)
            end
            UIDropDownMenu_AddButton(info, level)
        end
    end)

    panel.scroll = CreateFrame("ScrollFrame", nil, panel,
        "UIPanelScrollFrameTemplate")
    panel.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -115)
    panel.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -30, 12)
    panel.content = CreateFrame("Frame", nil, panel.scroll)
    panel.content:SetSize(1, 1)
    panel.scroll:SetScrollChild(panel.content)
    panel.rows = {}
    panel.emptyText = panel.content:CreateFontString(nil, "OVERLAY",
        "GameFontHighlight")
    panel.emptyText:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 8, -8)
    panel.emptyText:SetPoint("TOPRIGHT", panel.content, "TOPRIGHT", -8, -8)
    panel.emptyText:SetJustifyH("LEFT")

    panel.scroll:SetScript("OnSizeChanged", function(_, width)
        panel.content:SetWidth(math.max(1, width - 24))
        for _, row in ipairs(panel.rows) do
            row:SetWidth(math.max(1, panel.content:GetWidth() - 4))
        end
    end)

    panel:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        if self.isOpen then
            self.isOpen = false
            SetPanelPosition(self, -PANEL_WIDTH)
        end
    end)
    talentFrame:HookScript("OnShow", function()
        SetPanelOpen(true)
        CC:RunAfterCombat(RefreshBuildRows)

        if selectedBuild then
            UpdateBG(panel, selectedBuild)
        end
    end)
    talentFrame:HookScript("OnHide", function()
        if panel then
            panel.isOpen = false
            panel:SetScript("OnUpdate", nil)
            panel:Hide()
            SetPanelPosition(panel, -PANEL_WIDTH)
        end
        ClearSelectedTalent()
    end)

    if not CC.db.profile.talents.enable then
        tabButton:Hide()
    end
    CC:RunAfterCombat(RefreshBuildRows)
    return true
end

local function OnTalentEvent()
    if not TLTM:IsEnabled() then return end
    InitializeTalentWindow()
    if panel then
        C_Timer.After(0, function()
            CC:RunAfterCombat(RefreshBuildRows)
        end)
    end
end

function TLTM:OnEnable()
    eventFrame:RegisterEvent("ADDON_LOADED")
    eventFrame:RegisterEvent("PLAYER_LOGIN")
    eventFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
    eventFrame:RegisterEvent("PLAYER_LEVEL_UP")
    eventFrame:RegisterEvent("TRAIT_NODE_CHANGED")
    eventFrame:RegisterEvent("TRAIT_CONFIG_UPDATED")
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    eventFrame:SetScript("OnEvent", OnTalentEvent)
    InitializeTalentWindow()
    if tabButton then tabButton:Show() end
end

function TLTM:OnDisable()
    eventFrame:UnregisterAllEvents()
    eventFrame:SetScript("OnEvent", nil)
    if tabButton then tabButton:Hide() end
    if panel then
        panel.isOpen = false
        panel:SetScript("OnUpdate", nil)
        panel:Hide()
        SetPanelPosition(panel, -PANEL_WIDTH)
    end
    ClearSelectedTalent()
end
