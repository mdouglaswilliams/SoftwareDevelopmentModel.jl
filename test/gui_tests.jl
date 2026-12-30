# Tests of the parts of the window in gui/ that don't need GLMakie.

using SoftwareDevelopmentModel: UNLIMITED_STAFFING

include("../gui/settings.jl")

# The window's starting values, as they are typed, with some of them changed.
settings(; changes...) =
    parse_settings(; projects = "100", runs = "1", first_run = "0", min_utilization = 0.95,
                   project_management = "unlimited", development = "unlimited",
                   testing = "unlimited", changes...)

@testset "the starting values are settings with unlimited staff" begin
    s = settings()
    @test (s.projects, s.runs, s.first_run, s.min_utilization) == (100, 1, 0, 0.95)
    @test s.staffing == UNLIMITED_STAFFING
end

@testset "staff is a number, or blank or unlimited" begin
    @test settings(development = " 200 ").staffing[2] == (:development => 200.0)
    @test settings(development = "Unlimited").staffing[2] == (:development => Inf)
    @test settings(development = "").staffing[2] == (:development => Inf)
    @test first.(settings(testing = "5").staffing) == first.(UNLIMITED_STAFFING)
end

@testset "the largest and smallest values are allowed" begin
    s = settings(projects = "200", runs = "1000", min_utilization = 1)
    @test (s.projects, s.runs, s.min_utilization) == (200, 1000, 1.0)
    s = settings(projects = "1", testing = "1", min_utilization = 0)
    @test (s.projects, s.staffing[3], s.min_utilization) == (1, :testing => 1.0, 0.0)
end

@testset "anything else is an error: $box = $value" for (box, value) in (
        :projects => "0", :projects => "201", :projects => "ten", :projects => "",
        :runs => "0", :runs => "1001", :first_run => "-1", :first_run => "1.5",
        :project_management => "-3", :development => "0", :testing => "2.5",
        :min_utilization => 1.5)
    @test_throws ArgumentError settings(; box => value)
end

@testset "an error names the box and says what it needs" begin
    @test_throws "Projects must be a whole number from 1 to 200" settings(projects = "ten")
    @test_throws "Development staff must be blank, unlimited, or a whole number of 1 or more" (
        settings(development = "0"))
end
