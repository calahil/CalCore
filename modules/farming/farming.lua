local CC, L = unpack(select(2, ...))
local MODNAME = "farming"
local FM = CC:NewModule(MODNAME, "AceEvent-3.0", "AceTimer-3.0")

CC:RegisterModule(MODNAME)

local LOCATION_TIMER_INTERVAL = 15
local HOTSPOT_PRECISION = 1000
local MIN_RECOMMENDATION_SESSIONS = 3
local MIN_RECOMMENDATION_SECONDS = 1800

local function NewFarmingData()
    return {
        schemaVersion = 1,
        nextSessionID = 1,
        sessions = {},
        activeSessionID = nil,
        ignoredItems = {},
        items = {},
        zones = {}
    }
end

local function GetData()
    local data = CC.db.global.farming
    if type(data) ~= "table" then
        data = NewFarmingData()
        CC.db.global.farming = data
    end

    data.schemaVersion = data.schemaVersion or 1
    data.nextSessionID = data.nextSessionID or 1
    data.sessions = type(data.sessions) == "table" and data.sessions or {}
    data.ignoredItems =
        type(data.ignoredItems) == "table" and data.ignoredItems or {}
    data.items = type(data.items) == "table" and data.items or {}
    data.zones = type(data.zones) == "table" and data.zones or {}
    return data
end

local function GetSession(data)
    if not data.activeSessionID then return nil end
    return data.sessions[data.activeSessionID]
end

local function GetLocation()
    local mapID = C_Map.GetBestMapForUnit("player")
    local zoneName = GetZoneText() or ""
    local subzoneName = GetSubZoneText() or ""

    if mapID then
        local mapInfo = C_Map.GetMapInfo(mapID)
        if mapInfo and mapInfo.name and mapInfo.name ~= "" then
            zoneName = mapInfo.name
        end
    end

    local location = {
        mapID = mapID,
        zoneName = zoneName ~= "" and zoneName or L["Unknown area"],
        subzoneName = subzoneName
    }

    if mapID then
        local position = C_Map.GetPlayerMapPosition(mapID, "player")
        if position then location.x, location.y = position:GetXY() end
    end

    return location
end

local function GetLocationKey(location)
    if location.mapID then
        return tostring(location.mapID) .. ":" .. location.subzoneName
    end
    return "unlocated:" .. (location.zoneName or "") .. ":" ..
        (location.subzoneName or "")
end

local function GetOrCreateLocation(session, location)
    local key = GetLocationKey(location)
    local entry = session.locations[key]
    if not entry then
        entry = {
            mapID = location.mapID,
            zoneName = location.zoneName,
            subzoneName = location.subzoneName,
            observedSeconds = 0,
            items = {},
            hotspots = {}
        }
        session.locations[key] = entry
    end
    return entry
end

local function AddHotspotCount(locationEntry, itemID, quantity, location)
    if not location.x or not location.y then return end

    local x = math.max(0, math.min(1, location.x))
    local y = math.max(0, math.min(1, location.y))
    local roundedX = math.floor(x * HOTSPOT_PRECISION + 0.5) / HOTSPOT_PRECISION
    local roundedY = math.floor(y * HOTSPOT_PRECISION + 0.5) / HOTSPOT_PRECISION
    local key = ("%.3f:%.3f"):format(roundedX, roundedY)
    local hotspot = locationEntry.hotspots[key]
    if not hotspot then
        hotspot = { x = 0, y = 0, samples = 0, items = {} }
        locationEntry.hotspots[key] = hotspot
    end

    hotspot.x = hotspot.x + x
    hotspot.y = hotspot.y + y
    hotspot.samples = hotspot.samples + 1
    hotspot.items[itemID] = (hotspot.items[itemID] or 0) + quantity
end

local function EnsureItem(data, itemID, itemName)
    local item = data.items[itemID]
    if not item then
        item = {
            name = itemName,
            totalLooted = 0,
            unlocatedTotal = 0,
            zones = {}
        }
        data.items[itemID] = item
    else
        item.totalLooted = item.totalLooted or 0
        item.unlocatedTotal = item.unlocatedTotal or 0
        item.zones = type(item.zones) == "table" and item.zones or {}
        if (not item.name or item.name == "") and itemName then
            item.name = itemName
        end
    end
    return item
end

