# The exception `getfield` throws for a missing field.
const NoPropertyError = isdefined(Core, :FieldError) ? Core.FieldError : ErrorException

# Bytes allocated by `f(args...)`, measured after a warm-up call. This must be a
# separate function, specialized on `f` and the argument types: measured inside
# `@test`, Julia 1.7-1.11 count 16-32 bytes for boxing the result, which is
# test overhead, not DotCall (T6).
@noinline function allocated_after_warmup(f::F, args::Vararg{Any, N}) where {F, N}
    f(args...)
    return @allocated f(args...)
end

# Check that `f(args...)` infers a return type `<: T` and does not allocate.
function assert_rt(f::F, ::Type{T}, args::Vararg{Any, N}) where {F, T, N}
    @test (@inferred f(args...)) isa T
    @test allocated_after_warmup(f, args...) == 0
    return nothing
end

@testset "MyAs return types" begin

    # MyAs Int

    y = MyA(3)
    assert_rt(y.sx, Int, 4)
    assert_rt(() -> y.x(), Int)
    assert_rt(() -> y.sin(), Float64)
    assert_rt(() -> y.mycos(), Float64)
    @test y.y isa Int

    #  MyAs Float64

    y2 = MyA(3.0)
    assert_rt(y2.sx, Float64, 3)
    assert_rt(() -> y2.x(), Float64)
    assert_rt(() -> y2.sin(), Float64)
    assert_rt(() -> y2.mycos(), Float64)

    using MyBs: MyB, addto!, MyBs

    z = MyB(3)
    assert_rt(z.sx, Tuple{Symbol,Int}, 4)
    assert_rt(z.sin, Tuple{Symbol,Float64})
    assert_rt(() -> MyBs.addto!(z, MyBs.sx, 4), Tuple{Symbol,Int})

    using MyCs: MyC, MyCs
    w = MyC(10)
    assert_rt(w.f, Int, 3)
    @test w.data isa Int
end

@testset "DotCall.jl" begin
    y = MyA(3)
    @test y.sx(4) == 7
    @test MyAs.sx(y, 4) == 7
    @test y.mycos() == cos(y.data)
    @test y.y == 3
    @test_throws NoPropertyError y.cf  # MyAs.cf exists, but is not registered

    t = MyA(1)
    @test_throws NoPropertyError t.not_a_property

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

    @test_throws DotCall.DotCallSyntaxException DotCall.@dotcallify AbstractVector (map = (v, f) -> map(f, v),)
    @test_throws ArgumentError @dotcallify Int (f, g, 1, 2)
end

@testset "properties" begin
    # Same as Base: the fields of the type's own type (`UnionAll` or `DataType`).
    @test propertynames(MyA) == (:var, :body)
    @test propertynames(MyA, true) == (:var, :body, :__dotcall_list__, :__dotcall_list__expr,
                                       :__dotcall_callmethod__, :__dotcall_getproperty__, :__dotcall_dynamic__, :__module__)
    @test propertynames(MyA{Int}) == fieldnames(DataType)
    @test propertynames(MyA{Int}, true) == (fieldnames(DataType)..., :__dotcall_list__, :__dotcall_list__expr,
                                            :__dotcall_callmethod__, :__dotcall_getproperty__, :__dotcall_dynamic__, :__module__)
    @test fieldnames(MyA) == (:data,)
    z = MyA(4.1)
    @test propertynames(z) == (:data, :sx, :x, :sin, :sum, :y, :mycos)
    @test propertynames(z, true) == (:data, :sx, :x, :sin, :sum, :y, :mycos,
                                  :__dotcall_list__, :__dotcall_list__expr, :__dotcall_callmethod__, :__dotcall_getproperty__, :__dotcall_dynamic__, :__module__)
    @test_throws MethodError fieldnames(z)
end

@testset "dotcall_properties" begin
    props = dotcall_properties(MyA)
    @test props.sx == MyAs.sx
    @test props.x == MyAs.x
    @test props.y == 3
    @test props.sin == Base.sin
    @test isa(props.mycos, Function)
    @test length(props) == 6

    @test_throws DotCall.NotDotCallifiedException dotcall_properties(Int)
    @test_throws DotCall.AlreadyDotCallifiedException @dotcallify MyA (sx, x)
    @test whichmodule(MyA) == MyAs
    @test_throws DotCall.NotDotCallifiedException whichmodule(Float64)
    @test_throws DotCall.DotCallSyntaxException @dotcallify Int 3
