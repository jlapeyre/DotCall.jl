using DotCall
import Base.Iterators: Filter
import Base.Iterators: Drop
import Base.Iterators: drop as idrop
import Base: collect, Generator

if !is_dotcallified(Array)

    rmap(itr, f) = Iterators.map(f, itr)
    rfilter(itr, f) = Iterators.filter(f, itr)

    @dotcallify Array (map=rmap, collect)
    @dotcallify UnitRange (map=rmap, collect)
    @dotcallify Generator (map=rmap, collect, drop=idrop, filter=rfilter)
    @dotcallify Filter (map=rmap, collect, drop=idrop, filter=rfilter)
    @dotcallify Drop (map=rmap, collect, drop=idrop, filter=rfilter)

end
