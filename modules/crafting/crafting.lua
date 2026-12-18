local CC, L, V, P, G = unpack(select(2, ...))
local MODNAME = "crafting"
local TSM = CC:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

CC:RegisterModule(MODNAME)

local activeCraftTask
local activeCraftCount = 0
local activeCraftQty = 0
local pendingCrafts = {}
local queueBar
local queueSetupPending = false
local RECIPE_SELECTED_EVENT =
    "ProfessionsRecipeListMixin.Event.OnRecipeSelected"

CC.craftCount = 1

StaticPopupDialogs["CALCORE_FARM_ADVICE"] = {
    text = "%s",
    button1 = OKAY,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3
}

CC.options.args.crafting = {
        type = "group",
        name = L["Crafting Module"],
        args = {
            enable = {
                order = 0,
                type = "toggle",
                name = L["Enable Crafting Module"],
                get = function(info)
                    return CC.db.profile.crafting[info[#info]]
                end,
                set = function(info, value)
                    CC.db.profile.crafting[info[#info]] = value
                    if value then
                        CC:EnableModule(MODNAME)
                    else
                        CC:DisableModule(MODNAME)
                    end
                end
            }
        }
    }

local function InsertCraftTask(provider, task)
    local parentData = {
        isParent = task.isParent,
        category = task.category,
        itemID = task.itemID,
        recipeID = task.recipeID,
        craftQty = task.craftQty,
        subcategory = task.subcategory,
        memo = task.memo,
        ready = task.ready,
        craftReady = task.craftReady
    }
    local parentNode = provider:Insert(parentData)

    for _, reagent in ipairs(task.data or {}) do
        parentNode:Insert(reagent, parentNode)
    end
end

local function PurgeCraftTask(provider, task)
    local node = provider:FindElementDataByPredicate(
                     function(candidate)
            local data = candidate:GetData()
            return data.isParent and data.recipeID == task.recipeID
        end, false)

    if node then provider:Remove(node) end
end

local function AddCraftTask(struct)
    for i = #CC.db.profile.tasks, 1, -1 do
        if CC.db.profile.tasks[i].recipeID == struct.recipeID then
            StaticPopup_Show("CALCORE_INFO_DIALOG",
                             L["You already added this Crafting Task."])
            return
        end
    end

    CC.db.profile.tasks[#CC.db.profile.tasks + 1] = struct
    InsertCraftTask(CC.Frames.craftingFrame.db, struct)
    CC:Yell(L["Crafting Task Added!"])
end

local function RemoveCraftTask(struct)
    for i = #CC.db.profile.tasks, 1, -1 do
        if CC.db.profile.tasks[i].recipeID == struct.recipeID then
            table.remove(CC.db.profile.tasks, i)
        end
    end

    PurgeCraftTask(CC.Frames.craftingFrame.db, struct)
    CC:Yell(L["Crafting Task Completed!"])
end

local function GetSelectedRecipeDetails()
    if not (ProfessionsFrame and ProfessionsFrame:IsShown()) then return nil end

    local craftingPage = ProfessionsFrame.CraftingPage
    local schematicForm = craftingPage and craftingPage.SchematicForm
    local info = schematicForm and schematicForm:GetRecipeInfo()

    if not info or not info.recipeID then return nil end

    -- Pull the schematic containing all reagent slots and quantities
    local schematic = C_TradeSkillUI.GetRecipeSchematic(info.recipeID, false)
    if not schematic then return nil end

    local result = {
        recipeID = info.recipeID,
        recipeName = schematic.name or info.name or
            ("Recipe " .. info.recipeID),
        itemID = schematic.outputItemID,
        reagents = {}
    }

    for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
        -- Only include required basic reagents (skip optional/finishing slots)
        if slot.required and slot.reagents and #slot.reagents > 0 then
            -- For quality-tiered reagents, slot.reagents[1] is the base item
            local primaryReagent = slot.reagents[1]
            local itemID = primaryReagent.itemID
            local itemName = itemID and C_Item.GetItemNameByID(itemID) or
                             "Unknown Reagent"

            table.insert(result.reagents, {
                itemID = itemID,
                name = itemName,
                count = slot.quantityRequired or 1
            })
        end
    end

    return result
end

local function ShowFarmingSuggestions(details, craftQty)
    local farming = CC:GetModule("farming", true)
    if not farming or not farming:IsEnabled() then return end

    local lines = {}
    for _, reagent in ipairs(details.reagents) do
        if type(reagent.itemID) == "number" and reagent.itemID > 0 then
            local required = reagent.count * craftQty
            local owned = C_Item.GetItemCount(reagent.itemID, true, false, true) or
                         0
            local shortage = math.max(0, required - owned)
            if shortage > 0 then
                local best = farming:GetBestLocation(reagent.itemID)
                if best then
                    local provisional = best.provisional and
                                            L[" (provisional)"] or ""
                    lines[#lines + 1] = L["%s: need %d more. Best observed: %s (%.1f/hour, %d found over %s in %d sessions)%s"]:format(
                                            reagent.name, shortage,
                                            best.zoneName, best.perHour,
                                            best.count,
                                            SecondsToTime(best.observedSeconds),
                                            best.sessionCount, provisional)
                else
                    lines[#lines + 1] = L["%s: need %d more. %s"]:format(
                                            reagent.name, shortage,
                                            L["No CalCore location history yet."])
                end
            end
        end
    end

    if #lines > 0 then
        local title = L["Farming suggestions for %s"]:format(
                          details.recipeName)
        StaticPopup_Show("CALCORE_FARM_ADVICE",
                         title .. "\n\n" .. table.concat(lines, "\n"))
    end
end

local function SetupProfessionQueueControls()
    if not TSM:IsEnabled() then return end

    local parent = ProfessionsFrame and ProfessionsFrame.CraftingPage
    if not parent then return end
    if parent.CalCoreQueueBar then
        queueBar = parent.CalCoreQueueBar
        queueBar:Show()
        return
    end
    if not parent.CreateAllButton then
        if not parent.CalCoreQueueHooked then
            parent.CalCoreQueueHooked = true
            parent:HookScript("OnShow", function()
                if TSM:IsEnabled() then SetupProfessionQueueControls() end
            end)
        end
        return
    end

    local bar = CreateFrame("Frame", nil, parent)
    bar:SetSize(220, 26)
    -- Anchor above or beside the Craft / Create All buttons at the bottom-right 
    bar:SetPoint("BOTTOMLEFT", parent.CreateAllButton, "TOPLEFT", 10, 14)
    parent.CalCoreQueueBar = bar
    queueBar = bar

    -- 1. Decrement (-) Button
    local decBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    decBtn:SetSize(24, 22)
    decBtn:SetPoint("LEFT", bar, "LEFT", 0, 0)
    decBtn:SetText("-")

    -- 2. Manual Quantity Input Box
    local qtyBox = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
    qtyBox:SetSize(42, 22)
    qtyBox:SetPoint("LEFT", decBtn, "RIGHT", 6, 0)
    qtyBox:SetAutoFocus(false)
    qtyBox:SetNumeric(true)
    qtyBox:SetMaxLetters(4)
    qtyBox:SetJustifyH("CENTER")
    qtyBox:SetNumber(1)

    -- 3. Increment (+) Button
    local incBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    incBtn:SetSize(24, 22)
    incBtn:SetPoint("LEFT", qtyBox, "RIGHT", 6, 0)
    incBtn:SetText("+")

    -- 4. Add to Queue Button
    local queueBtn = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    queueBtn:SetSize(110, 22)
    queueBtn:SetPoint("LEFT", incBtn, "RIGHT", 6, 0)
    queueBtn:SetText(L["Queue"])

    -- Helper to safely read and clamp quantity
    local function GetQuantity()
        local val = tonumber(qtyBox:GetText()) or 1
        return math.max(1, math.min(9999, math.floor(val)))
    end

    local function SetQuantity(val)
        val = math.max(1, math.min(9999, math.floor(val)))
        qtyBox:SetNumber(val)
        qtyBox:ClearFocus()
    end

    -- Step Decrement (Shift-click steps by 5, normal click by 1)
    decBtn:SetScript("OnClick", function()
        local step = IsShiftKeyDown() and 5 or 1
        SetQuantity(GetQuantity() - step)
    end)

    -- Step Increment (Shift-click steps by 5, normal click by 1)
    incBtn:SetScript("OnClick", function()
        local step = IsShiftKeyDown() and 5 or 1
        SetQuantity(GetQuantity() + step)
    end)

    -- Manual Input Validation
    qtyBox:SetScript("OnEnterPressed",
                     function(self) SetQuantity(GetQuantity()) end)
    qtyBox:SetScript("OnEscapePressed",
                     function(self) SetQuantity(GetQuantity()) end)
    qtyBox:SetScript("OnEditFocusLost",
                     function(self) SetQuantity(GetQuantity()) end)

    -- Reset quantity to 1 whenever the player selects a different recipe
    EventRegistry:RegisterCallback(
        RECIPE_SELECTED_EVENT, function()
            if TSM:IsEnabled() then SetQuantity(1) end
        end, bar)

    -- Queue Button Click -> Pull recipe + multiply reagents by quantity
    queueBtn:SetScript("OnClick", function()
        if not TSM:IsEnabled() then return end

        local qty = GetQuantity()
        local details = GetSelectedRecipeDetails() -- From previous step
        if not details then
            print(L["CalCore: Select a recipe before adding it to the task list."])
            return
        end
        local mats = {}

        print(string.format("Queued %dx %s", qty, details.recipeName))
        for i, r in ipairs(details.reagents) do
            local totalNeeded = r.count * qty
            local collected = r.itemID and
                                  C_Item.GetItemCount(r.itemID, true, false,
                                                      true) or 0
            print(string.format("  - %dx %s (ID: %d)", totalNeeded, r.name,
                                r.itemID or 0))
            mats[i] = {
                ["name"] = r.name,
                ["itemID"] = r.itemID or 0,
                ["total"] = totalNeeded,
                ["unitsPerRecipe"] = r.count,
                ["collected"] = collected,
                ["shortage"] = math.max(0, totalNeeded - collected)
            }
        end
        local task = {
            ["memo"] = "" .. qty .. "x " .. details.recipeName,
            ["category"] = details.recipeName,
            ["itemID"] = details.itemID,
            ["recipeID"] = details.recipeID,
            ["craftQty"] = qty,
            ["subcategory"] = "CRAFT",
            ["isParent"] = true,
            ["ready"] = false,
            ["data"] = mats
        }
        AddCraftTask(task)
        ShowFarmingSuggestions(details, qty)
    end)

    bar:SetShown(TSM:IsEnabled())
end

local function RequestProfessionQueueControls()
    if queueBar then
        queueBar:SetShown(TSM:IsEnabled())
        return
    end
    if queueSetupPending then return end

    queueSetupPending = true
    EventUtil.ContinueOnAddOnLoaded("Blizzard_Professions", function()
        queueSetupPending = false
        SetupProfessionQueueControls()
    end)
end

local craftEvents = CreateFrame("Frame")
craftEvents:SetScript("OnEvent", function(_, _, unit, _, spellID)
    local task = activeCraftTask
    if not TSM:IsEnabled() or unit ~= "player" or not task or
        spellID ~= task.recipeID then
        return
    end

    activeCraftCount = activeCraftCount + 1

    if activeCraftCount >= activeCraftQty then
        activeCraftTask = nil
        activeCraftCount = 0
        activeCraftQty = 0
        RemoveCraftTask(task) -- already announces completion
    else
        local link = C_Spell.GetSpellLink(task.recipeID) or task.category
        print(("Crafted %s (%d/%d)"):format(link, activeCraftCount,
                                            activeCraftQty))
    end
end)

local function FinishPendingCraft(pending)
    if pending.done then return end

    pending.done = true
    EventRegistry:UnregisterCallback(RECIPE_SELECTED_EVENT, pending)
    pendingCrafts[pending] = nil
end

local function TryCraftPendingRecipe(pending)
    if pending.done or not TSM:IsEnabled() then return end

    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    if not page or not ProfessionsFrame:IsShown() then return end

    local form = page.SchematicForm
    local selectedRecipe = form and form:GetRecipeInfo()
    if not selectedRecipe or selectedRecipe.recipeID ~= pending.recipeID then
        return
    end

    FinishPendingCraft(pending)

    local quantityInput = page.CreateMultipleInputBox
    if not quantityInput or not quantityInput:IsShown() or
        not quantityInput:IsEnabled() then
        print(L["CalCore: Quantity input is unavailable for this recipe."])
        return
    end

    local requestedQty = math.floor(pending.craftQty)
    local maxQty = page:GetCraftableCount()
    if type(maxQty) ~= "number" then
        print(L["CalCore: Could not determine the craftable quantity."])
        return
    end
    local appliedQty = math.min(requestedQty, maxQty)

    if appliedQty < 1 then
        print(L["CalCore: No crafts are currently available."])
        return
    end

    quantityInput:SetValue(appliedQty)

    if appliedQty < requestedQty then
        print(
            (L["CalCore: Set quantity to %d; only that many crafts are currently available."]):format(
                appliedQty))
    end

    pending.data.craftReady = true

    local frame = CC.Frames.craftingFrame
    local node = frame.db:FindElementDataByPredicate(function(candidate)
        local data = candidate:GetData()
        return data.isParent and data.recipeID == pending.recipeID
    end, false)
    if node then node:GetData().craftReady = true end

    frame.scrollView:ForEachFrame(function(row)
        local data = row:GetData()
        if data.isParent and data.recipeID == pending.recipeID then
            row.CraftBtn:Show()
            return true
        end
    end)
end

local function CraftItem(data)
    if not TSM:IsEnabled() then return end

    if type(data.recipeID) ~= "number" or type(data.craftQty) ~= "number" or
        data.craftQty < 1 then
        print(L["CalCore: This task is missing a valid recipe ID or quantity."])
        return
    end

    local pending = {
        data = data,
        recipeID = data.recipeID,
        craftQty = math.floor(data.craftQty)
    }
    pendingCrafts[pending] = true

    EventRegistry:RegisterCallback(RECIPE_SELECTED_EVENT, function(owner)
        TryCraftPendingRecipe(owner)
    end, pending)

    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local form = page and page.SchematicForm
    local currentRecipe = form and form:GetRecipeInfo()

    if ProfessionsFrame and ProfessionsFrame:IsShown() and currentRecipe and
        currentRecipe.recipeID == pending.recipeID then
        TryCraftPendingRecipe(pending)
    elseif ProfessionsFrame and ProfessionsFrame:IsShown() then
        local recipeInfo = C_TradeSkillUI.GetRecipeInfo(pending.recipeID)
        if recipeInfo then
            page:SelectRecipe(recipeInfo)
        else
            C_TradeSkillUI.OpenRecipe(pending.recipeID)
        end
    else
        C_TradeSkillUI.OpenRecipe(pending.recipeID)
    end

    C_Timer.After(10, function()
        if pending.done then return end

        FinishPendingCraft(pending)
        print(
            L["CalCore: Could not open that recipe. Check that you have learned it."])
    end)
end

local function OnButtonEnter(self)
    if not self.tooltipTitle then return end

    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self.tooltipTitle, 1, 0.82, 0)

    if #self.tooltipText > 0 then
        for i, k in ipairs(self.tooltipText) do
            GameTooltip:AddLine(self.tooltipText[i], 1, 1, 1, true)
        end

    end

    GameTooltip:Show()
end

local function OnButtonLeave(self) GameTooltip:Hide() end

local function SetupWindow(frame)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", 344,0)
    frame.scrollView = CreateScrollBoxListTreeListView(20)
    frame.scrollView:SetElementExtent(28)

    frame.scrollView:SetElementInitializer("Button", function(row, node)
        local data = node:GetData()
        row:SetHeight(28)

        --[[ Create row widgets once when recycled ]]
        if not row.Initialized then
            row.Btn = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
            row.Btn:SetSize(22, 22)
            row.Btn:SetPoint("LEFT", 10, 0)
            row.Btn:SetText("-")

            row.Icon = row:CreateTexture(nil, "ARTWORK")
            row.Icon:SetSize(22, 22)
            row.Icon:SetPoint("LEFT", row.Btn, "RIGHT", 8, 0)

            row.Text = row:CreateFontString(nil, "OVERLAY",
                                            "GameFontBlackMedium")
            row.Text:SetWordWrap(true)
            row.Text:SetPoint("LEFT", row.Icon, "RIGHT", 8, 0)
            row.Text:SetPoint("RIGHT", -34, 0)
            row.Text:SetJustifyH("LEFT")

            row.CraftBtn = CreateFrame("Button", nil, row,
                                       "UIPanelButtonTemplate")
            row.CraftBtn:SetSize(44, 22)
            row.CraftBtn:SetPoint("RIGHT", row, "RIGHT", -42, 0)
            row.CraftBtn:SetText("Craft")

            row.Highlight = row:CreateTexture(nil, "HIGHLIGHT")
            row.Highlight:SetPoint("TOPLEFT", row.Text, "TOPLEFT", 0, 0)
            row.Highlight:SetPoint("BOTTOMRIGHT", row.Text, "BOTTOMRIGHT", 0, 0)
            row.Highlight:SetTexture(
                "Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row.Highlight:SetBlendMode("ADD")

            row.Initialized = true
        end

        --[[ Bind task data and local icon ]]
        local iconID = CC:GetTaskIcon(data)
        row.Icon:SetTexture(iconID)
        local pageIsOpenForTask = false
        if data.isParent then
            row.Btn:ClearAllPoints()
            row.Btn:SetPoint("LEFT", 10, 0)
            row.Btn:SetSize(22, 22)
            row.Btn:SetText(node:IsCollapsed() and "+" or "-")

            row.Btn:SetScript("OnClick", function()
                node:ToggleCollapsed()
                row.Btn:SetText(node:IsCollapsed() and "+" or "-")
            end)
            row.Btn:Show()

            row.Icon:ClearAllPoints()
            row.Icon:SetPoint("LEFT", row.Btn, "RIGHT", 8, 0)

            row.Text:SetTextColor(WHITE_FONT_COLOR:GetRGBA())
            row.Text:SetShadowColor(0, 0, 0, 0)
            row.Text:SetShadowOffset(0, 0)
            row.Text:SetText(data.category)

            row.CraftBtn:SetScript("OnClick", function(self, mouseButton)
                local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
                if not page or not ProfessionsFrame:IsShown() then
                    return
                end

                local form = page.SchematicForm
                local selectedRecipe = form and form:GetRecipeInfo()
                if not selectedRecipe or selectedRecipe.recipeID ~=
                    data.recipeID then return end

                activeCraftTask = data
                activeCraftCount = 0
                activeCraftQty = math.floor(data.craftQty)

                page:CreateInternal(data.recipeID, data.craftQty,
                                    form:GetCurrentRecipeLevel())

            end)
            local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
            local form = page and page.SchematicForm
            local selectedRecipe = form and form:GetRecipeInfo()

            pageIsOpenForTask = ProfessionsFrame ~= nil and
                                ProfessionsFrame:IsShown() and
                                selectedRecipe ~= nil and
                                selectedRecipe.recipeID == data.recipeID

            row:SetScript("OnClick",
                          function(self, mouseButton) CraftItem(data) end)

        else
            row.Btn:Hide()
            local indent = node:GetDepth() * 16
            row.Icon:ClearAllPoints()
            row.Icon:SetPoint("LEFT", 4 + indent, 0)

            row.CraftBtn:Hide()

            row.Text:SetShadowColor(0, 0, 0, 1)
            row.Text:SetShadowOffset(1, -2)
            row.Text:SetText(string.format("%d/%dx %s", data.collected,
                                           data.total, data.name))

            if data.collected >= data.total then
                row.Text:SetTextColor(GREEN_FONT_COLOR:GetRGBA())
            else
                row.Text:SetTextColor(RED_FONT_COLOR:GetRGBA())
            end
        end

        row.CraftBtn:SetShown(data.isParent and
                                  (data.craftReady == true or
                                      pageIsOpenForTask))

        row.tooltipTitle = CC.name
        row.tooltipText = {
            data.memo or data.name or "", " ",
            L["|cffeda55fLeft-Click|r to craft item(s)."]
        }
        row:SetScript("OnEnter", OnButtonEnter)
        row:SetScript("OnLeave", OnButtonLeave)
    end)

    ScrollUtil.InitScrollBoxListWithScrollBar(frame.scrollBox, frame.scrollBar,
                                              frame.scrollView)

    frame.db = CreateTreeDataProvider()

    if not CC.db.profile.tasks then CC.db.profile.tasks = {} end

    for _, task in ipairs(CC.db.profile.tasks) do InsertCraftTask(frame.db, task) end
    frame.scrollView:SetDataProvider(frame.db)
end

local function Initialize()
    if CC.Frames.craftingFrame then return end
    CC.Frames.craftingFrame = CC:Window(L["CalCore Crafting Window"], { width = 340, height = 300 })
    SetupWindow(CC.Frames.craftingFrame)
end

function TSM:OnEnable()
    Initialize()
    CC.Frames.craftingFrame:Show()
    craftEvents:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    RequestProfessionQueueControls()
end

function TSM:OnDisable()
    craftEvents:UnregisterAllEvents()
    if queueBar then queueBar:Hide() end
    if CC.Frames.craftingFrame then CC.Frames.craftingFrame:Hide() end

    activeCraftTask = nil
    activeCraftCount = 0
    activeCraftQty = 0
    for pending in pairs(pendingCrafts) do
        FinishPendingCraft(pending)
    end
end

function TSM:RefreshProfile()
    local frame = CC.Frames.craftingFrame
    if not frame or not frame.db then return end

    frame.db:Flush()
    for _, task in ipairs(CC.db.profile.tasks) do
        InsertCraftTask(frame.db, task)
    end
end
