# Only QuantumCircuit and show_gates are exported.
# x, cx, z are NOT brought into Main, avoiding name collisions.

dir = "./examples"
dir in LOAD_PATH || push!(LOAD_PATH, dir)

using QuantumCircuits

qc = QuantumCircuits.QuantumCircuit()

is_x_defined = @isdefined x
@show is_x_defined                       # false: not in user scope
@show isdefined(QuantumCircuits, :x)     # true: defined inside the module
@show :x in propertynames(qc)            # true: exposed as a property by DotCall

# Add some gates to the circuit qc

qc.x(0)
qc.cx(0, 1)

QuantumCircuits.show_gates(qc)

println("\nDone")

nothing;


