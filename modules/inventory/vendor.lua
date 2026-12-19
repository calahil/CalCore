local CC, L, V, P, G = unpack(select(2, ...))
local MODNAME = "vendor"
local INV = CC:GetModule("inventory")

local VEN = INV:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

INV:RegisterModule(MODNAME)

-- 1. Define the button mixin
CalCoreVendorButtonMixin = {}

CC.options.args.inventory.args.vendor = {
    type = "group",
    name = L["Vendor Module"],
    args = {
        enable = {
            order = 0,
            type = "toggle",
            name = L["Enable Vendor Module"],
            get = function(info)
                return CC.db.profile.venedor[info[#info]]
            end,
            set = function(info, value)
                CC.db.profile.vendor[info[#info]] = value
                if value then
                    INV:EnableModule(MODNAME)
                else
                    INV:DisableModule(MODNAME)
                end
            end
        }
    }
}

local function GetMaxBagID()
    return (Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag)
        or (Constants and Constants.InventoryConstants and Constants.InventoryConstants.NumBagSlots)
        or NUM_BAG_SLOTS
        or 4
end

local function GetItemCountInBags(targetItemID)
    local count = 0

    for bagID = 0, GetMaxBagID() do
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            local info = C_Container.GetContainerItemInfo(bagID, slot)
            if info and info.itemID == targetItemID then
                count = count + info.stackCount
            end
        end
    end
    return count
end

local function FindItemStack(targetItemID)
     for bagID = 0, GetMaxBagID() do
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            if C_Container.GetContainerItemID(bagID, slot) == targetItemID then
                local info = C_Container.GetContainerItemInfo(bagID, slot)
                if info and not info.isLocked and info.stackCount > 0 then
                    return bagID, slot, info
                end
            end
        end
    end
end

local function FindEmptyBagSlot()
    for bagID = 0, GetMaxBagID() do
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            if not C_Container.GetContainerItemID(bagID, slot) then
                return bagID, slot
            end
        end
    end
end

local activeRun
local pendingSale
local ProcessNextSale

local function UpdateButtonState()
    if VEN.button then
        VEN.button:UpdateState(CC.db.profile.inventory.items)
    end
end

local function StopPendingSale(message)
    local sale = pendingSale
    if not sale then
        return
    end

    pendingSale = nil
    if sale.timeout then
        sale.timeout:Cancel()
    end

    if message then
        print(message)
    end

    activeRun = nil
    UpdateButtonState()
end

local function CompletePendingSale(sale)
    if pendingSale ~= sale then
        return
    end

    pendingSale = nil
    if sale.timeout then
        sale.timeout:Cancel()
    end

    local items = CC.db.profile.inventory.items
    local actions = items[sale.entry.key]
    if actions then
        local allocated = tonumber(actions.VENDOR) or 0
        local left = math.max(0, allocated - sale.amount)
        actions.VENDOR = left > 0 and left or nil

        if not next(actions) then
            items[sale.entry.key] = nil
        end
    end

    sale.entry.remaining = math.max(0, sale.entry.remaining - sale.amount)
    print(format("ItemID: %d Sale confirmed: %d", sale.itemID, sale.amount))

    if sale.entry.remaining == 0 then
        activeRun.index = activeRun.index + 1
    end

    UpdateButtonState()
    ProcessNextSale()
end

local function TryPendingSale()
    local sale = pendingSale
    if not sale then
        return
    end

    local currentCount = GetItemCountInBags(sale.itemID)

    if sale.phase == "awaiting-confirmation" then
        if currentCount <= sale.countBeforeUse - sale.amount then
            CompletePendingSale(sale)
        end
        return
    end

    if not MerchantFrame
        or not MerchantFrame:IsShown()
        or MerchantFrame.selectedTab ~= 1
    then
        return
    end

    local info = C_Container.GetContainerItemInfo(sale.bag, sale.slot)
    if not info
        or info.itemID ~= sale.itemID
        or info.stackCount ~= sale.amount
        or info.isLocked
    then
        return
    end

    sale.countBeforeUse = currentCount
    sale.phase = "awaiting-confirmation"
    C_Container.UseContainerItem(sale.bag, sale.slot)
end

local saleWatcher = CreateFrame("Frame")
saleWatcher:RegisterEvent("BAG_UPDATE_DELAYED")
saleWatcher:RegisterEvent("ITEM_LOCK_CHANGED")
saleWatcher:SetScript("OnEvent", TryPendingSale)

local function BeginSale(entry, bagID, slot, info)
    local amount = math.min(info.stackCount, entry.remaining)
    local sale = {
        entry = entry,
        itemID = entry.itemID,
        amount = amount,
        bag = bagID,
        slot = slot,
        phase = "waiting-for-item",
    }

    pendingSale = sale
    sale.timeout = C_Timer.NewTimer(15, function()
        if pendingSale == sale then
            StopPendingSale(format(
                "Vendor sale timed out for item %d; allocation was kept.",
                sale.itemID
            ))
        end
    end)

    if amount == info.stackCount then
        TryPendingSale()
        return
    end

    local emptyBag, emptySlot = FindEmptyBagSlot()
    if not emptyBag then
        StopPendingSale("Vendor sale needs an empty bag slot to split the stack.")
        return
    end

    sale.bag = emptyBag
    sale.slot = emptySlot

    C_Container.SplitContainerItem(bagID, slot, amount)
    if not GetCursorInfo() then
        StopPendingSale(format("Could not split item %d.", sale.itemID))
        return
    end

    C_Container.PickupContainerItem(emptyBag, emptySlot)
    if GetCursorInfo() then
        C_Container.PickupContainerItem(bagID, slot)
        StopPendingSale(format("Could not stage item %d for sale.", sale.itemID))
    end
end

ProcessNextSale = function()
    if pendingSale or not activeRun then
        return
    end

    while activeRun do
        local entry = activeRun.entries[activeRun.index]
        if not entry then
            activeRun = nil
            UpdateButtonState()
            return
        end

        if entry.remaining <= 0 then
            activeRun.index = activeRun.index + 1
        else
            local bagID, slot, info = FindItemStack(entry.itemID)
            if not bagID then
                print(format(
                    "No unlocked stack found for item %d; remaining allocation kept.",
                    entry.itemID
                ))
                activeRun.index = activeRun.index + 1
            else
                BeginSale(entry, bagID, slot, info)
                return
            end
        end
    end
end

local function VendorItems()
    if activeRun or pendingSale then
        return
    end

    if not MerchantFrame
        or not MerchantFrame:IsShown()
        or MerchantFrame.selectedTab ~= 1
    then
        return
    end

    local items = CC.db.profile.inventory.items
    local entries = {}

    for key, actions in pairs(items or {}) do
        local itemID = tonumber(key)
        local amount = tonumber(actions.VENDOR) or 0

        if itemID and amount > 0 then
            entries[#entries + 1] = {
                key = key,
                itemID = itemID,
                remaining = amount,
            }
        end
    end

    if #entries == 0 then
        return
    end

    activeRun = {
        entries = entries,
        index = 1,
    }

    ProcessNextSale()
end

hooksecurefunc(C_MerchantFrame, "SellAllJunkItems", VendorItems)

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
                        local emptyBag, emptySlot = FindEmptyBagSlot(maxBag)
                        if not emptyBag then
                            return soldCount
                        end

                        C_Container.SplitContainerItem(bagID, slot, sellNow)
                        if not GetCursorInfo() then
                            return soldCount
                        end

                        C_Container.PickupContainerItem(emptyBag, emptySlot)
                        if GetCursorInfo() then
                            C_Container.PickupContainerItem(bagID, slot)
                            return soldCount
                        end
                        C_Timer.After(2, function()
                            C_Container.UseContainerItem(emptyBag, emptySlot)
                        end)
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

    self:SetScript("OnClick", VendorItems)
    self:SetScript("OnEnter", self.OnEnter)
    self:SetScript("OnShow", self.OnShow)
    self:SetScript("OnHide", self.OnHide)
    self:SetScript("OnEvent", self.OnEvent)
    self:SetScript("OnLeave", GameTooltip_Hide)
end

function CalCoreVendorButtonMixin:OnShow()
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("MERCHANT_UPDATE")
    self:UpdateState(CC.db.profile.inventory.items)
end

function CalCoreVendorButtonMixin:OnHide()
    self:UnregisterEvent("BAG_UPDATE_DELAYED")
    self:UnregisterEvent("MERCHANT_UPDATE")
end

function CalCoreVendorButtonMixin:OnEvent()
    self:UpdateState(CC.db.profile.inventory.items)
end

function CalCoreVendorButtonMixin:OnEnter()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Vendor List", 1, 1, 1)
    GameTooltip:AddLine("Sell all the items in your Vendor list.", nil, nil, nil, true)
    GameTooltip:Show()
end

function CalCoreVendorButtonMixin:UpdateState(vendorList)
    local isEnabled = false

        for _, actions in pairs(vendorList or {}) do
            if (tonumber(actions.VENDOR) or 0) > 0 then
                isEnabled = true
                break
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
        local btn = CreateFrame("Button", "CalCoreVendorButton", MerchantFrame, "UIPanelButtonTemplate")
        Mixin(btn, CalCoreVendorButtonMixin)
        VEN.button = btn

        btn:OnLoad()
    end
    self:UnregisterEvent("PLAYER_LOGIN")
end)

local function Initialize()
    CC.db.profile.vendor = CC.db.profile.vendor or {}
end

function VEN:OnEnable() Initialize() end

function VEN:OnDisable() end

function VEN:RefreshProfile() end
