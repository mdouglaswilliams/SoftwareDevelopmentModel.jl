using SoftwareDevelopmentModel
using Test

@testset "SoftwareDevelopmentModel" begin
    @testset "Project and formulas" include("project_tests.jl")
    @testset "Generator" include("generator_tests.jl")
    @testset "Development activities" include("development_tests.jl")
    @testset "Staffing rules" include("management_tests.jl")
    @testset "Processes and runs" include("run_tests.jl")
    @testset "Script" include("script_tests.jl")
    @testset "Window settings and results" include("gui_tests.jl")
    @testset "Lessons" include("lessons_tests.jl")
end
