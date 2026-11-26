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

## Readiness the ending bot still cannot reach (26 November 2026, see PROGRESS)

- [ ] **The office ends with Mara and Paige down, away from home.** On seed 1 both
  lie at about (130-170, 2180), outside the home lot ("Down - carry to shelter"),
  when the bot turns to the boss; the bot now names them in its readiness line.
  Find what downs them there, then teach the bot the player's recovery: carry
  each to the home shelter (`companion_rescue.gd`, `carrying.gd`) and start home
  rest at the porch (`home_rest.gd`, needs food and a safe home).
- [ ] **The works' `parts_store` never joins home**: `parts_store_crossing` stays an
  uncontrolled yard on seeds 1-3, and the bot gives up on the `gatehouse_yard_office`
  passage ("Secure both yards and clear the passage"). Find whether the bot is
  missing a lot to take or the link cannot be made.

## Rules that still hold

Verification is headless scripts and `Capture.ps1` captures; look at the
image before saying a visual change works. Commit each slice. See
`AGENTS.md`.
