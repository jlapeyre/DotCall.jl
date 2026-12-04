"""
`DotCall`: zero-overhead dot-call syntax for user types.

- `@dotcallify T (f, g, alias = otherf)` makes `obj.f(args...)` call `f(obj, args...)`.
  With `callmethod=cm`, it calls `cm(obj, f, args...)` instead.
- `add_dotcalls(T, ...)` adds properties later; `dotcall_properties(T)` lists them.
- `add_dynamic!(T, name, val)` adds a property at run time, without new methods.
- `is_dotcallified(T)` and `whichmodule(T)` inspect a type.
- `@dotcallify` defines `Base.getproperty` and `Base.propertynames` methods for instances of `T`.
"""
module DotCall

# `_dotcall_meta(T)`: DotCall's data about a dotcallified type `T`, as a `NamedTuple`;
# `nothing` if `T` is not dotcallified. `@dotcallify` adds a method for `T`.
# This is a function of DotCall's own, not `getproperty(::Type{T}, ...)`: a new method of
# `Base.getproperty` for a type object invalidated ~6600 compiled methods (X2).
_dotcall_meta(::Type) = nothing

export @dotcallify, add_dotcalls, add_dynamic!, is_dotcallified,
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

# `dynamic_properties`: code for the `Dict` of properties added with `add_dynamic!`.
# `add_dotcalls` passes the existing `Dict` itself, so those properties are kept (B2).
function _dotcallify(
        _Type; functup = :(()), callmethod = nothing, _getproperty = :getfield,
        dynamic_properties = :(Dict{Symbol, Any}())
    )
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
            dynamic_properties,
        )
    )
    return func_decl
end

"""
Return the code `@dotcallify` generates for a type, apart from `FuncMap`:

- `getproperty(obj, name)`, which checks `FuncMap`, then `getfieldcode`
  (fields, dynamic properties, or a user `getproperty`).
  A `Function` entry `func` is returned as the closure
  `(args...) -> callmethod(obj, func, args...)`; any other entry is returned as is.
  With a constant property name all of this is resolved at compile time.
- `propertynames` for instances.
- A method of `DotCall._dotcall_meta`: DotCall's data about the type, including the
  `Dict` of properties added at run time with `add_dynamic!`.
"""
function _emit_getproperty_code(
        _escaped_Type,  # Type to dotcallify
        unesc_pairs,
        call_method_def::Union{Expr, Symbol},
        dotcall_getproperty,
        _callmethod,
        call_method_sym,  # Symbol, Expr (e.g. `Mod.f`), or nothing
        getfieldcode,
        dynamic_properties,  # code that makes the Dict, or an existing Dict
    )
    return quote
        $call_method_def
        const DYNAMIC_PROPERTIES = $dynamic_properties

        # DotCall's data about the type, returned by `DotCall._dotcall_meta(T)`.
        # `properties` is FuncMap; `properties_expr` (the raw pairs), `callmethod`, `getproperty`
        # (the keywords) and `dynamic` (the Dict, so it is kept; B2) are used by add_dotcalls.
        # `DotCall` is not escaped, so it is resolved in this module, not the caller's.
        function DotCall._dotcall_meta(::Type{TTT}) where {TTT <: $_escaped_Type}
            return (
                properties = FuncMap,
                properties_expr = $(QuoteNode(unesc_pairs)),
                callmethod = $(QuoteNode(call_method_sym)),
                getproperty = $(QuoteNode(dotcall_getproperty)),
                dynamic = DYNAMIC_PROPERTIES,
                mod = @__MODULE__,
            )
        end

        @inline function Base.getproperty(a::TTT, f::Symbol) where {TTT <: $_escaped_Type}
            # Check `hasfield` directly: with a constant `f` it folds, so the result type is
            # exact. (A `(success, value)` tuple was not folded on Julia 1.10; see P8.)
            addfunc(func::Function) = (args...) -> ($_callmethod)(a, func, args...)
            addfunc(not_a_func) = not_a_func
            hasfield(typeof(FuncMap), f) && return addfunc(getfield(FuncMap, f))
            $getfieldcode
        end

        # Found before the `propertynames` method below is defined (X5).
        const ORIGINAL_PROPERTYNAMES = DotCall._original_propertynames($_escaped_Type)

        @inline function Base.propertynames(a::TTT, private::Bool = false) where {TTT <: $_escaped_Type}
            return (
                DotCall._call_original_propertynames(ORIGINAL_PROPERTYNAMES, a, private)...,
                keys(FuncMap)..., keys(DYNAMIC_PROPERTIES)...,
            )
        end
    end
