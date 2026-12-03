# DotCall.jl

Julia package: `@dotcallify T (f, g)` makes `obj.f(args...)` call `f(obj, args...)` with no runtime overhead.
All code is in `src/DotCall.jl`. Test fixture modules are in `test/test_modules/`.

## Working on this repo

- Ongoing work is tracked in `PLAN.md`. Read it first. Work on one item at a time, and mark it
  `[x]` with the commit hash when done.
- Bug workflow (details in `PLAN.md`): first commit a test in `test/known_bugs_tests.jl`
  that pins the current wrong behavior and has `@test_broken` for the desired
  behavior; then fix in a separate commit, changing `@test_broken` to `@test`.
- Confirm a bug by running it, not only by reading the code.
- Keep changes in a patch release behavior-preserving. Anything that changes behavior
  goes to the next minor release, or to the Decisions list in `PLAN.md`.

## Running tests

```sh
julia --project -e 'using Pkg; Pkg.test()'
```

Check version-specific behavior on several Julia versions (minimum supported is 1.7 per `Project.toml`).
