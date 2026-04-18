module DotCall

function __add_dynamic end

export @dotcallify, add_dotcalls, is_dotcallified,
    dotcallified_properties, whichmodule

struct DotCallSyntaxException <: Exception
    msg::String
end

struct NotDotCallifiedException <: Exception
    type
end

function Base.showerror(io::IO, e::NotDotCallifiedException)
    print(io, lazy"Type $(e.type) is not DotCallified.")
end

struct AlreadyDotCallifiedException <: Exception
    type
end

function Base.showerror(io::IO, e::AlreadyDotCallifiedException)
    print(io, lazy"Type $(e.type) is already DotCallified. This can only be done once.")
end

# TODO: reorganize so we don't have to do this.
function _unesc(expr::Expr)
    expr.head === :escape && length(expr.args) == 1 &&
        return only(expr.args)
    throw(ArgumentError("Non-user error: Expression is not escaped"))
end

@inline _is_symbol(ex) = isa(ex, Symbol)
@inline _is_head(ex, _head) = (_is_expr(ex) && ex.head === _head)
@inline _is_tuple(ex) = _is_head(ex, :tuple)
@inline _is_expr(ex) = isa(ex, Expr)
@inline _is_assignment(ex) = _is_head(ex, :(=))

function _dotcallify(_Type; functup=:(()), callmethod=nothing, _getproperty=:getfield)
    _Type_esc = esc(_Type)
    named_tup_pairs = []
    _unesc_named_tup_pairs = []
    for ex in functup.args
        if isa(ex, Symbol)
            push!(named_tup_pairs, ((esc(ex)), (esc(ex))))
            push!(_unesc_named_tup_pairs, (ex, ex))
        elseif _is_head(ex, :(=))
            a = ex.args
            push!(named_tup_pairs, ((esc(a[1])), (esc(a[2]))))
            push!(_unesc_named_tup_pairs, (a[1], a[2]))
        else
            throw(ArgumentError("Expecting a function name or sym=func"))
        end
    end
    unesc_named_tup_pairs = (_unesc_named_tup_pairs...,)
    # Declare functions in case no methods for them are yet defined
    func_decl = Expr(:block, (:(function $func end) for (sym, func) in named_tup_pairs if isa(_unesc(func), Symbol))...)

    # Build a NamedTuple like (f=f, g=g, ....)
    tuple_arg = ((:($sym = $func) for (sym, func) in named_tup_pairs)...,)
    named_tuple = Expr(:const, Expr(:(=), :FuncMap, Expr(:tuple, tuple_arg...)))
    push!(func_decl.args, named_tuple)

    # Create a single function to call rather than generating one after a symbol matches.
    # The compiler can elide the latter only sometimes
    if callmethod === nothing
        callcode = :(callmethod(q::$_Type_esc, meth::Function, args...) = meth(q, args...);)
        _callmethod = :callmethod
    else # The user can also supply a function external to the macro to call instead.
        _callmethod = esc(callmethod) # use the user-supplied method
        callcode = :(nothing)
    end
    # The last thing to try before throwing an error is a slow lookup in a Dict.  This does
    # not slow any of the earlier lookups. Probably worse: the compiler can do less
    # optimization since the required function is not known at compile time.
    getfieldcode = _emit_getfield_code(_getproperty, _Type_esc)
    _getprop = _emit_getproperty_code(callcode, _Type_esc, _getproperty,
                                      _callmethod, callmethod, getfieldcode, unesc_named_tup_pairs)
    push!(func_decl.args, _getprop)
    return func_decl
end

# call getfield, or a  user-supplied function
function _emit_getfield_code(_getproperty, _Type_esc)
    _getproperty !== :getfield && return :($(esc(_getproperty))(a, f))
    return quote
            hasfield($_Type_esc, f) && return getfield(a, f)
            haskey(DYNAMIC_PROPERTIES, f) && return addfunc(DYNAMIC_PROPERTIES[f])
            return throw(FieldError(typeof(a), f))
            #                          ts = string($nType_to_dotcallify)
            #                          error("$ts has no property or key \"$f\"")
    end
end

