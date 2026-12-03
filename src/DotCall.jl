"""
`DotCall` — zero-overhead dot-call dispatch for user types.

- `@dotcallify(T, (f, g, alias = otherf); callmethod=nothing, getproperty=getfield)`
  makes `obj.f(args...)` call `ff(obj, args...)` (or `callmethod(obj, f, args...)` if given).

- `add_dotcalls(T, ...)` extends the property set; `dotcall_properties(T)` inspects it.

- `whichmodule(T)` shows where `@dotcallify` ran; `__add_dynamic` adds runtime properties.

- Defines `Base.getproperty`/`propertynames` specialized on `T`; internal helpers are underscored.
"""
module DotCall

function __add_dynamic end

export @dotcallify, add_dotcalls, is_dotcallified,
    dotcall_properties, whichmodule,
    DotCallSyntaxException,
    NotDotCallifiedException,
    AlreadyDotCallifiedException

"""
    DotCallSyntaxException(msg::String)

Thrown when @dotcallify receives invalid syntax, arguments, or keywords.
Fields: msg::String — human-readable explanation.
"""
struct DotCallSyntaxException <: Exception
    msg::String
end

function Base.showerror(io::IO, e::DotCallSyntaxException)
    return print(io, "DotCallSyntaxException: ", e.msg)
end

"""
    NotDotCallifiedException(type)

Thrown when an API requires a dotcallified type but `type` has not been dotcallified.
Fields: type — the offending type.
"""
struct NotDotCallifiedException <: Exception
    type
end

function Base.showerror(io::IO, e::NotDotCallifiedException)
    return print(io, "Type ", e.type, " is not DotCallified.")
end

"""
    AlreadyDotCallifiedException(type)

Thrown when attempting to dotcallify `type` more than once.
Fields: type — the already dotcallified type.
"""
struct AlreadyDotCallifiedException <: Exception
    type
end

function Base.showerror(io::IO, e::AlreadyDotCallifiedException)
    return print(io, "Type ", e.type, " is already DotCallified. This can only be done once.")
end

@inline _is_symbol(ex) = isa(ex, Symbol)
@inline _is_head(ex, _head) = (_is_expr(ex) && ex.head === _head)
@inline _is_tuple(ex) = _is_head(ex, :tuple)
@inline _is_expr(ex) = isa(ex, Expr)
@inline _is_assignment(ex) = _is_head(ex, :(=))

function _parse_dotcall_properties(prop_func_tuple)
    _named_tup_pairs = []
    _unesc_named_tup_pairs = []
    for ex in prop_func_tuple.args
        (prop, func) =
            isa(ex, Symbol) ? (ex, ex) :
            _is_head(ex, :(=)) ? (ex.args[1], ex.args[2]) :
            return nothing
        push!(_named_tup_pairs, ((esc(prop)), (esc(func))))
        push!(_unesc_named_tup_pairs, (prop, func))
    end
    unesc_named_tup_pairs = (_unesc_named_tup_pairs...,)
    escaped_named_tup_pairs = ((:($sym = $func) for (sym, func) in _named_tup_pairs)...,)
    return (escaped_named_tup_pairs, unesc_named_tup_pairs)
end

