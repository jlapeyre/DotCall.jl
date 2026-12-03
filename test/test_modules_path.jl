# Make the test fixture modules (MyAs, MyBs, MyCs) loadable.
# Safe to include more than once, so a test file can also be run on its own,
# e.g. `include("test/bench_tests.jl")`.
let dir = joinpath(@__DIR__, "test_modules")
    dir in LOAD_PATH || push!(LOAD_PATH, dir)
end
