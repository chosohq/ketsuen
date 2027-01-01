# Ketsuen engineering rules

Run `bash scripts/check` from a clean checkout with Blood 0.0.28 and Git 2.45+
before handing off a change. On Windows use Git Bash for this script; neither
the executable nor the integration runner requires a shell. Keep the native
matrix green. Do not replace a missing platform result with a cross-compile.

## Blood

- Read `blood guide style`, `blood guide ownership` and the pinned compiler's
  `share/skill/SKILL.md`. Look up primitives with `blood pkg search`, `blood map
  --sig` and `blood show` before writing a replacement.
- Follow [Bloodshot's contributor conventions](https://github.com/anomalyco/bloodshot/blob/c524d08d907b83d09b14a5c9a48069f36d53fe2f/AGENTS.md)
  where applicable: explicit visibility, one concept per file, private helpers
  and `*_tests.blood` tests, no trailing semicolons, no lint suppressions or
  public allocation budgets. Keep code, tests and benchmarks in Blood. Shell
  glue is for orchestrating builds, not implementing Git behavior.
- Borrow first. Use views for records and paths, `get_view_str` for lookups,
  `move` for a single owner and `append_move` for buffers. Duplicate only when
  both owners must survive, or the value must outlive its lender. Review
  `.to_owned()`, `.slice()` and by-value lookups as well as `.clone()`. Keep
  the zero-allocation and zero-buffer-copy admission test live.
- Keep policy pure. Declare narrow `needs` and `fails` rows. Scope native
  operations in `clone.blood`; review every added FFI symbol and capability.
  Release linear resources on errors too. Run `blood lint --dead` in both
  packages and resolve **all** findings, including advice.

## Worktrees

- Git owns refs, index bytes, checkout conversions and hook execution. Pass
  argument vectors, never shell strings. If a flag is ambiguous, pass it to
  `git worktree` unmodified. Do not change the user's Git configuration.
- Never hard-link a source file into a checkout. Verify the actual staged
  clone against the target blob. Never overwrite an include destination,
  dereference a source symlink or follow a linked directory to place a file.
- For behavior changes, update the [rule inventory](docs/verification.md),
  native models and relevant real Git fixtures together. Preserve stable IDs
  and report the exact **proved/total** and OS results in the PR. A sampled
  run, truncated graph, or missing positive/negative witness is not proof.
- Benchmark a release build before claiming any speed or space improvement.
  Include the filesystem, Git version, fixture, baseline revision and raw
  samples. Do not present logical cloned bytes as measured disk savings.