function _dotcallify(_Type; functup = :(()), callmethod = nothing, _getproperty = :getfield)
    _escaped_Type = esc(_Type)

    parse_prop_result = _parse_dotcall_properties(functup)
    isnothing(parse_prop_result) && return :(throw(ArgumentError("Expecting a function name or sym=func")))
    (escaped_pairs, unesc_pairs) = parse_prop_result

    # Declare functions in case no methods for them are yet defined
    func_decl = Expr(:block, (:(function $(esc(func)) end) for (sym, func) in unesc_pairs if isa(func, Symbol))...)

    # Build a NamedTuple like (f=f, g=g, ....)
    # FuncMap: per-type constant NamedTuple mapping property Symbols to entries.
    # Entries may be Functions or values; getproperty wraps Functions via callmethod, returns values as-is.
    # Keys(FuncMap) are the dotcallified properties; used by propertynames(obj) and dotcall_properties(T).
    # FuncMap is not mutated at runtime; add_dotcalls regenerates this binding to extend it.
    # Distinct from DYNAMIC_PROPERTIES, which holds runtime-added entries.
    push!(
        func_decl.args,
        let
            property_to_func_map = Expr(:(=), :FuncMap, Expr(:tuple, escaped_pairs...))
            const_named_tuple = Expr(:const, property_to_func_map)
        end
    )
    # Create a single function to call rather than generating one after a symbol matches.
    # The compiler can elide the latter only sometimes.
    if callmethod === nothing
        callcode = :(local _callmethod_ref = (q, meth::Function, args...) -> meth(q, args...))
        _callmethod = :_callmethod_ref
    else # The user can also supply a function external to the macro to call instead.
        _callmethod = esc(callmethod) # use the user-supplied method
        callcode = :(nothing)
    end
    # The last thing to try before throwing an error is a slow lookup in a Dict.  This does
    # not slow any of the earlier lookups. Probably worse: the compiler can do less
    # optimization since the required function is not known at compile time.
    getfieldcode = _emit_getfield_code(_getproperty, _escaped_Type)

    push!(
        func_decl.args,

        _emit_getproperty_code(
            _escaped_Type,   # Type to dotcallify
            unesc_pairs, # pairs mapping properties to functions
            callcode,
            _getproperty,
            _callmethod,
            callmethod,
            getfieldcode,
        )
    )
    return func_decl
end

"""
The following line
```
_as_property(f::Function) = (args...) -> (_callmethod_ref)(a, f, args...)
```
Does:
- It defines a method for _as_property when given a Function f.
- It returns a new anonymous function (a closure) that takes varargs args....
- That returned function, when invoked, calls _callmethod_ref(a, f, args...), i.e.:
  - binds the instance a from the surrounding scope,
  - uses the callmethod adapter _callmethod_ref,
  - forwards the caller’s arguments to f via that adapter.
- It captures a and _callmethod_ref lexically; it does not call f at definition time.
- Net effect: adapt a stored function into a property value that behaves like obj.f(args...) with custom callmethod.

# Example
```
 _callmethod_ref = addto!
 a = MyB(3)
 g = _as_property(MyBs.sx)
 g(4)  # calls addto!(a, MyBs.sx, 4)
```
"""
function _emit_getproperty_code(
        _escaped_Type,  # Type to dotcallify
        unesc_pairs,
        call_method_def::Union{Expr, Symbol},
        dotcall_getproperty,
        _callmethod,
        call_method_sym,  # Symbol, Expr (e.g. `Mod.f`), or nothing
        getfieldcode,
    )
    return quote
        $call_method_def
        const DYNAMIC_PROPERTIES = Dict{Symbol, Any}()

        # Expose FuncMap for introspection: T.__dotcall_list__ === FuncMap.
        # Stored raw pairs in __dotcall_list__expr support add_dotcalls regeneration.
        # __dotcall_callmethod__ and __dotcall_getproperty__ record original keywords.
        const private_prop = (
            __dotcall_list__ = FuncMap,
            __dotcall_list__expr = $(QuoteNode(unesc_pairs)),
            __dotcall_callmethod__ = $(QuoteNode(call_method_sym)),
            __dotcall_getproperty__ = $(QuoteNode(dotcall_getproperty)),
            __module__ = @__MODULE__
        )

        @inline function Base.getproperty(a::TTT, f::Symbol) where {TTT <: $_escaped_Type}
            ((success, field) = _try_getfield(private_prop, f))[1] && return field
            addfunc(func::Function) = (args...) -> ($_callmethod)(a, func, args...)
            addfunc(not_a_func) = not_a_func
            (success, field) = _try_getfield(FuncMap, f)
            success && return addfunc(field)
            $getfieldcode
        end

        @inline function Base.getproperty(t::Type{TTT}, f::Symbol) where {TTT <: $_escaped_Type}
            (success, field) = _try_getfield(private_prop, f)
            return success ? field : getfield(t, f)
        end

        @inline function Base.propertynames(a::TTT, private::Bool = false) where {TTT <: $_escaped_Type}
            fields = parentmodule($_escaped_Type) === private_prop.__module__ ? fieldnames($_escaped_Type) : ()
            pnames = (fields..., keys(FuncMap)..., keys(DYNAMIC_PROPERTIES)...)
            return private ? (pnames..., keys(private_prop)...) : pnames
        end

        @inline function Base.propertynames(::Type{TTT}, private::Bool = false) where {TTT <: $_escaped_Type}
            return private ?
                (fieldnames(typeof($_escaped_Type))..., keys(private_prop)...) :
                fieldnames(typeof($_escaped_Type))
        end

        import DotCall: __add_dynamic
        function DotCall.__add_dynamic(::Type{TTT}, f::Symbol, val) where {TTT <: $_escaped_Type}
            return DYNAMIC_PROPERTIES[f] = val # TODO: probably want to prohibit clobbering
        end
    end
