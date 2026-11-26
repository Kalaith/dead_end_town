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

## Rules that still hold

Verification is headless scripts and `Capture.ps1` captures; look at the
image before saying a visual change works. Commit each slice. See
`AGENTS.md`.
