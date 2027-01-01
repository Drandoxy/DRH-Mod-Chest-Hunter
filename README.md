# Chest Hunter

<!-- drh:show -->
Chest Hunter adds two square **+** buttons to the inventory chest card, next to UNLOCK and ABANDON.

- **Open more**: pick how many chests or item boxes of the selected type to open (RESET, -, +, MAX, or type the number). Your keys are used first; for the rest a key is bought with coins (never gems). A confirmation shows the keys used and the coins spent. Chests open quickly without the reveal animation, for the hero selected on the chest card. A STOP button ends the run early. At the end a popup lists everything gained, with full totals (two "9 Booster Potions" show as Booster Potions x18): keys first, then gems and other items, then the weapons kept (with their level, modifiers and the usual pop-ups) and last the weapons sold. When + and MAX turn grey, pressing them tells you why (not enough coins, or no more chests of that type).
- **Auto keep / sell settings** (weapon chests): per hero, every weapon type it can use, with OFF / ON and a plan. The default plan keeps everything. EDIT sets auto keep all, auto sell all, or keep only weapons with at least 1 to 3 of the modifiers you tick (main and extra modifiers in two columns); the others are sold right after opening and shown as SOLD in the results. With no modifier ticked every weapon is kept, and a count higher than one weapon can have of the ticked modifiers is lowered to what is possible. "Apply for all weapons" copies the ticked modifiers and the count to every weapon type of the hero. "Stop when receiving a wanted weapon?" (YES by default, one setting for the whole account) ends the run as soon as a weapon is kept for its preferred modifiers; weapons kept by a keep all plan do not stop it.
- **Abandon more**: pick how many chests of the selected type to abandon, confirm once, and they are abandoned.

The run stops on its own when weapon storage is full (auto sell frees places as it goes), the coins run out or the server reports an error. With weapon storage full, OPEN is disabled for weapon chests and item boxes alike. With the Full Inventory mod active there is no storage check: chests open past the storage limit, as the game allows with that mod. Item boxes whose reward is already at its 99 stack limit are opened again for free; the run stops when every reward of the box is full.

Long runs keep RAM low: old icons the game leaves in its hidden weapon tooltips are cleared, and in town the unused memory is handed back to Windows whenever it has grown by 300 MB (only once the game has been quiet for 10 seconds, never in the middle of a run). The results list shows at most 100 items per page: change pages with the arrows under it or by swiping left or right, and only the shown page is kept in memory. With Game Booster active, Chest Hunter leaves this to Game Booster.

Every chest request, server reply and server error is written to `chest-hunter-log.txt` in the mod's data folder, together with chest counts, keys and free weapon storage.
<!-- /drh:show -->

## Screenshots

The **+** buttons on the chest card:

![Chest card](docs/screenshots/01-card-plus-buttons.png)

Open more, with the hero the weapons are for and the auto keep / sell settings:

![Open more](docs/screenshots/02-open-more-picker.png)

The confirmation with the keys and coins it costs:

![Confirmation](docs/screenshots/03-open-confirm.png)

Opening, with the STOP button:

![Opening](docs/screenshots/04-opening-progress.png)

The results: keys, gems and other items first, then the kept weapons, then the weapons the settings sold, marked SOLD:

![Results](docs/screenshots/05-open-results-auto-sold.webp)

Abandon more:

![Abandon more](docs/screenshots/06-abandon-more-picker.png)

Auto keep / sell settings of one hero:

![Auto keep / sell settings](docs/screenshots/07-keep-sell-settings.webp)

EDIT for one weapon type: keep only weapons with enough preferred modifiers, or auto sell / keep all:

![Keep some](docs/screenshots/08-edit-plan-keep-some.webp)

![Sell all](docs/screenshots/09-edit-plan-sell-all.webp)

## Notes

- Requires DRH 18 to 22 and API 1.5 (`extends`). Restart the game after installing.
- Keys are bought with coins only, never with gems. Item boxes are paid with coins when they open, as in the game.
- Up to 3 requests are sent at once. Selling is the game's normal sell: sold weapons are gone.
- A weapon has at most 2 main (starred) modifiers and 1 extra modifier, so a count of 3 needs at least one extra modifier ticked.
- Settings are saved per account and hero in `keep-settings.json` in the mod's data folder.

## Credits

The base idea of opening many chests at once comes from [Multi Chest Opener](https://github.com/clawsuit/DRH-Mod-MultiChestOpener) by [iClawSuit](https://github.com/clawsuit). Chest Hunter is a separate mod with its own UI, written from scratch, and adds the auto keep / sell settings on top of that idea.

## License

GPL-3.0, see [LICENSE](LICENSE).
