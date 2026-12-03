using DotCall
using Test
using BenchmarkTools

# It looks like JET tries to analyze itself in v1.7
# And it finds ambiguities. So, let's skip JET for v1.7
# if VERSION >= v"1.8" && VERSION < v"1.12"
#     include("jet_test.jl")
# end

# Run first: it uses no shared fixtures, and other test sets currently error on
# some Julia versions (e.g. P1), which would stop the run before this file.
include("known_bugs_tests.jl")

const oldLOAD_PATH = copy(LOAD_PATH)

try
    basedir = joinpath(dirname(dirname(pathof(DotCall))), "test")
    tstmods = joinpath.(basedir, ["test_modules"])
    for mod in tstmods
        mod in LOAD_PATH ||  push!(LOAD_PATH, mod)
    end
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
