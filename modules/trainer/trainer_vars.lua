local CC, L, V, P, G = unpack(select(2, ...))

function CC:LoadTrainerVars()
    local GetProfessions = GetProfessions
    local GetProfessionInfo = GetProfessionInfo
    local prof1, prof2 = GetProfessions()

    local profession1 = prof1 and GetProfessionInfo(prof1)
    local profession2 = prof2 and GetProfessionInfo(prof2)
    local profName1 = profession1 and string.upper(profession1) or "DEFAULT"
    local profName2 = profession2 and string.upper(profession2) or "DEFAULT"

    CC.trainerButtons = {}

    CC.strings = {
        ["Spellbook"] = "Go to the " .. CC.playerClass .. " trainer",
        ["Profession1"] = profession1 and
            ("Go to your " .. profession1 .. " trainer") or
                "Choose a primary profession first",
        ["Profession2"] = profession2 and
            ("Go to your " .. profession2 .. " trainer") or
                "Choose a secondary profession first",
        ["Profession3"] = "Go to your Cooking trainer",
        ["Profession4"] = "Go to your Fishing trainer",
        ["Profession5"] = "Go to your First Aid trainer"

    }

    local professionButtons = {}
    if profession1 then
        professionButtons[#professionButtons + 1] = {
            addon = "Blizzard_Professions",
            frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.PrimaryProfession1",
            memo = CC.strings["Profession1"],
            category = profName1,
            offset = {-7, -7}
        }
    end
    if profession2 then
        professionButtons[#professionButtons + 1] = {
            addon = "Blizzard_Professions",
            frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.PrimaryProfession2",
            memo = CC.strings["Profession2"],
            category = profName2,
            offset = {-7, -7}
        }
    end
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession1",
        memo = CC.strings["Profession3"],
        category = "COOKING",
        offset = {-7, -7}
    }
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession2",
        memo = CC.strings["Profession4"],
        category = "FISHING",
        offset = {-7, -7}
    }
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession3",
        memo = CC.strings["Profession5"],
        category = "FIRSTAID",
        offset = {-7, -7}
    }

    CC.blizzUI = {
        spells = {
            {
                addon = "Blizzard_PlayerSpells",
                frame = "PlayerSpellsFrame.SpellBookFrame",
                memo = CC.strings["Spellbook"],
                category = CC.playerClass,
                offset = {-24, -72}
            }
        },
        professions = professionButtons
    }

    CC:LoadClassTrainers()
    CC:LoadProfTrainers()

    CC.varsLoaded = true
end
