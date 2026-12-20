# #0037 gh pr checks --watch exited zero after a cancelled tap job, which dispatched brew pr-pull before all checks passed

- 2026-12-18T14:30:38Z `issue`: gh pr checks --watch exited zero after a cancelled tap job, which dispatched brew pr-pull before all checks passed [homebrew-tap/.github/workflows/publish.yml]
- 2026-12-18T18:02:28Z `attempt`: Cancelled premature run 50315946487. Checked PR #12 exact head and both SUCCESS conclusions via JSON before dispatching publish run 50355979692. (worked)
- 2026-12-18T18:04:28Z `fix`: Cancelled run never reached Push commits. Explicitly verified both CI SUCCESS conclusions for tap PR #12 head before running brew pr-pull. Run 50355979692 succeeded; tap main serves v1.0.2 and the bottle digest matches.
