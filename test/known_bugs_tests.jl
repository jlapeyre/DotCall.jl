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


@testset "P7: DotCallSyntaxException has no showerror" begin
    shown = sprint(showerror, DotCallSyntaxException("@dotcallify: Invalid argument x"))
    @test shown == "DotCallSyntaxException(\"@dotcallify: Invalid argument x\")"  # BUG:
    @test_broken shown == "DotCallSyntaxException: @dotcallify: Invalid argument x"
end
