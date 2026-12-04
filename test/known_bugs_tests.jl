# Known bugs. See PLAN.md for the workflow.
#
# Each test set is named after a PLAN.md item. It contains:
#   - a test pinning the current (wrong) behavior,  marked `# BUG:`
#   - `@test_broken` for the desired behavior.
# When fixing: delete the `# BUG:` test, change `@test_broken` to `@test`,
# and move the test set to the regular test files.
#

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

module B2Mod
using DotCall: @dotcallify
struct A
    data::Int
end
@dotcallify A (f,)
f(a::A) = 1
g(a::A) = 2
end # module B2Mod

@testset "B2: add_dotcalls keeps dynamic properties" begin
    A = B2Mod.A
    DotCall.__add_dynamic(A, :dyn, a -> 99)
    @test A(0).dyn() == 99
    add_dotcalls(A, (:g,))
    @test A(0).g() == 2
    (ok, result) = attempt(() -> A(0).dyn())
    @test !ok                                    # BUG: `dyn` was erased
    @test propertynames(A(0)) == (:data, :f, :g) # BUG
    @test_broken ok && result == 99
    @test_broken propertynames(A(0)) == (:data, :f, :g, :dyn)
end
