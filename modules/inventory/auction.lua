local CC, L, V, P, G = unpack(select(2, ...))
local PROPER = L["Auction"]
local MODNAME = string.lower(PROPER)
local INV = CC:GetModule("inventory")

local AUCT = INV:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

INV:RegisterModule(MODNAME)

CC:ConfigBuilder(PROPER, nil, INV:GetName())

local postList = {
    commodity = {},
    item = {},
    vendor = {},
}

local postQueue = {}
local postIndex = 1
local pendingConfirmation

local scanQueue = {}
local scanIndex = 0
local pendingSearch
local scanComplete = false
local pendingPosts = {}

local SearchNextAllocation

local function CountAuctionPosts()
    return #postList.commodity + #postList.item
end

local function BuildPostQueue()
    wipe(postQueue)
    postIndex = 1

    for _, post in ipairs(postList.commodity) do
        postQueue[#postQueue + 1] = {
            itemID = post.itemID,
            remaining = post.amount,
            price = post.price,
            kind = "commodity",
        }
    end

    for _, post in ipairs(postList.item) do
        postQueue[#postQueue + 1] = {
            itemID = post.itemID,
            remaining = post.amount,
            price = post.price,
            kind = "item",
        }
    end
end

local function UpdatePostButton()
    local panel = CC.Frames.auctionFrame
    if not panel then
        return
    end

    panel.btn:SetEnabled(
        scanComplete
        and (pendingConfirmation ~= nil or postQueue[postIndex] ~= nil)
    )
end

local function FinishPriceSearch(entry, listName, price)
    if not entry or pendingSearch ~= entry then
        return
    end

    if price and price > 0 then
        local sellPrice = select(11, C_Item.GetItemInfo(entry.itemID))

        local list = postList[listName]
        if sellPrice and sellPrice > price then
            list = postList.vendor
        end

        list[#list + 1] = {
            itemID = entry.itemID,
            amount = entry.amount,
            price = price
        }
    end

    pendingSearch = nil
    scanIndex = scanIndex + 1
    SearchNextAllocation()
end

SearchNextAllocation = function()
    local entry = scanQueue[scanIndex]
    if not entry then
    BuildPostQueue()
    scanComplete = true
    UpdatePostButton()
    return
    end

    pendingSearch = entry

    local sorts = {
        {
            sortOrder = Enum.AuctionHouseSortOrder.Price,
            reverseSort = false,
        },
    }
    print("Sending query")
    C_AuctionHouse.SendSearchQuery(
        C_AuctionHouse.MakeItemKey(entry.itemID),
        sorts,
        false
    )
end

local function StartPriceScan()
    local panel = CC.Frames.auctionFrame
    if not panel or not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then
        print("AH not visible")
        return
    end

    panel.btn:Disable()
    scanComplete = false
    pendingSearch = nil
    scanQueue = {}
    scanIndex = 1

    wipe(postList.commodity)
    wipe(postList.vendor)
    wipe(postList.item)

    for key in pairs(CC.db.profile.inventory.items or {}) do
        local itemID = tonumber(key)
        local amount = itemID and INV:GetAllocation(itemID, "AUCTION") or 0

        if itemID and amount > 0 then
            scanQueue[#scanQueue + 1] = {
                itemID = itemID,
                amount = amount,
            }
        end
    end

    table.sort(scanQueue, function(a, b)
        return a.itemID < b.itemID
    end)

    SearchNextAllocation()
end

local function HandleAuctionSearchResult(self, event, ...)
    local entry = pendingSearch
    if not entry then
        return
    end
    print("events:", event)
    if event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        local itemID = ...
        if itemID ~= entry.itemID then
            return
        end

        local info
        if C_AuctionHouse.GetNumCommoditySearchResults(itemID) > 0 then
            info = C_AuctionHouse.GetCommoditySearchResultInfo(itemID, 1)
        end

        FinishPriceSearch(entry, "commodity", info and info.unitPrice)
        return
    end

    if event == "ITEM_SEARCH_RESULTS_UPDATED" then
        local itemKey = ...
        if not itemKey or itemKey.itemID ~= entry.itemID then
            return
        end

        local info
        if C_AuctionHouse.GetNumItemSearchResults(itemKey) > 0 then
            info = C_AuctionHouse.GetNumItemSearchInfo(itemKey, 1)
        end

        local unitPrice
        if info and info.buyoutAmount and info.quantity and info.quantity > 0 then
            unitPrice = math.ceil(info.buyoutAmount / info.quantity)
        end

        FinishPriceSearch(entry, "item", unitPrice)
        return
    end
end

local postWatcher = CreateFrame("Frame")
postWatcher:RegisterEvent("BAG_UPDATE_DELAYED")
postWatcher:SetScript("OnEvent", ConfirmPostedItems)

