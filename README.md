# EyeKneed

> **All rights reserved.** You may install EyeKneed and use it for your own play. Copying, changing or reusing its code, designs, artwork or texts, or uploading it anywhere else, is not allowed without written permission. See [LICENSE](LICENSE). Parts made by others stay under their own licences, listed there.

A World of Warcraft: Forever addon - one button for "I need...": repairs, food and water, an innkeeper,
a flight master, your trainers, profession trainers, anvils, forges and more. EverArrow leads you there
(the way round walls and up stairs, flights, boats, hearthstone, the arrow and the map line) - it ships in
EyeKneed's package (`.pkgmeta` externals: github.com/foreverfraddons/EverArrow, main) and EyeKneed needs it
(`## Dependencies: EverArrow`). Needs ForeverDB (a CurseForge
required dependency).

CurseForge project 1857650. Every push to `main` that changes `EyeKneed/` is released automatically, as a full release
(see `.github/workflows/release.yml`; needs the `CF_API_KEY` secret).

Farming: a route's start window has an amount for each thing you gather on it (its own -/+ each). The farm
list (`/eyekneed farm`, the pick icon at the bottom of the list, or the farm icon beside a material in the
profession window's materials list) takes things to farm with how many of each; "Plan the route" picks the
zones that fit your level and give the most nearby, gathers herbs and ores of one zone on one route, and orders
the legs nearest-next; Start runs them one after another. "Where" shows every place for a thing with its zone
level. Beside each material: a gold coin (auction house: shopping list, right-click goes to the auction house)
and the farm icon (farm list, right-click: Where) - each only when that way applies.

Data bars: EyeKneed registers a LibDataBroker launcher named "EyeKneed" (its icon; left-click the list,
right-click stop / farm list, shift-click show / hide the button), so it can sit in EllesmereUI DataBars'
"Broker Plugin" block, Titan Panel, ChocolateBar and the like. The text shows a running route's goals.
On an EllesmereUI data bar the block is an icon that watches what runs low (gear, arrows or bullets, food, bag
space, new spells at your class trainer: orange, then red) and the search box beside it.

Auction house: the shopping list's icon sits on the window's edge with the number of items to buy. Click it for
the list (open or closed is kept for the next visit), Alt + hold left click to move it.

Creature drops: every item that drops from (or is skinned from) creatures with a known spot has a "Farm" row
with routes, like ores and herbs - camps per zone (a lone named or rare creature counts), and creatures inside a
dungeon or raid as one entry per instance that takes you to its entrance and names who to kill. There are no
separate "Kill for" rows.
