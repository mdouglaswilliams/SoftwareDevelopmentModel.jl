# Tests of src/project.jl: project types, sizes, criticality, and the COCOMO formulas.

using SoftwareDevelopmentModel: PROJECT_TYPES, PROJECT_SIZES, CRITICALITY_CATEGORIES,
    Project, find_criticality_category, description, programmer_months, development_time

type_named(name) = only(filter(t -> t.name == name, PROJECT_TYPES))
size_named(name) = only(filter(s -> s.name == name, PROJECT_SIZES))

make_project(type; lines_of_code = 10_000, criticality = 6.0) =
    Project(:PROJECT_1, type_named(type), size_named(:medium), lines_of_code, criticality)

@testset "project types are in the order the generator draws them" begin
    @test [t.name for t in PROJECT_TYPES] == [:applications, :utility, :systems]
end

@testset "project sizes cover 1 to 10,000,000 lines with no gaps" begin
    @test [s.name for s in PROJECT_SIZES] ==
          [:trivial, :small, :medium, :large, :very_large, :extremely_large]
    @test [s.minimum for s in PROJECT_SIZES] == [1, 1001, 5001, 50_001, 100_001, 1_000_001]
    @test [s.maximum for s in PROJECT_SIZES] ==
          [1000, 5000, 50_000, 100_000, 1_000_000, 10_000_000]
end

@testset "criticality categories have increasing ordinals" begin
    @test [(c.name, c.ordinal) for c in CRITICALITY_CATEGORIES] ==
          [(:routine, 0), (:important, 1), (:critical, 2)]
end

@testset "a boundary criticality belongs to the lower category" begin
    @test find_criticality_category(0.0).name == :routine
    @test find_criticality_category(5.0).name == :routine
    @test find_criticality_category(nextfloat(5.0)).name == :important
    @test find_criticality_category(8.0).name == :important
    @test find_criticality_category(nextfloat(8.0)).name == :critical
    @test find_criticality_category(10.0).name == :critical
end

@testset "a criticality outside 0 to 10 is an error" begin
    @test_throws ArgumentError find_criticality_category(10.1)
    @test_throws ArgumentError find_criticality_category(-0.1)
    @test_throws ArgumentError find_criticality_category(NaN)
end

@testset "a new project has its criticality's category and no delay" begin
    project = make_project(:utility; criticality = 9.0)
    @test project.category.name == :critical
    @test project.cum_delay == 0.0
end

@testset "description reads like the Racket model's" begin
    @test description(make_project(:applications)) ==
          "PROJECT_1 is a important, medium (10000 lines of code) applications program"
end

# Expected values worked out separately from the COCOMO formulas:
# effort = a * KDSI^b, time = 2.5 * effort^c.
@testset "COCOMO effort in programmer months, at 10 KDSI" begin
    @test programmer_months(make_project(:applications)) ≈ 26.9284 atol = 1e-3
    @test programmer_months(make_project(:utility)) ≈ 39.5477 atol = 1e-3
    @test programmer_months(make_project(:systems)) ≈ 57.0562 atol = 1e-3
end

@testset "COCOMO effort at 1 KDSI is the type's coefficient" begin
    @test programmer_months(make_project(:applications; lines_of_code = 1000)) ≈ 2.4
    @test programmer_months(make_project(:utility; lines_of_code = 1000)) ≈ 3.0
    @test programmer_months(make_project(:systems; lines_of_code = 1000)) ≈ 3.6
end

@testset "COCOMO development time in months, at 10 KDSI" begin
    @test development_time(make_project(:applications)) ≈ 8.7382 atol = 1e-3
    @test development_time(make_project(:utility)) ≈ 9.0559 atol = 1e-3
    @test development_time(make_project(:systems)) ≈ 9.1192 atol = 1e-3
end
