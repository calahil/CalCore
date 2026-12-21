-- US English Localization
local AceLocale = LibStub:GetLibrary("AceLocale-3.0")
local L = AceLocale:NewLocale("CalCore", "enUS", true)

L["Welcome to |cff0070deCalCore|r "] = true

--Config Text
L["A suite of leveling and profession tools."] = true
L["Debug Mode"] = true

--Util
L["|cff00ff00[CalCore]|r Error: parent frame not found"] = true

--Inventory Module
L["Inventory Module"] = true
L["Enable Inventory Module"] = true
L["|cff00ff00[CalCore]|r %s -> %s: %d"] = true
L["How many %s to %s"] = true
L["|T%d:14:14:0:0|t |c%s%s|r"] = true
L[" |cffffffff(%d)|r"] = true
L["%s?\n|cffaaaaaa(In bags: %d)|r"] = true
L["|cffff4444Clear All Allocations|r"] = true
L["|cff00ff00[CalCore]|r Cleared:"] = true
L["Inventory Allocations:"] = true
L["  |T%d:12:12:0:0|t |c%s%s|r"] = true
L["Auction"] = true
L["Bank / Warband"] = true
L["Vendor"] = true
L["Mail"] = true

--Inventory: Vendor Module
L["Vendor Module"] = true
L["Enable Vendor Module"] = true
L["|cffffcc00[CalCore]|r Another inventory operation is already running."] = true

--Trainer Module
L["CalCore Trainer Window"] = true
L["Trainer Module"] = true
L["Enable Trainer Module"] = true
L["%s Trainer Note Completed!"] = true
L["Go to a %s trainer"] = true
L["Go to a Cooking trainer"] = true
L["Go to a Fishing trainer"] = true
L["Go to a First Aid trainer"] = true
L["|cff00ff00[CalCore]|r Choose a primary/secondary profession first"] = true
L["Message"] = true
L["The message to be displayed when you get home."] = true
L["<Your Message>"] = true
L["Show on Screen"] = true
L["Whether to show the message on screen or in chat when you get home."] = true
L["You already added this Trainer note."] = true
L["%s Trainer Note Added"] = true
L["|cff00ff00[CalCore]|r %s is at %.1f, %.1f"] = true
L["|cff00ff00[CalCore]|r No matching trainer for %s in this city."] = true
L["You do not have enough money."] = true
L["You bought\n%s\navailable spells for:"] = true
L["Buy all\n%s\navailable spells?"] = true
L["There are no spells to learn."] = true
L["You just leveled up and have spells to learn! Do you want to set a reminder to see a trainer?"] = true
L["|cff00ff00[TrainerScraper]|r %s (%s): Scanned %d spells, added %d new unique entries."] = true
L["|cff00ff00[TrainerScraper]|r Starting spell dump from %s"] = true
L["You Are you sure you want to set a reminder?"] = true
L["Adding a reminder will popup an alert when you enter an area with an %s trainer."] = true
L["Adding a reminder will popup an alert when you enter an area with a %s trainer."] = true
L["TomTom waypoint support and map pin support"] = true
L["|cffeda55fLeft-Click|r to add a reminder to go to your %s trainer."] = true

--Minimap Config
L["Minimap"] = true
L["CalCore"] = true
L["|cffeda55fLeft-Click|r to toggle trainer window."] = true
L["|cffeda55fShift Left-Click|r to toggle crafting window."] = true
L["|cffeda55fShift Right-Click|r to open addon settings."] = true
L["|cffeda55fRight-Click|r to toggle farming window."] = true
L["You have changed zones!"] = true

