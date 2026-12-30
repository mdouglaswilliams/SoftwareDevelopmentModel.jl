# Tests of src/development.jl: the development activities and their staffing.

using SoftwareDevelopmentModel: ACTIVITIES, Activity, PROJECT_TYPES, PROJECT_SIZES, Project,
    next_activity, activity_staffing, programmer_months, development_time

function project_of(type, lines_of_code)
    size = only(filter(s -> s.minimum <= lines_of_code <= s.maximum, PROJECT_SIZES))
    Project(:PROJECT_1, only(filter(t -> t.name == type, PROJECT_TYPES)), size,
            lines_of_code, 6.0)
end

staffings(project) = [activity_staffing(a, project) for a in ACTIVITIES]

@testset "the activities are in order, each in its functional area" begin
    @test [(a.name, a.area) for a in ACTIVITIES] ==
          [(:planning_and_requirements, :project_management),
           (:architectural_design, :development),
           (:detailed_design, :development),
           (:coding_and_unit_test, :development),
           (:system_test, :testing)]
end

# Planning and requirements is on top of the COCOMO estimate, so the shares pass 1.
@testset "effort shares sum to 1.06 and schedule shares to 1.13" begin
    @test sum(a.effort for a in ACTIVITIES) ≈ 1.06
    @test sum(a.schedule for a in ACTIVITIES) ≈ 1.13
end

@testset "next_activity goes through the activities, then gives nothing" begin
    @test [next_activity(a) for a in ACTIVITIES] == [ACTIVITIES[2:end]..., nothing]
end

@testset "next_activity of an unknown activity is an error" begin
    @test_throws ArgumentError next_activity(Activity(:lunch, :development, 0.1, 0.1))
end

# At 1000 lines of code, a utility project takes 2.0 programmer months in all.
@testset "an activity takes its share of the project's effort and time" begin
    project = project_of(:utility, 1000)
    coding = ACTIVITIES[4]
    @test programmer_months(coding, project) ≈ 0.72
    @test development_time(coding, project) ≈ 19.7557 / 20 atol = 1e-4
end

# The expected values below were worked out separately from the Racket formulas.

@testset "less than one person's work gets one person, partly used" begin
    result = staffings(project_of(:utility, 1000))
    @test first.(result) == [1, 1, 1, 1, 1]
    @test last.(result) ≈ [0.2897, 0.5286, 0.7218, 0.7289, 0.5231] atol = 1e-4
end

@testset "staffing rounds up when everyone is at least 95% used" begin
    result = staffings(project_of(:systems, 75_000))
    @test first.(result) == [15, 28, 38, 38, 27]
    @test last.(result) ≈ [0.9966, 0.9741, 0.9802, 0.9898, 0.9997] atol = 1e-4
end

# The work here needs 1.42, 2.60, 3.54, 3.58 and 2.57 people. Rounding up would leave
# people under 95% used, so the Racket model rounds down, and the activities run late.
@testset "otherwise staffing rounds down, with everyone fully used" begin
    result = staffings(project_of(:applications, 10_000))
    @test first.(result) == [1, 2, 3, 3, 2]
    @test last.(result) == [1.0, 1.0, 1.0, 1.0, 1.0]
end

# The work needs 1.42, 2.60, 3.54, 3.58 and 2.57 people.
@testset "min_utilization sets how busy people must be for staffing to round up" begin
    project = project_of(:applications, 10_000)
    staff(min_utilization) = [activity_staffing(a, project; min_utilization)[1] for a in ACTIVITIES]
    @test staff(0) == [2, 3, 4, 4, 3]
    @test staff(0.86) == [1, 3, 4, 4, 2]    # 71%, 87%, 89%, 89% and 86% (0.856) busy
    @test staff(0.95) == [1, 2, 3, 3, 2]
    @test staff(1) == [1, 2, 3, 3, 2]
    @test activity_staffing(ACTIVITIES[2], project; min_utilization = 0)[2] ≈ 2.5951 / 3 atol = 1e-4
end
