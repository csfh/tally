# Tally

Part of **Brassware**, our set of World of Warcraft addons (Almanac, Atelier, Automaton, Brassware, Garrison, Halo, Swatch, Tally, Tether, Toaster). With the Brassware addon installed, this addon's
minimap button is shown in its flyout instead of on the minimap's rim.

A status bar you click through: experience, reputation, honor and gold per hour in one bar.

Reputation and honor keep a session of their own, like gold per hour does. Beside the percent the bar shows how much is
left (`11.5k to Honored`, `17k to cap`), and once the session is a minute old and has earned something, the rate an hour
and the time to go (`+1.2k/hr · 8h`); the tooltip adds the session's gain, what is left to the next
standing (named) or to the honor cap, and how long that takes at the current rate. Honor at its cap reads `AT CAP`.
Honor counts only what you earn (spending it is not a loss); reputation is the net change, and watching another faction
starts a session for it. Shift-right-click starts the shown state's session over; `/tally reset` or the settings
button starts all three.

Tally needs **Swatch** (it is listed as a hard dependency in `Tally.toc`) for its bar textures. Atelier is optional: with it, the bar's parts can be restyled.

## Installing

For the Forever client (interface 16001). Download `Tally-<version>.zip` from the
[latest release](https://github.com/csfh/tally/releases/latest) and unzip it into the game's `Interface/AddOns` folder (the zip
holds the `Tally` folder). Or, from a checkout, copy `src` into `Interface/AddOns` and name the copy `Tally`.

## Tests

Offline, from the repository root: `lua5.1 tools/test_<name>.lua`. `brassware/scripts/run_tests.sh` (the brassware repository,
with the repositories side by side) runs the tests of every addon.

Lint, from the repository root: `luacheck --std lua51 src tools` (its settings are in `.luacheckrc`).

## Licence

MIT, see [LICENSE](LICENSE).
