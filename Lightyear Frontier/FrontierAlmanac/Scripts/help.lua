-- Frontier Almanac: the Help tab's words (0.12.0; copy review; Seeds Tab "To Make counts them too" stands only if the 0.12.0 run Q3 passes).
-- the tester: "write the help content and have copy review review it... it should be a
-- separate page in the menu bar"; "all user facing text needs to be ran through copy review".
-- copy review's wording (column names kept in the UI's own case: To fill, To make,
-- Seeds to replant, until his review of the existing labels). Each section: a one-line heading and a
-- short body that wraps. Keys are filled in by main.lua ({menu}, {panel}).
local M = {}

M.sections = {
    { head = "What the Almanac Does",
      body = "The Frontier Almanac reads your farm and shows what to water, what's ready to harvest and"
          .. " what to plant next. It only reads: your game and your save stay exactly as they are." },
    { head = "Keys",
      body = "{menu} opens and closes this menu, and Esc closes it too. {panel} shows or hides the side panel."
          .. " Away from your farm, it shows the panel for 10 seconds." },
    { head = "Side Panel",
      body = "It sits at the right of the screen while you play, with one row per patch: its crop, the"
          .. " yield on that soil, the days to harvest, and which rows still need water. Under it, Seeds to"
          .. " Replant lists the seeds you still need to make or splice for your next planting, with the same counts as the Seeds tab. Harvest days assume you water every day;"
          .. " a missed day adds one. The panel hides while a game menu is open"
          .. " and while you're away from your farm. Away from your farm, press {panel} to show it for 10 seconds." },
    { head = "Mound Card",
      body = "Look at a mound to see its crop, soil, harvest and water, what to plant next in its patch (Plant"
          .. " Next), and which crops get High Yield or Mutated on that soil. Only seeds you've discovered are listed. A Mutated crop's harvest"
          .. " gives its Mutated item as well as the normal one." },
    { head = "Seeds Tab",
      -- 0.11.10: copy review approved (option b + To Splice, the tester).
      -- 0.12.1: copy review (1-5 approved, 6 edited). The splicer clauses ("or are splicing", Being Spliced)
      -- stand only if the 0.12.1 run shows the Seed Splicer read working (copy review's condition, as A).
      -- 0.13.0 H1: copy review (ground seeds).
      body = "One row per crop: the seeds you carry, the seeds in storage, the seeds on the ground, and its mounds. To Fill is the"
          .. " seeds needed for the patches the Layout tab picks for that crop next; To Make is how many more seeds"
          .. " that takes. Spliced counts the spliced seeds you carry and store. On Ground counts every seed lying on the ground, spliced ones included. A spliced seed makes its crop Mutated even where the soil"
          .. " wouldn't, so To Splice counts the spliced seeds those patches could use, less the ones you have or are"
          .. " splicing. Being Spliced counts spliced seeds your Seed Splicers are still making."
          .. " Spliced seeds are optional: To Fill and To Make never count them. Extracting counts seeds your Seed"
          .. " Extractors are still making, and To Make counts them too. Crops Needed is how many crops to put in"
          .. " a Seed Extractor for To Make, at 2 seeds a crop. A Mutated crop makes 3, so you may need fewer."
          .. " Replants is how many times the seeds you have could replant that crop's next patches. Spliced seeds don't count." },
    { head = "Layout Tab",
      body = "Your farm drawn from above, how many patches to have, and what each patch grows next. After a harvest,"
          .. " a mound's soil becomes the type of the crop you just harvested, so each crop decides which"
          .. " crops get High Yield or Mutated there next. Each patch's next crop is the quickest-growing crop that"
          .. " gets your goal's bonus on its soil. If one of those crops hasn't been planted for about 10 in-game"
          .. " days, it goes first. Two patches can grow the same crop. Auto, Patches or"
          .. " Field sets how your farm is read; Auto picks for you. The recommended patch size is how many mounds"
          .. " your Seed Shooter locks on to, including any Lock-on Targets on it."
          -- 0.13.0 H2: copy review, his 0.12.2 sentence back; reverts with the headline if the lock-on is parked again.
          .. " Goal sets what the suggestions aim for: High Yield, Mutated or Deliveries. Deliveries plans patches"
          .. " for the crops the Delivery Cannon's next delivery asks for, less what you've put in, carry and store: Mutated"   -- 0.13.0 H3: copy review
          .. " where it still needs Mutated crops, High Yield where it needs more normal ones. Pick it if you want"
          .. " to progress. They're only suggestions: plant any size and layout you like." },   -- copy review
    { head = "Refresh",
      body = "On a big farm, the Layout tab catches up with changes by itself within about 15 seconds."
          .. " Refresh reads every mound at once instead." },
    { head = "Settings Tab",
      body = "Turn the side panel and the mound card on or off, and choose what the side panel shows. Your"
          .. " settings apply to all your saves." },
    { head = "Report a Bug and Request a Feature",
      body = "Report a Bug saves a report file, shows it in Explorer and opens the bug form on GitHub: drag"
          .. " the file into the form and press Create. Request a Feature opens the feature form. GitHub"
          .. " needs a free account." },
}

-- Fill the key names in.
function M.build(keys)
    local out = {}
    for _, s in ipairs(M.sections) do
        local body = s.body:gsub("{(%w+)}", function(k) return keys[k] or k end)
        out[#out + 1] = { head = s.head, body = body }
    end
    return out
end

return M
