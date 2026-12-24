local addonName, Engine = ...

---@class CC : AceAddon-3.0, AceConsole-3.0, AceEvent-3.0, AceTimer-3.0
---@field CopyTable fun(self: CC, currentTable: table|nil, defaultTable: table|nil): table
---@field Window fun(self: CC, name: string): table
---@field GetModule fun(self: CC, name: string, silent?: boolean): AceAddon-3.0|nil
local CC = LibStub("AceAddon-3.0"):NewAddon(addonName, "AceConsole-3.0",
    "AceEvent-3.0", "AceTimer-3.0")
CC.Frames = {}
CC.RegisteredModules = {}

local L = LibStub("AceLocale-3.0"):GetLocale(addonName, false)

local GetAddOnMetadata = C_AddOns.GetAddOnMetadata
local GetRealmName = GetRealmName
local UnitClass = UnitClass
local UnitName = UnitName
local UnitGUID = UnitGUID

CC.icons = {
    --[[ Professions ]]
    ["ALCHEMY"] = 136240, --[[ Trade_Alchemy ]]
    ["BLACKSMITHING"] = 136241, --[[ Trade_BlackSmithing ]]
    ["ENCHANTING"] = 136244, --[[ Trade_Engraving ]]
    ["ENGINEERING"] = 136243, --[[ Trade_Engineering ]]
    ["HERBALISM"] = 136246, --[[ Trade_Herbalism ]]
    ["LEATHERWORKING"] = 136247, --[[ Trade_LeatherWorking ]]
    ["MINING"] = 136248, --[[ Trade_Mining ]]
    ["SKINNING"] = 134366, --[[ INV_Misc_Pelt_Wolf_01 ]]
    ["TAILORING"] = 136249, --[[ Trade_Tailoring ]]
    ["COOKING"] = 133971, --[[ INV_Misc_Food_15 ]]
    ["FIRSTAID"] = 135966, --[[ Spell_Holy_SealOfSacrifice ]]
    ["FISHING"] = 136245, --[[ Trade_Fishing ]]
    ["LOCKPICKING"] = 136058, --[[ Spell_Nature_MoonKey ]]
    ["CAMPING"] = 135805, --[[ Spell_Fire_Fire (Forever Campfires) ]]

    --[[ Classes ]]
    ["CLASS"] = 132333, --[[ Ability_Warrior_BattleShout (Generic Class Trainer) ]]
    ["DRUID"] = 625999, --[[ ClassIcon_Druid ]]
    ["HUNTER"] = 626000, --[[ ClassIcon_Hunter ]]
    ["MAGE"] = 626001, --[[ ClassIcon_Mage ]]
    ["PALADIN"] = 626003, --[[ ClassIcon_Paladin ]]
    ["PRIEST"] = 626004, --[[ ClassIcon_Priest ]]
    ["ROGUE"] = 626005, --[[ ClassIcon_Rogue ]]
    ["SHAMAN"] = 626006, --[[ ClassIcon_Shaman ]]
    ["WARLOCK"] = 626007, --[[ ClassIcon_Warlock ]]
    ["WARRIOR"] = 626008, --[[ ClassIcon_Warrior ]]

    --[[ Fallback ]]
    ["DEFAULT"] = 134400 --[[ INV_Misc_QuestionMark ]]
}

StaticPopupDialogs["CALCORE_INFO_DIALOG"] = {
    text = "%s",
    button1 = OKAY,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3
}

CC.ver = GetAddOnMetadata(addonName, "Version")
CC.addonName = addonName
CC.icon = GetAddOnMetadata(addonName, "IconTexture")

CC.playerClass = select(2, UnitClass("player"))
CC.playerName = UnitName("player")
CC.playerRealm = GetRealmName()
CC.playerGUID = UnitGUID("player")

CC.DF = {}
CC.DF["profile"] = {
    debug = { enable = false },
    trainers = { enable = true, message = "Welcome Home!", showOnScreen = true },
    crafting = { enable = true },
    farming = { enable = true },
    talents = { enable = true },
    player = { prof1 = "", prof2 = "" },
    memos = {},
    tasks = {},
    vendor = { enable = true },
    mail = { enable = true },
    bank = { enable = true },
    auction = { enable = true },
    inventory = {
        enable = true,
        items = {}
    }
}

CC.DF["global"] = {
    minimap = { hide = false },
    farming = {
        schemaVersion = 1,
        nextSessionID = 1,
        sessions = {},
        activeSessionID = nil,
        ignoredItems = {},
        items = {},
        zones = {}
    },
    trainer_spells = {}
}

CC.privateVars = {}
CC.privateVars["profile"] = {} -- Defaults

CC.options = { name = addonName .. " " .. CC.ver, type = "group", args = {} }

Engine[1] = CC
Engine[2] = L
Engine[3] = CC.privateVars["profile"]
Engine[4] = CC.DF["profile"]
Engine[5] = CC.DF["global"]

_G[addonName] = Engine

CC.options.args = {
    descrip = {
        order = 0,
        type = "description",
        name = L["A suite of leveling and profession tools."]
    },
    h1 = { order = 4, type = "header", name = "" },
    debug = {
        order = 8,
        name = L["Debug Mode"],
        type = "toggle",
        get = function() return CC.db.profile.debug.enable end,
        set = function(info, value) CC.db.profile.debug.enable = value end
    }
}

