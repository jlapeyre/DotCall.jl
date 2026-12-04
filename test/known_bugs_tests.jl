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

module X5Def
struct S
    a::Int
    b::Int
end
end # module X5Def

module X5Other
using DotCall: @dotcallify
import ..X5Def
f(s) = 1
@dotcallify X5Def.S (f,)
end # module X5Other

@testset "X5: propertynames when @dotcallify ran in another module" begin
    s = X5Def.S(1, 2)
    @test (s.a, s.b) == (1, 2)
    @test propertynames(s) == (:f,)            # BUG: fields missing
    @test_broken propertynames(s) == (:a, :b, :f)
end
