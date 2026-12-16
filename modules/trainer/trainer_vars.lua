local CC, L, V, P, G = unpack(select(2, ...))

function CC:LoadTrainerVars()
    local GetProfessions = GetProfessions
    local GetProfessionInfo = GetProfessionInfo
    local prof1, prof2 = GetProfessions()

    local profession1 = prof1 and GetProfessionInfo(prof1)
    local profession2 = prof2 and GetProfessionInfo(prof2)
    CC.playerProf1 = profession1 and string.upper(profession1) or "DEFAULT1"
    CC.playerProf2 = profession2 and string.upper(profession2) or "DEFAULT2"

    CC.trainerButtons = {}

    local professionButtons = {}
    if profession1 then
        professionButtons[#professionButtons + 1] = {
            addon = "Blizzard_Professions",
            frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.PrimaryProfession1",
            memo = "",
            category = CC.playerProf1,
            offset = {-7, -7}
        }
    end
    if profession2 then
        professionButtons[#professionButtons + 1] = {
            addon = "Blizzard_Professions",
            frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.PrimaryProfession2",
            memo = "",
            category = CC.playerProf2,
            offset = {-7, -7}
        }
    end
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession1",
        memo = "",
        category = "COOKING",
        offset = {-7, -7}
    }
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession2",
        memo = "",
        category = "FISHING",
        offset = {-7, -7}
    }
    professionButtons[#professionButtons + 1] = {
        addon = "Blizzard_Professions",
        frame = "ProfessionsFrame.BookPage.ProfessionsContentFrame.SecondaryProfession3",
        memo = "",
        category = "FIRSTAID",
        offset = {-7, -7}
    }

    CC.blizzUI = {
        spells = {
            {
                addon = "Blizzard_PlayerSpells",
                frame = "PlayerSpellsFrame.SpellBookFrame",
                memo = "",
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
