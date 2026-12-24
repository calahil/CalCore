local CC, L, V, P, G = unpack(select(2, ...))
local PROPER = L["Bank"]
local MODNAME = string.lower(PROPER)
local INV = CC:GetModule("inventory")

local BANK = INV:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

INV:RegisterModule(MODNAME)

CC:ConfigBuilder(PROPER, nil, INV:GetName())

local activeRun
local pendingMove
local operation
local ProcessNextMove

local function UpdateButtonState()
    if BANK.button then
        BANK.button:UpdateState(CC.db.profile.inventory.items)
    end
end

local function StopRun(message)
    local op = operation

    activeRun = nil
    pendingMove = nil
    operation = nil

    if op then
        INV:EndOperation(op)
    end

    if message then
        print(message)
    end

    UpdateButtonState()
end

local function CompletePendingMove(move)
    if pendingMove ~= move or not INV:IsCurrentOperation(operation) then
        return
    end

    INV:ClearOperationTimeout(operation)
    pendingMove = nil

    INV:ConsumeAllocation(move.itemID, "BANK", move.amount)
    move.entry.remaining = math.max(0, move.entry.remaining - move.amount)

    if move.entry.remaining == 0 then
        activeRun.index = activeRun.index + 1
    end

    UpdateButtonState()
    ProcessNextMove()
end

local function TryPendingMove()
    local move = pendingMove
    if not move or not INV:IsCurrentOperation(operation) then
        return
    end

    local currentCount = INV:GetItemCountInBags(move.itemID)

    if move.phase == "awaiting-confirmation" then
        if currentCount <= move.countBeforeUse - move.amount then
            CompletePendingMove(move)
        end
        return
    end

    local bankPanel = CC.Frames.bankFrame
    local bankParent = bankPanel and bankPanel.BankFrame
    if not bankParent or not bankParent:IsShown() then
        return
    end

    local info = C_Container.GetContainerItemInfo(move.bag, move.slot)
    if not info
        or info.itemID ~= move.itemID
        or info.stackCount ~= move.amount
        or info.isLocked
    then
        return
    end

    move.countBeforeUse = currentCount
    move.phase = "awaiting-confirmation"
    INV:ArmOperationTimeout(operation, 15, function()
        if pendingMove == move then
            StopRun(format(
                L["|cffff0000[CalCore]|r [%s] Operation timed out for item %d; allocation was kept."],
                PROPER,
                move.itemID
            ))
        end
    end)
    C_Container.UseContainerItem(move.bag, move.slot)
end

local moveWatcher = CreateFrame("Frame")
moveWatcher:RegisterEvent("BAG_UPDATE_DELAYED")
moveWatcher:RegisterEvent("ITEM_LOCK_CHANGED")
moveWatcher:SetScript("OnEvent", TryPendingMove)

local function BeginMove(entry, bagID, slot, info)
    local amount = math.min(info.stackCount, entry.remaining)
    local move = {
        entry = entry,
        itemID = entry.itemID,
        amount = amount,
        bag = bagID,
        slot = slot,
        phase = "waiting-for-item",
    }

    pendingMove = move
    INV:ArmOperationTimeout(operation, 15, function()
        if pendingMove == move then
            StopRun(format(
                L["|cffff0000[CalCore]|r [%s] Operation timed out for item %d; allocation was kept."],
                PROPER,
                move.itemID
            ))
        end
    end)

    if amount == info.stackCount then
        TryPendingMove()
        return
    end

    local emptyBag, emptySlot = INV:FindEmptyBagSlot()
    if not emptyBag then
        StopRun(L["|cffff0000[CalCore]|r [%s] Operation needs an empty bag slot to split the stack."], PROPER)
        return
    end

    move.bag = emptyBag
    move.slot = emptySlot

    C_Container.SplitContainerItem(bagID, slot, amount)
    if not GetCursorInfo() then
        StopRun(format(L["|cffff0000[CalCore]|r [%s] Could not split item %d."],
            PROPER,
            move.itemID))
        return
    end

    C_Container.PickupContainerItem(emptyBag, emptySlot)
    if GetCursorInfo() then
        C_Container.PickupContainerItem(bagID, slot)
        StopRun(format(L["|cffff0000[CalCore]|r [%s] Could not stage item %d for move."],
            PROPER,
            move.itemID))
    end