end

@testset "missing property (P1)" begin
    a = MyA(1)
    @test_throws NoPropertyError a.nope
    # Same exception type and message as `getfield` gives for a missing field.
    e_dot = try a.nope catch e; e end
    e_get = try getfield(a, :nope) catch e; e end
    @test typeof(e_dot) === typeof(e_get)
    @test sprint(showerror, e_dot) == sprint(showerror, e_get)
end

struct NotDotcallified  # Never dotcallified, so `@dotcallify` reaches argument parsing.
    x::Int
end

# Invalid arguments are reported as written, not evaluated.
@testset "invalid macro arguments (P4, P6)" begin
    for (code, msg) in [
            (:(@dotcallify NotDotcallified foo = bar (f,)), "@dotcallify: Invalid keyword foo"),
            (:(@dotcallify NotDotcallified notatuple), "@dotcallify: Invalid argument notatuple"),
            (:(@dotcallify NotDotcallified (f,) extra.thing), "@dotcallify: Invalid argument extra.thing"),
            (:(@dotcallify NotDotcallified 3), "@dotcallify: Invalid argument 3"),
            (:(@dotcallify 3 (f,)), "@dotcallify: 3 is not a type"),                  # P4
            (:(@dotcallify NotDotcallified(1) (f,)), "@dotcallify: NotDotcallified(1) is not a type"),  # P4
        ]
        err = try
            eval(code)
            nothing
        catch e
            e
        end
        @test err isa DotCallSyntaxException
        @test err isa DotCallSyntaxException && err.msg == msg
    end
    @test !is_dotcallified(NotDotcallified)
end

module QualifiedCallmethod
using DotCall: @dotcallify
module H
cm(obj, f, args...) = (:cm, f(obj, args...))
end
struct E
    x::Int
end
@dotcallify E callmethod = H.cm (f,)
f(e::E) = e.x
g(e::E, y) = e.x + y
end # module QualifiedCallmethod

@testset "qualified callmethod (P3)" begin
    E = QualifiedCallmethod.E
    @test E(3).f() == (:cm, 3)
    @test add_dotcalls(E, (:g,)) == [(:g, :g)]
    @test E(3).g(4) == (:cm, 7)
end

@testset "DotCallSyntaxException display (P7)" begin
    shown = sprint(showerror, DotCallSyntaxException("@dotcallify: Invalid argument x"))
    @test shown == "DotCallSyntaxException: @dotcallify: Invalid argument x"
end

# add_dotcalls and dynamic properties change the type, so they get their own type.
module AddLater
using DotCall: @dotcallify
struct A
    data::Int
end
@dotcallify A (sx,)
sx(a::A, x) = a.data + x
cf(a::A) = 1
bf(a::A) = 2
end # module AddLater

@testset "add_dotcalls and dynamic properties" begin
    A = AddLater.A
    y = A(3)
    @test_throws NoPropertyError y.cf
    @test add_dotcalls(A, (:sx, :cf)) == [(:cf, :cf)]
    result = add_dotcalls(A, (:sx, :cf))
    @test isempty(result)
    @test eltype(result) <: Tuple{Symbol, Symbol}
    @test y.cf() == 1
    @test y.sx(4) == 7
    @test dotcall_properties(A) == (sx = AddLater.sx, cf = AddLater.cf)
    @test propertynames(y) == (:data, :sx, :cf)

    DotCall.__add_dynamic(A, :dyn, a -> 99)
    @test A(0).dyn() == 99
    @test propertynames(y) == (:data, :sx, :cf, :dyn)

    # B3: no DotCall names in the user's module, also after add_dotcalls
    @test !isdefined(AddLater, :__add_dynamic)

    # B2: add_dotcalls keeps the dynamic properties
    @test add_dotcalls(A, (:bf,)) == [(:bf, :bf)]
    @test y.bf() == 2
    @test y.dyn() == 99
    @test propertynames(y) == (:data, :sx, :cf, :bf, :dyn)
    @test !isdefined(AddLater, :__add_dynamic)
end
