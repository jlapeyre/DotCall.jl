# Run the code in README.md's Quickstart section and check the shown output.
#
# Each ```julia block is evaluated in a sandbox module, in order. In each ```julia-repl
# block, every `julia> expr` line is evaluated and its displayed value is compared with
# the lines that follow it, up to the next prompt or blank line.
# A line ending in `;` must show no output.

using DotCall
using Test

const README = joinpath(dirname(@__DIR__), "README.md")

# The text of the section with heading `## <name>`, up to the next `## ` heading.
function readme_section(name)
    text = replace(read(README, String), "\r\n" => "\n")  # git on Windows checks out CRLF
    m = match(Regex("(?ms)^## " * name * "\\s*\\n(.*?)(?=^## |\\z)"), text)
    m === nothing && error("README.md has no section \"## $name\"")
    return m.captures[1]
end

# Code blocks as (language, code) pairs, in order.
code_blocks(text) = [(m.captures[1], m.captures[2]) for m in eachmatch(r"(?ms)^```([\w-]+)\n(.*?)^```", text)]

# `julia>` inputs and their expected output, from a julia-repl block.
function repl_pairs(code)
    pairs = Tuple{String, String}[]
    lines = split(code, '\n')
    i = 1
    while i <= length(lines)
        line = lines[i]
        if startswith(line, "julia> ")
            input = line[length("julia> ")+1:end]
            out = String[]
            i += 1
            while i <= length(lines) && !startswith(lines[i], "julia> ") && !isempty(strip(lines[i]))
                push!(out, lines[i])
                i += 1
            end
            push!(pairs, (input, join(out, '\n')))
        else
            i += 1
        end
    end
    return pairs
end

shown(val) = val === nothing ? "" : sprint(show, MIME("text/plain"), val; context = :limit => true)

@testset "README Quickstart" begin
    sandbox = Module(:ReadmeSandbox)
    blocks = code_blocks(readme_section("Quickstart"))
    @test !isempty(blocks)
    for (lang, code) in blocks
        if lang == "julia"
            @test (Base.include_string(sandbox, code); true)
        elseif lang == "julia-repl"
            for (input, expected) in repl_pairs(code)
                val = Base.include_string(sandbox, input)
                got = endswith(strip(input), ";") ? "" : shown(val)
                @test got == expected
            end
        end
    end
end
