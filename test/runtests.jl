using SoftwareDevelopmentModel
using Test

@testset "SoftwareDevelopmentModel" begin
    @testset "Project and formulas" include("project_tests.jl")
    @testset "Generator" include("generator_tests.jl")
end
