if not UnitClass("player") == "HUNTER" then return end

local CC, L, V, P, G = unpack(select(2, ...))
--local MODNAME = "hunter"
--local HUN = CC:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

--CC:RegisterModule(MODNAME)

local function GetAmmoBagEmptySlots()
    local maxBags = Constants.InventoryConstants.NumBagSlots or 4

    for bagID = 1, maxBags do
        local numFreeSlots, bagFamily = C_Container.GetContainerNumFreeSlots(bagID)
        if bagFamily and bit.band(bagFamily, 3) > 0 then
            local emptySlotIndices = C_Container.GetContainerFreeSlots(bagID)
            return bagID, numFreeSlots, emptySlotIndices
        end
    end

    return nil, 0, nil
end

local wasResting = nil
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_UPDATE_RESTING")

frame:SetScript("OnEvent", function(self, event)
    local isResting = IsResting()
    if event == "PLAYER_ENTERING_WORLD" then
        wasResting = isResting
        return
    end

    if event == "PLAYER_UPDATE_RESTING" then
        -- Only fire when transitioning from rested to un-rested
        if wasResting and not isResting then
            local ammoBagID, freeCount = GetAmmoBagEmptySlots()
            if ammoBagID and freeCount > 0 then
                local msg = string.format("Ammo bag has %d empty slots!", freeCount)
                RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"])
            end
        end
        wasResting = isResting
    end
end)
