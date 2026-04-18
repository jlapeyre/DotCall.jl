# @testset "namespace collisions" begin
#     MyAs.eval(:(struct Z end))
# #    MyAs.eval(:(DotCall.@dotcallify Z ()))
# #    @test_throws UndefVarError MyAs.eval(:(DotCall.@dotcallify Z ()))
# end

@testset "DotCall.jl" begin
    y = MyA(3)
    @test y.sx(4) == 7
    @test MyAs.sx(y, 4) == 7
    @test y.mycos() == cos(y.data)
    @test y.y == 3
    @test_throws FieldError y.cf
#    @test_throws ErrorException y.cf # find a better error to throw
#    @test_throws KeyError y.cf  # if we look up in dynamic dict
    result = add_dotcalls(MyA, (:x, :sx, :cf))
    @test result == [(:cf, :cf)]
    result2 = add_dotcalls(MyA, (:x, :sx, :cf))
    @test isempty(result2)
    @test eltype(result2) <: Tuple{Symbol, Symbol}
    @test y.cf() == 1

    t = MyA(1)
    @test_throws FieldError t.not_a_property
#    @test_throws ErrorException t.not_a_property
    @test_broken begin
        e = try
            t.not_a_property
            nothing
        catch ex
            ex
        end
        e isa ArgumentError
    end

    DotCall.__add_dynamic(MyA, :dyn, a -> 99)
    y = MyA(0)
    @test y.dyn() == 99
    @test :dyn in propertynames(y)

    using MyBs: MyB, addto!, MyBs
    z = MyB(3)
    result = z.sx(4)
    @test result == (:addto!, 7)
    @test MyBs.addto!(z, MyBs.sx, 4) == (:addto!, 7)

    using MyCs: MyC, MyCs
    w = MyC(10)
    @test w.f(3) == 13
    @test w.f(3) == MyCs.f(w, 3)
    @test w.data == 10

    Main.eval(:(module ShadowFieldMod; using DotCall: @dotcallify; struct S; f::Int; end; g(s) = 99; @dotcallify S (f = g,); end))
    # Main.eval(:(
    #     module ShadowFieldMod
    #     using DotCall
    #     @dotcallify struct S
    #         f::Int
    #     end
    #     g(s) = 99
    #     @dotcallify S (f = g,)
    #     end
    # ))
    using .ShadowFieldMod
    s = ShadowFieldMod.S(10)
    @test s.f() == 99
    @test_broken s.f == 10

end

@testset "properties" begin
    @test propertynames(MyA) == (:var, :body)
    @test propertynames(MyA, true) == (:var, :body, :__dotcall_list__, :__dotcall_list__expr,
                                       :__dotcall_callmethod__, :__dotcall_getproperty__, :__module__)
    @test fieldnames(MyA) == (:data,)
    z = MyA(4.1)
    @test propertynames(z) == (:data, :sx, :x, :sin, :y, :mycos, :cf, :dyn)
    @test propertynames(z, true) == (:data, :sx, :x, :sin, :y, :mycos, :cf, :dyn,
                                  :__dotcall_list__, :__dotcall_list__expr, :__dotcall_callmethod__, :__dotcall_getproperty__, :__module__)
    @test_throws MethodError fieldnames(z)
end

@testset "dotcallified_properties" begin
    props = dotcallified_properties(MyA)
    @test props.sx == MyAs.sx
    @test props.x == MyAs.x
    @test props.cf == MyAs.cf
    @test props.y == 3
    @test props.sin == Base.sin
    @test isa(props.mycos, Function)
    @test length(props) == 6

    @test_throws DotCall.NotDotCallifiedException dotcallified_properties(Int)
    @test_throws DotCall.AlreadyDotCallifiedException @macroexpand @dotcallify MyA (sx, x)
    @test whichmodule(MyA) == MyAs
    @test_throws DotCall.NotDotCallifiedException whichmodule(Float64)
    @test_throws DotCall.DotCallSyntaxException @macroexpand @dotcallify Int 3
end