end

# `propertynames(obj)` of a dotcallified type starts from what `propertynames` returned
# before `@dotcallify` (X5): the fields of a plain struct, `()` for an `Array` on Julia >= 1.12
# (issue #9), or the type's own method. `_original_propertynames(T)`, called before DotCall's
# method is defined, returns the argument types with which to `invoke` the original methods:
# `(types1, types2)`, for `propertynames(x)` and `propertynames(x, private)`.
# - `types2` is `nothing` when the 2-argument method is Base's generic one, which calls
#   `propertynames(x)` and so would call DotCall's method again; `types1` is used instead.
# - `types1` is `nothing` when the original method has exactly the signature of DotCall's
#   method, which replaces it; Base's default, `fieldnames`, is used instead.
function _original_propertynames(::Type{T}) where {T}
    t1 = Base.tuple_type_tail(which(propertynames, (T,)).sig)
    m2 = which(propertynames, (T, Bool))
    generic2 = m2.sig == Tuple{typeof(propertynames), Any, Bool}
    t2 = generic2 || Base.tuple_type_tail(m2.sig) == Tuple{T, Bool} ? nothing : Base.tuple_type_tail(m2.sig)
    return (t1 == Tuple{T} ? nothing : t1, t2)
end

@inline function _call_original_propertynames(orig, a, private::Bool)
    (types1, types2) = orig
    types2 === nothing || return invoke(propertynames, types2, a, private)
    types1 === nothing && return fieldnames(typeof(a))
    return invoke(propertynames, types1, a)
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


"""
    @dotcallify T [callmethod=cm] [getproperty=gp] (f1, f2, name = func, ...)

Enable zero-overhead `obj.f(args...)` calls for a set of functions on instances of `T`.

`obj.f(args...)` dispatches to `f(obj, args...)`.

- Properties: each entry is `f` or `name = func`. `name` becomes the property.
  If `func` is not a `Function`, it is returned as a value (not called). E.g. `@dotcallify MyStruct (y = 3,)`.
  Callable objects that are not `Function`s must be wrapped in a function to be called.
- Keywords, before or after the tuple; or, in the form with parentheses, after `;`:
  `@dotcallify(T, (f, g); callmethod = cm)`.
  - `callmethod`: if given, `obj.f(args...)` becomes `callmethod(obj, f, args...)`.
  - `getproperty`: function called as `getproperty(obj, name)` for names that are not
    registered properties. The default uses `getfield`, with a further lookup for
    dynamically added properties.
- Notes: Must be called after defining `T` (it may be in the same `begin` block);
  the functions can be defined later. Defines `Base.getproperty` and `Base.propertynames`
  methods for instances of `T`. May be called only once per `T`; use [`add_dotcalls`](@ref) to add more.

In an entry `name = func`, `name` must be a symbol. `func` is not
required to be a symbol. For example `myf = Base._unexportedf`.

`T` must not be an abstract type. A parametric type such as `MyA` covers all its
instances `MyA{Int}`, `MyA{Float64}`, ....

# Examples

```jldoctest
julia> struct A
           x::Int
       end

julia> @dotcallify A (w, z, double = (a -> 2 * a.x), limit = 10);

julia> w(a::A, y) = a.x + y;

julia> z(a::A, x, y) = a.x + y + x;

julia> a = A(3);

julia> a.w(4) == w(a, 4) == 7
true

julia> a.z(1, 2)
6

julia> a.double()
6

julia> a.limit
10

julia> keys(dotcall_properties(A))
(:w, :z, :double, :limit)
```

With `callmethod`, every call goes through one function:
```jldoctest
julia> struct Circuit
           gates::Vector{Any}
       end

julia> addgate!(c::Circuit, gate, qubits...) = push!(c.gates, (nameof(gate), qubits));

julia> function x end; function cx end;  # gate names: no methods needed

julia> @dotcallify Circuit callmethod=addgate! (x, cx);

julia> circ = Circuit([]);

julia> circ.x(0); circ.cx(0, 1);

julia> circ.gates
2-element Vector{Any}:
 (:x, (0,))
 (:cx, (0, 1))
```

The same, with parentheses: `@dotcallify(Circuit, (x, cx); callmethod = addgate!)`.
"""
macro dotcallify(T, args...)
    # `@dotcallify(T, (f,); callmethod = g)`: Julia passes the part after `;` first,
    # as `Expr(:parameters, ...)`. Move it to the end, as `callmethod = g` (X3).
    if _is_head(T, :parameters)
        isempty(args) && return _syntax_error("@dotcallify: no type given")
        kws = T.args
        T = first(args)
        args = (Base.tail(args)..., map(_keyword_to_assignment, kws)...)
    end
    code = _prep_dotcallify(T, args...)
    # `T` is checked when the generated code runs, not here: at macro expansion `T` may
    # not exist yet, e.g. `struct T ... end` and `@dotcallify T ...` in one `begin` block,
    # which is expanded as a whole before it runs (X7). `DotCall` is not escaped,
    # so it is resolved in this module.
    return Expr(:block, :(DotCall._check_dotcallify($(esc(T)), $(QuoteNode(T)))), code)
