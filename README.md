# DotCall

[![Stable](https://img.shields.io/badge/docs-stable-blue.svg)](https://jlapeyre.github.io/DotCall.jl/stable/)
[![Dev](https://img.shields.io/badge/docs-dev-blue.svg)](https://jlapeyre.github.io/DotCall.jl/dev/)
[![Build Status](https://github.com/jlapeyre/DotCall.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/jlapeyre/DotCall.jl/actions/workflows/CI.yml?query=branch%3Amain)
[![Coverage](https://codecov.io/gh/jlapeyre/DotCall.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/jlapeyre/DotCall.jl)
[![Aqua QA](https://raw.githubusercontent.com/JuliaTesting/Aqua.jl/master/badge.svg)](https://github.com/JuliaTesting/Aqua.jl)

DotCall enables “dot notation” for calling functions on your own types. Its macro,
`@dotcallify`, lets you call a method
```julia
f(a::A, args...)
```
like this:
```julia
a.f(args...)
```
There is no runtime overhead: `a.f(args...)` compiles to the same code as `f(a, args...)`.

## Installation

DotCall supports Julia 1.7 and later. Install it from the Pkg REPL (press `]` at the `julia>` prompt):
```julia-repl
pkg> add DotCall
```

## Quickstart

Three examples covering common features.

1) Basic: call functions as properties. The functions can be defined before or after `@dotcallify`.
```julia
module M1
using DotCall: @dotcallify
struct A
    x::Int
end
@dotcallify A (f, g)
f(a::A, y) = a.x + y
g(a::A) = a.x
end
```
```julia-repl
julia> a = M1.A(3);

julia> a.f(2), a.g()
(5, 3)
```

2) Aliases and values. `sq` is a function given in place, and `y` is a value that is returned, not called.
```julia
module M2
using DotCall: @dotcallify
struct B
    x::Float64
end
@dotcallify B (sq = b -> b.x^2, y = 3)
end
```
```julia-repl
julia> b = M2.B(4.0);

julia> b.sq()
16.0

julia> b.y
3
```

3) A custom `callmethod`. With `callmethod=addto!`, `c.inc(5)` calls `addto!(c, inc, 5)` instead of `inc(c, 5)`.
```julia
module M3
using DotCall: @dotcallify
struct C
    x::Int
end
@dotcallify C callmethod=addto! (inc,)
inc(c::C, y) = c.x + y
addto!(c::C, f::Function, args...) = (:called, f(c, args...))
end
```
```julia-repl
julia> c = M3.C(10);

julia> c.inc(5)
(:called, 15)
```

## Concepts

- Properties
  - `@dotcallify T (f, g)` makes `obj.f(args...)` call `f(obj, args...)`.
  - `name = func` registers a function under another name, and `name = value` registers a value:
    `@dotcallify T (y = 3, mycos = a -> cos(a.x))`.
- `callmethod`
  - With `callmethod=cm`, `obj.f(args...)` calls `cm(obj, f, args...)`.
- Other property names
  - By default, a name that is not registered is looked up as a field with `getfield`.
  - With `getproperty=gp`, it is looked up with `gp(obj, name)` instead.
- Once per type
  - Each type can be dotcallified only once; use `add_dotcalls` to register more properties later.

## Advanced usage

- Register more properties with `add_dotcalls` (see the limitations below)
```julia
@dotcallify T (f, g)
add_dotcalls(T, (:h, :(k = othermod.k)))  # adds obj.h(...) and obj.k(...)
```

- Add a property at run time with `add_dynamic!`. It defines no methods, so it can be used at once,
  even in the same function, but it is looked up in a `Dict`: slower, and not inferred.
```julia
add_dynamic!(T, :twice, t -> 2 * t.x)  # obj.twice() returns 2 * obj.x
add_dynamic!(T, :limit, 10)            # obj.limit returns 10
```

- Introspection
```julia
dotcall_properties(T)  # NamedTuple: registered names => functions or values
whichmodule(T)         # the module where @dotcallify was called
is_dotcallified(T)     # true or false
```

- Custom `getproperty`, for names that are not registered
```julia
@dotcallify T getproperty=mygetproperty (f, g)
mygetproperty(t::T, s::Symbol) = s === :double ? 2 * getfield(t, :x) : getfield(t, s) # T has a field x
```

## API reference

- Macros and functions
  - `@dotcallify T [callmethod=cm] [getproperty=gp] (f1, f2, name = func)`,
    or with parentheses: `@dotcallify(T, (f1, f2); callmethod=cm, getproperty=gp)`
  - `add_dotcalls(::Type{T}, dotcalllist)`: register more properties.
  - `add_dynamic!(::Type{T}, name::Symbol, val)`: add a property at run time.
  - `is_dotcallified(::Type{T}) -> Bool`
  - `dotcall_properties(::Type{T}) -> NamedTuple`
  - `whichmodule(::Type{T}) -> Module`
- Exceptions
  - `DotCallSyntaxException`
  - `NotDotCallifiedException`
  - `AlreadyDotCallifiedException`

## Performance

A call `obj.f(args...)` compiles to the same code as `f(obj, args...)`: it adds no
instructions and no allocations. The test suite checks this by comparing the compiled code of
dot-calls and direct calls.

To compare them yourself:
```julia
using DotCall, BenchmarkTools
struct A; x::Int; end
@dotcallify A (f,)
f(a::A, y) = a.x + y
a = A(5)
@btime f($a, 10)
@btime $a.f(10)
```

## Limitations and caveats

- Abstract types are not supported. A parametric type such as `MyA` works, and covers
  `MyA{Int}`, `MyA{Float64}`, and so on.
- You can dotcallify a given type only once; use `add_dotcalls` to add more later.
- The package defines `Base.getproperty`/`Base.propertynames` methods for instances of your type (not for the type itself).
- Name collisions: a registered property hides a field with the same name (`obj.f` returns
  the property; `getfield(obj, :f)` still returns the field).
- If an entry is not a function, it is returned as a value and not called.
- `@dotcallify T ...` must come after the definition of `T` (it may be in the same `begin ... end` block),
  at top level, not inside a function.
- `add_dotcalls` defines new methods at run time, so:
  - a property added inside a function can't be called later in that same function
    (Julia's "world age"); call it from top level or with `Base.invokelatest`.
  - it can't be used at the top level of a package (it fails during precompilation).
    Use it in scripts and at the REPL.
- Applying `@dotcallify` to a type you don't own, such as a type from `Base`, is
  [type piracy](https://docs.julialang.org/en/v1/manual/style-guide/#Avoid-type-piracy)
  and can change the behavior of other code that uses that type.

## Contributing

- Issues and PRs are welcome.
- Run the tests (they include Aqua checks):
```sh
julia --project -e 'using Pkg; Pkg.test()'
DOTCALL_BENCH=true julia --project -e 'using Pkg; Pkg.test()'   # also run timing benchmarks
```

## License

MIT License. See the LICENSE file in this repository.
