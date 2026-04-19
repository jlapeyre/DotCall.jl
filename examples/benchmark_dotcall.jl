using Printf
using BenchmarkTools
import DotCall

basedir = joinpath(dirname(dirname(pathof(DotCall))), "test")
tstmods = joinpath.(basedir, ["MyAs", "MyBs", "MyCs"])
for mod in tstmods
    mod in LOAD_PATH ||  push!(LOAD_PATH, mod)
end

using Test
using DotCall

println("Loading module MyAs")
using MyAs

println("Loading module MyBs")
using MyBs: MyB, addto!, MyBs

println("Loading module MyCs")
using MyCs: MyC, MyCs

function run_dotcall_checks()
@testset "DotCall.jl" begin
    y = MyA(3)
    @test y.sx(4) == 7
    @test MyAs.sx(y, 4) == 7
    @test y.mycos() == cos(y.data)
    @test y.y == 3
    @test_throws FieldError y.cf
    result = add_dotcalls(MyA, (:x, :sx, :cf))
    @test result == [(:cf, :cf)]
    result2 = add_dotcalls(MyA, (:x, :sx, :cf))
    @test isempty(result2)
    @test eltype(result2) <: Tuple{Symbol, Symbol}
    @test y.cf() == 1

    t = MyA(1)
    @test_throws FieldError t.not_a_property

    DotCall.__add_dynamic(MyA, :dyn, a -> 99)
    y = MyA(0)
    @test y.dyn() == 99
    @test :dyn in propertynames(y)


    z = MyB(3)
    result = z.sx(4)
    @test result == (:addto!, 7)
    @test MyBs.addto!(z, MyBs.sx, 4) == (:addto!, 7)

#    using MyCs: MyC, MyCs
    w = MyC(10)
    @test w.f(3) == 13
    @test w.f(3) == MyCs.f(w, 3)
    @test w.data == 10

    @test_throws DotCall.DotCallSyntaxException DotCall.@dotcallify AbstractVector (map = (v, f) -> map(f, v),)
    @test_throws ArgumentError @dotcallify Int (f, g, 1, 2)
end

end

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

#run_benchmarks()
