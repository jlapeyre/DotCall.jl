using DotCall
using Test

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
    include("zero_overhead_tests.jl")
    include("aqua_test.jl")
    # Timing benchmarks are slow and their ratios are noisy; run them with DOTCALL_BENCH=true.
    if get(ENV, "DOTCALL_BENCH", "false") == "true"
        include("bench_tests.jl")
    end

finally
    empty!(LOAD_PATH)
    copy!(LOAD_PATH, oldLOAD_PATH)
end
