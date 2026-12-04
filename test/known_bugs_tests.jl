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

module B3Mod
using DotCall: @dotcallify
struct A
    data::Int
end
@dotcallify A (f,)
end # module B3Mod

@testset "B3: no names leak into the user's module" begin
    @test isdefined(B3Mod, :__add_dynamic)        # BUG
    @test_broken !isdefined(B3Mod, :__add_dynamic)
end
