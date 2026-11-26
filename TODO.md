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

- [ ] **Seed 1 goes for the office boss at 64 s with home not held.** The bot
  reports "Reclaim all 4 properties ... [lot home]" and fights the boss with
  no reclaiming done (seeds 2 and 3 prepare 170 s and are ready). Find what
  happened to home (overrun and unclaimed while the team was carried in?) and
  why the reclaim step was empty.

## Rules that still hold

Verification is headless scripts and `Capture.ps1` captures; look at the
image before saying a visual change works. Commit each slice. See
`AGENTS.md`.
