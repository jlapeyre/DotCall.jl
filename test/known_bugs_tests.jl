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

module KB_P8
using DotCall: @dotcallify
struct C
    data::Int
end
@dotcallify C getproperty = mygf (f,)
mygf(c::C, sym::Symbol) = getfield(c, sym)
f(c::C) = c.data
end # module KB_P8

@testset "P8: custom getproperty: property inference includes Nothing on Julia 1.10" begin
    c_data = Base.return_types(c -> c.data, (KB_P8.C,))
    c_f = Base.return_types(c -> c.f, (KB_P8.C,))
    if v"1.10" <= VERSION < v"1.11"
        @test c_data == [Union{Nothing, Int}]  # BUG:
        @test_broken c_data == [Int]
        @test length(c_f) == 1 && c_f[1] isa Union && Nothing <: c_f[1]  # BUG:
        @test_broken length(c_f) == 1 && isconcretetype(c_f[1])
    else
        @test c_data == [Int]
        @test length(c_f) == 1 && isconcretetype(c_f[1])
    end
end