--Crafting
L["CalCore Crafting Window"] = true
L["Crafting Module"] = true
L["Enable Crafting Module"] = true
L["Crafted %s (%d/%d)"] = true
L["You already added this Crafting task."] = true
L["Crafting Task Added!"] = true
L["Crafting Task Completed!"] = true
L["|cffffcc00[CalCore]|r Quantity input is unavailable for this recipe."] = true
L["|cffffcc00[CalCore]|r No crafts are currently available."] = true
L["|cffffcc00[CalCore]|r This task is missing a valid recipe ID or quantity."] = true
L["|cffffcc00[CalCore]|r Could not open that recipe. Check that you have learned it."] = true
L["|cffffcc00[CalCore]|r Select a recipe before adding it to the task list."] = true
L["|cffffcc00[CalCore]|r Quantity input is unavailable for this recipe."] = true
L["|cffffcc00[CalCore]|r Could not determine the craftable quantity."] = true
L["|cffffcc00[CalCore]|r No crafts are currently available."] = true
L["|cffffcc00[CalCore]|r Set quantity to %d; only that many crafts are currently available."] = true
L["|cffffcc00[CalCore]|r This task is missing a valid recipe ID or quantity."] = true
L["|cffffcc00[CalCore]|r Could not open that recipe. Check that you have learned it."] = true
L["|cffeda55fLeft-Click|r to craft item(s)."] = true
L["Queue"] = true
L["Farming suggestions for %s"] = true
L["%s: need %d more. Best observed: %s (%.1f/hour, %d found over %s in %d sessions)%s"] = true
L["No CalCore location history yet."] = true
L[" (provisional)"] = true
L["%s: need %d more. %s"] = true

--Farming
L["Farming Module"] = true
L["Enable Farming Module"] = true
L["Open Farming Window"] = true
L["Enable the Farming module to open its window."] = true
L["Use /cc farm to open the farming window."] = true
L["Unknown area"] = true
L["Unknown subzone"] = true
L["Item %d"] = true
L["Delete all farming history for %s?"] = true
L["CalCore Farming History"] = true
L["Tracked"] = true
L["Ignored"] = true
L["Session History"] = true
L["Session active: %s"] = true
L["Stop Session"] = true
L["No active farming session."] = true
L["Start Session"] = true
L["No items recorded yet. Start a session to collect loot."] = true
L["No tracked items yet. Start a session to collect loot."] = true
L["No ignored items."] = true
L["%s - %d total"] = true
L[" (session: %d)"] = true
L[" - ignored"] = true
L["Track"] = true
L["Ignore"] = true
L["Delete History"] = true
L["Right-click for item actions."] = true
L["%d total observed"] = true
L["%d observed without location"] = true
L["Tracking is ignored for this item."] = true
L["No location data recorded."] = true
L["Observed locations:"] = true
L["%s - %d items"] = true
L["%.1f/hour over %s in %d sessions"] = true
L["  %s: %d"] = true
L["  %.1f%%, %.1f%% (%d)"] = true
L["Approximate hotspots:"] = true
L["A farming session is already active."] = true
L["Farming session started."] = true
L["Farming session saved."] = true
L["No farming sessions recorded yet."] = true
L["%s | %s | %s | %d item types%s"] = true
L[" (interrupted)"] = true
L["Session %d"] = true
L["Started: %s"] = true
L["Duration: %s"] = true
L["Interrupted session"] = true
L["Locations:"] = true
L["%s / %s - %s"] = true
L["Items:"] = true
L["  and %d more"] = true

--Slash command setup
L["|cff0070deSNow|r "] = true
L["/sn |cff0070deconfig|r - open the config frame."] = true
L["/sn |cff0070delock|r - unlock/lock the frames."] = true
L["/sn |cff0070dereset|r - reset the frames."] = true
L["options"] = true
L["config"] = true
L["lock"] = true
L["unlock"] = true
L["Frames Unlocked"] = true
L["Frames Locked"] = true
L["reset"] = true
L["defaults"] = true
L["Command Unknown."] = true
L["Can not do that while in combat"] = true

--Talents
L["Talent Build Guide"] = true
L["Enable Talent Build Guide"] = true
L["Build"] = true
L["No builds available for this class."] = true
L["Unable to select that talent in the talent tree."] = true
L["Could not find talent background atlas: "] = true