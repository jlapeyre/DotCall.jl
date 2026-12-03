# Known bugs. See PLAN.md for the workflow.
#
# Each test set is named after a PLAN.md item. It contains:
#   - a test pinning the current (wrong) behavior,  marked `# BUG:`
#   - `@test_broken` for the desired behavior.
# When fixing: delete the `# BUG:` test, change `@test_broken` to `@test`,
# and move the test set to the regular test files.
#
# P2 (package fails to load on Julia 1.7) can't be tested here; see PLAN.md.

using DotCall
using Test

# Run `f()`. Return `(true, value)` or `(false, exception)`, unwrapping `LoadError`
# (code that fails at macro expansion is run with `@eval` and throws `LoadError`).
function attempt(f)
    try
        return (true, f())
    catch e
        return (false, e isa LoadError ? e.error : e)
    end
end

module KB_Fixture
using DotCall: @dotcallify
struct F
    x::Int
end
@dotcallify F (g,)
g(f::F) = f.x
struct NotDotcallified  # Never dotcallified, so the macro reaches argument parsing.
    x::Int
end
end # module KB_Fixture

@testset "P1: missing property on Julia < 1.12" begin
    ok, err = attempt(() -> KB_Fixture.F(1).nope)
    if VERSION < v"1.12"
        @test !ok && err isa UndefVarError && err.var === :FieldError  # BUG:
        @test_broken !ok && err isa ErrorException
    else
        @test !ok && err isa FieldError  # Correct; no bug on these versions.
    end
end

@testset "P3: callmethod=Mod.f" begin
    ok, val = attempt(
        () -> begin
            @eval module KB_P3
            using DotCall: @dotcallify
            module H
            cm(obj, f, args...) = (:cm, f(obj, args...))
            end
            struct E
                x::Int
            end
            @dotcallify E callmethod = H.cm (f,)
            f(e::E) = e.x
            end # module KB_P3
            @eval KB_P3.E(3).f()
        end
    )
    @test !ok && val isa MethodError && val.f === DotCall._emit_getproperty_code  # BUG:
    @test_broken ok && val == (:cm, 3)
end

@testset "P4: @dotcallify on a non-type" begin
    ok, err = attempt(() -> @eval @dotcallify 3 (f,))
    @test !ok && err isa MethodError && err.f === DotCall.is_dotcallified  # BUG:
    @test_broken !ok && err isa DotCallSyntaxException
end

# README Quickstart example 3. The tuple `(inc)` should be `(inc,)`.
# Kept verbatim from README.md; the fix for P5 changes the README and replaces this
# test with one that runs the README's code.
@testset "P5: README Quickstart example 3" begin
    ok, val = attempt(
        () -> begin
            @eval module KB_P5
            using DotCall: @dotcallify
            struct C
                x::Int
            end
            @dotcallify C callmethod=addto! (inc)
            inc(c::C, y) = c.x + y
            addto!(c::C, gate::Function, args...) = (:called, gate(c, args...))
            end
            @eval KB_P5.C(10).inc(5)
        end
    )
    # BUG: also shows P6: the message evaluates `inc` instead of quoting it.
    @test !ok && val isa UndefVarError && val.var === :inc  # BUG:
    @test_broken ok && val == (:called, 15)
end

@testset "P6: invalid macro arguments are evaluated, not quoted" begin
    T = KB_Fixture.NotDotcallified
    # Invalid keyword
    ok, err = attempt(() -> @eval @dotcallify $T foo = bar (f,))
    @test !ok && err isa UndefVarError && err.var === :foo  # BUG:
    @test_broken !ok && err isa DotCallSyntaxException
    # Not a tuple
    ok, err = attempt(() -> @eval @dotcallify $T notatuple)
    @test !ok && err isa UndefVarError && err.var === :notatuple  # BUG:
    @test_broken !ok && err isa DotCallSyntaxException
end