end

# `callmethod = g` after `;` arrives as `Expr(:kw, :callmethod, :g)`; `; callmethod` means `callmethod = callmethod`.
# Anything else is passed on, and reported by `_parse_dotcall_args`.
_keyword_to_assignment(ex) =
    _is_head(ex, :kw) ? Expr(:(=), ex.args...) :
    _is_symbol(ex) ? Expr(:(=), ex, ex) :
    ex

# Throw if `T` (written as `T_expr`) can't be dotcallified. Called first by the code `@dotcallify` generates.
function _check_dotcallify(T, T_expr)
    T isa Type || throw(DotCallSyntaxException(string("@dotcallify: ", T_expr, " is not a type")))
    isabstracttype(T) && throw(DotCallSyntaxException(string("@dotcallify: cannot dotcallify abstract type ", T)))
    is_dotcallified(T) && throw(AlreadyDotCallifiedException(T))
    return nothing
end

"""
    is_dotcallified(::Type{T}) -> Bool

Return `true` if `@dotcallify` has been applied to `T`.

See also [`dotcall_properties`](@ref).
"""
is_dotcallified(::Type{T}) where {T} = _dotcall_meta(T) !== nothing

# Used by `add_dotcalls`. `dynamic_properties` is the type's existing `Dict` of dynamic properties.
macro _add_dotcalls(dynamic_properties, T, args...)
    return _prep_dotcallify(T, args...; dynamic_properties)
end

# _Type is Symbol or UnionAll, possibly other types as well
function _prep_dotcallify(_Type, args...; dynamic_properties = :(Dict{Symbol, Any}()))
    (success, argd) = _parse_dotcall_args(args)
    success || return argd # Found a syntax error
    return _dotcallify(
        _Type; functup = argd[:functup], callmethod = argd[:callmethod],
        _getproperty = argd[:getproperty], dynamic_properties
    )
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
    add_dotcalls(::Type{T}, dotcalllist) -> Vector{<:Tuple}

Add more dot-callable properties to a type `T` that was already dotcallified.

`dotcalllist` is an iterable of `Symbol`s or expressions `:(name = func)`.
Names that are already registered are left unchanged.
Return the entries that were added, as `(name, func)` tuples, where `func` is a
`Symbol` or an expression.

`add_dotcalls` evaluates new method definitions in the module where `@dotcallify` was
called. So:
- new properties can't be called later in the same function that called `add_dotcalls`
  (they are newer than the running code); call them from top level or with `Base.invokelatest`.
- it can't be called while a package is being precompiled; use it in scripts and at the REPL.

