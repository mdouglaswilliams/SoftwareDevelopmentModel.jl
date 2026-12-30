# Tests of notebook/lessons.jl, the numbers behind the lessons of the teaching notebook.

using EventLoom: history_data
using SoftwareDevelopmentModel: ACTIVITIES, run_model

# In a module of its own, as it includes the same files of the window as gui_tests.jl
include("../notebook/lessons.jl")
# Not make_project, as project_tests.jl has another one
using .Lessons: activity_plan, make_staffing, many_runs, share_full, staff_timeline, total_staff

lesson_project = Lessons.make_project(:A, :applications, 10_000, 5.0)

@testset "a project's plan has the staff it asks for" begin
    @test [a.staff for a in activity_plan(lesson_project; min_utilization = 0.95)] ==
          [1, 2, 3, 3, 2]
    @test [a.staff for a in activity_plan(lesson_project; min_utilization = 0)] ==
          [2, 3, 4, 4, 3]
end

@testset "a plan's delay is the model's, with unlimited staff" begin
    late(plan) = sum(a.actual_days - a.ideal_days for a in plan)
    @test late(activity_plan(lesson_project; min_utilization = 0.95)) ≈ 51.157 atol = 1e-2
    @test late(activity_plan(lesson_project; min_utilization = 0)) ≈ 0 atol = 1e-6
end

two_projects(staffing) = staff_timeline(staffing; min_utilization = 0.95) do develop
    develop(Lessons.make_project(:R, :applications, 10_000, 1.0))
    develop(Lessons.make_project(:C, :applications, 10_000, 9.0); at = 5.0)
end

@testset "a critical project takes the only manager, and the other one waits" begin
    (; segments, result) = two_projects(make_staffing(project_management = 1))
    planning = [(s.project, s.staff, round(s.from; digits = 2), round(s.to; digits = 2))
                for s in segments if s.activity == :planning_and_requirements]
    @test sort(planning) == [(:C, 1, 5.0, 37.31), (:R, 0, 5.0, 37.31),
                             (:R, 1, 0.0, 5.0), (:R, 1, 37.31, 64.63)]
    @test [p.cum_delay for p in result.projects] ≈ [83.471, 51.157] atol = 1e-2
end

@testset "a timeline has the person days that the areas' statistics have" begin
    (; segments, result) = two_projects(make_staffing(project_management = 1,
                                                      development = 4, testing = 2))
    for area in result.areas
        activities = [a.name for a in ACTIVITIES if a.area == area.name]
        days = sum((s.staff * (s.to - s.from) for s in segments if s.activity in activities);
                   init = 0.0)
        @test days ≈ area.assigned.stats.mean * area.assigned.stats.n atol = 1e-6
    end
end

@testset "many runs have run_model's numbers" begin
    staffing = make_staffing(development = 100)
    runs = many_runs(10, 3, staffing)
    model = redirect_stdout(() -> run_model(10; runs = 3, staffing), devnull)
    @test runs.mean_delays ≈ history_data(model.mean_delays).values
    @test runs.most_staff.development == history_data(last(model.maximums[2])).values
end

@testset "the exercise can be done, and isn't done by the staff it starts with" begin
    delay(staffing) = (d = many_runs(20, 10, staffing).mean_delays; sum(d) / length(d))
    @test delay(make_staffing(project_management = 200, development = 1000, testing = 500)) < 200
    @test delay(make_staffing(project_management = 100, development = 500, testing = 250)) > 200
end

@testset "the total staff leaves out unlimited areas" begin
    @test total_staff(make_staffing(project_management = 10, testing = 5)) == 15
end

@testset "the share of the time that an area has nobody free" begin
    history = (; times = [0.0, 2.0, 5.0, 10.0], values = [1, 4, 3, 3])
    @test share_full(history, 4) == 0.3
    @test share_full(history, 5) == 0
    @test share_full((; times = [0.0], values = [0]), 4) == 0     # nothing happened
end
