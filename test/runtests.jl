using DotCall
using Test
using BenchmarkTools

# Run first: it uses no shared fixtures, so a failure elsewhere can't stop it.
include("known_bugs_tests.jl")

const oldLOAD_PATH = copy(LOAD_PATH)

try
    include("test_modules_path.jl")
    using MyAs
    using MyBs
    using MyCs
    include("dotcall_tests.jl")
    include("readme_tests.jl")
    include("aqua_test.jl")
    include("bench_tests.jl")

finally
    empty!(LOAD_PATH)
    copy!(LOAD_PATH, oldLOAD_PATH)
end