end

# call getfield, or a  user-supplied function
function _emit_getfield_code(_getproperty, _escaped_Type)
    _getproperty !== :getfield && return :($(esc(_getproperty))(a, f))
    return quote
        hasfield($_escaped_Type, f) && return getfield(a, f)
        haskey(DYNAMIC_PROPERTIES, f) && return addfunc(DYNAMIC_PROPERTIES[f])
        return _throw_no_property(typeof(a), f)
    end
end

# Throw the same exception `getfield` throws for a missing field:
# `FieldError` on Julia ≥ 1.12, where it exists, otherwise `ErrorException`.
@noinline function _throw_no_property(::Type{T}, f::Symbol) where {T}
    @static if isdefined(Core, :FieldError)
        throw(FieldError(T, f))
    else
        throw(ErrorException(string("type ", nameof(T), " has no field ", f)))
    end
end

# Try to get the field name, and indicate success or failure
function _try_getfield(obj, name)
    return hasfield(typeof(obj), name) ? (true, getfield(obj, name)) : (false, nothing)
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

julia> DotCall.dotcall_properties(a)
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
    _T isa Type || return _syntax_error("@dotcallify: ", T, " is not a type")
    isabstracttype(_T) && return :(
        throw(
            DotCallSyntaxException(
                string("@dotcallify: cannot dotcallify abstract type ", $_T)
            )
        )
    )
    is_dotcallified(_T) &&
        return :(throw(AlreadyDotCallifiedException($_T)))
    return _prep_dotcallify(T, args...)  # Generate and return code
end

"""
    is_dotcallified(::Type{T}) -> Bool

Return `true` if `@dotcallify` has been applied to `T`.

This checks if the property `__dotcall_list__` is defined for `T`.

See [@ref(dotcall_properties)]
"""
is_dotcallified(::Type{T}) where {T} = :__dotcall_list__ in propertynames(T, true)

macro _add_dotcalls(T, args...)
    code = _prep_dotcallify(T, args...)
    return code
end

# _Type is Symbol or UnionAll, possibly other types as well
function _prep_dotcallify(_Type, args...)
    (success, argd) = _parse_dotcall_args(args)
    success || return argd # Found a syntax error
    return _dotcallify(_Type; functup = argd[:functup], callmethod = argd[:callmethod], _getproperty = argd[:getproperty])
end

_fail(x) = (false, x)

# Code that throws `DotCallSyntaxException`. The message is built here, at macro
# expansion, so the offending syntax is printed, never evaluated.
_syntax_error(parts...) = :(throw(DotCallSyntaxException($(string(parts...)))))

# Return a dictionary containing the parsed arguments or else code that throws an exception.
function _parse_dotcall_args(args)
    argd = Dict{Symbol, Any}()

    # Set defaults. These will be overwritten if passed in args.
    argd[:functup] = :(())

    # By default each property is mapped separately to a function.
    argd[:callmethod] = nothing

    # By default, getproperty dispatches to getfield
    argd[:getproperty] = :getfield

    for arg in args
        if _is_tuple(arg)
            argd[:functup] = arg
        elseif _is_assignment(arg)
            length(arg.args) == 2 || return _fail(:(throw(DotCallSyntaxException("@dotcallify: Bad assignment"))))
            (sym, rhs) = (arg.args...,)
            _is_symbol(sym) || return _fail(:(throw(DotCallSyntaxException("@dotcallify: LHS is not a symbol"))))
            haskey(argd, sym) || return _fail(_syntax_error("@dotcallify: Invalid keyword ", sym))
            argd[sym] = rhs
        else
            return _fail(_syntax_error("@dotcallify: Invalid argument ", arg))
        end
    end
    return (true, argd) # success
