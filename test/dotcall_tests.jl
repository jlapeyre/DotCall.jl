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

    # `@eval`: the code `@dotcallify` generates must run at top level.
    @test_throws DotCall.DotCallSyntaxException @eval DotCall.@dotcallify AbstractVector (map = (v, f) -> map(f, v),)
    @test_throws ArgumentError @eval @dotcallify Int (f, g, 1, 2)
end

@testset "properties" begin
    # The type object is untouched by DotCall (X2): same as Base.
    @test propertynames(MyA) == (:var, :body)
    @test propertynames(MyA, true) == propertynames(MyA)
    @test propertynames(MyA{Int}) == fieldnames(DataType)
    @test MyA.body === MyA{MyA.var}
    @test which(getproperty, (Type{MyA{Int}}, Symbol)).module === Base
    @test which(propertynames, (Type{MyA{Int}},)).module === Base
    @test fieldnames(MyA) == (:data,)
    z = MyA(4.1)
    @test propertynames(z) == (:data, :sx, :x, :sin, :sum, :y, :mycos)
    @test propertynames(z, true) == propertynames(z)
    # DotCall's data is no longer reachable as properties (X2)
    @test_throws NoPropertyError z.__module__
    @test_throws NoPropertyError MyA{Int}.__module__
    @test is_dotcallified(MyA) && is_dotcallified(MyA{Int})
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
    @test_throws DotCall.AlreadyDotCallifiedException @eval @dotcallify MyA (sx, x)
    @test whichmodule(MyA) == MyAs
    @test_throws DotCall.NotDotCallifiedException whichmodule(Float64)
    @test_throws DotCall.DotCallSyntaxException @eval @dotcallify Int 3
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

    add_dynamic!(A, :dyn, a -> 99)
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

module X5Def
abstract type Hiding end
Base.propertynames(::Hiding) = (:visible,)
Base.propertynames(::Hiding, private::Bool) = private ? (:visible, :hidden) : (:visible,)
struct H <: Hiding
    visible::Int
    hidden::Int
end
abstract type Hiding1 end
Base.propertynames(::Hiding1) = (:visible,)   # 1-argument method only
struct H1 <: Hiding1
    visible::Int
    hidden::Int
end
struct S
    a::Int
    b::Int
end
struct E   # its own propertynames is replaced by @dotcallify's
    e::Int
end
Base.propertynames(::E) = (:custom,)
end # module X5Def

module X5Other
using DotCall: @dotcallify
import ..X5Def
f(s) = 1
g(s) = 2
@dotcallify X5Def.S (f,)
@dotcallify X5Def.H (f,)
@dotcallify X5Def.H1 (f,)
end # module X5Other

# Julia warns that DotCall's method replaces `propertynames(::E)`; that is expected here.
# (Julia 1.12 prints the warning anyway.)
redirect_stderr(devnull) do
    @eval X5Other @dotcallify X5Def.E (f,)
end

@testset "X5: propertynames starts from the original propertynames" begin
    s = X5Def.S(1, 2)
    @test propertynames(s) == (:a, :b, :f)
    @test propertynames(s, true) == (:a, :b, :f)
    @test add_dotcalls(X5Def.S, (:g,)) == [(:g, :g)]
    @test propertynames(s) == (:a, :b, :f, :g)
    h = X5Def.H(1, 2)
    @test propertynames(h) == (:visible, :f)
    @test propertynames(h, true) == (:visible, :hidden, :f)
    h1 = X5Def.H1(1, 2)
    @test propertynames(h1) == (:visible, :f)
    @test propertynames(h1, true) == (:visible, :f)
    # `propertynames(::E)` has the same signature as DotCall's method. Julia >= 1.10 replaces it
    # (DotCall then starts from `fieldnames`); Julia 1.7 calls the two methods ambiguous.
    if VERSION >= v"1.10"
        @test propertynames(X5Def.E(1)) == (:e, :f)
    else
        @test_throws MethodError propertynames(X5Def.E(1))
    end
end

# X7: `struct` and `@dotcallify` in one block. At top level the whole block is
# macro-expanded before it runs, so `@dotcallify` can't look `T` up at expansion.
module X7Mod
using DotCall: @dotcallify
begin
    struct OneBlock
        x::Int
    end
    @dotcallify OneBlock (f,)
    f(o::OneBlock) = o.x + 1
end
end # module X7Mod

@testset "X7: struct and @dotcallify in one block" begin
    @test X7Mod.OneBlock(1).f() == 2
    @test is_dotcallified(X7Mod.OneBlock)
    @test_throws UndefVarError @eval module X7Undefined
        using DotCall: @dotcallify
        @dotcallify NotDefinedAnywhere (f,)
    end
end

# X3: keywords after `;` in the form with parentheses.
module X3Mod
using DotCall: @dotcallify
struct A
    x::Int
end
struct B
    x::Int
end
struct C
    x::Int
end
cm(o, f, args...) = (:cm, f(o, args...))
callmethod(o, f, args...) = (:callmethod, f(o, args...))
gp(o, s::Symbol) = s === :double ? 2 * getfield(o, :x) : getfield(o, s)
f(o) = o.x
@dotcallify(A, (f,); callmethod = cm)
@dotcallify(B, (f,); callmethod, getproperty = gp)   # `; callmethod` means `callmethod = callmethod`
@dotcallify(C; callmethod = cm)
end # module X3Mod

@testset "X3: keywords after ;" begin
    @test X3Mod.A(1).f() == (:cm, 1)
    @test X3Mod.B(2).f() == (:callmethod, 2)
    @test X3Mod.B(2).double == 4
    @test is_dotcallified(X3Mod.C)
    for (code, msg) in [
            (:(@dotcallify(NotDotcallified, (f,); foo = 1)), "@dotcallify: Invalid keyword foo"),
            (:(@dotcallify(; callmethod = cm)), "@dotcallify: no type given"),
        ]
        err = try
            eval(code)
            nothing
        catch e
            e
        end
        @test err isa DotCallSyntaxException && err.msg == msg
    end
end

# X4: `add_dynamic!` (was the internal `__add_dynamic`)
module X4Mod
using DotCall: @dotcallify
struct A
    x::Int
end
struct B
    x::Int
end
struct Never
    x::Int
end
gp(b, s::Symbol) = getfield(b, s)
f(a) = 1
@dotcallify A (f,)
@dotcallify B getproperty=gp (f,)
end # module X4Mod

@testset "X4: add_dynamic!" begin
    A = X4Mod.A
    a = A(5)
    @test add_dynamic!(A, :plus, (a, y) -> a.x + y) isa Function
    @test a.plus(1) == 6                  # usable at once, in the same function
    @test add_dynamic!(A, :val, 3) == 3
    @test a.val == 3
    add_dynamic!(A, :val, 4)              # a dynamic name may be replaced
    @test a.val == 4
    pn = propertynames(a)   # dynamic names are in a Dict: no fixed order
    @test pn[1:2] == (:x, :f) && Set(pn[3:end]) == Set([:plus, :val]) && length(pn) == 4
    @test_throws ArgumentError add_dynamic!(A, :f, 0)      # registered with @dotcallify
    @test_throws ArgumentError add_dynamic!(A, :x, 0)      # a field
    @test_throws ArgumentError add_dynamic!(X4Mod.B, :y, 0) # custom getproperty
    @test_throws NotDotCallifiedException add_dynamic!(X4Mod.Never, :y, 0)
    @test a.f() == 1 && a.x == 5
    # The old internal name still works, with a deprecation warning.
    @test (@test_deprecated DotCall.__add_dynamic(A, :old, 7)) == 7
    @test a.old == 7
end
