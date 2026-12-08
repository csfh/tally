# Tally

A World of Warcraft addon for the Forever client (Interface 16001). It removes the ticks that cut the game's experience and reputation bars into segments, fills them with the game's cooldown bar texture in calmer colours, and writes the bars' text in Fira Sans Bold, outlined, with a shadow. It needs Swatch, which provides the font.

On the experience and reputation bars the text is three labels: on the left the level or the faction, in the middle
how far is left to the next level or standing (`-11.3K`), on the right the gain per hour this session (`5.2K`). The numbers are in Fira Mono Bold, and a number that comes to
nothing is an em dash (`—`) instead of 0. They
show when the game shows the bar's text (always with Show Text on, otherwise on hover). The rate counts from login or
the last `/reload`, over at least a minute. Other bars keep the game's text.

**Left-click the main bar** to cycle it between experience, reputation and gold. Tally lays its own bar over the
game's (the game's bars are left as they are), and keeps the choice per character (`TallyDB`). Gold fills the bar with
the gold gained this session, 10g at a time, then starts again: the middle is what is left to the next 10g, the right
the gold gained an hour. Gains only: spending is not taken off. Gold is written in gold (`3.45`, `52.3`, `312`, `1.2K`).
A view with nothing to show (no faction watched, or no experience to gain) is skipped. Clicks do nothing in Edit Mode.

There is nothing to set. Its page in the game's Settings (under AddOns) says what it changes, and its line in the
game's Addon Compartment (the button by the minimap) opens that page.

## Install

Put `src/` in the game's `Interface/AddOns/` folder under the name `Tally` (or run `../link.sh tally`), then restart
the game.

## Tests

Offline, from the repository root: `lua5.1 tools/test_tally.lua` and `lua5.1 tools/test_labels.lua`. Lint: `luacheck .`. The Addon Compartment line:
`lua5.1 tools/check_compartment.lua tally` from `wow/`.

## License

MIT. See [LICENSE](LICENSE). Copyright (c) 2026 Christoffer Hallas.

If you send a pull request or other contribution, you agree to the [CLA](CLA.md).
