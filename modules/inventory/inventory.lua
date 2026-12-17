local CC, L, V, P, G = unpack(select(2, ...))
local MODNAME = "inventory"
local INV = CC:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

local ACTIONS = {
    { key = "AUCTION", label = L["Auction"],        icon = 133784, color = "ffffd100" },  -- Gold Coin
    { key = "VENDOR",  label = L["Vendor"],         icon = 133789, color = "ffeda55f" },  -- Copper Coin
    { key = "BANK",    label = L["Bank / Warband"], icon = 132594, color = "ff69ccf0" },  -- Chest
    { key = "MAIL",    label = L["Mail"],           icon = 133468, color = "ff00ff96" },  -- Letter/Envelope
}

CC.options.args.inventory = {
    type = "group",
    name = L["Inventory Module"],
    args = {
        enable = {
            order = 0,
            type = "toggle",
            name = L["Enable Inventory Module"],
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

-- Helper to apply or remove an allocation
local function SetItemAllocation(itemID, itemLink, actionKey, count)
    count = floor(tonumber(count) or 0)
    CC.db.profile.inventory[itemID] = CC.db.profile.inventory[itemID] or {}

    if count <= 0 then
        CC.db.profile.inventory[itemID][actionKey] = nil
    else
        CC.db.profile.inventory[itemID][actionKey] = count
    end

    -- Clean up empty item tables
    if not next(CC.db.profile.inventory[itemID]) then
        CC.db.profile.inventory[itemID] = nil
    end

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
        local existing = CC.db.profile.inventory[data.itemID] and CC.db.profile.inventory[data.itemID][data.actionKey]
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
    local entry = CC.db.profile.inventory[itemID]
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
            local currentQty = CC.db.profile.inventory[itemID] and CC.db.profile.inventory[itemID][action.key]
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
        if CC.db.profile.inventory[itemID] and next(CC.db.profile.inventory[itemID]) then
            rootDescription:CreateDivider()
            rootDescription:CreateButton(L["|cffff4444Clear All Allocations|r"], function()
                CC.db.profile.inventory[itemID] = nil
                print(L["|cff00ff00[CalCore]|r Cleared:"], itemLink)
            end)
        end
    end)
end

hooksecurefunc(C_MerchantFrame, "SellAllJunkItems", function()
    local vendorList = CC.db.profile.inventory

    if #vendorList > 0 then
        for k, v in pairs(vendorList) do
            if k["VENDOR"] then
            end
        end
    end
end)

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
    local entry = CC.db.profile.inventory and CC.db.profile.inventory[data.id]
    if not entry or not next(entry) then return end

    tooltip:AddLine(" ")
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

-- 1. Define the button mixin
CalCoreVendorButtonMixin = {}

function CalCoreVendorButtonMixin:SellItemByID(targetItemID, totalToSell)
    if not MerchantFrame or not MerchantFrame:IsShown() then
        return 0
    end

    if GetCursorInfo() then
        ClearCursor()
    end

    local remaining = totalToSell or math.huge
    local soldCount = 0

    -- Includes Backpack (0), regular bags (1-4), and Reagent Bag (5 on Retail)
    local maxBag = (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag)
        or (Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumBagSlots)
        or NUM_BAG_SLOTS
        or 4

    for bagID = 0, maxBag do
        local numSlots = C_Container.GetContainerNumSlots(bagID)
        for slot = 1, numSlots do
            if remaining <= 0 then
                return soldCount
            end

            local itemID = C_Container.GetContainerItemID(bagID, slot)
            if itemID == targetItemID then
                local info = C_Container.GetContainerItemInfo(bagID, slot)
                if info and not info.isLocked and info.stackCount > 0 then
                    local sellNow = math.min(info.stackCount, remaining)

                    if sellNow == info.stackCount then
                        C_Container.UseContainerItem(bagID, slot)
                    else
                        C_Container.SplitContainerItem(bagID, slot, sellNow)
                        PickupMerchantItem(0)

                        if GetCursorInfo() then
                            ClearCursor()
                            return soldCount
                        end
                    end

                    remaining = remaining - sellNow
                    soldCount = soldCount + sellNow
                end
            end
        end
    end

    return soldCount
end

function CalCoreVendorButtonMixin:OnLoad()
    self:SetSize(28, 28)
    self:SetPoint("TOPRIGHT", MerchantFrame, "TOPRIGHT", -12, -28)
    self.Icon = self:CreateTexture(nil, "ARTWORK")
    self.Icon:SetAllPoints()
    self.Icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")

    self:SetScript("OnClick", self.OnClick)
    self:SetScript("OnEnter", self.OnEnter)
    self:SetScript("OnShow", self.OnShow)
    self:SetScript("OnHide", self.OnHide)
    self:SetScript("OnEvent", self.OnEvent)
    self:SetScript("OnLeave", GameTooltip_Hide)
end

function CalCoreVendorButtonMixin:OnShow()
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("MERCHANT_UPDATE")
    self:UpdateState(CC.db.profile.inventory)
end

function CalCoreVendorButtonMixin:OnHide()
    self:UnregisterEvent("BAG_UPDATE_DELAYED")
    self:UnregisterEvent("MERCHANT_UPDATE")
end

function CalCoreVendorButtonMixin:OnEvent()
    self:UpdateState(CC.db.profile.inventory)
end

function CalCoreVendorButtonMixin:OnClick(mouseButton, down)
    local vendorList = CC.db.profile.inventory
    if not vendorList or not next(vendorList) then
        return
    end

    for itemID, actions in pairs(vendorList) do
        local qtyToSell = actions["VENDOR"]
        local numericID = tonumber(itemID)

        if numericID and qtyToSell and qtyToSell > 0 then
            local count = self:SellItemByID(numericID, qtyToSell)
            print(format("ItemID: %d Count: %d", numericID, count))

            if count > 0 then
                actions["VENDOR"] = nil
                if not next(actions) then
                    vendorList[itemID] = nil
                end
            end
        end
    end

    self:UpdateState(vendorList)
    print("Mixin button clicked with:", mouseButton)
end

function CalCoreVendorButtonMixin:OnEnter()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Vendor List", 1, 1, 1)
    GameTooltip:AddLine("Sell all the items in your Vendor list.", nil, nil, nil, true)
    GameTooltip:Show()
end

function CalCoreVendorButtonMixin:UpdateState(vendorList)
    local isEnabled = false

    if vendorList then
        for itemID, actions in pairs(vendorList) do
            if actions["VENDOR"] and actions["VENDOR"] > 0 then
                isEnabled = true
                break
            end
        end
    end

    self:SetEnabled(isEnabled)

    self.Icon:SetDesaturated(not isEnabled)
    self.Icon:SetAlpha(isEnabled and 1.0 or 0.5)
end

-- 2. Instantiate and apply the mixin once MerchantFrame is ready
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self)
    if MerchantFrame then
        local btn = CreateFrame("Button", "CalCoreVendorButtonMixin", MerchantFrame, "UIPanelButtonTemplate")
        Mixin(btn, CalCoreVendorButtonMixin)
        btn:OnLoad()
    end
    self:UnregisterEvent("PLAYER_LOGIN")
end)


local function Initialize()
    if not CC.db.profile.inventory then
        CC.db.profile.inventory = {}
    end
end

function INV:OnEnable()
    Initialize()
end

function INV:OnDisable()
    craftEvents:UnregisterAllEvents()
end

function INV:RefreshProfile()

end