# The type annotations here are only for clarity. There may be valid cases that are not covered by these annotations
function _emit_getproperty_code(call_method_def::Union{Expr, Symbol}, _Type_esc,
                                      _getproperty,
                                      _callmethod, call_method_sym::Union{Symbol, Nothing}, getfieldcode, unesc_named_tup_pairs)
    quote
        $call_method_def;
        const DYNAMIC_PROPERTIES = Dict{Symbol,Any}();
        const private_properties = (__dotcall_list__ = FuncMap, __dotcall_list__expr = $(QuoteNode(unesc_named_tup_pairs)),
                            __dotcall_callmethod__ = $(QuoteNode(call_method_sym)), __dotcall_getproperty__ = $(QuoteNode(_getproperty)),
                            __module__ = @__MODULE__);
        function Base.getproperty(a::$_Type_esc, f::Symbol)
            addfunc(func::Function) = (args...) -> ($_callmethod)(a, func, args...);
            addfunc(notfunc) = notfunc;
            f in keys(private_properties) && return getfield(private_properties, f)
            f in keys(FuncMap) && return addfunc(getproperty(FuncMap, f))
            $getfieldcode;
            # I don't know why I disabled the following line. It was part of a commit
            # with message "Stop mysterious bug in QuantumCircuits.jl"
            #                $(esc(_getproperty))(a, f) # call getfield, or a  user-supplied function
        end;
        function Base.getproperty(t::Type{$_Type_esc}, f::Symbol)
            f in keys(private_properties) && return getfield(private_properties, f)
            return getfield(t, f)
        end;

        function Base.propertynames(a::$_Type_esc, private::Bool=false)
            fields = parentmodule($_Type_esc) === private_properties.__module__ ? fieldnames($_Type_esc) : ()
            pnames = (fields..., keys(FuncMap)..., keys(DYNAMIC_PROPERTIES)...)
            return private ? (pnames..., keys(private_properties)...) : pnames
        end;

        function Base.propertynames(::Type{$_Type_esc}, private::Bool=false)
            return private ?
                (fieldnames(typeof($_Type_esc))..., keys(private_properties)...) :
                fieldnames(typeof($_Type_esc))
            # if private
            #     return (fieldnames(typeof($nType_to_dotcallify))..., keys(private_properties)...)
            # else
            #     return fieldnames(typeof($nType_to_dotcallify))
            # end
        end;
        #            function (@__MODULE__).__add_dynamic(::Type{$nType_to_dotcallify}, f::Symbol, val)
        import DotCall: __add_dynamic
        function DotCall.__add_dynamic(::Type{$_Type_esc}, f::Symbol, val)
            # TODO: probably want to prohibit clobbering
            DYNAMIC_PROPERTIES[f] = val
        end;
    end
end

"""
    @dotcallify(T, (f1, f2, alias = othermod.f); callmethod=nothing, getproperty=getfield)

Enable zero-overhead `obj.f(args...)` calls for a set of functions on instances of `T`


E.g., `obj.f(args...)` dispatches to `f(obj, args...)`.

- Functions: each entry is `:name` or `:(name = func)`. `name` becomes the property.
  If `func` is not callable, it is returned as a value (not called). E.g. `@dotcallify MyStruct (y=3,)`.
  Callable objects meant to be called must be wrapped in a function.
- Keywords:
  - `callmethod`: if given, `obj.f(args...)` becomes `callmethod(obj, f, args...)`.
  - `getproperty`: handler used to resolve non-dotcall properties (default uses `getfield`
    with an extra lookup for dynamically added properties).
- Notes: Must be called after defining `T`; functions can be defined later.
  Writes `Base.getproperty`/`Base.propertynames` methods specialized on `T`.
  May be called only once per `T`.

If an element of the `Tuple` is an assignment `sym = func`, then `sym` is the property
that will call `func`. `sym` must be a simple identifier (a symbol). `func` is not
required to be a symbol. For example `myf = Base._unexportedf`.

`getproperty` must be a function. If given, it is called rather than `getfield`, when looking up a
property that is not on the list of functions. This can be useful if you want further
specialized behavior of `getproperty`.

`T` must be a concrete type (abstract types are not supported).

# Examples:

* Use within a module

```julia
module Amod
import DotCall

struct A
    x::Int
end

DotCall.@dotcallify A (w, z)

w(a::A, y) = a.x + y
z(a::A, x, y) = a.x + y + x
end # module
```
```julia-repl
julia> a = Amod.A(3);

julia> Amod.w(a, 4) == a.w(4) == 7
true

julia> DotCall.whichmodule(a)
Main.Amod

julia> DotCall.dotcallified_properties(a)
(w = Main.Amod.w, z = Main.Amod.z)
```

* The following two calls have the same effect.

```julia
@dotcallify(Type_to_dotcallify, (f1, f2, ...))

@dotcallify(Type_to_dotcallify, (f1, f2, ...); callmethod=nothing, getproperty=getfield)
```
"""
macro dotcallify(T, args...)
    _T = Core.eval(__module__, T)
    isabstracttype(_T) && return
    quote
        throw(DotCallSyntaxException(
            LazyString("@dotcallify: cannot dotcallify abstract type ", $_T))
              )
    end
    is_dotcallified(_T) &&
        return :(throw(AlreadyDotCallifiedException($_T)))
    _prep_dotcallify(T, args...)  # Generate and return code
end

"""
    is_dotcallified(::Type{T}) -> Bool

Return `true` if `@dotcallify` has been applied to `T`.
"""
is_dotcallified(::Type{T}) where T = :__dotcall_list__ in propertynames(T, true)

macro _add_dotcalls(T, args...)
    code = _prep_dotcallify(T, args...)
    return code
end

# _Type is Symbol or UnionAll, possibly other types as well
function _prep_dotcallify(_Type, args...)
    argd = _parse_dotcall_args(args)
    argd isa Expr && return argd # Found a syntax error
    return _dotcallify(_Type; functup=argd[:functup], callmethod=argd[:callmethod], _getproperty=argd[:getproperty])
