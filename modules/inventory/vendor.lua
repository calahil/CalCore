local CC, L, V, P, G = unpack(select(2, ...))
local MODNAME = "vendor"
local INV = CC:GetModule("inventory")

local VEN = INV:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

INV:RegisterModule(MODNAME)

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

local function VendorItems()
     local vendorList = CC.db.profile.inventory.items
    if not vendorList or not next(vendorList) then
        return
    end

    for itemID, actions in pairs(vendorList) do
        local qtyToSell = actions["VENDOR"]
        local numericID = tonumber(itemID)

        if numericID and qtyToSell and qtyToSell > 0 then
            print(format("ItemID: %d Count Pre-Sell: %d", numericID, qtyToSell))
            local count = CalCoreVendorButtonMixin:SellItemByID(numericID, qtyToSell)
            print(format("ItemID: %d Count: %d", numericID, count))

            if count > 0 then
                actions["VENDOR"] = nil
                if not next(actions) then
                    vendorList[itemID] = nil
                end
            end
        end
    end

    CalCoreVendorButtonMixin:UpdateState(vendorList)
end

hooksecurefunc(C_MerchantFrame, "SellAllJunkItems", function()
    VendorItems()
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
    self:UpdateState(CC.db.profile.inventory.items)
end

function CalCoreVendorButtonMixin:OnHide()
    self:UnregisterEvent("BAG_UPDATE_DELAYED")
    self:UnregisterEvent("MERCHANT_UPDATE")
end

function CalCoreVendorButtonMixin:OnEvent()
    self:UpdateState(CC.db.profile.inventory.items)
end

function CalCoreVendorButtonMixin:OnClick(mouseButton, down)
    VendorItems()
    if MerchantFrame and MerchantFrame.SellAllJunkItems then
        C_MerchantFrame.SellAllJunkItems()
    end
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

    VEN.button:SetEnabled(isEnabled)

    VEN.button.Icon:SetDesaturated(not isEnabled)
    VEN.button.Icon:SetAlpha(isEnabled and 1.0 or 0.5)
end

-- 2. Instantiate and apply the mixin once MerchantFrame is ready
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self)
    if MerchantFrame then
        local btn = CreateFrame("Button", "CalCoreVendorButtonMixin", MerchantFrame, "UIPanelButtonTemplate")
        Mixin(btn, CalCoreVendorButtonMixin)
        VEN.button = btn

        btn:OnLoad()
    end
    self:UnregisterEvent("PLAYER_LOGIN")
end)

local function Initialize()
    if not CC.db.profile.vendor then
        CC.db.profile.vendor = {}
    end
end

function VEN:OnEnable() Initialize() end

function VEN:OnDisable() end

function VEN:RefreshProfile() end