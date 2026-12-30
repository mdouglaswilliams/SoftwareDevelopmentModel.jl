# Opens the teaching notebook in the browser. From the project's folder:
#
#     julia --project=notebook notebook/start.jl
#
# Press Ctrl+C here to end it.

using Pluto

Pluto.run(notebook = joinpath(@__DIR__, "teaching.jl"))
