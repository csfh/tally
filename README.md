# Tally

Part of **Brassware**, our set of World of Warcraft addons (Almanac, Atelier, Brassware, Halo, Swatch, Tally, Toaster). With the Brassware addon installed, this addon's
minimap button is shown in its flyout instead of on the minimap's rim.

A status bar you click through: experience, reputation, honor and gold per hour in one bar.

Tally needs **Swatch** (it is listed as a hard dependency in `Tally.toc`) for its bar textures. Atelier is optional: with it, the bar's parts can be restyled.

## Installing

For the Forever client (interface 16001). Download `Tally-<version>.zip` from the
[latest release](https://github.com/csfh/tally/releases/latest) and unzip it into the game's `Interface/AddOns` folder (the zip
holds the `Tally` folder). Or, from a checkout, copy `src` into `Interface/AddOns` and name the copy `Tally`.

## Tests

Offline, from the repository root: `lua5.1 tools/test_<name>.lua`. `brassware/scripts/run_tests.sh` (the brassware repository,
with the repositories side by side) runs the tests of every addon.

## Licence

MIT, see [LICENSE](LICENSE).