local function RecordLoot(itemID, itemName, quantity)
    local data = GetData()
    if data.ignoredItems[itemID] then return end

    local session = GetSession(data)
    if not session then return end

    local location = GetLocation()
    local locationEntry = GetOrCreateLocation(session, location)
    session.items[itemID] = (session.items[itemID] or 0) + quantity
    locationEntry.items[itemID] = (locationEntry.items[itemID] or 0) + quantity
    AddHotspotCount(locationEntry, itemID, quantity, location)

    local item = EnsureItem(data, itemID, itemName)
    item.totalLooted = item.totalLooted + quantity
    if not location.mapID then
        item.unlocatedTotal = item.unlocatedTotal + quantity
    end
end

local function AggregateSession(data, session)
    if session.aggregated then return end

    local sessionZones = {}
    local sessionItemZones = {}
    for _, location in pairs(session.locations) do
        if location.mapID then
            local zoneID = location.mapID
            local zone = data.zones[zoneID]
            if not zone then
                zone = {
                    zoneName = location.zoneName,
                    observedSeconds = 0,
                    sessionCount = 0,
                    items = {},
                    subzones = {}
                }
                data.zones[zoneID] = zone
            end

            zone.sessionCount = zone.sessionCount or 0
            zone.observedSeconds = zone.observedSeconds or 0
            zone.items = type(zone.items) == "table" and zone.items or {}
            zone.subzones = type(zone.subzones) == "table" and zone.subzones or
                {}
            zone.zoneName = location.zoneName
            zone.observedSeconds = zone.observedSeconds +
                location.observedSeconds
            sessionZones[zoneID] = true

            local subzoneName = location.subzoneName
            local subzone = zone.subzones[subzoneName]
            if not subzone then
                subzone = { observedSeconds = 0, items = {} }
                zone.subzones[subzoneName] = subzone
            end
            subzone.observedSeconds = subzone.observedSeconds or 0
            subzone.items = type(subzone.items) == "table" and subzone.items or
                {}
            subzone.observedSeconds = subzone.observedSeconds +
                location.observedSeconds

            for itemID, quantity in pairs(location.items) do
                zone.items[itemID] = (zone.items[itemID] or 0) + quantity
                subzone.items[itemID] = (subzone.items[itemID] or 0) + quantity

                local item = EnsureItem(data, itemID)
                local itemZone = item.zones[zoneID]
                if not itemZone then
                    itemZone = {
                        zoneName = location.zoneName,
                        count = 0,
                        subzones = {},
                        hotspots = {}
                    }
                    item.zones[zoneID] = itemZone
                end
                itemZone.count = itemZone.count or 0
                itemZone.sessionCount = itemZone.sessionCount or 0
                itemZone.subzones = type(itemZone.subzones) == "table" and
                    itemZone.subzones or {}
                itemZone.hotspots = type(itemZone.hotspots) == "table" and
                    itemZone.hotspots or {}
                itemZone.count = itemZone.count + quantity
                itemZone.zoneName = location.zoneName
                itemZone.subzones[subzoneName] =
                    (itemZone.subzones[subzoneName] or 0) + quantity
                sessionItemZones[zoneID] = sessionItemZones[zoneID] or {}
                sessionItemZones[zoneID][itemID] = true

                for hotspotKey, hotspotSource in pairs(location.hotspots) do
                    local hotspotQuantity = hotspotSource.items[itemID]
                    if hotspotQuantity then
                        local itemHotspot = itemZone.hotspots[hotspotKey]
                        if not itemHotspot then
                            itemHotspot = {
                                x = hotspotSource.x / hotspotSource.samples,
                                y = hotspotSource.y / hotspotSource.samples,
                                samples = 0,
                                count = 0,
                                lastSeen = 0
                            }
                            itemZone.hotspots[hotspotKey] = itemHotspot
                        end
                        itemHotspot.samples =
                            itemHotspot.samples + hotspotSource.samples
                        itemHotspot.count = itemHotspot.count + hotspotQuantity
                        itemHotspot.lastSeen = session.endTime
                        itemHotspot.x = (itemHotspot.x *
                                (itemHotspot.samples -
                                    hotspotSource.samples) +
                                hotspotSource.x) /
                            itemHotspot.samples
                        itemHotspot.y = (itemHotspot.y *
                                (itemHotspot.samples -
                                    hotspotSource.samples) +
                                hotspotSource.y) /
                            itemHotspot.samples
                    end
                end
            end
        end
    end

    for zoneID in pairs(sessionZones) do
        local zone = data.zones[zoneID]
        zone.sessionCount = zone.sessionCount + 1
    end
    for zoneID, itemIDs in pairs(sessionItemZones) do
        for itemID in pairs(itemIDs) do
            local itemZone = data.items[itemID].zones[zoneID]
            itemZone.sessionCount = itemZone.sessionCount + 1
        end
    end

    session.aggregated = true
