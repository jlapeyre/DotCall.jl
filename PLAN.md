# DotCall development plan

Work items are done one at a time, one commit each (or a small group of commits).
Mark items `[x]` when done. Commit messages name the item ID, so `git log --grep=P1` finds them.
Item IDs (P1, B1, ...) are used in test set names and commit messages.

## Conventions for bugs

1. First commit: add a test in `test/known_bugs_tests.jl` that shows the bug, in a
   test set named after its ID, e.g. `@testset "P3: callmethod=Mod.f" begin ... end`. It contains:
   - a test that pins the current wrong behavior exactly (e.g. `@test_throws MethodError ...`),
   - `@test_broken <desired behavior>`.
   Code that fails at macro expansion is wrapped in `@eval` so the failure happens at test time.
2. Fix commit: delete the "current behavior" test, change `@test_broken` to `@test`, and
   move the test set to the regular test files. `@test_broken` reports "Unexpected Pass"
   (an error) once the bug is fixed, so a fix can't go in without updating the test.

Bugs that stop the package loading (P2 on Julia 1.7) can't be tested in the suite.
The evidence is the failing load on that Julia version, recorded here.

---

## Test-suite status

| Julia | Before fixes (2026-12-02) | Now (all 0.2.1 code items done) |
|---|---|---|
| 1.7.3 | fails to load (P2) | passes |
| 1.10.12, 1.11.9 | fails (T6, then P1) | passes |
| 1.12.7, 1.13.4 | passes | passes |

Benchmarks (`DOTCALL_BENCH=true`) are not included in these runs.

## v0.2.1: patch release (no behavior change on Julia ≥ 1.12, no decisions needed)

### Bugs
- [x] **P1** On Julia < 1.12, a missing property throws `UndefVarError: FieldError not defined`
      (confirmed on 1.10.12, 1.11.9). Fix: helper that throws `FieldError` if defined,
      otherwise `ErrorException`. Tests accept either. (The existing `@test_throws FieldError` tests in
      `dotcall_tests.jl` also fail on < 1.12, but the run currently stops before reaching them; see T6.)
- [x] **P2** Julia 1.7: package fails to load: `UndefVarError: @lazy_str not defined`
      (confirmed on 1.7.3). `lazy"..."`/`LazyString` need Julia 1.8. Fix: plain `string(...)`.
- [x] **P3** `@dotcallify T callmethod=Mod.f (...)` → `MethodError` at macro expansion
      (`call_method_sym::Union{Symbol,Nothing}` in `_emit_getproperty_code`).
- [x] **P4** `@dotcallify 3 (f,)` → internal `MethodError` (`is_dotcallified(::Int64)`) instead
      of `DotCallSyntaxException`. Check `_T isa Type` in the macro.
- [x] **P5** README Quickstart example 3: `@dotcallify C callmethod=addto! (inc)` fails
      (`(inc)` is not a tuple). Fix to `(inc,)`. Test: run the README Quickstart code.
- [x] **P6** Invalid `@dotcallify` arguments are spliced unquoted into the error message, so they
      are *evaluated*: `@dotcallify T foo=bar (f,)` → `UndefVarError: foo`, `@dotcallify T notatuple`
      → `UndefVarError: notatuple`, never `DotCallSyntaxException`. Fix: `QuoteNode` in `_parse_dotcall_args`.
- [x] **P7** `DotCallSyntaxException` has no `showerror`; it displays as `DotCallSyntaxException("...")`,
      unlike the other two exceptions. Add one that prints the message.
- [x] **P8** Julia 1.10 only: with a custom `getproperty`, properties infer as `Union{Nothing, ...}`
      (`w.data` → `Union{Nothing, Int64}`), so the compiled code differs from the direct call (zero-overhead
      invariant broken). Found by T1. Cause: the generated `getproperty` looks names up with
      `_try_getfield`, which returns a `(success, value)` tuple; 1.10 doesn't fold it. Fix: check
      `hasfield` directly (hand-written copies infer exactly on 1.10 and 1.11).

