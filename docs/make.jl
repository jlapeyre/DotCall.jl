# Build the documentation:  julia --project=docs docs/make.jl
# (Julia >= 1.11: docs/Project.toml finds DotCall in the parent directory via [sources].)
# The doctests in the docstrings run as part of the build; a failing doctest fails it.

using Documenter
using DotCall

# The home page is README.md, without its "API reference" section (the API page has the
# docstrings instead), so the text is kept in one place. docs/src/index.md is generated; not in git.
let readme = replace(read(joinpath(@__DIR__, "..", "README.md"), String), "\r\n" => "\n")
    readme = replace(readme, r"(?ms)^## API reference\n.*?(?=^## )" => "## API reference\n\nSee [API reference](api.md).\n\n")
    write(joinpath(@__DIR__, "src", "index.md"), readme)
end

# Every doctest starts with `using DotCall`.
DocMeta.setdocmeta!(DotCall, :DocTestSetup, :(using DotCall); recursive = true)

makedocs(;
    modules = [DotCall],
    sitename = "DotCall.jl",
    format = Documenter.HTML(; prettyurls = get(ENV, "CI", "false") == "true", edit_link = "main"),
    pages = ["Home" => "index.md", "API reference" => "api.md"],
    checkdocs = :exports,
)

deploydocs(; repo = "github.com/jlapeyre/DotCall.jl.git", devbranch = "main")
