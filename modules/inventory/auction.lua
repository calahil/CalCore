local CC, L, V, P, G = unpack(select(2, ...))
local PROPER = L["Auction"]
local MODNAME = string.lower(PROPER)
local INV = CC:GetModule("inventory")

local AUCT = INV:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

INV:RegisterModule(MODNAME)

CC:ConfigBuilder(PROPER, nil, INV:GetName())

local activeRun
local pendingSale
local operation
local ProcessNextSale

local searchItem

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
end

local function CompletePendingSale(sale)
    if pendingSale ~= sale or not INV:IsCurrentOperation(operation) then
        return
    end

    INV:ClearOperationTimeout(operation)
    pendingSale = nil

    INV:ConsumeAllocation(sale.itemID, "AUCTION", sale.amount)
    sale.entry.remaining = math.max(0, sale.entry.remaining - sale.amount)

    if sale.entry.remaining == 0 then
        activeRun.index = activeRun.index + 1
    end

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

    if not AuctionHouseFrame
        or not AuctionHouseFrame:IsShown()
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
    
    local salePrice

    if Auctionator and Auctionator.API and Auctionator.API.v1 then
        salePrice = Auctionator.API.v1.GetAuctionPriceByItemID(CC.addonName, sale.itemID)
        print("Price:", salePrice)
        C_AuctionHouse.PostItem(
            ItemLocation:CreateFromBagAndSlot(sale.bag, sale.slot),
            1,
            sale.amount,
            nil,
            salePrice)
    else
        local itemKey = C_AuctionHouse.MakeItemKey(sale.itemID)
        searchItem = sale.itemID
        local sorts = {
            {
                sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false
            }
        }
        C_AuctionHouse.SendSearchQuery(itemKey, sorts, false)
    end

    --C_Container.UseContainerItem(sale.bag, sale.slot)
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

local function AuctionItems()
    if operation
        or not AuctionHouseFrame
        or not AuctionHouseFrame:IsShown()
    then
        return
    end

    local entries = {}
    for key, actions in pairs(CC.db.profile.inventory.items or {}) do
        local itemID = tonumber(key)
        local amount = itemID and INV:GetAllocation(itemID, "AUCTION") or 0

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

    local op, reason = INV:BeginOperation(AUCT)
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

local function Initialize()
    CC.db.profile.auction = CC.db.profile.auction or {}

    if _G["Auctionator"] then
        AuctionatorLoaded = true
    end

    local frame = AuctionHouseFrame

    CC.Frames.auctionFrame = CC:PortraitScrollFrame(
        frame,
        {
            title = L["Auction"],
            tooltipTitle = L["Auction"],
            tooltipText = {
                " ",
                L["Delete Auction allocations for:"]
            },
            portrait = "Crosshair_mail_48",
            buttonUp = "plunderstorm-icon-plunderCoins-big",
            buttonSize = { width = 32, height = 32 },
            empty = L["Your auction queue is empty"],
            event = "CALCORE_ALLOCATION_UPDATE"
        },
        function()
            return INV:GetAllocationsForType("AUCTION")
        end,
        function(item)
            INV:ConsumeAllocation(item.itemID, "AUCTION", item.qty)
        end,
        function()
            AuctionItems()
        end)

    if CC.Frames.auctionFrame then
        if not CC.Frames.auctionFrame:IsShown() then
            CC.Frames.auctionFrame:Show()
        end
        CC.Frames.auctionFrame:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED")
        CC.Frames.auctionFrame:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
        CC.Frames.auctionFrame.Initialized = true
        CC.Frames.auctionFrame:SetScript("OnEvent", function(self, event, ...)
            if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
                local itemID = ...
                if itemID == searchItem and C_AuctionHouse.GetNumCommoditySearchResults(itemID) > 0 then
                    local info = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, 1)
                    if info then
                        print("Lowest Commodity Price:", GetMoneyString(info.unitPrice))
                    end
                end
            elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
                local itemKey = ...
                if itemKey.itemID == searchItem and C_AuctionHouse.GetNumItemSearchResults(itemKey) > 0 then
                    local info = C_AuctionHouse.GetItemSearchResultInfo(itemKey, 1)
                    if info then
                        local price = info.buyoutAmount or info.minBid
                        print("Lowest Item Price:", GetMoneyString(price))
                    end
                end
            end
        end)
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("AUCTION_HOUSE_SHOW")
loader:SetScript("OnEvent", function(self)
    if not CC.Frames.auctionFrame or not CC.Frames.auctionFrame.Initialized then
        C_Timer.After(5, Initialize)
    end
    if CC.Frames.auctionFrame and CC.Frames.auctionFrame.quoteBox then
        CC.Frames.auctionFrame.quoteBox:SetText(CC:GetRandomQuote())
    end
end)

function AUCT:OnEnable()
    Initialize()
end

function AUCT:OnDisable()
    if operation and operation.owner == BANK then
        StopRun(L["|cffff0000[CalCore]|r [%s] Operation stopped; unconfirmed allocations were kept."],
            PROPER)
    end
end

function AUCT:RefreshProfile() end
