-- US English Localization
local AceLocale = LibStub:GetLibrary("AceLocale-3.0")
local L = AceLocale:NewLocale("CalCore", "enUS", true)

L["Welcome to |cffff0000[CalCore]|r "] = true
L["|cffff0000[CalCore]|r"] = true
L["No items in database."] = true

--Config Text
L["A suite of leveling and profession tools."] = true
L["Debug Mode"] = true
L["%s Module"] = true
L["Enable %s Module"] = true
L["Inventory"] = true
L["Mail"] = true
L["Bank"] = true
L["Vendor"] = true
L["Farming"] = true
L["Mail"] = true
L["Talents"] = true
L["Trainers"] = true
L["Crafting"] = true

--Util
L["|cff00ff00[CalCore]|r Error: parent frame not found"] = true
L["Delete Mail allocations for:"] = true

--Inventory Module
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
L["%s List"] = true
L["|cffff0000[CalCore]|r [%s] Could not split item %d."] = true
L["|cffff0000[CalCore]|r [%s] Could not stage item %d."] = true
L["|cffffcc00[CalCore]|r [%s] Another inventory operation is already running."] = true
L["|cffff0000[CalCore]|r [%s] Operation needs an empty bag slot to split the stack."] = true
L["|cffff0000[CalCore]|r [%s] Operation timed out for item %d; allocation was kept."] = true
L["|cffff0000[CalCore]|r [%s] No unlocked stack found for item %d; allocation kept."] = true
L["|cffff0000[CalCore]|r [%s] Operation stopped; unconfirmed allocations were kept."] = true
L["|cff00ff00[CalCore]|r [%s] Queue complete."] = true

--Inventory: Vendor Module
L["Sell all the items in your Vendor list."] = true
L["Delete Vendor allocations for:"] = true
L["Your vendor queue is empty"] = true

--Inventory: Bank Module
L["Deposit all the items in your Bank list."] = true
L["Delete Bank allocations for:"] = true
L["Your bank queue is empty"] = true

--Inventory: Auction Module
L["Delete Auction allocations for:"] = true
L["Your auction queue is empty"] = true
L["|cffff0000[CalCore]|r [%s] Could not confirm posting item %d; allocation was kept."] = true

--Inventory: Mail Module
L["Default recipient"] = true
L["Do you want to mail the\n%s items\nin your Mail Queue?"] = true
L["|cffff0000[CalCore]|r Could not pick up item %d for mailing."] = true
L["|cffff0000[CalCore]|r Could not attach item %d."] = true
L["|cff00ff00[CalCore]|r No more allocated items to mail."] = true
L["|cffff0000[CalCore]|r Mail send timed out; this batch allocation was kept."] = true
L["CalCore Mail (%d items)"] = true
L["|cff00ff00[CalCore]|r Finished mailing allocated items."] = true
L["|cffffcc00[CalCore]|r No mailable stack remains for item %d; allocation kept."] = true
L["|cffff0000[CalCore]|r Mail needs an empty bag slot to split a stack."] = true
L["|cffff0000[CalCore]|r Mail stack split timed out; allocation was kept."] = true
L["|cffffcc00[CalCore]|r Remove existing mail attachments before sending allocated items."] = true
L["|cffffcc00[CalCore]|r Enter a recipient in the To field or set a default recipient."] = true
L["|cffffcc00[CalCore]|r No mailable allocated items found in bags."] = true
L["|cffff0000[CalCore]|r Mail send failed. Unconfirmed allocation was kept."] = true
L["|cffffcc00[CalCore]|r Mail operation stopped; unconfirmed allocation was kept."] = true
L["|cffffcc00[CalCore]|r Mail module disabled; unconfirmed allocation was kept."] = true
L["Your mail queue is empty"] = true

--Trainer Module
L["CalCore Trainer Window"] = true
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
L["You just leveled up and have spells to learn!\nDo you want to set a reminder to see a trainer?"] = true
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
L["Open Farming Window"] = true
L["|cffffcc00[CalCore]|r Enable the Farming module to open its window."] = true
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
L["|cffffcc00[CalCore]|r A farming session is already active."] = true
L["|cffffcc00[CalCore]|r Farming session started."] = true
L["|cffffcc00[CalCore]|r Farming session saved."] = true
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
L["Build"] = true
L["Talent Build Guide"] = true
L["No builds available for this class."] = true
L["|cffffcc00[CalCore]|r Unable to select that talent in the talent tree."] = true
L["|cffffcc00[CalCore]|r Could not find talent background atlas: "] = true