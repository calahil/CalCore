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

function CC:GetRandomQuote()
    local blob = CC.QuoteBlob
    local offsets = CC.QuoteOffsets
    if not blob or not offsets or #offsets == 0 then
        return nil
    end

    local count = #offsets / 2
    local pick = math.random(count)
    local idx = (pick - 1) * 2 + 1

    return string.sub(blob, offsets[idx], offsets[idx + 1])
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

local PANEL_WIDTH = 500
local SLIDE_DURATION = 0.18
local ROW_HEIGHT = 48
local ROW_SPACING = 4
local ROW_STEP = ROW_HEIGHT + ROW_SPACING
local ROW_SIDE_PADDING = 4
local ROW_TOP_PADDING = 4

local function OnButtonEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.settings.title, 1, 0.82, 0)

    for _, v in ipairs(self.settings.text) do
        GameTooltip:AddLine(v)
    end
    local data = self:GetParent().data
    GameTooltip:AddLine(data.name)
    GameTooltip:Show()
end

local function OnButtonLeave(self) GameTooltip:Hide() end

local function CreateRow(parent)
    local row = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate,BackdropTemplate")

    row:SetHeight(ROW_HEIGHT)
    row:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })

    row:SetBackdropBorderColor(0.42, 0.22, 0.10, 1)
    row:RegisterForClicks("LeftButtonUp")
    row:SetHighlightTexture("vas-receipt-greenbg", --"Interface\\QuestFrame\\UI-QuestTitleHighlight",
        "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(36, 36)
    row.icon:SetPoint("LEFT", row, "LEFT", 12, 0)

    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.text:SetPoint("LEFT", row.icon, "RIGHT", 7, 0)
    row.text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.text:SetJustifyH("LEFT")

    row.btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    row.btn:SetSize(32, 32)
    row.btn:SetPoint("RIGHT", row, "RIGHT", -12, 0)
    row.btn:SetNormalTexture("128-RedButton-Delete")
    row.btn:SetHighlightTexture("128-RedButton-Delete-Highlight", "ADD")
    row.btn:SetPushedTexture("128-RedButton-Delete-Pressed")
    row.btn:SetScript("OnEnter", OnButtonEnter)
    row.btn:SetScript("OnLeave", OnButtonLeave)
    return row
end

function CC:PortraitScrollFrame(frame, settings, getData, onClickAction, mainButton)
    if not frame then return end
    if frame.CalCoreBlizzPanel then return frame.CalCoreBlizzPanel end

    local panel
    local RefreshBuildRows

    panel = CreateFrame("Frame", nil, frame, "PortraitFrameTemplate")
    frame.CalCoreBlizzPanel = panel

    panel:SetWidth(PANEL_WIDTH)
    panel:SetFrameStrata("DIALOG")

    local container = panel.PortraitContainer
    container:ClearAllPoints()
    container:SetSize(52, 52)
    container:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)

    local portrait = container.portrait
    portrait:ClearAllPoints()
    portrait:SetAllPoints(container)

    panel.PortraitContainer.portrait:SetAtlas(settings.portrait, true)
    local portrait = panel.PortraitContainer.portrait
    portrait:ClearAllPoints()
    portrait:SetSize(52, 52)
    portrait:SetPoint("CENTER", panel.PortraitContainer, "CENTER", -2, 4)

    local portraitBg = panel.PortraitContainer:CreateTexture(nil, "BACKGROUND")
    portraitBg:SetAllPoints(portrait)
    portraitBg:SetColorTexture(0.06, 0.06, 0.08, 0.95)
    portraitBg:AddMaskTexture(panel.PortraitContainer.CircleMask)

    panel.TitleContainer.TitleText:SetText(settings.title)

    local function SetPanelPosition(f, offset)
        f:ClearAllPoints()

        if frame:GetHeight() < 400 then
            f:SetHeight(450)
            f:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", 0, 0)
        else
            f:SetPoint("TOPLEFT", frame, "TOPRIGHT", 0, -20)
            f:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", offset, 0)
        end

        f.currentOffset = offset
    end

    local function SetPanelOpen(open)
        if not panel or panel.isOpen == open then return end

        local startOffset = panel.currentOffset or PANEL_WIDTH
        local targetOffset = open and 0 or PANEL_WIDTH
        local elapsed = 0

        panel.isOpen = open
        if open then
            panel:Show()
            RefreshBuildRows()
        end

        panel:SetScript("OnUpdate", function(self, delta)
            elapsed = elapsed + delta
            local progress = math.min(elapsed / SLIDE_DURATION, 1)
            local eased = progress * progress * (3 - 2 * progress)
            SetPanelPosition(self, startOffset +
                (targetOffset - startOffset) * eased)

            if progress >= 1 then
                self:SetScript("OnUpdate", nil)
                if not open then self:Hide() end
            end
        end)
    end

    panel.CloseButton:SetScript("OnClick", function()
        SetPanelOpen(false)
    end)
    panel.currentOffset = PANEL_WIDTH
    SetPanelPosition(panel, panel.currentOffset)
    panel:Hide()

    panel.quoteBoxBG = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    panel.quoteBoxBG:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        tile = true,
        tileSize = 32,
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    panel.quoteBoxBG:SetBackdropBorderColor(0.42, 0.22, 0.10, 1)
    panel.quoteBoxBG:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -58)
    panel.quoteBoxBG:SetWidth(PANEL_WIDTH * 0.62)
    panel.quoteBoxBG:SetHeight(80)

    panel.quoteBox = panel.quoteBoxBG:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.quoteBox:SetFontHeight(12)
    panel.quoteBox:SetPoint("TOPLEFT", panel.quoteBoxBG, "TOPLEFT", 4, -4)
    panel.quoteBox:SetWidth(panel.quoteBoxBG:GetWidth() - 8)
    panel.quoteBox:SetJustifyH("LEFT")
    panel.quoteBox:SetMaxLines(6)
    panel.quoteBox:SetWordWrap(true)
    panel.quoteBox:SetText(CC:GetRandomQuote())

    panel.btn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.btn:SetSize(70, 30)
    panel.btn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -18, -40)
    panel.btn:SetNormalTexture(settings.buttonUp)

    local normal = panel.btn:GetNormalTexture()
    normal:ClearAllPoints()
    normal:SetSize(settings.buttonSize.width, settings.buttonSize.height)
    normal:SetPoint("CENTER")

    panel.btn:SetScript("OnClick", function()
        mainButton()
        RefreshBuildRows()
    end)

    if settings.buildControls then
        settings.buildControls(panel, PANEL_WIDTH)
    end

    panel.scroll = CreateFrame(
        "ScrollFrame",
        nil,
        panel,
        "UIPanelScrollFrameTemplate,BackdropTemplate"
    )
    panel.scroll:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        tile = true,
        tileSize = 32,
    })
    panel.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -144)
    panel.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -30, 12)
    panel.content = CreateFrame("Frame", nil, panel.scroll)
    panel.content:SetSize(1, 1)
    panel.scroll:SetScrollChild(panel.content)
    panel.rows = {}
    panel.emptyText = panel.content:CreateFontString(nil, "OVERLAY",
        "GameFontHighlight")
    panel.emptyText:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 8, -8)
    panel.emptyText:SetPoint("TOPRIGHT", panel.content, "TOPRIGHT", -8, -8)
    panel.emptyText:SetJustifyH("LEFT")

    panel.scroll:SetScript("OnSizeChanged", function(_, width)
        panel.content:SetWidth(math.max(1, width - 2))
        for _, row in ipairs(panel.rows) do
            row:SetWidth(panel.content:GetWidth() - 2 * ROW_SIDE_PADDING)
        end
    end)

    panel:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        if self.isOpen then
            self.isOpen = false
            SetPanelPosition(self, -PANEL_WIDTH)
        end
    end)
    frame:HookScript("OnShow", function()
        SetPanelOpen(true)
        RefreshBuildRows()
    end)
    frame:HookScript("OnHide", function()
        if panel then
            panel.isOpen = false
            panel:SetScript("OnUpdate", nil)
            panel:Hide()
            SetPanelPosition(panel, -PANEL_WIDTH)
        end
    end)

    RefreshBuildRows = function()
        if not panel then return end

        local data = getData()
        local items = {}

        for k, v in pairs(data) do
            for _, value in pairs(v) do
                local name, _, _, _, _, _, _, _, _, texture = C_Item.GetItemInfo(k)
                items[#items + 1] = {
                    name = name,
                    itemID = k,
                    texture = texture,
                    qty = value
                }
            end
        end

        panel.emptyText:SetShown(#items == 0)
        if #items == 0 then
            panel.emptyText:SetText(settings.empty)
        end
        panel.content:SetHeight(math.max(1,
            #items * ROW_HEIGHT
            + math.max(0, #items - 1) * ROW_SPACING
            + (#items > 0 and ROW_TOP_PADDING or 0)))

        for index, item in ipairs(items) do
            local row = panel.rows[index]
            if not row then
                row = CreateRow(panel.content)
                if onClickAction then
                    row.btn:SetScript("OnClick", function(button, mouseButton, down)
                        if mouseButton == "LeftButton" then
                            onClickAction(button:GetParent().data)
                            RefreshBuildRows()
                        end
                    end)
                end

                row.btn.settings = {
                    title = settings.tooltipTitle,
                    text = settings.tooltipText
                }

                panel.rows[index] = row
            end
            row.data = item
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel.content, "TOPLEFT", ROW_SIDE_PADDING,
                -(ROW_TOP_PADDING + (index - 1) * ROW_STEP))
            row:SetWidth(math.max(1,
                panel.content:GetWidth() - 2 * ROW_SIDE_PADDING))
            local texture = items[index].texture
            row.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.text:SetText(tostring(items[index].qty) .. "x " .. items[index].name)
            row.text:SetTextColor(1, 0.82, 0)

            row:Show()
        end

        for index = #items + 1, #panel.rows do
            panel.rows[index]:Hide()
        end
    end

    if not CC.callbacks then
        CC.callbacks = {}
    end
    if not CC.callbacks[settings.event] then
        CC.callbacks[settings.event] = CreateFromMixins(CallbackRegistryMixin)
        CC.callbacks[settings.event]:OnLoad()
        CC.callbacks[settings.event]:SetUndefinedEventsAllowed(true)
    end

    CC.callbacks[settings.event]:RegisterCallback(settings.event, function(ownerID, newState)
        if newState == "ADDED" then
            RefreshBuildRows()
        elseif newState == "REMOVED" then
            RefreshBuildRows()
        end
    end)

    RefreshBuildRows()

    return panel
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