end

local function TickSession(self, now)
    local data = GetData()
    local session = GetSession(data)
    if not session then return end

    now = now or time()
    local previousTick = session.lastTickAt or now
    local elapsed = math.max(0, now - previousTick)
    session.duration = (session.duration or 0) + elapsed
    session.lastTickAt = now

    if elapsed > 0 and session.currentLocation then
        local location = GetOrCreateLocation(session, session.currentLocation)
        location.observedSeconds = location.observedSeconds + elapsed
    end

    local current = GetLocation()
    session.currentLocation = current

    if CC.Frames.farmingFrame and CC.Frames.farmingFrame:IsShown() then
        self:RefreshWindow()
    end
end

local function FinalizeSession(self, interrupted, endTime)
    local data = GetData()
    local session = GetSession(data)
    if not session then return end

    if endTime then
        session.endTime = endTime
    else
        TickSession(self)
        session.endTime = time()
    end
    session.interrupted = interrupted == true
    session.lastTickAt = nil
    session.currentLocation = nil
    AggregateSession(data, session)
    data.activeSessionID = nil
    if self.locationTimer then
        self:CancelTimer(self.locationTimer)
        self.locationTimer = nil
    end
    if CC.Frames.farmingFrame and CC.Frames.farmingFrame:IsShown() then
        self:RefreshWindow()
    end
end

local function GetItemName(itemID, link)
    local itemName = C_Item.GetItemNameByID(itemID)
    if itemName and itemName ~= "" then return itemName end
    if link then
        itemName = link:match("|h%[(.-)%]|h")
        if itemName then return itemName end
    end
    return L["Item %d"]:format(itemID)
end

local function EscapeLuaPattern(text)
    return text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
end

