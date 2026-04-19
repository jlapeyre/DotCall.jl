using Printf
using BenchmarkTools

# @testset "bench" begin
#     y2 = MyA(3.0)
#     y2.sx(3)
#     tusual = @belapsed(MyAs.sx($y2, 3))
#     tdotcall = @belapsed($y2.sx(3))
#     @show tusual, tdotcall
# end

# TODO: Just use BenchmarkTools here
@testset "bench2" begin
    println("Benchmark tests...")

    y2 = MyA(3.0)

    # f_dotcall = (_=nothing) -> [y2.sx(i) for i in 1:100];
    # f_usual = (_=nothing) -> [MyAs.sx(y2, i) for i in 1:100];

    ninner = 10^3

    f_dotcall = (_=nothing) -> sum(i -> y2.sx(i), 1:ninner)
    f_usual = (_=nothing) -> sum(i -> MyAs.sx(y2, 3), 1:ninner)

    _pr(t) = @sprintf("%.3g", t)

    local t_dotcall
    local t_usual

    f_dotcall()
    f_usual()
    _ = @elapsed foreach(f_dotcall, 1:10)
    _ = @elapsed foreach(f_usual, 1:10)

    n = 10^6

    println("Measure: usual first, then dotcall")
    try
        GC.enable(false)
        GC.gc()
        t_usual = @elapsed foreach(f_usual, 1:n)
        GC.gc()
        t_dotcall = @elapsed foreach(f_dotcall, 1:n)
    finally
        GC.enable(true)
    end

#    err = (t_dotcall - t_usual) / t_dotcall
    err = (t_dotcall - t_usual) / t_usual
    println("bench: t_dotcall = $(_pr(t_dotcall)), t_usual = $(_pr(t_usual))")
#    println("bench: (t_dotcall - t_usual) / t_dotcall = $(_pr(err))")
    println("bench: (t_dotcall - t_usual) / t_usual = $(_pr(err))")
    @test abs(err) < 0.2

    println("Measure: reverse order: dotcall first, then usual")
    try # reverse order
        GC.enable(false)
        GC.gc()
        t_dotcall = @elapsed foreach(f_dotcall, 1:n)
        GC.gc()
        t_usual = @elapsed foreach(f_usual, 1:n)
    finally
        GC.enable(true)
    end

#    err = (t_dotcall - t_usual) / t_dotcall
    err = (t_dotcall - t_usual) / t_usual

    println("bench: t_dotcall = $(_pr(t_dotcall)), t_usual = $(_pr(t_usual))")
#    println("bench: (t_dotcall - t_usual) / t_dotcall = $(_pr(err))")
    println("bench: (t_dotcall - t_usual) / t_usual = $(_pr(err))")
    @test abs(err) < 0.2

    t_dotcall = @belapsed $f_dotcall() # foreach(f_dotcall, 1:n)
    t_usual = @belapsed $f_usual() #foreach(f_usual, 1:n)
    err = (t_dotcall - t_usual) / t_dotcall
    println("@belapsed")
    println("bench: t_dotcall = $(_pr(t_dotcall)), t_usual = $(_pr(t_usual))")
    println("bench: (t_dotcall - t_usual) / t_dotcall = $(_pr(err))")
    @test abs(err) < 0.2
end
