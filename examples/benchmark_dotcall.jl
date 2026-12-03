using Printf
using BenchmarkTools
import DotCall

# The test fixture modules MyAs, MyBs, MyCs
include(joinpath(dirname(dirname(pathof(DotCall))), "test", "test_modules_path.jl"))

using DotCall

println("Loading module MyAs")
using MyAs

println("Loading module MyBs")
using MyBs: MyB, addto!, MyBs

println("Loading module MyCs")
using MyCs: MyC, MyCs

function run_benchmarks()
    println("Running benchmarks")

    y2 = MyA(3.0)

    f_dotcall = (_=nothing) -> [y2.sx(i) for i in 1:100];
    f_usual = (_=nothing) -> [MyAs.sx(y2, i) for i in 1:100];
    _pr(t) = @sprintf("%.3g", t)

    local t_dotcall
    local t_usual

    # Warmup
    println("Warmup...")

    f_dotcall()
    f_usual()
    _ = @elapsed foreach(f_dotcall, 1:10)
    _ = @elapsed foreach(f_usual, 1:10)

    # Measure

    println("\nMeasuring...")
    n = 10^7
    try
        println("n = ", n)
        GC.enable(false)
        GC.gc()
        t_usual = @elapsed foreach(f_usual, 1:n)
        GC.gc()
        t_dotcall = @elapsed foreach(f_dotcall, 1:n)
    finally
        GC.enable(true)
    end

    println()
    err = (t_dotcall - t_usual) / t_dotcall
    println("bench: t_dotcall = $(_pr(t_dotcall)), t_usual = $(_pr(t_usual))")
    println("bench: (t_dotcall - t_usual) / t_dotcall = $(_pr(err))")
#    @assert abs(err) < 0.2

    println("\nMeasuring in reverse order...")
    try # reverse order
        GC.enable(false)
        GC.gc()
        t_dotcall = @elapsed foreach(f_dotcall, 1:n)
        GC.gc()
        t_usual = @elapsed foreach(f_usual, 1:n)
    finally
        GC.enable(true)
    end

    println()
    err = (t_dotcall - t_usual) / t_dotcall
    println("bench: t_dotcall = $(_pr(t_dotcall)), t_usual = $(_pr(t_usual))")
    println("bench: (t_dotcall - t_usual) / t_dotcall = $(_pr(err))")
#    @assert abs(err) < 0.2

    # println("\n@belapsed...\n")
    # t_dotcall = @belapsed $f_dotcall() # foreach(f_dotcall, 1:n)
    # t_usual = @belapsed $f_usual() #foreach(f_usual, 1:n)
    # err = (t_dotcall - t_usual) / t_dotcall

    # println("bench: t_dotcall = $(_pr(t_dotcall)), t_usual = $(_pr(t_usual))")
    # println("bench: (t_dotcall - t_usual) / t_dotcall = $(_pr(err))")
#    @assert abs(err) < 0.2
end

# Compare a loop of dot-calls with the same loop of direct calls.
# Run with: julia --project examples/benchmark_dotcall.jl
run_benchmarks()
