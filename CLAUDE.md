# DotCall.jl

Julia package: `@dotcallify T (f, g)` makes `obj.f(args...)` call `f(obj, args...)` with no runtime overhead.
All code is in `src/DotCall.jl`. Test fixture modules are in `test/test_modules/`.

## Invariant: zero overhead

`obj.f(args...)` must compile to the same code as `f(obj, args...)`: no extra
allocations, no extra instructions. Check any change to the generated code
(`_emit_getproperty_code`, `_emit_getfield_code`, the call closures) by comparing
`code_llvm` for a dot-call and the direct call, before and after the change.
Keep error-message construction out of the generated methods (call a `@noinline` helper).

## Working on this repo

- Ongoing work is tracked in `PLAN.md`. Read it first. Work on one item at a time, and mark it
  `[x]` when done. Put the item ID in the commit message.
- Bug workflow (details in `PLAN.md`): first commit a test in `test/known_bugs_tests.jl`
  that pins the current wrong behavior and has `@test_broken` for the desired
  behavior; then fix in a separate commit, changing `@test_broken` to `@test`.
- Confirm a bug by running it, not only by reading the code. More generally, the generated code is
  subtle (macro hygiene: which module a name resolves in; world age after `add_dotcalls`; `UnionAll` vs
  `DataType`; what Base does without DotCall). Check a claim about its behavior by running code, on
  more than one Julia version when it may differ, before stating it or writing it into `PLAN.md`.
- Bump the version only for a change a user could detect (behavior, API, supported Julia versions).
  A purely internal change (refactor, tests, CI) is not released by itself.
- Leave untracked files alone (e.g. in `examples/`): they are the user's, not part of the package, and need no fixes.
- Choosing which exception to throw is left to Claude's judgment (e.g. `ArgumentError` for a bad argument
  value, the package's own exceptions for DotCall-specific conditions); say which in the commit message.
- Keep changes in a patch release behavior-preserving. Anything that changes behavior
  goes to the next minor release, or to the Decisions list in `PLAN.md`.

## Git workflow

- Work on a local branch, not on `main`. Don't push unless asked. One branch per theme: a group of
  related commits (e.g. `fix-b1-b3` for bug fixes, `docs-readme` for documentation), named for that theme.
- Merge a branch into `main` with `git merge --no-ff <branch>`, so the merge commit has two parents and the
  history can be read either way: `git log --first-parent main` shows one entry per branch,
  `git log main` shows every commit. The merge message says what the branch did (item IDs included).
  Then delete the branch label (`git branch -d <branch>`); the commits stay reachable through the merge.
- Make small commits as checkpoints. To correct an earlier commit on the branch, use
  `git commit --fixup=<sha>`. Before merging, fold the fixups in with
  `GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash main`.
- Keep the "pin the bug" and "fix the bug" commits separate; don't squash them together.
- Before merging into `main`, run the full suite on every supported Julia version, in parallel
  (one background process and log file per version; the machine has plenty of memory).
- Merging, pushing `main`, and registering are done when the user asks. CI runs on pushes to
  `main`; problems on Windows or macOS get fixed afterwards.

## Running tests

```sh
julia --project -e 'using Pkg; Pkg.test()'
DOTCALL_BENCH=true julia --project -e 'using Pkg; Pkg.test()'   # also run timing benchmarks
```

`test/zero_overhead_tests.jl` checks the zero-overhead invariant by comparing compiled code.
`test/readme_tests.jl` runs the README Quickstart; keep it passing when editing the README.

Check version-specific behavior on several Julia versions (minimum supported is 1.7 per `Project.toml`).