# Examples
```jldoctest
julia> struct B
           x::Int
       end

julia> @dotcallify B (f,);

julia> f(b::B) = b.x; g(b::B) = 2 * b.x;

julia> add_dotcalls(B, (:f, :g))
1-element Vector{Tuple{Symbol, Symbol}}:
 (:g, :g)

julia> B(3).g()
6

julia> add_dotcalls(B, (:f, :g))
Tuple{Symbol, Symbol}[]
```
"""
function add_dotcalls(::Type{DottedT}, dotcalllist) where {DottedT}
    meta = _dotcall_meta(DottedT)
    meta === nothing && throw(NotDotCallifiedException(DottedT))
    toadd = filter(
        x -> !in(first(x), keys(meta.properties)),
        [isa(y, Symbol) ? (y, y) : (y.args...,) for y in dotcalllist]
    )
    isempty(toadd) && return Tuple{Symbol, Symbol}[]
    expr = (meta.properties_expr..., toadd...)
    expreq = ((:($(x[1]) = $(x[2])) for x in expr)...,)
    callmethod = meta.callmethod
    _getproperty = meta.getproperty
    dynamic_properties = meta.dynamic
    # Delete methods to supress warning on overwriting `Core.eval(...` lines.
    _un_dotcall(DottedT, meta.mod)

    Core.eval(meta.mod, :(using DotCall: @_add_dotcalls))
    Core.eval(
        meta.mod,
        :(@_add_dotcalls $dynamic_properties $DottedT callmethod = $callmethod getproperty = $_getproperty ($(expreq...),))
    )
    return toadd
end

"""
    add_dynamic!(::Type{T}, name::Symbol, val) -> val

Add the property `name` to the dotcallified type `T` at run time.
As with `@dotcallify`, if `val` is a `Function`, `obj.name(args...)` calls
`val(obj, args...)` (or goes through `callmethod`); otherwise `obj.name` returns `val`.

Unlike [`add_dotcalls`](@ref), this defines no new methods, so the property can be used
immediately, even later in the same function. But it is looked up in a `Dict` when the
code runs: it is slower, and the compiler can't infer its result.

Calling it again with the same `name` replaces the value. It throws an `ArgumentError` if `name`
is registered with `@dotcallify` or `add_dotcalls`, or is a field of `T`, or if `T` was
dotcallified with a custom `getproperty` (which is not given dynamic properties).

# Examples
```jldoctest
julia> struct C
           x::Int
       end

julia> @dotcallify C ();

julia> add_dynamic!(C, :twice, c -> 2 * c.x);

julia> C(3).twice()
6

julia> add_dynamic!(C, :x, 0)
ERROR: ArgumentError: add_dynamic!: x is a field of C
[...]
```
"""
function add_dynamic!(::Type{T}, name::Symbol, val) where {T}
    meta = _dotcall_meta(T)
    meta === nothing && throw(NotDotCallifiedException(T))
    meta.getproperty === :getfield || throw(
        ArgumentError(
            string(
                "add_dynamic!: ", T, " was dotcallified with getproperty=", meta.getproperty,
                ", which does not look up dynamic properties"
            )
        )
    )
    name in keys(meta.properties) &&
        throw(ArgumentError(string("add_dynamic!: ", name, " is registered with @dotcallify or add_dotcalls")))
    name in fieldnames(T) && throw(ArgumentError(string("add_dynamic!: ", name, " is a field of ", T)))
    meta.dynamic[name] = val
    return val
end

# Old internal name, used before `add_dynamic!` was public.
@deprecate __add_dynamic(T, name, val) add_dynamic!(T, name, val) false

# Delete the methods `@dotcallify` defined for `DottedT`, so they can be defined again
# without a warning about overwriting. Delete only methods defined in `mod` (where
# `@dotcallify` ran), never a fallback that `which` might find instead, e.g. Base's.
function _un_dotcall(::Type{DottedT}, mod::Module) where {DottedT}
    for (f, argtypes) in (
            (Base.getproperty, (DottedT, Symbol)),
            (Base.propertynames, (DottedT,)),
            (Base.propertynames, (DottedT, Bool)),
            (_dotcall_meta, (Type{DottedT},)),
        )
        hasmethod(f, argtypes) || continue
        m = which(f, argtypes)
        m.module === mod && Base.delete_method(m)
    end
    return nothing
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
    return _dotcall_meta(T).properties
end

@deprecate dotcallified_properties(x) dotcall_properties(x)

"""
    whichmodule(::Type{T}) -> Module

Return the module in which `@dotcallify` was invoked for `T`.

This is stored by DotCall and may differ from where `T` itself was defined.
"""
function whichmodule(::Type{T}) where {T}
    is_dotcallified(T) || throw(NotDotCallifiedException(T))
    return _dotcall_meta(T).mod
end

end # module DotCall
