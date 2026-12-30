# A test of the script run.jl, in a process of its own.

@testset "run.jl does one run and then many, with the numbers given, and times them" begin
    script = joinpath(@__DIR__, "..", "run.jl")
    julia = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project())`
    output = read(`$julia $script 5 3`, String)
    @test occursin("Functional area: development, assigned staff", output)
    @test occursin("Model results after 1 run\n", output)
    @test occursin("Model results after 3 runs\n", output)
    @test count(" seconds", output) == 2
end
