local CC, L, V, P, G = unpack(select(2, ...))
local PROPER = L["Trainers"]
local MODNAME = string.lower(PROPER)

local TM = CC:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

CC:RegisterModule(MODNAME)

local TomTom = _G["TomTom"]
local HBDPins = _G["HBDPins"]
local lastTrainerMapID

local GetBestMapForUnit = C_Map.GetBestMapForUnit

local function FormatCategory(category)
    if category == CC.playerClass then
        local class = UnitClass("player")
        if class then
            return class
        end
    else
        if category == "FIRSTAID" then
            return "First Aid"
        else
            local prefix = string.sub(category, 1, 1)
            local suffix = string.lower(string.sub(category, 2))

            return prefix .. suffix
        end
    end
    return "nil"
end

local function RemoveMemoTask(struct)
    for i = #CC.db.profile.memos, 1, -1 do
        if CC.db.profile.memos[i].category == struct.category then
            table.remove(CC.db.profile.memos, i)
        end
    end

    CC.Frames.trainerFrame.db:Remove(struct)
    StaticPopup_Show("CALCORE_INFO_DIALOG",
        format(L["%s Trainer Note Completed!"], FormatCategory(struct.category)))
end

local function UpdateTrainerFrameVisibility()
    local frame = CC.Frames.trainerFrame
    if not frame or not frame.db then return end

    local mapID = GetBestMapForUnit("player")
    local hasMemoTrainer = false

    if mapID then
        local profList = CC.profTrainerDB and CC.profTrainerDB[mapID]
        local classList = CC.classTrainerDB and CC.classTrainerDB[mapID]

        for _, memo in ipairs(CC.db.profile.memos) do
            if profList then
                for _, trainer in ipairs(profList) do
                    if trainer.prof == memo.category then
                        hasMemoTrainer = true
                        break
                    end
                end
            end

            if not hasMemoTrainer and classList then
                for _, trainer in ipairs(classList) do
                    if trainer.class == memo.category then
                        hasMemoTrainer = true
                        break
                    end
                end
            end

            if hasMemoTrainer then break end
        end
    end

    if hasMemoTrainer and frame.db:GetSize() > 0 then
        CC:MinMax(frame, true)
    else
        CC:MinMax(frame, false)
    end
end

local function AddMemoTask(struct)
    for i = 1, #CC.db.profile.memos do
        if CC.db.profile.memos[i].category == struct.category then
            StaticPopup_Show("CALCORE_INFO_DIALOG",
                L["You already added this Trainer note."])
            return
        end
    end

    table.insert(CC.db.profile.memos, struct)

    if CC.Frames.trainerFrame and CC.Frames.trainerFrame.db then
        CC.Frames.trainerFrame.db:Insert(struct)
    end
    UpdateTrainerFrameVisibility()
    StaticPopup_Show("CALCORE_INFO_DIALOG",
        format(L["%s Trainer Note Added"], FormatCategory(struct.category)))
end


StaticPopupDialogs["CALCORE_TRAINER_LEVEL_ADDMEMO"] = {
    text = L["You just leveled up and have spells to learn!\nDo you want to set a reminder to see a trainer?"],
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data, data2)
        local memo = {
            ["memo"] = data.memo,
            ["category"] = data.category,
            ["itemID"] = data.itemID,
            ["subcategory"] = "ERRAND",
            ["ready"] = false,
            ["data"] = data.data
        }
        AddMemoTask(memo)
    end,
    OnCancel = function(self, data, reason)
        if reason == "clicked" then return end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3 -- Helps prevent UI taint with Blizzard popups
}

StaticPopupDialogs["CALCORE_TRAINER_BOOK_ADDMEMO"] = {
    text = L["You Are you sure you want to set a reminder?"],
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data, data2)
        local memo = {
            ["memo"] = data.memo,
            ["category"] = data.category,
            ["itemID"] = data.itemID,
            ["subcategory"] = "ERRAND",
            ["ready"] = false,
            ["data"] = data.data
        }
        AddMemoTask(memo)
    end,
    OnCancel = function(self, data, reason)
        if reason == "clicked" then return end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3 -- Helps prevent UI taint with Blizzard popups
}

