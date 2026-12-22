local CC, L, V, P, G = unpack(select(2, ...))
local PROPER = L["Bank"]
local MODNAME = string.lower(PROPER)
local INV = CC:GetModule("inventory")

local BANK = INV:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

INV:RegisterModule(MODNAME)

-- 1. Define the button mixin
CalCoreBankButtonMixin = {}

CC:ConfigBuilder(PROPER, nil, INV:GetName())

StaticPopupDialogs["CALCORE_MAIL"] = {
    text = L["Do you want to mail the\n%s items\nin your Mail Queue?"],
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, _, _)
        MAIL:StartSending()
    end,
    OnCancel = function(self, _, reason)
        if reason == "clicked" then return end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3 -- Helps prevent UI taint with Blizzard popups
}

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

    if not MerchantFrame
        or not MerchantFrame:IsShown()
        or MerchantFrame.selectedTab ~= 1
    then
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
    if operation
        or not BankFrame
        or not BankFrame:IsShown()
        or BankFrame.selectedTab ~= 1
    then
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

function CalCoreBankButtonMixin:OnLoad()
    self:SetSize(28, 28)
    self:SetPoint("TOPRIGHT", BankFrame, "TOPRIGHT", -12, -28)
    self.Icon = self:CreateTexture(nil, "ARTWORK")
    self.Icon:SetAllPoints()
    self.Icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_08")

    self:SetScript("OnClick", BankItems)
    self:SetScript("OnEnter", self.OnEnter)
    self:SetScript("OnShow", self.OnShow)
    self:SetScript("OnHide", self.OnHide)
    self:SetScript("OnEvent", self.OnEvent)
    self:SetScript("OnLeave", GameTooltip_Hide)
end

function CalCoreBankButtonMixin:OnShow()
    self:RegisterEvent("BAG_UPDATE_DELAYED")
    self:RegisterEvent("BANKFRAME_OPENED")
    self:UpdateState(CC.db.profile.inventory.items)
end

function CalCoreBankButtonMixin:OnHide()
    self:UnregisterEvent("BAG_UPDATE_DELAYED")
    self:UnregisterEvent("BANKFRAME_OPENED")
end

function CalCoreBankButtonMixin:OnEvent()
    self:UpdateState(CC.db.profile.inventory.items)
end

function CalCoreBankButtonMixin:OnEnter()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(format(L["%s List"], PROPER), 1, 1, 1)
    GameTooltip:AddLine(L["Deposit all the items in your Bank list."], nil, nil, nil, true)
    GameTooltip:Show()
end

function CalCoreBankButtonMixin:UpdateState(bankList)
    local isEnabled = false

    for _, actions in pairs(bankList or {}) do
        if (tonumber(actions.BANK) or 0) > 0 then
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
    if BankFrame then
        local btn = CreateFrame("Button", "CalCoreBankButton", BankFrame, "UIPanelButtonTemplate")
        Mixin(btn, CalCoreBankButtonMixin)
        BANK.button = btn

        btn:OnLoad()
    end
    self:UnregisterEvent("PLAYER_LOGIN")
end)

local function Initialize()
    CC.db.profile.bank = CC.db.profile.bank or {}
end

function BANK:OnEnable() Initialize() end

function BANK:OnDisable()
    if operation and operation.owner == BANK then
        StopRun(L["|cffff0000[CalCore]|r [%s] Operation stopped; unconfirmed allocations were kept."],
            PROPER)
    end
end

function BANK:RefreshProfile() end
