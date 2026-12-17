local CC, L, V, P, G = unpack(select(2, ...))

function CC:LoadTrainerVars()
    local GetProfessions = GetProfessions
    local GetProfessionInfo = GetProfessionInfo
    local prof1, prof2 = GetProfessions()

    local profession1 = prof1 and GetProfessionInfo(prof1)
    local profession2 = prof2 and GetProfessionInfo(prof2)
    CC.playerProf1 = profession1 and string.upper(profession1) or "DEFAULT"
    CC.playerProf2 = profession2 and string.upper(profession2) or "DEFAULT"

    CC.trainerButtons = {}

    local prof1Memo
    if CC.playerProf1 == "DEFAULT" then
        prof1Memo = format(L["|cff00ff00[CalCore]|r Choose a primary/secondary profession first"])
    else
        prof1Memo = format(L["Go to a %s trainer"], CC.playerProf1)
    end

    local prof2Memo
    if CC.playerProf2 == "DEFAULT" then
        prof2Memo = format(L["|cff00ff00[CalCore]|r Choose a primary/secondary profession first"])
    else
        prof2Memo = format(L["Go to a %s trainer"], CC.playerProf2)
    end

    local firstaidMemo, fishingMemo, cookingMemo = L["|cff00ff00[CalCore]|r Choose a primary/secondary profession first"]

    local a = {}
    a[1], a[2], a[3], a[4], a[5], a[6], a[7] = GetProfessions()

    for i = 1, #a do
        if not a[i] == nil then
            local name = GetProfessionInfo(a[i])
            if name == "First Aid" then
                firstaidMemo = L["Go to a First Aid trainer"]
            elseif name == "Fishing" then
                fishingMemo = L["Go to a First Aid trainer"]
            elseif name == "Cooking" then
                cookingMemo = L["Go to a Cooking trainer"]
            end
        end
    end

    local professionButtons = {}
    if profession1 then
        professionButtons[#professionButtons + 1] = {
            addon = "Blizzard_Professions",
            frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.PrimaryProfession1",
            memo = prof1Memo,
            category = CC.playerProf1,
            offset = { -7, -7 }
        }
    end
    if profession2 then
        professionButtons[#professionButtons + 1] = {
            addon = "Blizzard_Professions",
            frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.PrimaryProfession2",
            memo = prof2Memo,
            category = CC.playerProf2,
            offset = { -7, -7 }
        }
    end
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession1",
        memo = cookingMemo,
        category = "COOKING",
        offset = { -7, -7 }
    }
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession2",
        memo = fishingMemo,
        category = "FISHING",
        offset = { -7, -7 }
    }
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession3",
        memo = firstaidMemo,
        category = "FIRSTAID",
        offset = { -7, -7 }
    }

    CC.blizzUI = {
        spells = {
            {
                addon = "Blizzard_PlayerSpells",
                frame = "PlayerSpellsFrame.SpellBookFrame",
                memo = format(L["Go to a %s trainer"], UnitClass("player")),
                category = CC.playerClass,
                offset = { -24, -72 }
            }
        },
        professions = professionButtons
    }

    CC:LoadClassTrainers()
    CC:LoadProfTrainers()

    CC.varsLoaded = true
end