### Documentation
- [x] **D1** README: remove JET badge and "includes Aqua and JET checks".
- [x] **D2** README: "Only concrete types" → "not abstract types; parametric types like `MyA` work".
- [x] **D3** README: add a limitations section: `add_dotcalls` and world age (a property
      added inside a function can't be called later in that same function); `add_dotcalls`
      can't be used at a package's top level (precompilation); `struct` and `@dotcallify`
      can't be in one top-level `begin` block; `@dotcallify` on Base types is type piracy.
- [x] **D4** `@dotcallify` docstring: the example calls `whichmodule(a)` / `dotcall_properties(a)` on an
      instance (MethodError); should pass the type. Remove the claim that the
      `@dotcallify(T, (f,); callmethod=..., getproperty=...)` form works (it is a syntax error; see decision X3).
- [x] **D5** Module docstring: typo `ff(obj, args...)`; don't advertise `__add_dynamic`.
- [x] **D6** `_emit_getproperty_code` docstring describes nonexistent `_as_property`; code uses `addfunc`.
- [x] **D7** `is_dotcallified` docstring: broken `[@ref(dotcall_properties)]`.
- [x] **D8** `add_dotcalls` docstring: return type is not `Vector{Tuple{Symbol,Symbol}}`
      when an entry is `name = expr`.
- [x] **D9** README: wording and clarity (intro states the zero-overhead guarantee; each Quickstart
      example says what it shows; Concepts, Advanced usage, Performance and Contributing reworded; custom
      `getproperty` example does something).

### Tests
- [x] **T1** Benchmarks are opt-in (`DOTCALL_BENCH=true`); their 0.7–1.2 ratio bounds were flaky (1.33 seen on 1.12).
      New `test/zero_overhead_tests.jl` compares normalized `code_llvm` of dot-calls and direct calls: default and custom
      `callmethod`, custom `getproperty`, field access, value property, alias. Skipped under code coverage (counters differ).
      Note: on Julia ≥ 1.12 the first `code_llvm` call takes ~30 s (one-time compilation in Julia itself).
- [x] **T2** Make test sets independent (`"properties"` relies on `:cf`/`:dyn` added earlier).
- [x] **T3** Delete `test/jet_test.jl`; remove JET comments from `runtests.jl`.
- [x] **T4** Keep only `test/Project.toml` (with compat bounds); remove `[extras]`/`[targets]` and the
      `Aqua`/`Test` compat entries from root `Project.toml`.
- [x] **T5** Remove the duplicated `LOAD_PATH` setup in `bench_tests.jl`.
- [x] **T6** `"MyAs return types"`: 9 `@allocated(...) == 0` checks failed on 1.7, 1.10, 1.11 (16–32 bytes).
      Cause: `@allocated` run inside `@test` boxes non-cached results (Float64, tuples) on Julia ≤ 1.11.
      DotCall itself allocates 0. Fixed by measuring in a separate function specialized on `f` and the argument types.

### CI / housekeeping
- [x] **H1** CI: `actions/checkout@v7`, `julia-actions/setup-julia@v2`, `julia-actions/cache@v3`, `codecov/codecov-action@v7`.
      Not setup-julia v3: it errors on x86_64 Julia on Apple Silicon macOS, which the matrix requests (macOS-latest, x64). See X1.
- [x] **H2** `examples/benchmark_dotcall.jl`: `LOAD_PATH` pointed to `test/MyAs` etc. (nonexistent); now uses
      `test/test_modules_path.jl`. Removed `run_dotcall_checks`, an old copy of the tests that can't work inside a
      function (`add_dotcalls` world age); the test suite covers it.
- [x] **H5** Commit or revert the stray whitespace change in `src/DotCall.jl`. (committed)

### Release
- [x] **R1** Run the tests on julia-1.7, 1.10, 1.11, 1.12, 1.13 (done after P8; all pass). Bump version to 0.2.1.
- [x] **R2** Fold fixup commits, merge `release-0.2.1` into `main`, push `main` (CI runs), fix any CI failures.
- [x] **R3** Register 0.2.1 (TagBot tags). Release notes: everything since 0.2.0, including the
      rename `dotcallified_properties` → `dotcall_properties` (old name deprecated).
      Done 2026-12-03: General PR #178841 merged; tags v0.2.0 and v0.2.1 pushed by hand; GitHub release v0.2.1 created.
      TagBot could not push tags (read-only workflow token); fixed by setting repo Settings > Actions > Workflow
      permissions to "Read and write". (Alternative: a `permissions:` block in `TagBot.yml`.)

---

## v0.3.0: behavior changes with an obvious fix (done 2026-12-03)

- [x] **B1** `propertynames(P{Int})` → `(:var, :body)` (fields of `UnionAll`); Base gives `fieldnames(DataType)`.
      Used `typeof($T)` instead of `typeof(t)`. (`propertynames(A)` → DataType fields, and `propertynames(P)` → `(:var, :body)`,
      were already the same as Base.) Would go away if X2 is adopted.
- [x] **B2** `add_dotcalls` erases properties added with `__add_dynamic`
      (`_un_dotcall` deletes the method; a new empty `Dict` is created). Fix: new private property
      `__dotcall_dynamic__` (the `Dict`); `add_dotcalls` passes it to the regenerated code, which reuses it.
- [x] **B3** The generated code runs `import DotCall: __add_dynamic` in the user's module (leaks a name; not needed:
      the unescaped `DotCall` in the macro output resolves in DotCall itself).