local function GetQuantityFromTemplate(message, template)
    if type(template) ~= "string" then return nil end

    local pattern = {}
    local index = 1
    while index <= #template do
        local character = template:sub(index, index)
        if character == "%" then
            local specifier = template:sub(index + 1, index + 1)
            if specifier == "s" then
                pattern[#pattern + 1] = ".-"
                index = index + 2
            elseif specifier == "d" then
                pattern[#pattern + 1] = "(%d+)"
                index = index + 2
            elseif specifier == "%" then
                pattern[#pattern + 1] = "%%"
                index = index + 2
            else
                pattern[#pattern + 1] = "%%"
                index = index + 1
            end
        else
            pattern[#pattern + 1] = EscapeLuaPattern(character)
            index = index + 1
        end
    end

    local result = message:match("^" .. table.concat(pattern) .. "$")
    return tonumber(result)
end

local function ParseLootMessage(message)
    if type(message) ~= "string" then return nil end
    local itemID = tonumber(message:match("|Hitem:(%d+)"))
    if not itemID then return nil end

    local quantity
    for _, template in pairs({
        LOOT_ITEM_MULTIPLE_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE,
        LOOT_ITEM_CREATED_SELF_MULTIPLE
    }) do
        quantity = GetQuantityFromTemplate(message, template)
        if quantity then break end
    end
    quantity = quantity or tonumber(message:match("[xX]%s*(%d+)")) or 1
    quantity = math.max(1, quantity)
    local link = message:match("(|Hitem:.-|h.-|h)")
    return itemID, GetItemName(itemID, link), quantity
end

local function GetSortedItems(data, ignoredOnly)
    local entries = {}
    local included = {}
    for itemID, item in pairs(data.items) do
        local ignored = data.ignoredItems[itemID] ~= nil
        if ignored == ignoredOnly then
            entries[#entries + 1] = {
                itemID = itemID,
                item = item,
                ignored = ignored
            }
        end
        included[itemID] = true
    end
    if ignoredOnly then
        for itemID, ignored in pairs(data.ignoredItems) do
            if not included[itemID] then
                entries[#entries + 1] = {
                    itemID = itemID,
                    item = { name = ignored.name, totalLooted = 0 },
                    ignored = true
                }
            end
        end
    end
    table.sort(entries, function(a, b)
        local aName = a.item.name or tostring(a.itemID)
        local bName = b.item.name or tostring(b.itemID)
        if a.item.totalLooted ~= b.item.totalLooted then
            return a.item.totalLooted > b.item.totalLooted
        end
        return aName < bName
    end)
    return entries
end

local function GetSortedSessions(data)
    local entries = {}
    for sessionID, session in pairs(data.sessions) do
        entries[#entries + 1] = { sessionID = sessionID, session = session }
    end
    table.sort(entries, function(a, b)
        return (a.session.startTime or 0) > (b.session.startTime or 0)
    end)
    return entries
end

local function GetSessionZoneNames(session)
    local names = {}
    local found = {}
    for _, location in pairs(session.locations or {}) do
        if location.zoneName and not found[location.zoneName] then
            found[location.zoneName] = true
            names[#names + 1] = location.zoneName
        end
    end
    table.sort(names)
    if #names == 0 then names[1] = L["Unknown area"] end
    return table.concat(names, ", ")
end

local function RemoveItemHistory(data, itemID)
    data.items[itemID] = nil
    for _, session in pairs(data.sessions) do
        session.items[itemID] = nil
        for _, location in pairs(session.locations or {}) do
            location.items[itemID] = nil
            for _, hotspot in pairs(location.hotspots or {}) do
                hotspot.items[itemID] = nil
            end
        end
    end
    for _, zone in pairs(data.zones) do
        zone.items[itemID] = nil
        for _, subzone in pairs(zone.subzones or {}) do
            subzone.items[itemID] = nil
        end
    end
end

local function SetIgnored(itemID, itemName, deleteHistory)
    local data = GetData()
    data.ignoredItems[itemID] = { name = itemName, ignoredAt = time() }
    if deleteHistory then RemoveItemHistory(data, itemID) end
end

StaticPopupDialogs["CALCORE_FARM_DELETE_HISTORY"] = {
    text = L["Delete all farming history for %s?"],
    button1 = DELETE,
    button2 = CANCEL,
    OnAccept = function(_, itemData)
        if not itemData or not itemData.itemID then return end
        SetIgnored(itemData.itemID, itemData.itemName, true)
        if FM:IsEnabled() then FM:RefreshWindow() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3
}

CC.options.args.farming = {
    type = "group",
    name = L["Farming Module"],
    args = {
        enable = {
            order = 0,
            type = "toggle",
            name = L["Enable Farming Module"],
            get = function() return CC.db.profile.farming.enable end,
            set = function(_, value)
                CC.db.profile.farming.enable = value
                if value then
                    CC:EnableModule(MODNAME)
                else
                    CC:DisableModule(MODNAME)
                end
            end
        },
        open = {
            order = 1,
            type = "execute",
            name = L["Open Farming Window"],
            func = function()
                if not FM:IsEnabled() then
                    CC:Print(L["Enable the Farming module to open its window."])
                    return
                end
                FM:OpenWindow()
            end
        }
    }
}

local function Initialize()
    if CC.Frames.farmingFrame then return end
    local frame = CC:BaseFrame(L["CalCore Farming History"], { width = 330, height = 400 })

    frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")

    frame.status:SetPoint("TOPLEFT", frame, "TOPLEFT", 18, -38)
    frame.status:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -18, -38)
    frame.status:SetJustifyH("LEFT")
    frame.status:SetWordWrap(true)
    frame.CustomFrames[#frame.CustomFrames + 1] = frame.status

    frame.sessionButton = CreateFrame("Button", nil, frame,
        "UIPanelButtonTemplate")
    frame.sessionButton:SetSize(100, 24)
    frame.sessionButton:SetPoint("TOPLEFT", frame.status, "BOTTOMLEFT", 0, -8)
    frame.sessionButton:SetScript("OnClick", function()
        if GetSession(GetData()) then
            FM:StopSession()
        else
            FM:StartSession()
        end
    end)
    frame.CustomFrames[#frame.CustomFrames + 1] = frame.sessionButton

    frame.activeTab = 1
    frame.tabs = {}
    local tabLabels = { L["Tracked"], L["Ignored"], L["Session History"] }
    local tabOffsets = { 12, 84, 154 } -- { 12, 92, 172 }
    local tabWidths = { 80, 80, 140 }
    for index, label in ipairs(tabLabels) do
        local tab = CreateFrame("Button", "CalCoreFarmingFrameTab" .. index,
            frame, "PanelTabButtonTemplate")
        tab:SetID(index)
        tab:SetText(label)
        tab:SetSize(tabWidths[index], 24)
        tab:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", tabOffsets[index], -1)
        tab:Show()
        tab:SetScript("OnClick", function(button)
            frame.activeTab = button:GetID()
            PanelTemplates_SetTab(frame, frame.activeTab)
            FM:RefreshWindow()
        end)
        frame.tabs[index] = tab
        frame.CustomFrames[#frame.CustomFrames + 1] = tab
    end
    frame.numTabs = #frame.tabs
    PanelTemplates_SetTab(frame, frame.activeTab)

    frame.scroll = CreateFrame("ScrollFrame", nil, frame,
        "UIPanelScrollFrameTemplate")
    frame.scroll:SetPoint("TOPLEFT", frame.sessionButton, "BOTTOMLEFT", -2, -10)
    frame.scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 8)
    frame.content = CreateFrame("Frame", nil, frame.scroll)
    frame.content:SetSize(1, 1)
    frame.emptyMessage = frame.content:CreateFontString(nil, "OVERLAY",
        "GameFontHighlight")
    frame.emptyMessage:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 8, -8)
    frame.scroll:SetScrollChild(frame.content)
    frame.rows = {}
    frame.contextMenu = CreateFrame("Frame", nil, UIParent,
        "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(frame.contextMenu, function(_, level)
        if level ~= 1 then return end
        local itemID = frame.contextItemID
        local itemName = frame.contextItemName
        local ignored = frame.contextItemIgnored
        if not itemID then return end

        local info = UIDropDownMenu_CreateInfo()
        info.notCheckable = true
        if ignored then
            info.text = L["Track"]
            info.func = function()
                GetData().ignoredItems[itemID] = nil
                FM:RefreshWindow()
            end
            UIDropDownMenu_AddButton(info, level)
            info = UIDropDownMenu_CreateInfo()
            info.notCheckable = true
        else
            info.text = L["Ignore"]
            info.func = function()
                SetIgnored(itemID, itemName, false)
                FM:RefreshWindow()
            end
            UIDropDownMenu_AddButton(info, level)
            info = UIDropDownMenu_CreateInfo()
            info.notCheckable = true
        end

        info.text = L["Delete History"]
        info.func = function()
            StaticPopup_Show("CALCORE_FARM_DELETE_HISTORY", itemName, nil,
                { itemID = itemID, itemName = itemName })
        end
        UIDropDownMenu_AddButton(info, level)
    end, "MENU")

    frame.scroll:SetScript("OnSizeChanged", function(scroll, width)
        frame.content:SetWidth(math.max(1, width - 24))
        for _, row in ipairs(frame.rows) do
            row:SetWidth(frame.content:GetWidth())
        end
    end)

    local function SetChromeAlpha(alpha)
        if not CC:IsMaximized(frame) then return end

        for i = 1, select("#", frame:GetRegions()) do
            local region = select(i, frame:GetRegions())
            if region:GetObjectType() == "Texture" then -- and region ~= frame.InsetBg then
                region:SetAlpha(alpha)
            end
        end
        if frame.scroll.ScrollBar then frame.scroll.ScrollBar:SetAlpha(alpha) end
        if frame.TitleText then frame.TitleText:SetAlpha(alpha) end
        if frame.status and alpha == 1 then
            frame.status:Show()
            frame.emptyMessage:Show()
        else
            frame.status:Hide()
            frame.emptyMessage:Hide()
        end
        if frame.sessionButton then frame.sessionButton:SetAlpha(alpha) end
        if frame.CloseButton then frame.CloseButton:SetAlpha(alpha) end

        for _, tab in ipairs(frame.tabs) do tab:SetAlpha(alpha) end
    end

    local function IsChromeHovered()
        if frame:IsMouseOver() then return true end
        for _, tab in ipairs(frame.tabs) do
            if tab:IsMouseOver() then return true end
        end
        return false
    end

    local function OnChromeLeave()
        C_Timer.After(0, function()
            if not IsChromeHovered() then SetChromeAlpha(0) end
        end)
    end

    frame:SetScript("OnEnter", function() SetChromeAlpha(1) end)
    frame:SetScript("OnLeave", OnChromeLeave)
    for _, tab in ipairs(frame.tabs) do
        tab:SetScript("OnEnter", function() SetChromeAlpha(1) end)
        tab:SetScript("OnLeave", OnChromeLeave)
    end

    frame.CustomFrames[#frame.CustomFrames + 1] = frame.scroll

    if CC:IsMaximized(frame) then
        frame.btn:Maximize()
    else
        frame.btn:Minimize()
    end
    CC.Frames.farmingFrame = frame
    FM:RefreshWindow()
end

function FM:RefreshWindow()
    local frame = CC.Frames.farmingFrame
    if not frame then return end

    local data = GetData()
    local session = GetSession(data)
    if session then
        local elapsed = session.duration or 0
        frame.status:SetText(L["Session active: %s"]:format(SecondsToTime(
            elapsed)))
        frame.sessionButton:SetText(L["Stop Session"])
    else
        frame.status:SetText(L["No active farming session."])
        frame.sessionButton:SetText(L["Start Session"])
    end

    local showingSessions = frame.activeTab == 3
    local showingIgnored = frame.activeTab == 2
    local entries = showingSessions and GetSortedSessions(data) or
        GetSortedItems(data, showingIgnored)
    local rowHeight = 32
    frame.content:SetHeight(math.max(1, #entries * rowHeight))
    for index, entry in ipairs(entries) do
        local rowEntry = entry
        local row = frame.rows[index]
        if not row then
            row = CreateFrame("Frame", nil, frame.content)
            row:SetHeight(rowHeight)
            row:SetWidth(frame.content:GetWidth())
            row:EnableMouse(true)
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetSize(24, 24)
            row.icon:SetPoint("LEFT", row, "LEFT", 4, 0)
            row.text = row:CreateFontString(nil, "OVERLAY",
                "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
            row.text:SetPoint("RIGHT", row, "RIGHT", -8, 0)
            row.text:SetJustifyH("LEFT")
            frame.rows[index] = row
        end

        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0,
            -((index - 1) * rowHeight))
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.text:SetPoint("RIGHT", row, "RIGHT", -8, 0)

        if showingSessions then
            local history = rowEntry.session
            local sessionID = rowEntry.sessionID
            row:SetScript("OnMouseUp", nil)
            local interrupted = history.interrupted and L[" (interrupted)"] or
                ""
            row.text:SetText(L["%s | %s | %s | %d item types%s"]:format(date(
                    "%Y-%m-%d %H:%M",
                    history.startTime or
                    time()),
                SecondsToTime(
                    history.duration or
                    0),
                GetSessionZoneNames(
                    history),
                CC:tcount(
                    history.items or
                    {}),
                interrupted))
            row.icon:SetTexture(CC.icons.DEFAULT)
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(L["Session %d"]:format(sessionID))
                GameTooltip:AddLine(L["Started: %s"]:format(date(
                        "%Y-%m-%d %H:%M",
                        history.startTime or
                        time())), 1,
                    1, 1)
                GameTooltip:AddLine(L["Duration: %s"]:format(SecondsToTime(
                        history.duration or
                        0)), 1, 1,
                    1)
                if history.interrupted then
                    GameTooltip:AddLine(L["Interrupted session"], 1, 0.6, 0.2)
                end
                local locations = {}
                for _, location in pairs(history.locations or {}) do
                    locations[#locations + 1] = location
                end
                table.sort(locations, function(a, b)
                    if a.zoneName == b.zoneName then
                        return a.subzoneName < b.subzoneName
                    end
                    return a.zoneName < b.zoneName
                end)
                if #locations > 0 then
                    GameTooltip:AddLine(L["Locations:"], 0.2, 1, 0.2)
                    for _, location in ipairs(locations) do
                        local subzoneName =
                            location.subzoneName ~= "" and location.subzoneName or
                            L["Unknown subzone"]
                        GameTooltip:AddLine(
                            L["%s / %s - %s"]:format(location.zoneName,
                                subzoneName, SecondsToTime(
                                    location.observedSeconds or
                                    0)), 1, 1, 1)
                    end
                end
                GameTooltip:AddLine(L["Items:"], 0.2, 1, 0.2)
                local items = {}
                for itemID, quantity in pairs(history.items or {}) do
                    local known = data.items[itemID]
                    local ignored = data.ignoredItems[itemID]
                    items[#items + 1] = {
                        name = (known and known.name) or
                            (ignored and ignored.name) or
                            L["Item %d"]:format(itemID),
                        quantity = quantity
                    }
                end
                table.sort(items, function(a, b)
                    return a.name < b.name
                end)
                for index = 1, math.min(12, #items) do
                    GameTooltip:AddLine(L["  %s: %d"]:format(items[index].name,
                            items[index]
                            .quantity), 1,
                        1, 1)
                end
                if #items > 12 then
                    GameTooltip:AddLine(L["  and %d more"]:format(#items - 12),
                        0.8, 0.8, 0.8)
                end
                GameTooltip:Show()
            end)
        else
            local item = rowEntry.item
            local itemID = rowEntry.itemID
            local ignored = rowEntry.ignored
            local name = item.name or L["Item %d"]:format(itemID)
            local currentCount = session and session.items[itemID] or 0
            local itemCount = item.totalLooted or 0
            local label = L["%s - %d total"]:format(name, itemCount)
            if session and currentCount > 0 then
                label = label .. L[" (session: %d)"]:format(currentCount)
            end
            if ignored then label = label .. L[" - ignored"] end
            row.text:SetText(label)
            row.icon:SetTexture(C_Item.GetItemIconByID(itemID) or
                CC.icons.DEFAULT)
            row:SetScript("OnMouseUp", function(_, button)
                if button ~= "RightButton" then return end
                frame.contextItemID = itemID
                frame.contextItemName = name
                frame.contextItemIgnored = ignored
                ToggleDropDownMenu(1, nil, frame.contextMenu, "cursor", 0, 0)
            end)
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(name)
                GameTooltip:AddLine(L["%d total observed"]:format(itemCount), 1,
                    1, 1)
                GameTooltip:AddLine(L["Right-click for item actions."], 0.8,
                    0.8, 0.8)
                if item.unlocatedTotal and item.unlocatedTotal > 0 then
                    GameTooltip:AddLine(
                        L["%d observed without location"]:format(
                            item.unlocatedTotal), 0.8, 0.8, 0.8)
                end
                if ignored then
                    GameTooltip:AddLine(L["Tracking is ignored for this item."],
                        1, 0.6, 0.2)
                end

                local zones = {}
                for mapID, itemZone in pairs(item.zones or {}) do
                    zones[#zones + 1] = { mapID = mapID, data = itemZone }
                end
                table.sort(zones, function(a, b)
                    return a.data.count > b.data.count
                end)

                if #zones == 0 then
                    GameTooltip:AddLine(L["No location data recorded."], 0.8,
                        0.8, 0.8, true)
                else
                    GameTooltip:AddLine(L["Observed locations:"], 0.2, 1, 0.2)
                    for _, entryData in ipairs(zones) do
                        local zone = data.zones[entryData.mapID]
                        local stats = entryData.data
                        GameTooltip:AddLine(
                            L["%s - %d items"]:format(stats.zoneName,
                                stats.count), 1, 1, 1)
                        if zone and zone.observedSeconds > 0 then
                            GameTooltip:AddLine(
                                L["%.1f/hour over %s in %d sessions"]:format(
                                    stats.count * 3600 / zone.observedSeconds,
                                    SecondsToTime(zone.observedSeconds),
                                    zone.sessionCount or 0), 0.8, 0.8, 0.8, true)
                        end

                        local subzones = {}
                        for subzoneName, count in pairs(stats.subzones or {}) do
                            subzones[#subzones + 1] = {
                                name = subzoneName ~= "" and subzoneName or
                                    L["Unknown subzone"],
                                count = count
                            }
                        end
                        table.sort(subzones,
                            function(a, b)
                                return a.count > b.count
                            end)
                        for subzoneIndex = 1, math.min(3, #subzones) do
                            GameTooltip:AddLine(
                                L["  %s: %d"]:format(
                                    subzones[subzoneIndex].name,
                                    subzones[subzoneIndex].count), 0.8, 0.8, 0.8)
                        end

                        local hotspots = {}
                        for _, hotspot in pairs(stats.hotspots or {}) do
                            hotspots[#hotspots + 1] = hotspot
                        end
                        table.sort(hotspots,
                            function(a, b)
                                return a.count > b.count
                            end)
                        if #hotspots > 0 then
                            GameTooltip:AddLine(L["Approximate hotspots:"], 0.2,
                                1, 0.2)
                        end
                        for hotspotIndex = 1, math.min(3, #hotspots) do
                            local hotspot = hotspots[hotspotIndex]
                            GameTooltip:AddLine(
                                L["  %.1f%%, %.1f%% (%d)"]:format(hotspot.x *
                                    100,
                                    hotspot.y *
                                    100,
                                    hotspot.count),
                                0.8, 0.8, 0.8)
                        end
                    end
                end
                GameTooltip:Show()
            end)
        end
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row:Show()
    end
    for index = #entries + 1, #frame.rows do frame.rows[index]:Hide() end
    frame.emptyMessage:SetText("")
    if #entries == 0 then
        local emptyMessage = showingSessions and
            L["No farming sessions recorded yet."] or
            showingIgnored and L["No ignored items."] or
            L["No tracked items yet. Start a session to collect loot."]
        frame.emptyMessage:SetText(emptyMessage)
        frame.content:SetHeight(40)
    else
        frame.emptyMessage:SetText("")
    end
end

function FM:OpenWindow()
    Initialize()
    self:RefreshWindow()
    CC.Frames.farmingFrame:Show()
end

function FM:StartSession()
    local data = GetData()
    if GetSession(data) then
        CC:Print(L["A farming session is already active."])
        return
    end

    local now = time()
    local sessionID = data.nextSessionID
    data.nextSessionID = sessionID + 1
    data.sessions[sessionID] = {
        id = sessionID,
        startTime = now,
        duration = 0,
        items = {},
        locations = {},
        lastTickAt = now,
        currentLocation = GetLocation(),
        interrupted = false,
        aggregated = false
    }
    data.activeSessionID = sessionID
    self.locationTimer = self:ScheduleRepeatingTimer("TickActiveSession",
        LOCATION_TIMER_INTERVAL)
    self:RefreshWindow()
    CC:Print(L["Farming session started."])
end

function FM:StopSession()
    if not GetSession(GetData()) then return end
    FinalizeSession(self, false)
    CC:Print(L["Farming session saved."])
end

function FM:TickActiveSession() TickSession(self) end

function FM:OnLootMessage(_, message)
    local itemID, itemName, quantity = ParseLootMessage(message)
    if not itemID then return end
    RecordLoot(itemID, itemName, quantity)
    if CC.Frames.farmingFrame and CC.Frames.farmingFrame:IsShown() then
        self:RefreshWindow()
    end
end

function FM:OnLocationChanged() TickSession(self) end

function FM:OnPlayerLogout()
    if GetSession(GetData()) then FinalizeSession(self, true) end
end

function FM:OnEnable()
    Initialize()
    local data = GetData()
    if GetSession(data) then
        local session = GetSession(data)
        FinalizeSession(self, true, session.lastTickAt or time())
    end

    self:RegisterEvent("CHAT_MSG_LOOT", "OnLootMessage")
    self:RegisterEvent("ZONE_CHANGED", "OnLocationChanged")
    self:RegisterEvent("ZONE_CHANGED_INDOORS", "OnLocationChanged")
    self:RegisterEvent("ZONE_CHANGED_NEW_AREA", "OnLocationChanged")
    self:RegisterEvent("PLAYER_LOGOUT", "OnPlayerLogout")
    self:RefreshWindow()
end

function FM:OnDisable()
    if GetSession(GetData()) then FinalizeSession(self, true) end
    self:UnregisterAllEvents()
    if CC.Frames.farmingFrame then CC.Frames.farmingFrame:Hide() end
end

function FM:GetBestLocation(itemID)
    local data = GetData()
    local item = data.items[itemID]
    if not item then return nil end

    local best
    for mapID, itemZone in pairs(item.zones or {}) do
        local zone = data.zones[mapID]
        local seconds = zone and zone.observedSeconds or 0
        if seconds > 0 and itemZone.count > 0 then
            local candidate = {
                mapID = mapID,
                zoneName = itemZone.zoneName,
                count = itemZone.count,
                observedSeconds = seconds,
                sessionCount = itemZone.sessionCount or 0,
                perHour = itemZone.count * 3600 / seconds
            }
            candidate.provisional = candidate.sessionCount <
                MIN_RECOMMENDATION_SESSIONS or seconds <
                MIN_RECOMMENDATION_SECONDS
            if not best or candidate.perHour > best.perHour then
                best = candidate
            end
        end
    end
    return best
end
