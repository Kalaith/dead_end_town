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

- [ ] **The office ends with the team down at home.** On seeds 1-3 the office is
  connected and prepared, but readiness asks to "Recover the downed team at home
  before the watch". Find who goes down and why, then teach the bot the recovery a
  player would do (or fix the cause if a survivor should not fall there).
- [ ] **The works' `parts_store` never joins home**: `parts_store_crossing` stays an
  uncontrolled yard on seeds 1-3, and the bot gives up on the `gatehouse_yard_office`
  passage ("Secure both yards and clear the passage"). Find whether the bot is
  missing a lot to take or the link cannot be made.

## Rules that still hold

Verification is headless scripts and `Capture.ps1` captures; look at the
image before saying a visual change works. Commit each slice. See
`AGENTS.md`.
