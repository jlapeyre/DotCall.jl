#using Revise
using DotCall

<<<<<<< Updated upstream
DotCall.DotCallSyntaxException DotCall.@dotcallify AbstractVector (map = (v, f) -> map(f, v),)
=======
DotCall.@dotcallify AbstractVector (map = (v, f) -> map(f, v),)
>>>>>>> Stashed changes

import Base.Iterators: Filter
import Base.Iterators: Drop
import Base.Iterators: drop as idrop
import Base: collect, Generator

rmap(itr, f) = Iterators.map(f, itr)
rfilter(itr, f) = Iterators.filter(f, itr)

@dotcallify Array (map=rmap, collect)
@dotcallify UnitRange (map=rmap, collect)
@dotcallify Generator (map=rmap, collect, drop=idrop, filter=rfilter)
@dotcallify Filter (map=rmap, collect, drop=idrop, filter=rfilter)
@dotcallify Drop (map=rmap, collect, drop=idrop, filter=rfilter)

chain_result = (1:10).map(x -> x + 1).filter(iseven).drop(2).collect()

chain_result =
    (1:10).
    map(x -> x + 1).
    filter(iseven).
    drop(2).
    collect()

@show chain_result

vector_result = [-1, 2, -3].map(abs).collect()

vector_result =
    [-1, 2, -3].
    map(abs).
    collect()

@show vector_result

nothing;

# Jakob Nissen's example
# itr = get_my_itr(x)
# itr = Iterators.map(foobar, itr)
# itr = Iterators.filter(foofilter, itr)
# itr = Iterators.drop(itr, 3)
