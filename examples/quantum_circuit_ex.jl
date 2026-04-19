# Run this example from the Julia repl:
# julia> include("examples/quantum_circuit_ex.jl")
#
# Or on the command line:
# julia --project="." examples/quantum_circuit_ex.jl

import DotCall
dir = joinpath(dirname(dirname(pathof(DotCall))), "examples")
dir in LOAD_PATH || push!(LOAD_PATH, dir)

# Only QuantumCircuit and show_gates are exported.
# x, cx, z are NOT brought into Main, avoiding name collisions.

using QuantumCircuits

qc = QuantumCircuits.QuantumCircuit()

# No symbol `:x` defined in the current scope
is_x_defined = @isdefined x
@show is_x_defined

# A symbol `:x` is defined in the module QuantumCircuits
@show isdefined(QuantumCircuits, :x)

# qc has a property `x`. i.e. `qc.x` is valid
@show :x in propertynames(qc)

# So we can add gates to the QuantumCircuit without importing `x`.
qc.x(0)
qc.cx(0, 1)

QuantumCircuits.show_gates(qc)

println("\nDone")

nothing;


