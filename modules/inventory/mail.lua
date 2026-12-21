local CC, L = unpack(select(2, ...))
local MODNAME = "mail"
local INV = CC:GetModule("inventory")
local MAIL = INV:NewModule(MODNAME, "AceEvent-3.0")

INV:RegisterModule(MODNAME)

local MAX_ATTACHMENTS = ATTACHMENTS_MAX_SEND or 12

CC.options.args.inventory.args.mail = {
    type = "group",
    name = "Mail Module",
    args = {
        enable = {
            order = 0,
            type = "toggle",
            name = "Enable Mail Module",
            get = function(info)
                return CC.db.profile.mail[info[#info]]
            end,
            set = function(info, value)
                CC.db.profile.mail[info[#info]] = value
                if value then
                    INV:EnableModule(MODNAME)
                else
                    INV:DisableModule(MODNAME)
                end
            end,
        },
        recipient = {
            order = 1,
            type = "input",
            name = "Default recipient",
            get = function(info)
                return CC.db.profile.mail[info[#info]] or ""
            end,
            set = function(info, value)
                CC.db.profile.mail[info[#info]] = strtrim(value or "")
            end,
        },
    },
}

StaticPopupDialogs["CALCORE_MAIL"] = {
    text = "Do you want to mail the\n%s items\nin your Mail Queue?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(self, data, data2)
        MAIL:StartSending()
    end,
    OnCancel = function(self, data, reason)
        if reason == "clicked" then return end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3 -- Helps prevent UI taint with Blizzard popups
}

local function GetAttachedCount()
    local count = 0
    for index = 1, MAX_ATTACHMENTS do
        if GetSendMailItem(index) then
            count = count + 1
        end
    end
    return count
end

function MAIL:GetRecipient()
    if SendMailNameEditBox then
        local text = strtrim(SendMailNameEditBox:GetText() or "")
        if text ~= "" then
            return text
        end
    end

    local fallback = CC.db.profile.mail.recipient
    fallback = fallback and strtrim(fallback) or ""
    return fallback ~= "" and fallback or nil
end

function MAIL:IsMailableSlot(bagID, slot)
    local info = C_Container.GetContainerItemInfo(bagID, slot)
    if not info or info.isLocked then
        return false
    end

    local location = ItemLocation:CreateFromBagAndSlot(bagID, slot)
    if C_Item.DoesItemExist(location) and C_Item.IsBound(location) then
        return false
    end

    return true, info
end

function MAIL:GetMailableCount(itemID)
    local total = 0

    for bagID = 0, INV:GetMaxBagID() do
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            local mailable, info = self:IsMailableSlot(bagID, slot)
            if mailable and info.itemID == itemID then
                total = total + (info.stackCount or 0)
            end
        end
    end

    return total
end

function MAIL:FindMailableStack(itemID)
    for bagID = 0, INV:GetMaxBagID() do
        for slot = 1, C_Container.GetContainerNumSlots(bagID) do
            local mailable, info = self:IsMailableSlot(bagID, slot)
            if mailable and info.itemID == itemID then
                return bagID, slot, info
            end
        end
    end
end

function MAIL:BuildQueue()
    local entries = {}

    for key, actions in pairs(CC.db.profile.inventory.items or {}) do
        local itemID = tonumber(key)
        local allocated = itemID and INV:GetAllocation(itemID, "MAIL") or 0

        if itemID and allocated > 0 then
            local available = self:GetMailableCount(itemID)
            local amount = math.min(allocated, available)
            if amount > 0 then
                entries[#entries + 1] = {
                    itemID = itemID,
                    remaining = amount,
                }
            end
        end
    end

    table.sort(entries, function(a, b)
        return a.itemID < b.itemID
    end)

    return entries
end

function MAIL:ArmTimeout(seconds, message)
    local operation = self.operation
    INV:ArmOperationTimeout(operation, seconds, function()
        if self.operation == operation then
            self:Abort(message)
        end
    end)
end

function MAIL:Finish()
    local operation = self.operation

    self.operation = nil
    self.entries = nil
    self.entryIndex = nil
    self.batch = nil
    self.pendingSplit = nil
    self.phase = nil

    if operation then
        INV:EndOperation(operation)
    end

    self:UpdateButtonState()
end

function MAIL:Abort(message)
    if not self.operation then
        return
    end

    self.pendingSplit = nil
    self:Finish()

    if message then
        print(message)
    end
end

function MAIL:AttachStack(bagID, slot, itemID, amount)
    local before = GetAttachedCount()

    C_Container.PickupContainerItem(bagID, slot)
    if not GetCursorInfo() then
        self:Abort(format("|cffff0000[CalCore]|r Could not pick up item %d for mailing.", itemID))
        return false
    end

    ClickSendMailItemButton()
    ClearCursor()

    if GetAttachedCount() ~= before + 1 then
        self:Abort(format("|cffff0000[CalCore]|r Could not attach item %d.", itemID))
        return false
    end

    self.batch[#self.batch + 1] = {
        itemID = itemID,
        amount = amount,
    }

    local entry = self.entries[self.entryIndex]
    entry.remaining = entry.remaining - amount
    return true
end

function MAIL:SendBatch()
    if #self.batch == 0 then
        self:Finish()
        print("|cff00ff00[CalCore]|r No more allocated items to mail.")
        return
    end

    self.phase = "awaiting-send"
    self:ArmTimeout(60, "|cffff0000[CalCore]|r Mail send timed out; this batch allocation was kept.")

    SendMail(self.recipient, format("CalCore Mail (%d items)", #self.batch), "")
end

function MAIL:ProcessQueue()
    if not self.operation or not INV:IsCurrentOperation(self.operation) then
        return
    end

    if self.pendingSplit or self.phase == "awaiting-send" then
        return
    end

    while true do
        if #self.batch >= MAX_ATTACHMENTS then
            self:SendBatch()
            return
        end

        local entry = self.entries[self.entryIndex]
        if not entry then
            if #self.batch > 0 then
                self:SendBatch()
            else
                self:Finish()
                print("|cff00ff00[CalCore]|r Finished mailing allocated items.")
            end
            return
        end

        if entry.remaining <= 0 then
            self.entryIndex = self.entryIndex + 1
        else
            local bagID, slot, info = self:FindMailableStack(entry.itemID)
            if not bagID then
                print(format(
                    "|cffffcc00[CalCore]|r No mailable stack remains for item %d; allocation kept.",
                    entry.itemID
                ))
                entry.remaining = 0
                self.entryIndex = self.entryIndex + 1
            else
                local amount = math.min(info.stackCount, entry.remaining)
                if amount == info.stackCount then
                    if not self:AttachStack(bagID, slot, entry.itemID, amount) then
                        return
                    end
                else
                    local emptyBag, emptySlot = INV:FindEmptyBagSlot()
                    if not emptyBag then
                        self:Abort("|cffff0000[CalCore]|r Mail needs an empty bag slot to split a stack.")
                        return
                    end

                    self.pendingSplit = {
                        bag = emptyBag,
                        slot = emptySlot,
                        itemID = entry.itemID,
                        amount = amount,
                        sourceBag = bagID,
                        sourceSlot = slot,
                    }

                    self:ArmTimeout(15, "|cffff0000[CalCore]|r Mail stack split timed out; allocation was kept.")
                    C_Container.SplitContainerItem(bagID, slot, amount)

                    if not GetCursorInfo() then
                        self:Abort(format("|cffff0000[CalCore]|r Could not split item %d.", entry.itemID))
                        return
                    end

                    C_Container.PickupContainerItem(emptyBag, emptySlot)
                    if GetCursorInfo() then
                        C_Container.PickupContainerItem(bagID, slot)
                        self:Abort(format("|cffff0000[CalCore]|r Could not stage item %d.", entry.itemID))
                    end
                    return
                end
            end
        end
    end
end

function MAIL:OnBagUpdateDelayed()
    if self.pendingSplit then
        local split = self.pendingSplit
        local info = C_Container.GetContainerItemInfo(split.bag, split.slot)

        if not info
            or info.itemID ~= split.itemID
            or info.stackCount ~= split.amount
            or info.isLocked
        then
            return
        end

        self.pendingSplit = nil
        INV:ClearOperationTimeout(self.operation)

        if self:AttachStack(split.bag, split.slot, split.itemID, split.amount) then
            self:ProcessQueue()
        end
    else
        self:UpdateButtonState()
    end
end

function MAIL:StartSending()
    if self.operation then
        return
    end

    if GetAttachedCount() > 0 then
        print("|cffffcc00[CalCore]|r Remove existing mail attachments before sending allocated items.")
        return
    end

    local recipient = self:GetRecipient()
    if not recipient then
        print("|cffffcc00[CalCore]|r Enter a recipient in the To field or set a default recipient.")
        return
    end

    local entries = self:BuildQueue()
    if #entries == 0 then
        print("|cffffcc00[CalCore]|r No mailable allocated items found in bags.")
        return
    end

    local operation, reason = INV:BeginOperation(self)
    if not operation then
        print("|cffffcc00[CalCore]|r Another inventory operation is already running.")
        return
    end

    self.operation = operation
    self.recipient = recipient
    self.entries = entries
    self.entryIndex = 1
    self.batch = {}
    self.phase = "attaching"

    self:ProcessQueue()
end

function MAIL:OnMailSendSuccess()
    if not self.operation or self.phase ~= "awaiting-send" then
        return
    end

    INV:ClearOperationTimeout(self.operation)

    for _, attachment in ipairs(self.batch) do
        INV:ConsumeAllocation(attachment.itemID, "MAIL", attachment.amount)
    end

    self.batch = {}
    self.phase = "attaching"
    self:UpdateButtonState()

    local operation = self.operation
    C_Timer.After(0.15, function()
        if INV:IsCurrentOperation(operation) then
            MAIL:ProcessQueue()
        end
    end)
end

function MAIL:OnMailFailed()
    if self.operation and self.phase == "awaiting-send" then
        self:Abort("|cffff0000[CalCore]|r Mail send failed. Unconfirmed allocation was kept.")
    end
end

function MAIL:OnMailClosed()
    if self.operation then
        self:Abort("|cffffcc00[CalCore]|r Mail operation stopped; unconfirmed allocation was kept.")
    end
end

function MAIL:OnEnable()
    CC.db.profile.mail = CC.db.profile.mail or { enable = true, recipient = "" }

    self:RegisterEvent("MAIL_SHOW", "OnMailShow")
    self:RegisterEvent("MAIL_CLOSED", "OnMailClosed")
    self:RegisterEvent("MAIL_SEND_SUCCESS", "OnMailSendSuccess")
    self:RegisterEvent("MAIL_FAILED", "OnMailFailed")
    self:RegisterEvent("BAG_UPDATE_DELAYED", "OnBagUpdateDelayed")
end

function MAIL:OnDisable()
    if self.operation then
        self:Abort("|cffffcc00[CalCore]|r Mail module disabled; unconfirmed allocation was kept.")
    end
end

function MAIL:OnMailShow()

    local counts = INV:GetAllocationCounts()
    if counts.MAIL > 0 then
        StaticPopup_Show("CALCORE_MAIL", tostring(counts.MAIL))
    end
end