function CC:RegisterModule(module)
    CC.RegisteredModules[#CC.RegisteredModules + 1] = module
end

function CC:OnInitialize()
    self.db = LibStub("AceDB-3.0"):New("CCDB", self.DF)
    self.charSettings = LibStub("AceDB-3.0"):New("CCPrivateDB",
        self.privateVars)
    self.private = self.charSettings.profile
    self.global = self.db.global

    self.db.RegisterCallback(self, "OnProfileChanged", "UpdateAll")
    self.db.RegisterCallback(self, "OnProfileCopied", "UpdateAll")
    self.db.RegisterCallback(self, "OnProfileReset", "UpdateAll")

    LibStub("AceConfig-3.0"):RegisterOptionsTable(addonName .. "_options",
        self.options)
    local profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)
    LibStub("AceConfig-3.0"):RegisterOptionsTable(addonName .. "_Profiles",
        profiles)
    self.Frames.optionsFrame =
        LibStub("AceConfigDialog-3.0"):AddToBlizOptions(
            addonName .. "_options", addonName)
    self.Frames.optionsFrame.profiles =
        LibStub("AceConfigDialog-3.0"):AddToBlizOptions(
            addonName .. "_Profiles", "Profiles", addonName)

    local LDB = LibStub("LibDataBroker-1.1")
    local LDBIcon = LibStub("LibDBIcon-1.0")
    local calCoreLDB = LDB:NewDataObject("CalCore", {
        type = "launcher",
        text = "CalCore",
        icon = "Interface\\AddOns\\CalCore\\Media\\icon",
        OnClick = function(self, button)
            if button == "LeftButton" then
                if IsShiftKeyDown() then
                    if not CC.db.profile.crafting.enable then
                        Settings.OpenToCategory(CC.Frames.optionsFrame.name)
                    else
                        if CC.Frames.craftingFrame:IsShown() then
                            CC.Frames.craftingFrame:Hide()
                        else
                            CC.Frames.craftingFrame:Show()
                            if not CC:IsMaximized(CC.Frames.craftingFrame) then
                                CC.Frames.craftingFrame.btn:Maximize()
                            end
                        end
                    end
                    return
                else
                    if not CC.db.profile.trainers.enable then
                        Settings.OpenToCategory(CC.Frames.optionsFrame.name)
                    else
                        if CC.Frames.trainerFrame:IsShown() then
                            CC.Frames.trainerFrame:Hide()
                        else
                            CC.Frames.trainerFrame:Show()
                            if not CC:IsMaximized(CC.Frames.trainerFrame) then
                                CC.Frames.trainerFrame.btn:Maximize()
                            end
                        end
                    end
                end
            elseif button == "RightButton" then
                if IsShiftKeyDown() then
                    Settings.OpenToCategory(CC.Frames.optionsFrame.name)
                else
                    if not CC.db.profile.farming.enable then
                        Settings.OpenToCategory(CC.Frames.optionsFrame.name)
                    else
                        if CC.Frames.farmingFrame:IsShown() then
                            CC.Frames.farmingFrame:Hide()
                        else
                            CC.Frames.farmingFrame:Show()
                        end
                    end
                end
            end
        end,
        OnTooltipShow = function(tooltip)
            tooltip:AddLine(L["CalCore"])
            tooltip:AddLine(" ")
            tooltip:AddLine(L["|cffeda55fLeft-Click|r to toggle trainer window."],
                1, 1, 1)
            tooltip:AddLine(L["|cffeda55fShift Left-Click|r to toggle crafting window."],
                1, 1, 1)
            tooltip:AddLine(
                L["|cffeda55fShift Right-Click|r to open addon settings."], 1, 1, 1)
            tooltip:AddLine(
                L["|cffeda55fRight-Click|r to toggle farming window."], 1, 1, 1)
        end
    })
    LDBIcon:Register("CalCore", calCoreLDB, self.db.global.minimap)

    for _, name in ipairs(CC.RegisteredModules) do
        local module = self:GetModule(name, true)
        if module then
            module:SetEnabledState(self.db.profile[name].enable)
        end
    end

    self:RegisterChatCommand("calcore", "SlashCommand")
    self:RegisterChatCommand("cc", "SlashCommand")
end

function CC:UpdateAll()
    self.global = self.db.global
    for _, name in ipairs({ "trainers", "crafting", "farming", "talents" }) do
        local module = self:GetModule(name, true)
        local enabled = self.db.profile[name].enable
        if module and module:IsEnabled() ~= enabled then
            if enabled then
                self:EnableModule(name)
            else
                self:DisableModule(name)
            end
        end

        if module and enabled and module.RefreshProfile then
            module:RefreshProfile()
        end
    end
end

function CC:SlashCommand(msg)
    local command = msg and msg:trim():lower() or ""
    if command == "" then
        Settings.OpenToCategory(CC.Frames.optionsFrame.name)
    elseif command == "farm" or command == "farming" then
        local module = self:GetModule("farming", true)
        if module and module:IsEnabled() then
            module:OpenWindow()
        else
            self:Print(L["Enable the Farming module to open its window."])
        end
    else
        CC:Print(L["Use /cc farm to open the farming window."])
    end
end
