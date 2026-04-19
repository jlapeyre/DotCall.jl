# The example script quantum_circuit_ex.jl loads this module
module QuantumCircuits

using DotCall

# DotCall lets us expose qc.x(…) without exporting x, cx, … into the user's scope.

export QuantumCircuit, show_gates

struct QuantumCircuit
    gates::Vector{Tuple{Symbol, Tuple{Int64, Vararg{Int64}}}}
end

# The field `gates` looks like:
# Tuple{Int64, Vararg{Int64}}}[(:x, (0,)), (:cx, (0, 1))])

QuantumCircuit() = QuantumCircuit(Tuple{Symbol, Tuple{Int64, Vararg{Int64}}}[])

# Allow a quantum circuit qc to add gates with expressions like
# `qc.z(0)` and `qc.cx(0, 1)`.
@dotcallify QuantumCircuit callmethod=addto! (x, y, z, sx, cx, cz)

# qc.x(0) dispatches to `addto!(qc, x, 0)`
function addto!(qc::QuantumCircuit, gate::Function, args...)
    push!(qc.gates, (Base.nameof(gate), args))
    return qc
end

# We keep gate "names" as functions only inside this module and do not export them.
# We define no methods. The functions exist only to support the call syntax.
function x end
function z end
function cx end

function show_gates(qc::QuantumCircuit)
    println("Gates in circuit:")
    isempty(qc.gates) && (println("[none]"); return)
    for (name, args) in qc.gates
        println("  gate: ", name, "  args: ", args)
    end
end

end # module QuantumCircuits
