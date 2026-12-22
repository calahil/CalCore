local CC, L, V, P, G = unpack(select(2, ...))
---------------------
-- Table Functions --
---------------------
function CC:CopyTable(currentTable, defaultTable)
    if type(currentTable) ~= "table" then currentTable = {} end

    if type(defaultTable) == "table" then
        for option, value in pairs(defaultTable) do
            if type(value) == "table" then
                value = self:CopyTable(currentTable[option], value)
            end

            currentTable[option] = value
        end
    end

    return currentTable
end

function CC:tcount(table)
    local n = 0
    for _ in pairs(table) do n = n + 1 end
    return n
end

-- tremovebyval: remove a table row given its value
function CC:tremovebyval(tab, val)
    local counter = 1
    for k, v in pairs(tab) do
        if k == val then
            table.remove(tab, counter)
            return true
        end
        counter = counter + 1
    end
    return false
end

function CC:CheckTable(t, val)
    for i, v in ipairs(t) do if v == val then return true end end
    return false
end

-----------
-- Icons --
-----------
local GetItemIconByID = C_Item.GetItemIconByID

function CC:GetTaskIcon(struct)
    if struct.category == "CLASS" then
        if CC.playerClass then
            return CC.icons[CC.playerClass] or CC.icons["CLASS"]
        end
    end

    if type(struct.itemID) == "number" and struct.itemID > 0 then
        return GetItemIconByID(struct.itemID) or CC.icons["DEFAULT"]
    end
    return CC.icons[struct.category] or CC.icons["DEFAULT"]
end

----------
-- Math --
----------
function CC:IsEven(n) return n % 2 == 0 end

----------
-- Yell --
----------

function CC:Yell(msg)
    if CC.db.profile.trainers.showOnScreen then
        UIErrorsFrame:AddMessage(msg, 1, 1, 1)
    else
        self:Print(msg)
    end
end

function CC:ShowLocalRaidWarning(msg)
    local info = ChatTypeInfo["RAID_WARNING"] or { r = 1.0, g = 0.28, b = 0.04 }
    RaidNotice_AddMessage(RaidWarningFrame, msg, info)
    PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
end

local combatQueue = {}
local combatFrame = CreateFrame("Frame")
combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

combatFrame:SetScript("OnEvent", function()
    for i = 1, #combatQueue do
        combatQueue[i]()
    end
    wipe(combatQueue)
end)

function CC:RunAfterCombat(func)
    if InCombatLockdown() then
        table.insert(combatQueue, func)
    else
        func()
    end
end

---------------------
-- Frame Functions --
---------------------
local MinimizedSize = 40
function CC:IsMaximized(frame) return frame:GetHeight() > MinimizedSize end

function CC:MinMax(f, max)
    if max == nil then
        max = false
    end
    local minMax = CC:IsMaximized(f)

    if minMax then
        if max then
            f.btn:Maximize()
        else
            f.btn:Minimize()
        end
    else
        if max then
            f.btn:Maximize()
        else
            f.btn:Minimize()
        end
    end
end

function CC:BaseFrame(name, size)
    local f =
        CreateFrame("Frame", name, UIParent, "BasicFrameTemplateWithInset")
    f.DefaultSize = { width = size.width, height = size.height }
    f:SetSize(f.DefaultSize.width, MinimizedSize)
    f:SetPoint("TOPLEFT")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetFrameStrata("DIALOG")
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self, button) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f.CloseButton:SetSize(20, 20)
    f.CloseButton:SetPoint("TOPRIGHT", -3, -1)
    f.TitleText:SetText(name)
    f.CustomFrames = {}

    if f.Bg then f.Bg:SetAlpha(0.5) end
    if f.InsetBg then
        f.InsetBg:SetColorTexture(0, 0, 0, 0.5)
        f.InsetBg:SetAlpha(0.5)
    end

    local bodyRegions = {
        "Bg", "InsetBg", "LeftBorder", "RightBorder", "BottomBorder",
        "BotLeftCorner", "BotRightCorner", "InsetBorderTop",
        "InsetBorderBottom", "InsetBorderLeft", "InsetBorderRight",
        "InsetBorderTopLeft", "InsetBorderTopRight", "InsetBorderBottomLeft",
        "InsetBorderBottomRight", "TopTileStreaks", "TopBorder",
        "TopRightCorner", "TopLeftCorner"
    }

    local function SetBodyShown(shown)
        for _, key in ipairs(bodyRegions) do
            local region = f[key]
            if region then
                if shown then
                    region:Show()
                else
                    region:Hide()
                end
            end
        end
    end

    f.btn = CreateFrame("Frame", nil, f,
        "MaximizeMinimizeButtonFrameTemplate")

    f.btn:SetSize(20, 20)
    f.btn:SetPoint("RIGHT", f.CloseButton, "LEFT", -3, 0)
    f.btn:SetOnMaximizedCallback(function(self)
        local f = self:GetParent()
        if not f then
            print(L["|cffffcc00[CalCore]|r Error: parent frame not found"])
            return
        end

        for i, v in ipairs(f.CustomFrames) do
            v:Show()
        end
        SetBodyShown(true)
        f:SetSize(f.DefaultSize.width, f.DefaultSize.height)
    end)
    f.btn:SetOnMinimizedCallback(function(self)
        local f = self:GetParent()
        if not f then
            print(L["|cffffcc00[CalCore]|r Error: parent frame not found"])
            return
        end

        for i, v in ipairs(f.CustomFrames) do
            v:Hide()
        end
        SetBodyShown(false)
        f:SetSize(f.DefaultSize.width, MinimizedSize)
    end)

    CC:MinMax(f)

    return f
end

function CC:Window(name, size)
    --[[ Main Frame ]]
    local f = CC:BaseFrame(name, size)
    local inset = f

    --[[ Scroll Box ]]
    f.scrollBox = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
    f.scrollBox:SetPoint("TOPLEFT", inset, "TOPLEFT", 0, -52)
    f.scrollBox:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", 0, 8)

    f.CustomFrames[#f.CustomFrames + 1] = f.scrollBox

    --[[ Scroll Bar ]]
    f.scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
    f.scrollBar:SetPoint("TOPLEFT", f.scrollBox, "TOPRIGHT", -22, 26)
    f.scrollBar:SetPoint("BOTTOMLEFT", f.scrollBox, "BOTTOMRIGHT", -22, 0)

    f.CustomFrames[#f.CustomFrames + 1] = f.scrollBar

    CC:MinMax(f)

    return f
end
