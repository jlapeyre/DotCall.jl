import DotCall
using BenchmarkTools
using Test
using Printf

basedir = joinpath(dirname(dirname(pathof(DotCall))), "test")
tstmods = joinpath.(basedir, ["MyAs", "MyBs", "MyCs"])
for mod in tstmods
    mod in LOAD_PATH ||  push!(LOAD_PATH, mod)
end

using MyAs
using MyBs
using MyCs

@testset "benchmark test" begin
    _pr(t) = @sprintf("%.3g", t)

    y = MyA(2)
    sx_dot(y, n) = sum((i,) -> y.sx(i), 1:n)
    sx_std(y, n) = sum((i,) -> MyAs.sx(y, i), 1:n)

    N = 10^3
#    println("Timing sx_dot ...")
    time_sx_dot = @belapsed $sx_dot($y, $N)
#    println("Timing sx_std ...")
    time_sx_std = @belapsed $sx_std($y, $N)
    @show _pr(time_sx_dot)
    @show _pr(time_sx_std)
    time_ratio_sx = time_sx_dot / time_sx_std
    @show _pr(time_ratio_sx)
    @test time_ratio_sx < 1.1
    @test time_ratio_sx > 0.9

    # TODO: don't use expensive fp for this.
    sin_dot(y, n) = sum((i,) -> y.sin(), 1:n)
    sin_std(y, n) = sum((i,) -> MyAs.sin(y), 1:n)

    N = 2
#    println("Timing sin_dot ...")
    time_sin_dot = @belapsed $sin_dot($y, $N)
#    println("Timing sin_std ...")
    time_sin_std = @belapsed $sin_std($y, $N)
    @show _pr(time_sin_dot)
    @show _pr(time_sin_std)
    time_ratio_sin = time_sin_dot / time_sin_std
    @show _pr(time_ratio_sin)
    @test time_ratio_sin < 1.1
    @test time_ratio_sin > 0.9
end # testset
