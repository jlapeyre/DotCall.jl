# Zero overhead: a dot-call must compile to the same code as the direct call.
#
# Each case is a pair of one-argument functions, a dot-call and the equivalent direct
# call, with the same argument name. Their LLVM code is compared after removing what
# legitimately differs between two functions: names, SSA value and label numbering,
# attribute group numbers, and addresses.
#
# Code coverage adds per-line counters, so the comparison is skipped when coverage is on.

using DotCall
using InteractiveUtils: code_llvm
using Test

include("test_modules_path.jl")
using MyAs, MyBs, MyCs

function normalized_llvm(f, argtype)
    s = sprint(io -> code_llvm(io, f, Tuple{argtype}; debuginfo = :none); context = :color => false)
    s = replace(s, r";.*" => "")                               # comments
    s = replace(s, r"@\"?[\w.#:]+\"?" => "@NAME")               # function and global names
    s = replace(s, r"%\"[^\"]*\"|%[\w.]+" => "%V")              # SSA values and labels (%x, %"y::T")
    s = replace(s, r"^[\w.]+:"m => "LABEL:")                    # label definitions
    s = replace(s, r"#\d+" => "#ATTR")                          # attribute groups
    s = replace(s, r"\b\d{6,}\b" => "ADDR")                     # addresses
    return join(filter(!isempty, strip.(split(s, '\n'))), '\n')
end

# Pairs (description, argument type, dot-call function, direct-call function).
const ZERO_OVERHEAD_CASES = [
    ("default callmethod, y.sx(4)", MyA{Float64}, y -> y.sx(4), y -> MyAs.sx(y, 4)),
    ("default callmethod, y.x()", MyA{Float64}, y -> y.x(), y -> MyAs.x(y)),
    ("default callmethod, y.sin()", MyA{Float64}, y -> y.sin(), y -> MyAs.sin(y)),
    ("alias to an anonymous function, y.mycos()", MyA{Float64}, y -> y.mycos(), y -> cos(y.data)),
    ("value property, y.y", MyA{Float64}, y -> y.y, y -> 3),
    ("field access, y.data", MyA{Float64}, y -> y.data, y -> getfield(y, :data)),
    ("custom callmethod, z.sx(4)", MyB{Int}, z -> z.sx(4), z -> MyBs.addto!(z, MyBs.sx, 4)),
    ("custom getproperty, w.f(3)", MyC{Int}, w -> w.f(3), w -> MyCs.f(w, 3)),
    ("custom getproperty, field w.data", MyC{Int}, w -> w.data, w -> getfield(w, :data)),
]

# Known to differ (bug P8 in PLAN.md): with a custom getproperty, Julia 1.10 infers
# `Union{Nothing, ...}` for properties, so the compiled code is not the same.
const P8_BROKEN = v"1.10" <= VERSION < v"1.11" ?
    ("custom getproperty, w.f(3)", "custom getproperty, field w.data") : ()

@testset "zero overhead: compiled code" begin
    coverage = Base.JLOptions().code_coverage != 0
    for (desc, T, dot, direct) in ZERO_OVERHEAD_CASES
        @testset "$desc" begin
            if coverage
                @test_skip normalized_llvm(dot, T) == normalized_llvm(direct, T)
            elseif desc in P8_BROKEN
                @test_broken normalized_llvm(dot, T) == normalized_llvm(direct, T)
            else
                @test normalized_llvm(dot, T) == normalized_llvm(direct, T)
            end
        end
    end
end
