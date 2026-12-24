local CC, L, V, P, G = unpack(select(2, ...))
local PROPER = L["Vendor"]
local MODNAME = string.lower(PROPER)
local INV = CC:GetModule("inventory")

local VEND = INV:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

INV:RegisterModule(MODNAME)

-- 1. Define the button mixin
CalCoreVendorButtonMixin = {}

CC:ConfigBuilder(PROPER, nil, INV:GetName())

local activeRun
local pendingSale
local operation
local ProcessNextSale

local function StopRun(message)
    local op = operation

    activeRun = nil
    pendingSale = nil
    operation = nil

    if op then
        INV:EndOperation(op)
    end

    if message then
        print(message)
    end

    UpdateButtonState()
end

local function CompletePendingSale(sale)
    if pendingSale ~= sale or not INV:IsCurrentOperation(operation) then
        return
    end

    INV:ClearOperationTimeout(operation)
    pendingSale = nil

    INV:ConsumeAllocation(sale.itemID, "VENDOR", sale.amount)
    sale.entry.remaining = math.max(0, sale.entry.remaining - sale.amount)

    if sale.entry.remaining == 0 then
        activeRun.index = activeRun.index + 1
    end

    UpdateButtonState()
    ProcessNextSale()
end

local function TryPendingSale()
    local sale = pendingSale
    if not sale or not INV:IsCurrentOperation(operation) then
        return
    end

    local currentCount = INV:GetItemCountInBags(sale.itemID)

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
    INV:ArmOperationTimeout(operation, 15, function()
        if pendingSale == sale then
            StopRun(format(
                L["|cffff0000[CalCore]|r [%s] Operation timed out for item %d; allocation was kept."], PROPER, sale.itemID
            ))
        end
    end)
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
    INV:ArmOperationTimeout(operation, 15, function()
        if pendingSale == sale then
            StopRun(format(
                L["|cffff0000[CalCore]|r [%s] Operation timed out for item %d; allocation was kept."],
                PROPER,
                sale.itemID
            ))
        end
    end)

    if amount == info.stackCount then
        TryPendingSale()
        return
    end

    local emptyBag, emptySlot = INV:FindEmptyBagSlot()
    if not emptyBag then
        StopRun(format(L["|cffff0000[CalCore]|r [%s] Operation needs an empty bag slot to split the stack."], PROPER))
        return
    end

    sale.bag = emptyBag
    sale.slot = emptySlot

    C_Container.SplitContainerItem(bagID, slot, amount)
    if not GetCursorInfo() then
        StopRun(format("|cffff0000[CalCore]|r [%s] Could not split item %d.",
                PROPER,
                sale.itemID))
        return
    end

    C_Container.PickupContainerItem(emptyBag, emptySlot)
    if GetCursorInfo() then
        C_Container.PickupContainerItem(bagID, slot)
        StopRun(format("|cffff0000[CalCore]|r [%s] Could not stage item %d.",
                PROPER,
                sale.itemID))
    end
end

ProcessNextSale = function()
    if pendingSale or not activeRun or not INV:IsCurrentOperation(operation) then
        return
    end

    while activeRun do
        local entry = activeRun.entries[activeRun.index]
        if not entry then
            StopRun(format(L["|cff00ff00[CalCore]|r [%s] Queue complete."], PROPER))
            return
        end

        if entry.remaining <= 0 then
            activeRun.index = activeRun.index + 1
        else
            local bagID, slot, info = INV:FindItemStack(entry.itemID)
            if not bagID then
                print(format(
                    "|cffff0000[CalCore]|r [%s] No unlocked stack found for item %d; allocation kept.",
                    PROPER,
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
    if operation
        or not MerchantFrame
        or not MerchantFrame:IsShown()
        or MerchantFrame.selectedTab ~= 1
    then
        return
    end

    local entries = {}
    for key, actions in pairs(CC.db.profile.inventory.items or {}) do
        local itemID = tonumber(key)
        local amount = itemID and INV:GetAllocation(itemID, "VENDOR") or 0

        if itemID and amount > 0 then
            entries[#entries + 1] = {
                itemID = itemID,
                remaining = amount,
            }
        end
    end

    table.sort(entries, function(a, b)
        return a.itemID < b.itemID  
    end)

    if #entries == 0 then
        return
    end

    local op, reason = INV:BeginOperation(VEND)
    if not op then
        print(format(L["|cffffcc00[CalCore]|r [%s] Another inventory operation is already running."], PROPER))
        return
    end

    operation = op
    activeRun = {
        entries = entries,
        index = 1,
    }

    ProcessNextSale()
end

hooksecurefunc(C_MerchantFrame, "SellAllJunkItems", VendorItems)

local function Initialize()
    CC.db.profile.vendor = CC.db.profile.vendor or {}
    CC.Frames.vendorFrame = CC:PortraitScrollFrame(
        MerchantFrame,
        {
            title = L["Vendor"],
            tooltipTitle = L["Vendor"],
            tooltipText = {
                " ",
                L["Delete Vendor allocations for:"]
            },
            portrait = "SpellIcon-256x256-SellJunk",
            buttonUp = "bags-junkcoin",
            buttonSize = { width = 20, height = 18 },
            empty = L["Your vendor queue is empty"],
            event = "CALCORE_ALLOCATION_UPDATE"
        },
        function()
            return INV:GetAllocationsForType("VENDOR")
        end,
        function(item)
            INV:ConsumeAllocation(item.itemID, "VENDOR", item.qty)
        end,
        function()
            VendorItems()
        end)
end

function VEND:OnEnable() Initialize() end

function VEND:OnDisable()
    if operation and operation.owner == VEND then
        StopRun(format(L["|cffff0000[CalCore]|r [%s] Operation stopped; unconfirmed allocations were kept."], PROPER))
    end
end

function VEND:RefreshProfile() end