StaticPopupDialogs["CALCORE_TRAINER_PURCHASE"] = {
    text = L["Buy all\n%s\navailable spells?"],
    button1 = ACCEPT,
    button2 = CANCEL,
    hasMoneyFrame = 1,
    OnShow = function(self, data)
        -- 'data' receives the copper amount passed into StaticPopup_Show
        MoneyFrame_Update(self.MoneyFrame, data.totalCost)
    end,
    OnAccept = function(self, data)
        for i = GetNumTrainerServices(), 1, -1 do
            local name, category, icon, rank = GetTrainerServiceInfo(i)
            if category == "available" and data.spellData[name] then
                if data.spellData[name].spellCost <= GetMoney() then
                    BuyTrainerService(i)
                else
                    StaticPopup_Show("CALCORE_INFO_DIALOG",
                        L["You do not have enough money."])
                end
            end
        end
        StaticPopup_Show("CALCORE_TRAINER_PURCHASED", data.spellCount, nil, data)
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

StaticPopupDialogs["CALCORE_TRAINER_PURCHASED"] = {
    text = L["You bought\n%s\navailable spells for:"],
    button1 = OKAY,
    hasMoneyFrame = 1,
    OnShow = function(self, data)
        -- 'data' receives the copper amount passed into StaticPopup_Show
        MoneyFrame_Update(self.MoneyFrame, data.totalCost)
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

CC.trainerButtons = {}

local config = {
    msg = {
        type = "input",
        name = L["Message"],
        desc = L["The message to be displayed when you get home."],
        usage = L["<Your Message>"],
        get = function() return CC.db.profile.trainers.message end,
        set = function(info, value)
            CC.db.profile.trainers.message = value
        end
    },
    showOnScreen = {
        type = "toggle",
        name = L["Show on Screen"],
        desc = L["Whether to show the message on screen or in chat when you get home."],
        get = function(info)
            return CC.db.profile.trainers[info[#info]]
        end,
        set = function(info, value)
            CC.db.profile.trainers[info[#info]] = value
        end
    }
}

CC:ConfigBuilder(PROPER, config)

local function DecodeCoord(coord)
    local x = math.floor(coord / 10000) / 10000
    local y = (coord % 10000) / 10000
    return x, y
end

local function CleanTrainerTable(raw)
    local cleaned = {}
    if type(raw) ~= "table" then return cleaned end

    for mapID, nodes in pairs(raw) do
        cleaned[mapID] = {}
        for coord, info in pairs(nodes) do
            local x, y = DecodeCoord(coord)
            table.insert(cleaned[mapID], {
                npc = info.npc,
                name = info.name,
                class = info.class,
                prof = info.prof,
                tier = info.tier,
                title = info.title,
                side = info.side,
                kind = info.kind,
                x = x,
                y = y
            })
        end
    end
    return cleaned
end

local GetPlayerMapPosition = C_Map.GetPlayerMapPosition
local UnitFactionGroup = UnitFactionGroup
local UnitGUID = UnitGUID
local GetZoneText = GetZoneText
local GetSubZoneText = GetSubZoneText
local GetBindLocation = GetBindLocation

local function FindClosestTrainer(category)
    if not CC.profTrainerDB or not CC.classTrainerDB then return nil end

    local mapID = GetBestMapForUnit("player")
    if not mapID or not category then return nil end

    local pos = GetPlayerMapPosition(mapID, "player")
    local px, py = 0.5, 0.5
    if pos then px, py = pos:GetXY() end

    local sideCode = (UnitFactionGroup("player") == "Alliance") and "A" or "H"
    local candidates = {}

    -- 1. Check class trainers (data.category == p.class, e.g. "WARRIOR")
    local classList = CC.classTrainerDB[mapID]
    if classList then
        for _, entry in ipairs(classList) do
            if entry.side == sideCode and not entry.kind and entry.class ==
                category then
                table.insert(candidates, entry)
            end
        end
    end

    -- 2. Check profession trainers (data.category == "ALCHEMY", "COOKING", etc.)
    if #candidates == 0 then
        local profList = CC.profTrainerDB[mapID]
        if profList then
            local maxTier = 0
            for _, entry in ipairs(profList) do
                if entry.side == sideCode and entry.prof == category then
                    local t = entry.tier or 1
                    if t > maxTier then maxTier = t end
                end
            end

            for _, entry in ipairs(profList) do
                if entry.side == sideCode and entry.prof == category and
                    (entry.tier or 1) == maxTier then
                    table.insert(candidates, entry)
                end
            end
        end
    end

    -- 3. Pick the closest candidate by squared distance
    local closest, bestDistSq = nil, math.huge
    for _, entry in ipairs(candidates) do
        local dx = entry.x - px
        local dy = entry.y - py
        local distSq = (dx * dx) + (dy * dy)
        if distSq < bestDistSq then
            bestDistSq = distSq
            closest = entry
        end
    end

    return closest, mapID
end

local function SetTrainerWaypoint(data)
    local trainer, mapID = FindClosestTrainer(data.category)
    if not trainer then
        print(format(L["|cff00ff00[CalCore]|r No matching trainer for %s in this city."], FormatCategory(data.category)))
        return
    end

    -- 1. Route to TomTom if installed
    if _G["TomTom"] then
        _G["TomTom"]:AddWaypoint(mapID, trainer.x, trainer.y, {
            title = trainer.name ..
                (trainer.title and (" (" .. trainer.title .. ")") or ""),
            persistent = false,
            minimap = true,
            world = true
        })
        return
    end

    -- 2. Fallback to HereBeDragons-Pins-2.0 (Classic Era)
    local HBDPins = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
    if HBDPins then
        if not CC.worldPin then
            CC.worldPin = CreateFrame("Frame", nil, UIParent)
            CC.worldPin:SetSize(20, 20)
            CC.worldPin.tex = CC.worldPin:CreateTexture(nil, "OVERLAY")
            CC.worldPin.tex:SetAllPoints()

            CC.minimapPin = CreateFrame("Frame", nil, UIParent)
            CC.minimapPin:SetSize(16, 16)
            CC.minimapPin.tex = CC.minimapPin:CreateTexture(nil, "OVERLAY")
            CC.minimapPin.tex:SetAllPoints()
        end

        local icon = CC:GetTaskIcon(data)
        CC.worldPin.tex:SetTexture(icon)
        CC.minimapPin.tex:SetTexture(icon)
        CC.worldPin:Show()
        CC.minimapPin:Show()

        HBDPins:RemoveAllWorldMapIcons("CalCore")
        HBDPins:RemoveAllMinimapIcons("CalCore")
        HBDPins:AddWorldMapIconMap("CalCore", CC.worldPin, mapID, trainer.x,
            trainer.y)
        HBDPins:AddMinimapIconMap("CalCore", CC.minimapPin, mapID, trainer.x,
            trainer.y, true, true)
    end
    print(string.format(L["|cff00ff00[CalCore]|r %s is at %.1f, %.1f"], trainer.name,
        trainer.x * 100, trainer.y * 100))
end

local function GetTargetNpcID()
    local guid = UnitGUID("npc")
    if not guid then return nil end
    local unitType, _, _, _, _, npcID = strsplit("-", guid)
    if unitType == "Creature" then return tonumber(npcID) end
    return nil
end

local scanTooltip = CreateFrame("GameTooltip", "ForeverTrainerScanTooltip", nil, "GameTooltipTemplate")
scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")

local function GetTrainerServiceSpellID(index)
    scanTooltip:ClearLines()
    scanTooltip:SetTrainerService(index)
    local _, spellID = scanTooltip:GetSpell()
    return spellID
end

local function BuildClassSpellDB()
    if not CC.db.profile.debug.enable then return end
    local npcID = GetTargetNpcID()
    if not npcID then return end
    local mapID = GetBestMapForUnit("player")
    if not mapID then return end
    SetTrainerServiceTypeFilter("available", true, false)
    SetTrainerServiceTypeFilter("unavailable", true, false)
    SetTrainerServiceTypeFilter("used", true, false)

    local trainer_spells = CC.db.global.trainer_spells

    if not trainer_spells[CC.playerClass] then
        trainer_spells[CC.playerClass] = {}
    end

    local classSpells = trainer_spells[CC.playerClass]

    local addedCount = 0
    local totalScanned = 0

    for _, entry in ipairs(CC.classTrainerDB[mapID]) do
        if entry.npc == npcID then
            print(format(L["|cff00ff00[TrainerScraper]|r Starting spell dump from %s"], entry.name))
            for i = 1, GetNumTrainerServices() do
                local name, rank, category = GetTrainerServiceInfo(i)
                if name and category ~= "header" then
                    totalScanned = totalScanned + 1

                    local spellID = GetTrainerServiceSpellID(i)
                    local icon = GetTrainerServiceIcon(i) -- FileDataID (number)
                    local cost = GetTrainerServiceCost(i) or 0
                    local reqLevel = GetTrainerServiceLevelReq(i) or 1
                    local cleanRank = (rank and rank ~= "") and rank or nil

                    -- Use spellID as primary unique key; fallback to Name + Rank if nil
                    local key = spellID or (name .. ":" .. (cleanRank or "Base"))

                    if not classSpells[key] then
                        classSpells[key] = {
                            spellID = spellID,
                            name = name,
                            rank = cleanRank,
                            icon = icon,
                            cost = cost,
                            level = reqLevel,
                            trainers = { [entry.npc] = entry.name }
                        }
                        addedCount = addedCount + 1
                    elseif not classSpells[key].trainers[entry.npc] then
                        classSpells[key].trainers[entry.npc] = entry.name
                        addedCount = addedCount + 1
                    end
                end
            end
            print(format(
                L["|cff00ff00[TrainerScraper]|r %s (%s): Scanned %d spells, added %d new unique entries."],
                CC.playerClass, entry.name, totalScanned, addedCount
            ))
        end
    end
end

local function GetServices()
    local totalCost = 0
    local count = 0
    local spells = {}

    for i = 1, GetNumTrainerServices() do
        local name, category, icon, rank = GetTrainerServiceInfo(i)
        if category == "available" then
            local cost = GetTrainerServiceCost(i)
            totalCost = totalCost + cost
            count = count + 1
            spells[name] = {
                spellCost = cost,
                spellRank = rank,
                spellIcon = icon
            }
        end
    end

    BuildClassSpellDB()

    if table.count(spells) == 0 then
        StaticPopup_Show("CALCORE_INFO_DIALOG", L["There are no spells to learn."])
        return
    end

    local basket = {
        totalCost = totalCost,
        spellCount = count,
        spellData = spells
    }

    StaticPopup_Show("CALCORE_TRAINER_PURCHASE", count, nil, basket)
end

local function IsPlayerTrainer()
    if not ClassTrainerFrame or not ClassTrainerFrame:IsShown() then
        return false
    end

    return ClassTrainerFrame.money and ClassTrainerFrame.money:IsShown()
end

local trainerWatcher = CreateFrame("Frame")
trainerWatcher.askedUser = false

trainerWatcher:SetScript("OnEvent", function(self, event, ...)
    if not TM:IsEnabled() or not CC.classTrainerDB or not CC.profTrainerDB then
        return
    end

    if event == "TRAINER_CLOSED" then
        trainerWatcher.askedUser = false
        return
    end

    if ClassTrainerFrame and (event == "TRAINER_SHOW" or "TRAINER_UPDATE") then
        if trainerWatcher.askedUser then
            return
        end
        if not IsPlayerTrainer() then return end
        trainerWatcher.askedUser = true
        C_Timer.After(2, GetServices)
    end

    local npcID = GetTargetNpcID()
    if not npcID then return end

    local mapID = GetBestMapForUnit("player")
    if not mapID then return end

    local matchedCategory = nil

    local trainerLists = {}
    local classList = CC.classTrainerDB[mapID]
    local professionList = CC.profTrainerDB[mapID]
    if classList then trainerLists[#trainerLists + 1] = classList end
    if professionList then trainerLists[#trainerLists + 1] = professionList end

    for _, list in ipairs(trainerLists) do
        for _, entry in ipairs(list) do
            if entry.npc == npcID then
                matchedCategory = entry.class or entry.prof
                break
            end
        end
        if matchedCategory then break end
    end

    -- Remove matching memo and clear active pins
    if matchedCategory then
        for i = #CC.db.profile.memos, 1, -1 do
            if CC.db.profile.memos[i].category == matchedCategory then
                RemoveMemoTask(CC.db.profile.memos[i])
            end
        end
        local frame = CC.Frames.trainerFrame
        if frame and frame.db then
            frame.db:Flush()
            frame.db:InsertTable(CC.db.profile.memos)
        end

        if HBDPins then
            HBDPins:RemoveAllWorldMapIcons("CalCore")
            HBDPins:RemoveAllMinimapIcons("CalCore")
        end
        UpdateTrainerFrameVisibility()
    end
end)

local function OnButtonEnter(self)
    if not self.tooltipTitle then return end

    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.tooltipTitle, 1, 0.82, 0)
    if #self.tooltipText > 0 then
        for i, k in ipairs(self.tooltipText) do
            GameTooltip:AddLine(self.tooltipText[i], 1, 1, 1, true)
        end
    end

    GameTooltip:Show()
end

local function OnButtonLeave(self) GameTooltip:Hide() end

local function BlizzUI_Button(struct)
    local function CreateButton()
        if not TM:IsEnabled() then return end

        local parent = _G
        for key in string.gmatch(struct.frame, "[^%.]+") do
            parent = parent and parent[key]
        end

        if not parent then
            local rootName = struct.frame:match("^[^%.]+")
            local root = rootName and _G[rootName]
            if root and not struct.CalCoreShowHooked then
                struct.CalCoreShowHooked = true
                root:HookScript("OnShow", function()
                    if TM:IsEnabled() then CreateButton() end
                end)
            end
            return
        end

        if parent.CalCoreButton then return end

        local btnName = struct.frame:gsub("%.", "_") .. "_CalCoreButton"

        local f = CreateFrame("Frame", nil, parent)
        if struct.category == "DEFAULT" then
            struct.memo = L["Choose a primary/secondary profession first"]
        else
            struct.memo = format(L["Go to a %s trainer"], FormatCategory(struct.category))
        end

        --#region new
        local btn = CreateFrame("Button", btnName, f)
        btn.trainer = FormatCategory(struct.category)
        btn.tooltipTitle = btn.trainer .. " Trainers"
        if struct.category == CC.playerClass then
            f:SetSize(44, 44)
        else
            f:SetSize(34, 34)
        end
        local vowels = {
            a = true,
            e = true,
            i = true,
            o = true,
            u = true,
            y = true
        }

        local function startsWithSet(str, set)
            local firstChar = string.sub(str, 1, 1)
            return set[firstChar] == true
        end

        print()
        local properGrammer = ""

        if startsWithSet(btn.trainer, vowels) then
            properGrammer = format(L["Adding a reminder will popup an alert when you enter an area with an %s trainer."],
                btn.trainer)
        else
            properGrammer = format(L["Adding a reminder will popup an alert when you enter an area with a %s trainer."],
                btn.trainer)
        end
        btn.tooltipText = {
            properGrammer,
            " ",
            L["TomTom waypoint support and map pin support"],
            " ",
            format(L["|cffeda55fLeft-Click|r to add a reminder to go to your %s trainer."], btn.trainer)
        }

        local scale = 0.8055555555555556 --oooo the magic number. perhaps dangerous
        btn:SetSize(f:GetWidth() * scale, f:GetHeight() * scale)
        btn:SetPoint("CENTER", f)

        --/* 1. Spell Icon */
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetTexture(134943)
        btn.icon:SetAllPoints(btn)

        --/* 2. Apply the rounded-corner mask so the icon doesn't poke out of the frame */
        btn.mask = btn:CreateMaskTexture()
        btn.mask:SetAtlas("spellbook-item-spellicon-mask", false)
        btn.mask:SetAllPoints(btn.icon)
        btn.icon:AddMaskTexture(btn.mask)

        --/* 3. Ornate Spellbook Border Frame */
        btn.border = btn:CreateTexture(nil, "OVERLAY")
        btn.border:SetAtlas("spellbook-item-iconframe", false)
        btn.border:SetSize(f:GetWidth(), f:GetHeight())
        btn.border:SetPoint("CENTER", f, -6, -2)

        --/* 4. Hover Highlight */
        btn:SetHighlightTexture("spellbook-item-unassigned-glow", "ADD")
        btn:GetHighlightTexture():SetPointsOffset(0, 3)
        f:SetPoint("TOPRIGHT", parent, "TOPRIGHT", struct.offset[1],
            struct.offset[2])
        f:SetFrameStrata("HIGH")

        btn:SetScript("OnClick", function()
            if not TM:IsEnabled() then return end
            StaticPopup_Show("CALCORE_TRAINER_BOOK_ADDMEMO", nil, nil, struct)
        end)
        btn:SetScript("OnEnter", OnButtonEnter)
        btn:SetScript("OnLeave", OnButtonLeave)

        parent.CalCoreButton = btn

        CC.trainerButtons[#CC.trainerButtons + 1] = parent.CalCoreButton

        parent.CalCoreButton:SetShown(TM:IsEnabled() and
            CC.db.profile.trainers.enable)
    end

    EventUtil.ContinueOnAddOnLoaded(struct.addon, CreateButton)
end

local function SetTrainerButtonsShown(shown)
    for _, button in ipairs(CC.trainerButtons) do button:SetShown(shown) end
end

local function OnButtonEnter(self)
    if not self.tooltipTitle then return end

    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.tooltipTitle, 1, 0.82, 0)

    if #self.tooltipText > 0 then
        for i, k in ipairs(self.tooltipText) do
            GameTooltip:AddLine(self.tooltipText[i], 1, 1, 1, true)
        end
    end

    GameTooltip:Show()
end

local function OnButtonLeave(self) GameTooltip:Hide() end

local function SetupWindow(frame)
    frame.scrollView = CreateScrollBoxListLinearView()
    frame.scrollView:SetElementExtent(28)
    frame.scrollView:SetElementInitializer("Button", function(row, data)
        row:SetHeight(28)

        --[[ Create row widgets once when recycled ]]
        if not row.Initialized then
            row.Icon = row:CreateTexture(nil, "ARTWORK")
            row.Icon:SetSize(22, 22)
            row.Icon:SetPoint("LEFT", 10, 0)

            row.Text = row:CreateFontString(nil, "OVERLAY",
                "GameFontBlackMedium")
            row.Text:SetWordWrap(true)
            row.Text:SetPoint("LEFT", row.Icon, "RIGHT", 8, 0)
            row.Text:SetPoint("RIGHT", -34, 0)
            row.Text:SetJustifyH("LEFT")

            row.Highlight = row:CreateTexture(nil, "HIGHLIGHT")
            row.Highlight:SetPoint("TOPLEFT", row.Text, "TOPLEFT", 0, 0)
            row.Highlight:SetPoint("BOTTOMRIGHT", row.Text, "BOTTOMRIGHT", 0, 0)
            row.Highlight:SetTexture(
                "Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row.Highlight:SetBlendMode("ADD")

            row.Initialized = true
        end

        --[[ Bind task data and local icon ]]
        local iconID = CC:GetTaskIcon(data)
        row.Icon:SetTexture(iconID)
        row.Text:SetText(data.memo)
        row.Text:SetTextColor(WHITE_FONT_COLOR:GetRGBA())

        row.tooltipTitle = CC.name
        row.tooltipText = { data.memo }
        row:SetScript("OnEnter", OnButtonEnter)
        row:SetScript("OnLeave", OnButtonLeave)
        row:SetScript("OnClick", function() SetTrainerWaypoint(data) end)
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(frame.scrollBox, frame.scrollBar,
        frame.scrollView)

    frame.db = CreateDataProvider()

    if #CC.db.profile.memos > 0 then
        frame.db:InsertTable(CC.db.profile.memos)
    end
    frame.scrollView:SetDataProvider(frame.db)
end

local function Initialize()
    if TM.initialized then return end
    if not CC.profTrainerDB or not CC.classTrainerDB then
        CC:LoadTrainerVars()
        CC.profTrainerDB = CleanTrainerTable(CC.profTrainers)
        CC.classTrainerDB = CleanTrainerTable(CC.classTrainers)
    end

    if not CC.Frames.trainerFrame then
        CC.Frames.trainerFrame = CC:Window(L["CalCore Trainer Window"], { width = 340, height = 200 })
        CC.Frames.trainerFrame:ClearAllPoints()
        CC.Frames.trainerFrame:SetPoint("TOPLEFT", 698, 0)
        SetupWindow(CC.Frames.trainerFrame)
    end

    for _, group in pairs(CC.blizzUI) do
        for _, struct in ipairs(group) do BlizzUI_Button(struct) end
    end

    TM.initialized = true
end

local function OnZoneChanged(self, event, ...)
    local mapID = GetBestMapForUnit("player")
    if mapID == lastTrainerMapID then return end

    lastTrainerMapID = mapID
    UpdateTrainerFrameVisibility()
end

local function OnLevelChanged(self, event, ...)
    local level = ...

    if CC:IsEven(level) then StaticPopup_Show("CALCORE_TRAINER_LEVEL_ADDMEMO", nil, nil, CC.blizzUI.spells[1]) end
end

function TM:OnEnable()
    Initialize()
    SetTrainerButtonsShown(CC.db.profile.trainers.enable)

    local frame = CC.Frames.trainerFrame
    frame:RegisterEvent("ZONE_CHANGED")
    frame:RegisterEvent("ZONE_CHANGED_INDOORS")
    frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:RegisterEvent("PLAYER_LEVEL_UP")
    frame:SetScript("OnEvent", function(self, event, ...)
        if event == "PLAYER_LEVEL_UP" then
            OnLevelChanged(self, event, ...)
        else
            OnZoneChanged(self, event, ...)
        end
    end)
    trainerWatcher:RegisterEvent("TRAINER_SHOW")
    trainerWatcher:RegisterEvent("TRAINER_UPDATE")
    trainerWatcher:RegisterEvent("TRAINER_CLOSED")
    lastTrainerMapID = GetBestMapForUnit("player")
    UpdateTrainerFrameVisibility()
end

function TM:OnDisable()
    SetTrainerButtonsShown(false)

    local frame = CC.Frames.trainerFrame
    if frame then
        frame:UnregisterAllEvents()
        frame:Hide()
    end
    trainerWatcher:UnregisterAllEvents()

    if HBDPins then
        HBDPins:RemoveAllWorldMapIcons("CalCore")
        HBDPins:RemoveAllMinimapIcons("CalCore")
    end
end

function TM:RefreshProfile()
    local frame = CC.Frames.trainerFrame
    if not frame or not frame.db then return end

    frame.db:Flush()
    frame.db:InsertTable(CC.db.profile.memos)
    UpdateTrainerFrameVisibility()
end
