module MyCs

using DotCall: @dotcallify

export MyC, f

struct MyC{T}
    data::T
end

@dotcallify MyC getproperty=mygetfield (f, g)

mygetfield(c::MyC, sym::Symbol) = getfield(c, sym)

f(a::MyC, x) = a.data + x

end # module MyCs
