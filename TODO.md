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

- [ ] **The office starts with Mara and Paige already down.** They fall in the
  suburb's boss fight and travel brings them into the office still down, at the
  arrival point (130-170, 2180). The bot can now recover a casualty (lift with a
  held E, carry to the home porch, start home rest; only while the area's boss
  is alive), but in the office it reclaims first and later cannot route back to
  the arrival point (gives up on `lift paige` at (341, 1058)). Decide whether a
  team downed at a boss should travel at all, or have the bot carry them to the
  first held shelter right after arriving; then rerun seeds 1-3.

- [ ] **The works' `parts_store` never joins home**: `parts_store_crossing` stays an
  uncontrolled yard on seeds 1-3, and the bot gives up on the `gatehouse_yard_office`
  passage ("Secure both yards and clear the passage"). Find whether the bot is
  missing a lot to take or the link cannot be made.

## Rules that still hold

Verification is headless scripts and `Capture.ps1` captures; look at the
image before saying a visual change works. Commit each slice. See
`AGENTS.md`.
