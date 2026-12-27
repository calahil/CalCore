local CC, L, V, P, G = unpack(select(2, ...))
local PROPER = L["Inventory"]
local MODNAME = string.lower(PROPER)

local INV = CC:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

INV.RegisteredModules = {}

CC:RegisterModule(MODNAME)

local ACTIONS = {
    { key = "AUCTION", label = L["Auction"],        icon = 133784, color = "ffffd100" }, -- Gold Coin
    { key = "VENDOR",  label = L["Vendor"],         icon = 133789, color = "ffeda55f" }, -- Copper Coin
    { key = "BANK",    label = L["Bank / Warband"], icon = 132594, color = "ff69ccf0" }, -- Chest
    { key = "MAIL",    label = L["Mail"],           icon = 133468, color = "ff00ff96" }, -- Letter/Envelope
}

INV_EVENT = "CALCORE_ALLOCATION_UPDATE"
INV_STATES = {
    ["ADDED"] = "ADDED",
    ["REMOVED"] = "REMOVED"
}

CC:ConfigBuilder(PROPER)
CC.options.args.inventory = {
    type = "group",
    name = format(L["%s Module"], PROPER),
    args = {
        enable = {
            order = 0,
            type = "toggle",
            name = format(L["Enable %s Module"], PROPER),
            get = function(info)
                return CC.db.profile.inventory[info[#info]]
            end,
            set = function(info, value)
                CC.db.profile.inventory[info[#info]] = value
                if value then
                    CC:EnableModule(MODNAME)
                else
                    CC:DisableModule(MODNAME)
                end
            end
        }
    }
}

function INV:RegisterModule(module)
    INV.RegisteredModules[#INV.RegisteredModules + 1] = module
end

-- Helper to apply or remove an allocation
local function SetItemAllocation(itemID, itemLink, actionKey, count)
    count = floor(tonumber(count) or 0)
    CC.db.profile.inventory.items[itemID] = CC.db.profile.inventory.items[itemID] or {}
    local state
    if count <= 0 then
        CC.db.profile.inventory.items[itemID][actionKey] = nil
        state = INV_STATES["REMOVED"]
    else
        CC.db.profile.inventory.items[itemID][actionKey] = count
        state = INV_STATES["ADDED"]
    end

    -- Clean up empty item tables
    if not next(CC.db.profile.inventory.items[itemID]) then
        CC.db.profile.inventory.items[itemID] = nil
    end
    CC.callbacks[INV_EVENT]:TriggerEvent(INV_EVENT, state)
    print(format(L["|cff00ff00[CalCore]|r %s -> %s: %d"], itemLink, actionKey, count))
end

-- 2. Quantity Popup Dialog
StaticPopupDialogs["CALCORE_INVENTORY_COUNT_POPUP"] = {
    text = L["How many %s to %s"],
    button1 = ACCEPT,
    button2 = CANCEL,
    hasEditBox = true,
    maxLetters = 5,
    OnShow = function(self, data)
        -- Pre-fill with existing allocation if set, otherwise remaining unallocated bag count
        local existing = CC.db.profile.inventory.items[data.itemID] and
            CC.db.profile.inventory.items[data.itemID][data.actionKey]
        local defaultVal = existing or data.defaultCount or data.totalInBags
        self.EditBox:SetNumber(defaultVal)
        self.EditBox:HighlightText()
        self.EditBox:SetFocus()
    end,
    OnAccept = function(self, data)
        local qty = self.EditBox:GetNumber()
        SetItemAllocation(data.itemID, data.itemLink, data.actionKey, qty)
    end,
    EditBoxOnEnterPressed = function(self)
        local parent = self:GetParent()
        StaticPopup_OnClick(parent, 1)
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Helper to calculate how many items in bags aren't already assigned to OTHER actions
local function GetRemainingUnallocated(itemID, excludeActionKey, totalInBags)
    local allocatedOther = 0
    local entry = CC.db.profile.inventory.items[itemID]
    if entry then
        for k, v in pairs(entry) do
            if k ~= excludeActionKey then
                allocatedOther = allocatedOther + v
            end
        end
    end
    return max(0, totalInBags - allocatedOther)
end

-- 3. Context Menu Builder (Retail MenuUtil)
local function OpenRouterContextMenu(itemID, itemLink)
    -- C_Item.GetItemCount(itemID, includeBank, includeUses, includeReagentBank, includeAccountBank)
    local totalInBags = C_Item.GetItemCount(itemID, false, false, false, false)
    if totalInBags <= 0 then totalInBags = 1 end

    MenuUtil.CreateContextMenu(UIParent, function(owner, rootDescription)
        rootDescription:CreateTitle(itemLink)

        for _, action in ipairs(ACTIONS) do
            local currentQty = CC.db.profile.inventory.items[itemID] and
                CC.db.profile.inventory.items[itemID][action.key]
            local labelText = format(L["|T%d:14:14:0:0|t |c%s%s|r"], action.icon, action.color, action.label)
            if currentQty then
                labelText = labelText .. format(L[" |cffffffff(%d)|r"], currentQty)
            end

            rootDescription:CreateButton(labelText, function()
                if totalInBags == 1 and not currentQty then
                    -- Fast path: single item, no popup needed
                    SetItemAllocation(itemID, itemLink, action.key, 1)
                else
                    local remaining = GetRemainingUnallocated(itemID, action.key, totalInBags)
                    local actionWIthCount = format(L["%s?\n|cffaaaaaa(In bags: %d)|r"], action.label, totalInBags)
                    local dialog = StaticPopup_Show(
                        "CALCORE_INVENTORY_COUNT_POPUP",
                        itemLink,
                        actionWIthCount,
                        {
                            itemID = itemID,
                            itemLink = itemLink,
                            actionKey = action.key,
                            totalInBags = totalInBags,
                            defaultCount = remaining > 0 and remaining or totalInBags,
                        }
                    )
                end
            end)
        end

        -- Show "Clear All Tags" only if this item has at least one allocation
        if CC.db.profile.inventory.items[itemID] and next(CC.db.profile.inventory.items[itemID]) then
            rootDescription:CreateDivider()
            rootDescription:CreateButton(L["|cffff4444Clear All Allocations|r"], function()
                CC.db.profile.inventory.items[itemID] = nil

                CC.callbacks[INV_EVENT]:TriggerEvent(INV_EVENT, INV_STATES["REMOVED"])
                print(L["|cff00ff00[CalCore]|r Cleared:"], itemLink)
            end)
        end
    end)
end


-- 4. Bag-Addon-Friendly Alt + Left Click Hook
hooksecurefunc("HandleModifiedItemClick", function(link, itemLocation)
    if not (IsAltKeyDown() and GetMouseButtonClicked() == "LeftButton") then
        return
    end

    -- Verify click came from bags (via ItemLocationMixin or mouse focus fallback)
    local isBagItem = false
    if itemLocation and itemLocation.IsBagAndSlot and itemLocation:IsBagAndSlot() then
        isBagItem = true
    else
        local focus = GetMouseFoci and GetMouseFoci()[1] or GetMouseFocus()
        local name = focus and focus:GetName() or ""
        if name:lower():find("bag") or name:lower():find("container") then
            isBagItem = true
        end
    end

    if not isBagItem then return end

    local targetLink = link
    if not targetLink and itemLocation then
        targetLink = C_Item.GetItemLink(itemLocation)
    end
    if not targetLink then return end

    local itemID = C_Item.GetItemInfoInstant(targetLink)
    if itemID then
        OpenRouterContextMenu(itemID, targetLink)
    end
end)

-- 5. Tooltip Integration (Shows current split allocations on hover)
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
    if not data or not data.id then return end
    local entry = CC.db.profile.inventory.items and CC.db.profile.inventory.items[data.id]
    if not entry or not next(entry) then return end

    tooltip:AddLine(" ")
    tooltip:AddLine(L["|cffff0000[CalCore]|r"])
    tooltip:AddLine(L["Inventory Allocations:"], 0.4, 0.8, 1)
    for _, action in ipairs(ACTIONS) do
        local qty = entry[action.key]
        if qty and qty > 0 then
            tooltip:AddDoubleLine(
                format(L["  |T%d:12:12:0:0|t |c%s%s|r"], action.icon, action.color, action.label),
                tostring(qty),
                1, 1, 1, 1, 1, 1
            )
        end
    end
end)

local function Initialize()
    if not CC.db.profile.inventory.items then
        CC.db.profile.inventory.items = {}
    end

    for _, name in ipairs(INV.RegisteredModules) do
        local module = INV:GetModule(name, true)
        if module then
            module:SetEnabledState(CC.db.profile[name].enable)
        end
    end
    INV:GetAllocationsForType("VENDOR")
end

function INV:OnEnable()
    Initialize()
end

function INV:OnDisable()
    local operation = self.activeOperation
    if operation then
        self:EndOperation(operation)
    end
end

function INV:RefreshProfile() end

function INV:FindEmptyBagSlot()
    for bagID = 0, INV:GetMaxBagID() do
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            if not C_Container.GetContainerItemID(bagID, slot) then
                return bagID, slot
            end
        end
    end
end

function INV:GetMaxBagID()
    return (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag)
        or (Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumBagSlots)
        or NUM_BAG_SLOTS
        or 4
end

function INV:GetItemCountInBags(targetItemID)
    targetItemID = tonumber(targetItemID)
    if not targetItemID then
        return 0
    end

    local count = 0
    for bagID = 0, INV:GetMaxBagID() do
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            local info = C_Container.GetContainerItemInfo(bagID, slot)
            if info and info.itemID == targetItemID then
                count = count + info.stackCount
            end
        end
    end
    return count
end

function INV:FindItemStack(targetItemID)
    targetItemID = tonumber(targetItemID)
    if not targetItemID then
        return 0
    end

    for bagID = 0, INV:GetMaxBagID() do
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            local info = C_Container.GetContainerItemInfo(bagID, slot)
            if info
                and info.itemID == targetItemID
                and not info.isLocked
                and info.stackCount > 0
            then
                return bagID, slot, info
            end
        end
    end
end

function INV:GetAllocationsForType(allotType)
    local allocationsForType = {}

    for k, allocations in pairs(CC.db.profile.inventory.items or {}) do
        if type(allocations) == "table" then
            for key, value in pairs(allocations) do
                if key == allotType then
                    allocationsForType[k] = allocations
                end
            end
        end
    end

    return allocationsForType
end

function INV:GetAllocationCounts()
    local counts = {}

    for _, action in ipairs(ACTIONS) do
        counts[action.key] = 0
    end

    for _, allocations in pairs(CC.db.profile.inventory.items or {}) do
        if type(allocations) == "table" then
            for actionKey in pairs(counts) do
                if (tonumber(allocations[actionKey]) or 0) > 0 then
                    counts[actionKey] = counts[actionKey] + 1
                end
            end
        end
    end

    return counts
end

function INV:GetAllocation(itemID, action)
    local items = CC.db.profile.inventory.items
    local entry = items[itemID] or items[tostring(itemID)]
    return entry and (tonumber(entry[action]) or 0) or 0
end

function INV:SetAllocation(itemID, itemLink, actionKey, count)
    SetItemAllocation(itemID, itemLink, actionKey, count)
end

function INV:ConsumeAllocation(itemID, action, amount)
    amount = tonumber(amount)
    if not amount or amount <= 0 then
        return false
    end

    local items = CC.db.profile.inventory.items
    local key = items[itemID] and itemID or tostring(itemID)
    local entry = items[key]
    if not entry then
        return false
    end

    local remaining = math.max(0, (tonumber(entry[action]) or 0) - amount)
    entry[action] = remaining > 0 and remaining or nil

    if not next(entry) then
        items[key] = nil
    end

    CC.callbacks[INV_EVENT]:TriggerEvent(INV_EVENT, INV_STATES["REMOVED"])
    return true
end

-- Transaction Coordinator
function INV:BeginOperation(owner, onTimeout)
    if self.activeOperation then
        return nil, "busy"
    end

    local operation = { owner = owner }
    self.activeOperation = operation

    return operation
end

function INV:IsCurrentOperation(operation)
    return operation ~= nil and self.activeOperation == operation
end

function INV:ArmOperationTimeout(operation, seconds, callback)
    if not self:IsCurrentOperation(operation) then
        return false
    end

    if operation.timeout then
        operation.timeout:Cancel()
        operation.timeout = nil
    end

    operation.timeout = C_Timer.NewTimer(seconds, function()
        operation.timeout = nil
        if self:IsCurrentOperation(operation) then
            callback(operation)
        end
    end)

    return true
end

function INV:ClearOperationTimeout(operation, seconds, callback)
    if not self:IsCurrentOperation(operation) then
        return false
    end

    if operation.timeout then
        operation.timeout:Cancel()
        operation.timeout = nil
    end

    return true
end

function INV:EndOperation(operation)
    if not self:IsCurrentOperation(operation) then
        return false
    end

    self:ClearOperationTimeout(operation)
    self.activeOperation = nil
    return true
end