### Release
- [x] **R4** Full suite passes on julia-1.7, 1.10, 1.11, 1.12, 1.13 (run in parallel, after B3). Bump version to 0.3.0.
- [x] **R5** Merge `release-0.3.0` into `main` (`--no-ff`), push `main` (CI runs), fix any CI failures.
      Pushes didn't start CI at first (GitHub Actions incident, 2026-12-04); ran it by hand (`gh workflow run CI.yml`,
      added `workflow_dispatch`). All jobs passed on `71ea20b`.
- [ ] **R6** Register 0.3.0. Requested on `71ea20b`: General PR #178917. Then check TagBot tags v0.3.0 and makes the release. Release notes: B1, B2, B3; new private property `__dotcall_dynamic__`
      (shown by `propertynames(x, true)`).

---

## v1.0.0: the decisions below (some change the API or the supported Julia versions)

Agreed 2026-12-04. In this order:
- [x] **X2** (with **X6**) Type metadata in `DotCall._dotcall_meta(T)`; no more `getproperty`/`propertynames`
      methods on the type object. One `@dotcallify` invalidated 6703 compiled methods (1.13; 6616 on 1.10),
      almost all from `getproperty(::Type{<:T}, ::Symbol)`; now 2. Likely cause of issue #8 (REPL hangs).
      `obj.__module__` etc. are gone; `add_dotcalls` deletes 4 methods instead of 7. (Measured with
      SnoopCompile `@snoop_invalidations` in a scratch environment; not part of the test suite.)
