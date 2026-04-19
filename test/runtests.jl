using DotCall
using Test

# It looks like JET tries to analyze itself in v1.7
# And it finds ambiguities. So, let's skip JET for v1.7
if VERSION >= v"1.8" && VERSION < v"1.12"
    include("jet_test.jl")
end

const oldLOAD_PATH = copy(LOAD_PATH)
try
    for dir in ("./MyAs", "./MyBs", "./MyCs")
        dir in LOAD_PATH || push!(LOAD_PATH, dir)
    end

    using MyAs: MyA, MyAs
    include("dotcall_tests.jl")
    include("bench_tests.jl")

finally
    empty!(LOAD_PATH)
    copy!(LOAD_PATH, oldLOAD_PATH)
end

include("aqua_test.jl")
