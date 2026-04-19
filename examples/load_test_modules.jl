import DotCall

basedir = joinpath(dirname(dirname(pathof(DotCall))), "test")
tstmods = joinpath.(basedir, ["MyAs", "MyBs", "MyCs"])
for mod in tstmods
    mod in LOAD_PATH ||  push!(LOAD_PATH, mod)
end

using MyAs
using MyBs
using MyCs
