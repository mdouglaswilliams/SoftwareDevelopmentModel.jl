# Tests of the window and of the processes that do its runs. They need a display, so they
# aren't part of the main tests. From the project's folder:
#
#     julia --project=gui gui/test/runtests.jl

using Test

@testset "Window" begin
    @testset "Runner" include("runner_tests.jl")
    @testset "Window" include("window_tests.jl")
end
