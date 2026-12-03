# DotCall

[![Build Status](https://github.com/jlapeyre/DotCall.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/jlapeyre/DotCall.jl/actions/workflows/CI.yml?query=branch%3Amain)
[![Coverage](https://codecov.io/gh/jlapeyre/DotCall.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/jlapeyre/DotCall.jl)
[![Aqua QA](https://raw.githubusercontent.com/JuliaTesting/Aqua.jl/master/badge.svg)](https://github.com/JuliaTesting/Aqua.jl)

DotCall enables “dot notation” for calling functions on user-defined types, with zero runtime overhead. It provides a macro, `@dotcallify`, that allows you to call an existing method
```julia
f(a::A, args...)
```
like this:
```julia
a.f(args...)
```

## Installation

- Julia ≥ 1.7 is supported.
- In the Pkg REPL:
```julia
pkg> add DotCall
```

## Quickstart

Three examples covering common features.

1) Basic: call functions as properties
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

2) Aliases and non-callable properties (values and closures)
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

3) Custom call adapter via `callmethod`
```julia
module M3
using DotCall: @dotcallify
struct C
    x::Int
end
@dotcallify C callmethod=addto! (inc,)
inc(c::C, y) = c.x + y
addto!(c::C, gate::Function, args...) = (:called, gate(c, args...))
end
```
```julia-repl
julia> c = M3.C(10);

julia> c.inc(5)
(:called, 15)
```

## Concepts

- Properties and functions
  - `@dotcallify T (f, g)` exposes `obj.f(args...)` → `f(obj, args...)`.
  - Use `name = func` to register an alias or a non-callable value: `@dotcallify T (y = 3, mycos = a -> cos(a.x))`.
- callmethod adapter
  - With `callmethod=cm`, `obj.f(args...)` becomes `cm(obj, f, args...)`.
- Fallback getproperty
  - By default, non-dotcall properties fall back to `getfield`.
  - You can override with `getproperty=mygetproperty` to customize fallback behavior.
- Dot-call once per type
  - Each type can be dotcallified once; use `add_dotcalls` to extend later.

## Advanced usage

- Extend an existing set with `add_dotcalls`
```julia
@dotcallify T (f, g)
add_dotcalls(T, (:h, :(k = othermod.k)))
```

- Introspection
```julia
dotcall_properties(T)  # NamedTuple of registered properties → functions/values
whichmodule(T)              # Module where @dotcallify was invoked
is_dotcallified(T)          # Bool
```

- Custom `getproperty`
```julia
@dotcallify T getproperty=mygetproperty (f, g)
mygetproperty(t::T, s::Symbol) = getfield(t, s)  # example passthrough
```

## API reference

- Macros and functions
  - `@dotcallify T [callmethod=cm] [getproperty=gp] (f1, f2, name = func)`
  - `add_dotcalls(::Type{T}, dotcalllist)` — extend the registered properties.
  - `is_dotcallified(::Type{T}) -> Bool`
  - `dotcall_properties(::Type{T}) -> NamedTuple`
  - `whichmodule(::Type{T}) -> Module`
- Exceptions
  - `DotCallSyntaxException`
  - `NotDotCallifiedException`
  - `AlreadyDotCallifiedException`

## Performance

DotCall aims for zero-overhead dispatch; in practice, calls through `obj.f(...)` match direct calls to `f(obj, ...)` in throughput and allocation.

Benchmark code:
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
- The package defines specialized `Base.getproperty`/`Base.propertynames` methods for your type.
- Name collisions: a registered property hides a field with the same name (`obj.f` returns
  the property; `getfield(obj, :f)` still returns the field).
- If an entry is not a function, it is returned as a value and not called.
- `@dotcallify T ...` must come after the definition of `T`, and not in the same
  top-level `begin ... end` block.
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
- Run tests (includes Aqua checks):
```julia
julia --project -e 'using Pkg; Pkg.test()'
```

## License

MIT License. See the LICENSE file in this repository.
