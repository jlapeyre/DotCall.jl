using DotCall
using Test
using BenchmarkTools

# It looks like JET tries to analyze itself in v1.7
# And it finds ambiguities. So, let's skip JET for v1.7
# if VERSION >= v"1.8" && VERSION < v"1.12"
#     include("jet_test.jl")
# end

const oldLOAD_PATH = copy(LOAD_PATH)

try

    basedir = joinpath(dirname(dirname(pathof(DotCall))), "test")
#    tstmods = joinpath.(basedir, ["MyAs", "MyBs", "MyCs"])
    tstmods = joinpath.(basedir, ["test_modules"])
    for mod in tstmods
        mod in LOAD_PATH ||  push!(LOAD_PATH, mod)
    end

    using MyAs
    using MyBs
    using MyCs

    include("dotcall_tests.jl")
    include("bench_tests.jl")
    include("aqua_test.jl")

finally
    empty!(LOAD_PATH)
    copy!(LOAD_PATH, oldLOAD_PATH)
end

include("aqua_test.jl")