- [x] **X5** `propertynames(obj)`: start from what `propertynames` returned before DotCall, then add the dot-call names.
      (Replaces the rule from issue #9, "fields only if `@dotcallify` ran in the type's module".) A `propertynames`
      method on exactly `T` is replaced by DotCall's (Julia ≥ 1.10) or ambiguous with it (1.7), as before.
- [x] **X7** Allow `struct` and `@dotcallify` in one block: move the checks done at macro expansion into the generated code.
- [x] **X3** Support `@dotcallify(T, (f,); callmethod=g)`. Now: `syntax: invalid syntax ; (thismodule).callmethod = ...`.
- [x] **X4** Public `add_dynamic!` (deprecate `__add_dynamic`). Error for a name registered with `@dotcallify`;
      a name added dynamically may be replaced. Also an error (each was silently ineffective before) for a field
      name, and for a type with a custom `getproperty` (which never looks in the Dict).
- [x] **X8** Documenter.jl site with doctests (`docs/`; CI job `docs`). Home page generated from README.md.
      Deploying needs: GitHub Pages serving the `gh-pages` branch; for "stable" docs from release tags,
      a `DOCUMENTER_KEY` deploy key (TagBot pushes the tag with it, so the tag starts the docs build).
- [x] **X1** Keep Julia 1.7; CI on Ubuntu only. Workflows reviewed: TagBot and CompatHelper get explicit
      `permissions`; CompatHelper also checks `test/` (the package itself has no dependencies).

### Release 1.0.0
- [x] **R7** Bump version to 1.0.0 (branch `release-1.0.0`).
- [x] **R8** After 0.3.0 is merged in General (2026-12-04): merge `release-1.0.0` (`--no-ff`), push, CI passes (tests and docs).
- [ ] **R9** Register 1.0.0 with the notes below (General PR #178929); tag v1.0.0 and make the release.
      TagBot can't push these tags: GitHub refuses a tag from the workflow token when the tagged history changes
      `.github/workflows/` ("refusing to allow a GitHub App to create or update workflow ... without `workflows`
      permission"). v0.3.0 was tagged by hand (and its GitHub release made) on 2026-12-04; v1.0.0 likewise.
      With the `DOCUMENTER_KEY` deploy key (R10), TagBot pushes over SSH and this no longer happens.
- [ ] **R10** (user) GitHub Pages from `gh-pages`; `DOCUMENTER_KEY` deploy key, so tags build the "stable" docs.
      Re-run the docs job for the v1.0.0 tag if the key was added after tagging.

Draft release notes (AutoMerge needs the word "breaking"):

    ## Breaking changes

    - The private names `obj.__module__`, `obj.__dotcall_list__`, ... (on instances and on the type) are gone.
      Use `whichmodule(T)` and `dotcall_properties(T)`. `@dotcallify` no longer adds methods for the type
      object, so `propertynames(T)` and `T.name` etc. are Base's.
    - `propertynames(obj)` starts from what `propertynames` gave before `@dotcallify`, then adds the
      dot-call names (fields of a struct dotcallified in another module were missing).
    - `DotCall.__add_dynamic` is deprecated; use `add_dynamic!`.

    ## New features

    - `add_dynamic!(T, name, val)`: add a property at run time. Errors for names that would have no effect.
    - `@dotcallify(T, (f, g); callmethod = cm)`: keywords after `;`.
    - `struct T ... end` and `@dotcallify T ...` may be in one `begin` block.
    - Documentation site, with doctests.

    ## Performance

    - One `@dotcallify` invalidated about 6700 compiled methods (Julia 1.10, 1.13); now 2.
      Fixes the REPL pauses after `@dotcallify` (issue #8): the first tab completion, display and dot-call
      after it took 9.2 s (Julia 1.13) / 2.5 s (1.10) with 0.3.0; now 0.03 s.


- **X1** Minimum Julia: keep 1.7 or raise to 1.10 (LTS)? CI matrix: drop Windows x86?
      With setup-julia v3, macOS jobs need `arch: aarch64` (or must be dropped for versions without Apple Silicon builds).
      Seen in 0.2.1 CI: Windows x86 Julia 1.10 fails at setup ("Could not find i686/1.10.14 binaries"); macOS x64 jobs
      are sometimes cancelled after waiting 15 min for a runner.
      Decided 2026-12-04: keep Julia 1.7 as the minimum. CI runs only on Ubuntu (x64, x86); Windows and macOS are
      dropped (they can be added back later).
- **X2** Store type metadata in an internal `_dotcall_meta(T)` function instead of methods of
      `getproperty`/`propertynames` on `Type{<:T}`. Probably causes fewer invalidations (measure
      first); removes `obj.__module__` etc. on instances.
- **X3** Support the `@dotcallify(T, (f,); callmethod=...)` keyword form?
- **X4** `__add_dynamic`: make it public (`add_dynamic!`)? Allow overwriting a name? Should it work
      when a custom `getproperty` is given?
- **X5** `propertynames(obj)` omits the struct's fields when `@dotcallify` ran in a different module
      from the type, but `getproperty` still returns them. Intended?
- **X6** `add_dotcalls`: generate only the new methods instead of deleting and re-evaluating all of them?
- **X7** Support `struct` + `@dotcallify` in one block (avoid `Core.eval` at macro expansion)?
- **X8** Documenter.jl site with doctests?
- **X9** Keep `EXAMPLE.md` (it modifies Base)?

Untracked files in the working tree (e.g. in `examples/`) are the user's and are left alone; they are not part of any release.