end

# Return a dictionary containing the parsed arguments
# or else code that throws an exception.
function _parse_dotcall_args(args)
    argd = Dict{Symbol,Any}()
    argd[:functup] = :(())
    argd[:callmethod] = nothing
    argd[:getproperty] = :getfield
    for arg in args
        if _is_tuple(arg)
            argd[:functup] = arg
        elseif _is_assignment(arg)
            length(arg.args) == 2 || return :(throw(DotCallSyntaxException("@dotcallify: Bad assignment")))
            (sym, rhs) = (arg.args...,)
            _is_symbol(sym) || return :(throw(DotCallSyntaxException("@dotcallify: LHS is not a symbol")))
            haskey(argd, sym) || return :(throw(DotCallSyntaxException(LazyString("@dotcallify: Invalid keyword ", $sym))))
            argd[sym] = rhs
        else
            return :(throw(DotCallSyntaxException(LazyString("@dotcallify: Invalid argument ", $arg))))
        end
    end
    return argd
end


"""
    add_dotcalls(::Type{T}, dotcalllist) -> Vector{Tuple{Symbol,Symbol}}

Add more dot-callable properties to a type `T` that was already dotcallified.

`dotcalllist` is an iterable of `Symbol` or pairs `:(name = func)`.
Existing entries are left unchanged.
Returns the pairs that were actually added (in `(name, funcname)` form).

# Examples
```julia-repl
julia> dotcallified_properties(MyA)
(sx = MyAs.sx, x = MyAs.x, sin = sin, y = 3, mycos = MyAs.var"#1#3"())

julia> add_dotcalls(MyA, (:x, :sx, :cf))
1-element Vector{Tuple{Symbol, Symbol}}:
 (:cf, :cf)

julia> add_dotcalls(MyA, (:x, :sx, :cf))
Tuple{Symbol,Symbol}[]
```
"""
function add_dotcalls(::Type{DottedT}, dotcalllist) where DottedT
    is_dotcallified(DottedT) || throw(NotDotCallifiedException(DottedT))


    toadd = filter(x -> !in(first(x), keys(DottedT.__dotcall_list__)),
                   [isa(y, Symbol) ? (y, y) : (y.args...,) for y in dotcalllist])
    isempty(toadd) && return Tuple{Symbol, Symbol}[]
    expr = (DottedT.__dotcall_list__expr..., toadd...)
    expreq = ((:($(x[1])=$(x[2])) for x in expr)...,)
    callmethod = DottedT.__dotcall_callmethod__
    _getproperty = DottedT.__dotcall_getproperty__
    # Delete methods to supress warning on overwriting `Core.eval(...` lines.
    _un_dotcall(DottedT)

    Core.eval(DottedT.__module__, :(using DotCall: @_add_dotcalls))
    Core.eval(DottedT.__module__,
              :(@_add_dotcalls $DottedT callmethod=$callmethod getproperty=$_getproperty ($(expreq...),)))
    return toadd
end

function _un_dotcall(::Type{DottedT}) where DottedT
    hasmethod(Base.getproperty, (DottedT, Symbol)) && Base.delete_method(which(Base.getproperty, (DottedT, Symbol)))
    hasmethod(Base.getproperty, (Type{DottedT}, Symbol)) && Base.delete_method(which(Base.getproperty, (Type{DottedT}, Symbol)))
    hasmethod(Base.propertynames, (DottedT,)) && Base.delete_method(which(Base.propertynames, (DottedT,)))
    hasmethod(Base.propertynames, (DottedT, Bool)) && Base.delete_method(which(Base.propertynames, (DottedT, Bool)))
    hasmethod(Base.propertynames, (Type{DottedT},)) && Base.delete_method(which(Base.propertynames, (Type{DottedT},)))
    hasmethod(Base.propertynames, (Type{DottedT}, Bool)) && Base.delete_method(which(Base.propertynames, (Type{DottedT}, Bool)))
    hasmethod(DotCall.__add_dynamic, (Type{DottedT}, Symbol, Any)) && Base.delete_method(which(DotCall.__add_dynamic, (Type{DottedT}, Symbol, Any)))
end

"""
    dotcallified_properties(::Type{T}) -> NamedTuple

Return the `NamedTuple` mapping property names to the functions or values
registered by `@dotcallify` (including any added via `add_dotcalls`).
"""
function dotcallified_properties(::Type{T}) where T
    is_dotcallified(T) || throw(NotDotCallifiedException(T))
    return T.__dotcall_list__
end

"""
    whichmodule(::Type{T}) -> Module

Return the module in which `@dotcallify` was invoked for `T`.

This is stored by DotCall and may differ from where `T` itself was defined.
"""
function whichmodule(::Type{T}) where T
    is_dotcallified(T) || throw(NotDotCallifiedException(T))
    return T.__module__
end

end # module DotCall