end

ProcessNextMove = function()
    if pendingMove or not activeRun or not INV:IsCurrentOperation(operation) then
        return
    end

    while activeRun do
        local entry = activeRun.entries[activeRun.index]
        if not entry then
            StopRun(L["|cff00ff00[CalCore]|r [%s] Queue complete."])
            return
        end

        if entry.remaining <= 0 then
            activeRun.index = activeRun.index + 1
        else
            local bagID, slot, info = INV:FindItemStack(entry.itemID)
            if not bagID then
                print(format(
                    L["|cffff0000[CalCore]|r [%s] No unlocked stack found for item %d; allocation kept."],
                    PROPER,
                    entry.itemID
                ))
                activeRun.index = activeRun.index + 1
            else
                BeginMove(entry, bagID, slot, info)
                return
            end
        end
    end
end

local function BankItems()
    local bankPanel = CC.Frames.bankFrame
    local bankParent = bankPanel and bankPanel.BankFrame

    if operation or not bankParent or not bankParent:IsShown() then
        print("Uh Oh")
        return
    end

    local entries = {}
    for key, actions in pairs(CC.db.profile.inventory.items or {}) do
        local itemID = tonumber(key)
        local amount = itemID and INV:GetAllocation(itemID, "BANK") or 0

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

    local op, reason = INV:BeginOperation(BANK)
    if not op then
        print(L["|cffffcc00[CalCore]|r [%s] Another inventory operation is already running."],
            PROPER)
        return
    end

    operation = op
    activeRun = {
        entries = entries,
        index = 1,
    }

    ProcessNextMove()
end

local function Initialize()
    CC.db.profile.bank = CC.db.profile.bank or {}

    local frame

    if _G["Baganator"] then
        frame = Baganator_CategoryViewBankViewFrameblizzard or Baganator_SingleViewBankViewFrameblizzard
    elseif _G["Bagnon"] then
        print("Here")
        frame = BagnonBank1
    else
        frame = BankFrame
    end

    CC.Frames.bankFrame = CC:PortraitScrollFrame(
        frame,
        {
            title = L["Bank"],
            tooltipTitle = L["Bank"],
            tooltipText = {
                " ",
                L["Delete Bank allocations for:"]
            },
            portrait = "Crosshair_mail_48",
            buttonUp = "plunderstorm-icon-plunderCoins-big",
            buttonSize = { width = 32, height = 32 },
            empty = L["Your bank queue is empty"],
            event = "CALCORE_ALLOCATION_UPDATE"
        },
        function()
            return INV:GetAllocationsForType("BANK")
        end,
        function(item)
            INV:ConsumeAllocation(item.itemID, "BANK", item.qty)
        end,
        function()
            BankItems()
        end)

    if CC.Frames.bankFrame then
        if not CC.Frames.bankFrame:IsShown() then
            CC.Frames.bankFrame:Show()
        end
        CC.Frames.bankFrame.Initialized = true
        CC.Frames.bankFrame.BankFrame = frame
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("BANKFRAME_OPENED")
loader:SetScript("OnEvent", function(self)
    if not CC.Frames.bankFrame or not CC.Frames.bankFrame.Initialized then
        C_Timer.After(5, Initialize)
    end
    if CC.Frames.bankFrame and CC.Frames.bankFrame.quoteBox then
        CC.Frames.bankFrame.quoteBox:SetText(CC:GetRandomQuote())
    end
end)

function BANK:OnEnable()
    Initialize()
end

function BANK:OnDisable()
    if operation and operation.owner == BANK then
        StopRun(L["|cffff0000[CalCore]|r [%s] Operation stopped; unconfirmed allocations were kept."],
            PROPER)
    end
end

function BANK:RefreshProfile() end
