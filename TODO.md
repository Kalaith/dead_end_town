# Dead End Town: agent TODO

The current ending bot can advance past a boss with readiness objectives still unmet.
Keep separate results for preparation, combat and travel in
[PROGRESS](docs/PROGRESS.md).

## Next agent tasks for Steam

- [ ] Verify area transitions survive a process restart. In disposable slots, save on
  either side of the suburb-to-office and office-to-works transitions. Compare the area,
  claimed yards, survivors and carried equipment after Continue. Cover the return from a
  damaged primary save with the existing save/travel checks.

- [ ] Exercise the packaged town. Build locally with `publish.ps1 -BuildOnly`, extract the
  Windows package into an empty folder, and use scripted input to start a game, save, quit
  and Continue. Record the executable hash, restored area and startup or exit errors in
  `docs/PROGRESS.md`.

## Bugs found by the ending bot (26 November 2026, see PROGRESS)

- [ ] **The suburb's harvest goal cannot be met with a full larder.** Readiness asks
  for 4 food delivered from the garden, but `food_growing.gd` stops growing once
  the larder reaches its target (two meals plus a buffer). On seeds 1-3 the larder
  held 11 of a 10 target when the beds were done, so 0 food was ever delivered.
  Make the goal reachable (count the target reached, or let the readiness goal
  grow regardless) and rerun the bot.
- [ ] **The suburb workshop's armour approval is refused** with "Need materials or
  space on the work board" on seeds 1-3 after the workshop is restored. Find which
  (materials or board space) and whether a player could free it in the suburb.
- [ ] **The office's `car_park` never joins home**: `security_car_park` stays an
  uncontrolled yard on every seed. Find whether the bot is missing a lot to take or
  the link cannot be made, and fix the bot or the area.
- [ ] **Seed 2 stalls in the office** after giving up on opening the `home` gate:
  stuck at (1779, 492), 1,615 px from the boss, once the suburb ran longer. Find
  whether the boss is unreachable from there in play or only to the bot.

## Rules that still hold

Verification is headless scripts and `Capture.ps1` captures; look at the
image before saying a visual change works. Commit each slice. See
`AGENTS.md`.