local function TrackPostedItems(itemID, before, amount)
    local pending = pendingPosts[itemID]

    if not pending then
        pending = {
            before = before,
            amount = 0,
            confirmed = 0,
        }
        pendingPosts[itemID] = pending
    end

    pending.amount = pending.amount + amount

    if pending.timer then
        pending.timer:Cancel()
    end

    pending.timer = C_Timer.NewTimer(15, function()
        if pendingPosts[itemID] == pending then
            pendingPosts[itemID] = nil
            print(format(
                L["|cffff0000[CalCore]|r [%s] Could not confirm posting item %d; allocation was kept."],
                PROPER,
                itemID
            ))
        end
    end)
end

local function ConfirmPostedItems()
    for itemID, pending in pairs(pendingPosts) do
        local observed = math.max(
            0,
            pending.before - INV:GetItemCountInBags(itemID)
        )
        local confirmed = math.min(pending.amount, observed)
        local newlyConfirmed = confirmed - pending.confirmed

        if newlyConfirmed > 0 then
            INV:ConsumeAllocation(itemID, "AUCTION", newlyConfirmed)
            pending.confirmed = confirmed
        end

        if pending.confirmed >= pending.amount then
            if pending.timer then
                pending.timer:Cancel()
            end
            pendingPosts[itemID] = nil
        end
    end
end

local function CompletePostAction(action)
    TrackPostedItems(action.post.itemID, action.countBefore, action.quantity)

    action.post.remaining = action.post.remaining - action.quantity
    if action.post.remaining <= 0 then
        postIndex = postIndex + 1
    end

    UpdatePostButton()
end

local function ConfirmPendingPost()
    local action = pendingConfirmation
    if not action then
        return false
    end

    if action.post.kind == "commodity" then
        C_AuctionHouse.ConfirmPostCommodity(
            action.location,
            1,
            action.quantity,
            action.post.price
        )
    else
        C_AuctionHouse.ConfirmPostItem(
            action.location,
            1,
            action.quantity,
            nil,
            action.post.price * action.quantity
        )
    end

    pendingConfirmation = nil
    CompletePostAction(action)
    return true
end

local function PostPreparedAuctions()
    if not scanComplete then
        return
    end

    if ConfirmPendingPost() then
        return
    end

    while postQueue[postIndex] do
        local post = postQueue[postIndex]
        local bagID, slot, info

        for candidateBag = 0, INV:GetMaxBagID() do
            for candidateSlot = 1, C_Container.GetContainerNumSlots(candidateBag) do
                local candidateInfo =
                    C_Container.GetContainerItemInfo(candidateBag, candidateSlot)

                if candidateInfo
                    and candidateInfo.itemID == post.itemID
                    and not candidateInfo.isLocked
                    and candidateInfo.stackCount > 0
                then
                    bagID, slot, info = candidateBag, candidateSlot, candidateInfo
                    break
                end
            end

            if bagID then
                break
            end
        end

        if not bagID then
            print(format(
                "|cffffcc00[CalCore]|r [%s] No unlocked stack found for item %d; allocation kept.",
                PROPER,
                post.itemID
            ))
            postIndex = postIndex + 1
        else
            local quantity = math.min(post.remaining, info.stackCount)
            local location = ItemLocation:CreateFromBagAndSlot(bagID, slot)
            local action = {
                post = post,
                quantity = quantity,
                location = location,
                countBefore = INV:GetItemCountInBags(post.itemID),
            }

            local needsConfirmation
            if post.kind == "commodity" then
                needsConfirmation = C_AuctionHouse.PostCommodity(
                    location,
                    1,
                    quantity,
                    post.price
                )
            else
                needsConfirmation = C_AuctionHouse.PostItem(
                    location,
                    1,
                    quantity,
                    nil,
                    post.price * quantity
                )
            end

            if needsConfirmation then
                pendingConfirmation = action
            else
                CompletePostAction(action)
            end

            UpdatePostButton()
            return
        end
    end

    UpdatePostButton()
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
            PostPreparedAuctions()
        end)

    if CC.Frames.auctionFrame then
        if not CC.Frames.auctionFrame:IsShown() then
            CC.Frames.auctionFrame:Show()
        end
        CC.Frames.auctionFrame.btn:Disable()

        if not CC.Frames.auctionFrame.PriceScanHooked then
            CC.Frames.auctionFrame:HookScript("OnShow", StartPriceScan)
            CC.Frames.auctionFrame.PriceScanHooked = true
        end
        CC.Frames.auctionFrame:RegisterEvent("COMMODITY_SEARCH_RESULTS_UPDATED")
        CC.Frames.auctionFrame:RegisterEvent("ITEM_SEARCH_RESULTS_UPDATED")
        CC.Frames.auctionFrame.Initialized = true
        CC.Frames.auctionFrame:SetScript("OnEvent", HandleAuctionSearchResult)
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("AUCTION_HOUSE_SHOW")
loader:SetScript("OnEvent", function(self)
    local function StartScan(startType)
        if AuctionHouseFrame and AuctionHouseFrame:IsShown() then
            print(format("[%s] Start Scan", startType))
            StartPriceScan()
        end
    end

    if not CC.Frames.auctionFrame or not CC.Frames.auctionFrame.Initialized then
        C_Timer.After(1, function()
            Initialize()
            StartScan("Initialized")
        end)
    else
        StartScan("Loaded")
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
