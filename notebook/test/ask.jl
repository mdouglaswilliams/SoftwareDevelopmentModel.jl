# How the tests of the web page run its JavaScript, which needs Node.js

using JSON

const NODE = something(Sys.which("node"), "node")

"""
Ask the script `script` in notebook/test/web for the answers to the requests, which it reads as
JSON from standard input, with `data`, the random projects of the page.
"""
function ask(script, requests; data = nothing)
    input = JSON.json((; data, requests))
    JSON.parse(read(pipeline(`$NODE $(joinpath(@__DIR__, "web", script))`;
                             stdin = IOBuffer(input)), String))
end
