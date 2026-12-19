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
                return CC.db.profile.vendor[info[#info]]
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

local activeRun
local pendingSale
local operation
local ProcessNextSale

local function UpdateButtonState()
    if VEN.button then
        VEN.button:UpdateState(CC.db.profile.inventory.items)
    end
end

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

    print(format("ItemID: %d Sale confirmed: %d", sale.itemID, sale.amount))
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
                "Vendor sale timed out for item %d; allocation was kept.", sale.itemID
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
                "Vendor sale timed out for item %d; allocation was kept.",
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
        StopRun("Vendor sale needs an empty bag slot to split the stack.")
        return
    end

    sale.bag = emptyBag
    sale.slot = emptySlot

    C_Container.SplitContainerItem(bagID, slot, amount)
    if not GetCursorInfo() then
        StopRun(format("Could not split item %d.", sale.itemID))
        return
    end

    C_Container.PickupContainerItem(emptyBag, emptySlot)
    if GetCursorInfo() then
        C_Container.PickupContainerItem(bagID, slot)
        StopRun(format("Could not stage item %d for sale.", sale.itemID))
    end
end

ProcessNextSale = function()
    if pendingSale or not activeRun or not INV:IsCurrentOperation(operation) then
        return
    end

    while activeRun do
        local entry = activeRun.entries[activeRun.index]
        if not entry then
            StopRun("|cff00ff00[CalCore]|r Vendor queue complete.")
            return
        end

        if entry.remaining <= 0 then
            activeRun.index = activeRun.index + 1
        else
            local bagID, slot, info = INV:FindItemStack(entry.itemID)
            if not bagID then
                print(format(
                    "No unlocked stack found for item %d; allocation kept.",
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

    local op, reason = INV:BeginOperation(VEN)
    if not op then
        print("|cffffcc00[CalCore]|r Another inventory operation is already running.")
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

function VEN:OnDisable()
    if operation and operation.owner == VEN then
        StopRun("Vendor operation stopped; unconfirmed allocations were kept.")
    end
end

function VEN:RefreshProfile() end
