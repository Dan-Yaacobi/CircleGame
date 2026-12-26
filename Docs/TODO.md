# TODO: Runs and abilities

## Built (2026-12-26)

A round is: buy and scratch an easy, medium or hard card (each in a random shape), then buy an ability ticket or skip. The run ends when no card is affordable (no gold) or when the player cashes out (profit above $20 becomes gold). There is no limit to how many abilities you hold; buying one you have levels it up. A ticket can only be bought if that leaves enough for the cheapest card next round. Abilities never carry over between runs.

If the last card was scratched without revealing a single skull, a free bonus card can be played instead of buying an ability: no skulls, a short timer from the first flick, and sometimes nothing in it.

Gold unlocks coins on the coin select screen. That is the only meta progression.

Where to tune it:

- Price growth, card difficulty, ability prices and rarity odds: `Resources/run_rules.tres`
- Each ability's text and strength: `Resources/Abilities/*.tres`
- Bonus card time, coin size, level and empty chance: `Scripts/run_rules.gd` (shown in `Resources/run_rules.tres`)
- Coin prices: `unlock_price` in `Resources/Coins/*.tres`
- What abilities do: `Scripts/ability_effects.gd`

## Next

- [ ] **More abilities**: each color and rarity has only one or two, so a ticket's front nearly gives it away.
- [ ] Playtest coin prices (50 to 600 gold). They are a first guess.
- [ ] A run in progress is lost when the game closes. Only gold and unlocked coins are saved.
- [ ] Playtest: does price growth (15% a round) end runs at the right time once players have strong abilities?

# TODO: Card design

## Built (2026-12-26)

Every good symbol adds money to a pot. Cash out any time, bust on three skulls, finish automatically once every good symbol is found. Three alike double the reward, four alike triple it.

This replaced the match-three win, the hidden prize badge, and the earlier ideas for dead cards and cashing out on a pair.

Where to tune it:

- Symbol values and rarity: `Resources/Prizes/*.tres`
- Amount of symbols and skulls, level scaling, movement: `Resources/card_generator.tres`
- Set bonuses: `Scripts/pot.gd`
- Each difficulty's level, price, size and art: `Resources/Cards/*.tres`
- Shapes and their size: `Resources/ShapeTypes/*.tres`, listed in `Resources/run_rules.tres`

## To check in playtests

- [ ] Does the player hesitate over the cash out ticket?
- [ ] Are prices right? They were balanced against a simulation, not real players.
- [ ] Two sets on one card multiply (x2 and x2 = x4). Keep it, or count only the best set?
- [ ] A symbol counts when the coin goes over it and 75% of it is uncovered. One that drifts into the open waits for the coin. Is peeking at skulls too safe?

## Next

- [ ] **Skulls become obstacles** once revealed. Proposed: the coin bounces straight back. Flicks only go through the center, so check that a skull can't seal off too much of the card.
- [ ] Remove the aiming mode, if flicking through the center is the only shot.

## Mechanic ideas

- [ ] **Number tile**: shows how many skulls are nearby, like Minesweeper.
- [ ] **Wild**: counts as any symbol, to help complete a set.
- [ ] **Decoy**: looks like a good symbol until mostly uncovered.
- [ ] **Thick foil**: needs two passes.
- [ ] **Bomb**: uncovers everything nearby, good and bad.
- [ ] **Shield**: absorbs one skull.
- [ ] **Snake**: roams under the foil.
- [ ] **Coward**: a symbol that flees from the coin.

## Progression ideas

- [ ] Give each card one signature rule (e.g. "Minefield", "Snake Pit") instead of Easy/Medium/Hard.
- [ ] Teach, twist, combine: introduce a rule safely, add pressure, then mix it with an older one.
- [ ] Unlock cards gradually, with a few on the stand at a time.
