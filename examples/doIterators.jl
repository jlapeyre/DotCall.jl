include("dotcallIterators.jl")

chain_result = (1:10).map(x -> x + 1).filter(iseven).drop(2).collect()

chain_result =
    (1:10).
    map(x -> x + 1).
    filter(iseven).
    drop(2).
    collect()

@show chain_result

# vector_result = [-1, 2, -3].map(abs).collect()
# vector_result =
#     [-1, 2, -3].
#     map(abs).
#     collect()
# @show vector_result

nothing;

# Jakob Nissen's example
# itr = get_my_itr(x)
# itr = Iterators.map(foobar, itr)
# itr = Iterators.filter(foofilter, itr)
# itr = Iterators.drop(itr, 3)
