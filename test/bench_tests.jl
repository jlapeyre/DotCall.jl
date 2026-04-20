import DotCall
using BenchmarkTools
using Test
using Printf

try
    basedir
catch
    basedir = joinpath(dirname(dirname(pathof(DotCall))), "test")
    test_mods = joinpath.(basedir, "test_modules")
    test_mods in LOAD_PATH ||  push!(LOAD_PATH, test_mods)
end

using MyAs

@testset "benchmark test" begin
    _pr(t) = @sprintf("%.3g", t)

    for vec_length in (3, 50, 300)
        zin = collect(1:vec_length)
        z = MyA(zin)

        println("Timing sum vec_length = $vec_length")
        z.sum()
        MyAs.sum(z)
        t_dot = @belapsed $z.sum()
        t_std = @belapsed MyAs.sum($z)

        @show (t_dot, t_std)
        ratio = t_dot / t_std

        sratio = _pr(ratio)
        println("t_dot / t_std = ", sratio)

        @test  ratio < 1.2
        @test  ratio > 0.7
    end

    y = MyA(2)

    println("Timing sx...")

    y.sx(10)
    MyAs.sx(y, 10)

    t_dot = @belapsed $y.sx(10)
    t_std = @belapsed MyAs.sx($y, 10)

    @show (t_dot, t_std)
    ratio = t_dot / t_std

    sratio = _pr(ratio)
    println("t_dot / t_std = ", sratio)

    @test  ratio < 1.2
    @test  ratio > 0.7

    sx_dot(y, n) = sum((i,) -> y.sx(i), 1:n)
    sx_std(y, n) = sum((i,) -> MyAs.sx(y, i), 1:n)

    N = 10^3

    println("Timing sum sx...")
    sx_dot(y, N)
    sx_std(y, N)
    time_sx_dot = @belapsed $sx_dot($y, $N)

    time_sx_std = @belapsed $sx_std($y, $N)
    @show _pr(time_sx_dot)
    @show _pr(time_sx_std)
    time_ratio_sx = time_sx_dot / time_sx_std
    @show _pr(time_ratio_sx)
    @test time_ratio_sx < 1.2
    @test time_ratio_sx > 0.8

    # TODO: don't use expensive fp for this.
    sin_dot(y, n) = sum((i,) -> y.sin(), 1:n)
    sin_std(y, n) = sum((i,) -> MyAs.sin(y), 1:n)

    N = 2

    println("Timing sin...")
    time_sin_dot = @belapsed $sin_dot($y, $N)
#    println("Timing sin_std ...")
    time_sin_std = @belapsed $sin_std($y, $N)
    @show _pr(time_sin_dot)
    @show _pr(time_sin_std)
    time_ratio_sin = time_sin_dot / time_sin_std
    @show _pr(time_ratio_sin)
    @test time_ratio_sin < 1.2
    @test time_ratio_sin > 0.9
end # testset

nothing;