end


"""
    add_dotcalls(::Type{T}, dotcalllist) -> Vector{Tuple{Symbol,Symbol}}

Add more dot-callable properties to a type `T` that was already dotcallified.

`dotcalllist` is an iterable of `Symbol` or pairs `:(name = func)`.
Existing entries are left unchanged.
Returns the pairs that were actually added (in `(name, funcname)` form).

# Examples
```julia-repl
julia> dotcall_properties(MyA)
(sx = MyAs.sx, x = MyAs.x, sin = sin, y = 3, mycos = MyAs.var"#1#3"())

julia> add_dotcalls(MyA, (:x, :sx, :cf))
1-element Vector{Tuple{Symbol, Symbol}}:
 (:cf, :cf)

julia> add_dotcalls(MyA, (:x, :sx, :cf))
Tuple{Symbol,Symbol}[]
```
"""
function add_dotcalls(::Type{DottedT}, dotcalllist) where {DottedT}
    is_dotcallified(DottedT) || throw(NotDotCallifiedException(DottedT))
    toadd = filter(
        x -> !in(first(x), keys(DottedT.__dotcall_list__)),
        [isa(y, Symbol) ? (y, y) : (y.args...,) for y in dotcalllist]
    )
    isempty(toadd) && return Tuple{Symbol, Symbol}[]
    expr = (DottedT.__dotcall_list__expr..., toadd...)
    expreq = ((:($(x[1]) = $(x[2])) for x in expr)...,)
    callmethod = DottedT.__dotcall_callmethod__
    _getproperty = DottedT.__dotcall_getproperty__
    # Delete methods to supress warning on overwriting `Core.eval(...` lines.
    _un_dotcall(DottedT)

    Core.eval(DottedT.__module__, :(using DotCall: @_add_dotcalls))
    Core.eval(
        DottedT.__module__,
        :(@_add_dotcalls $DottedT callmethod = $callmethod getproperty = $_getproperty ($(expreq...),))
    )
    return toadd
end

function _un_dotcall(::Type{DottedT}) where {DottedT}
    hasmethod(Base.getproperty, (DottedT, Symbol)) && Base.delete_method(which(Base.getproperty, (DottedT, Symbol)))
    hasmethod(Base.getproperty, (Type{DottedT}, Symbol)) && Base.delete_method(which(Base.getproperty, (Type{DottedT}, Symbol)))
    hasmethod(Base.propertynames, (DottedT,)) && Base.delete_method(which(Base.propertynames, (DottedT,)))
    hasmethod(Base.propertynames, (DottedT, Bool)) && Base.delete_method(which(Base.propertynames, (DottedT, Bool)))
    hasmethod(Base.propertynames, (Type{DottedT},)) && Base.delete_method(which(Base.propertynames, (Type{DottedT},)))
    hasmethod(Base.propertynames, (Type{DottedT}, Bool)) && Base.delete_method(which(Base.propertynames, (Type{DottedT}, Bool)))
    return hasmethod(DotCall.__add_dynamic, (Type{DottedT}, Symbol, Any)) && Base.delete_method(which(DotCall.__add_dynamic, (Type{DottedT}, Symbol, Any)))
end

"""
    dotcall_properties(::Type{T}) -> NamedTuple

Return the `NamedTuple` mapping property names to the functions or values registered by `@dotcallify`.

This also includes any values added via `add_dotcalls`.
Typically, the entries in the `NamedTuple` are of the form `func = func`.
This means that `obj.func(args...)` dispatches to `func(obj, args...)`.
If, however, the entry is of the form `name = func`, then `obj.name(args...)` dispatches to `func(obj, args...)`.
"""
function dotcall_properties(::Type{T}) where {T}
    is_dotcallified(T) || throw(NotDotCallifiedException(T))
    return T.__dotcall_list__
end

@deprecate dotcallified_properties(x) dotcall_properties(x)

"""
    whichmodule(::Type{T}) -> Module

Return the module in which `@dotcallify` was invoked for `T`.

This is stored by DotCall and may differ from where `T` itself was defined.
"""
function whichmodule(::Type{T}) where {T}
    is_dotcallified(T) || throw(NotDotCallifiedException(T))
    return T.__module__
end

end # module DotCall
