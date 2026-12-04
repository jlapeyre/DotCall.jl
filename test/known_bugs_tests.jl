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

module B1Mod
using DotCall: @dotcallify
struct P{T}
    x::T
end
@dotcallify P (f,)
end # module B1Mod

@testset "B1: propertynames(P{Int})" begin
    P = B1Mod.P
    # Without DotCall, `propertynames(P{Int}) == fieldnames(DataType)`.
    @test propertynames(P) == fieldnames(UnionAll)   # correct already
    @test propertynames(P{Int}) == (:var, :body)     # BUG: fields of UnionAll
    @test_broken propertynames(P{Int}) == fieldnames(DataType)
    @test_broken propertynames(P{Int}, true)[1:fieldcount(DataType)] == fieldnames(DataType)
end
