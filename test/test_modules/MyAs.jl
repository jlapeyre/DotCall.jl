module MyAs

using DotCall: @dotcallify

export MyA, x, sx

struct MyA{T}
    data::T
end

import Base: sin, sum

#@dotcallify MyA nothing getfield (x, sx, sin)
@dotcallify MyA (sx, x, sin, sum, y = 3, mycos = (a -> Base.cos(a.data)))

sx(a::MyA, x::Int) = a.data + x
x(a::MyA) = (a.data)^2
sin(a::MyA) = sin(a.data)
sum(a::MyA) = sum(a.data)

bf(a::MyA) = 1
cf(a::MyA) = 1

end # module MyAs
