# Tests of the development and functional area processes together, and of src/run.jl.

using EventLoom: history_data
using SoftwareDevelopmentModel: ACTIVITIES, PROJECT_TYPES, PROJECT_SIZES, Project,
    UNLIMITED_STAFFING, activity_staffing, development_time, programmer_months, run_model,
    simulate, simulate_projects

function sized_project(name, type, lines_of_code, criticality)
    size = only(filter(s -> s.minimum <= lines_of_code <= s.maximum, PROJECT_SIZES))
    Project(name, only(filter(t -> t.name == type, PROJECT_TYPES)), size, lines_of_code,
            criticality)
end

# A project whose activities ask for 1, 2, 3, 3 and 2 people. By a separate calculation from
# the formulas, it takes 248.639 days, 51.157 more than its ideal time.
late_project(name, criticality) = sized_project(name, :applications, 10_000, criticality)

area_named(result, name) = only(filter(a -> a.name == name, result.areas))
# The staff assigned over the run, in person days.
person_days(area) = area.assigned.stats.mean * area.assigned.stats.n

# Run f and return what it prints.
function printed(f)
    mktemp() do _, io
        redirect_stdout(f, io)
        seekstart(io)
        read(io, String)
    end
end

@testset "a project whose staffing rounds up is developed with no delay" begin
    project = sized_project(:A, :systems, 75_000, 6.0)
    result = simulate(develop -> develop(project))
    @test result.end_time ≈ 446.775 atol = 1e-2
    @test project.cum_delay ≈ 0 atol = 1e-6
end

@testset "a project whose staffing rounds down is late, even with unlimited staff" begin
    project = late_project(:A, 6.0)
    result = simulate(develop -> develop(project))
    @test result.end_time ≈ 248.639 atol = 1e-2
    @test project.cum_delay ≈ 51.157 atol = 1e-2
end

@testset "each activity is staffed by its functional area" begin
    project = late_project(:A, 6.0)
    result = simulate(develop -> develop(project))
    effort = 20 * programmer_months(project)
    for (name, most, share) in ((:project_management, 1, 0.06), (:development, 3, 0.75),
                                (:testing, 2, 0.25), (:maintenance, 0, 0.0))
        area = area_named(result, name)
        @test area.assigned.stats.max == most
        @test person_days(area) ≈ share * effort atol = 1e-6
        @test area.assigned[] == 0
    end
end

@testset "utilization is the share of a finite staff that is assigned" begin
    staffing = [:project_management => 10, :development => 10, :testing => 4]
    result = simulate(develop -> develop(late_project(:A, 6.0)), staffing)
    @test area_named(result, :development).utilization.stats.max ≈ 0.3
    @test area_named(result, :testing).utilization.stats.max ≈ 0.5
end

@testset "with one person in each area, a project takes its whole effort in days" begin
    project = late_project(:A, 6.0)
    staffing = [:project_management => 1, :development => 1, :testing => 1]
    result = simulate(develop -> develop(project), staffing)
    @test result.end_time ≈ 20 * 1.06 * programmer_months(project)
    @test project.cum_delay ≈ result.end_time - 20 * 1.13 * development_time(project)
end

# The only project manager works on the routine project for 5 days, on the critical one for
# its 32.314 days, and then finishes the routine one, which keeps the progress it had made.
@testset "a project that loses its staff keeps its progress, and resumes later" begin
    routine, critical = late_project(:R, 1.0), late_project(:C, 9.0)
    staffing = [:project_management => 1, :development => Inf, :testing => Inf]
    result = simulate(staffing) do develop
        develop(routine)
        develop(critical; at = 5.0)
    end
    planning = 20 * 0.06 * programmer_months(critical)
    @test critical.cum_delay ≈ 51.157 atol = 1e-2
    @test routine.cum_delay ≈ 51.157 + planning atol = 1e-2
    @test result.end_time ≈ 248.639 + planning atol = 1e-2
end

# Both finish their designs at the same moment and ask for one more person. The critical one
# gets it from the routine one, so only the routine one is short of staff.
@testset "projects that ask for scarce staff at the same moment both finish" begin
    critical, routine = late_project(:C, 9.0), late_project(:R, 1.0)
    staffing = [:project_management => Inf, :development => 4, :testing => Inf]
    simulate(staffing) do develop
        develop(critical)
        develop(routine)
    end
    @test critical.cum_delay ≈ 51.157 atol = 1e-2
    @test routine.cum_delay > critical.cum_delay + 1
end

@testset "a run with developments that never finish is an error, not a result" begin
    staffing = [:project_management => Inf, :development => 0, :testing => Inf]
    @test_throws "1 of 1 developments are stuck" simulate(staffing) do develop
        develop(late_project(:A, 6.0))
    end
end

@testset "100 random projects take the staff and delays that the formulas give" begin
    result = simulate_projects(100, 0)
    @test [p.name for p in result.projects] == [Symbol("PROJECT_", i) for i in 0:99]
    @test all(a.assigned[] == 0 for a in result.areas)
    expected = Dict(a.name => 0.0 for a in result.areas)
    for project in result.projects
        delay = 0.0
        for activity in ACTIVITIES
            staff, utilization = activity_staffing(activity, project)
            days = 20 * programmer_months(activity, project) / (staff * utilization)
            expected[activity.area] += staff * days
            delay += days - 20 * development_time(activity, project)
        end
        @test project.cum_delay ≈ delay atol = 1e-6
    end
    for area in result.areas
        @test person_days(area) ≈ expected[area.name] atol = 1e-6 * (1 + expected[area.name])
    end
end

@testset "a run number always gives the same statistics, and different runs differ" begin
    numbers(run) = [(a.assigned.stats.max, a.assigned.stats.mean, a.assigned.stats.n)
                    for a in simulate_projects(30, run).areas]
    @test numbers(7) == numbers(7)
    @test numbers(7) != numbers(8)
end

@testset "run_model of one run prints the statistics of each area" begin
    output = printed(() -> run_model(10))
    for (name, _) in UNLIMITED_STAFFING
        @test occursin("Functional area: $name, assigned staff", output)
        @test occursin("Functional area: $name, staff utilization", output)
    end
    @test occursin("Model results after 1 run\n", output)
end

@testset "run_model of many runs gathers each run's maximum assigned staff" begin
    local maximums
    output = printed(() -> maximums = run_model(10; runs = 12).maximums)
    @test occursin(".........|..\n", output)
    @test occursin("Model results after 12 runs\n", output)
    @test !occursin("assigned staff", output)
    @test first.(maximums) == first.(UNLIMITED_STAFFING)
    for (i, (_, variable)) in enumerate(maximums)
        each = [simulate_projects(10, run).areas[i].assigned.stats.max for run in 0:11]
        @test variable.stats.n == 12
        @test variable.stats.max == maximum(each)
        @test variable.stats.mean ≈ sum(each) / 12
    end
end

@testset "the trace tells the story of a project, and is off by default" begin
    start(develop) = develop(late_project(:A, 6.0))
    @test printed(() -> simulate(start)) == ""
    trace = printed(() -> simulate(start; trace = true))
    events = ["0.0: A is a important, medium (10000 lines of code) applications program",
              "0.0: A development started",
              "0.0: A planning_and_requirements desired staffing is 1 with 1.0 utilization",
              "0.0: A planning_and_requirements assigned 1 people",
              "A planning_and_requirements completed with 9.59",
              "A architectural_design assigned 2 people",
              "A detailed_design assigned 3 people",
              "A system_test completed with 14.89",
              "A development completed with 51.15"]
    places = [findfirst(e, trace) for e in events]
    @test !any(isnothing, places)
    @test issorted(first.(filter(!isnothing, places)))
end

# EventLoom names a process by its arguments, in errors and traces. The default way to show an
# area would print its whole rule network, which takes practically for ever.
@testset "an area is shown by its name, so an error in a process can be printed" begin
    area = only(simulate(develop -> nothing, [:testing => 4]).areas)
    @test repr(area) == "FunctionalArea(:testing)"
    # There is no project management area for the first activity
    message = try
        simulate(develop -> develop(late_project(:A, 6.0)), [:testing => 4])
        "no error"
    catch e
        sprint(showerror, e)
    end
    @test occursin("project_management", message)
    @test length(message) < 20_000
end

# The number that print_stats printed for a statistic, under a title.
function printed_stat(output, title, stat)
    lines = split(output, '\n')
    start = findfirst(==(title), lines)
    isnothing(start) && return nothing
    line = lines[findnext(l -> startswith(strip(l), "$stat ="), lines, start)]
    parse(Float64, last(split(line, "= ")))
end

@testset "run_model of one run prints the statistics of the projects' delays" begin
    delays = [p.cum_delay for p in simulate_projects(10, 0).projects]
    output = printed(() -> run_model(10))
    title = "Project delay, in days"
    @test printed_stat(output, title, "n") == 10
    @test printed_stat(output, title, "min") ≈ minimum(delays)
    @test printed_stat(output, title, "max") ≈ maximum(delays)
    @test printed_stat(output, title, "mean") ≈ sum(delays) / 10
end

@testset "run_model of many runs prints each run's mean and longest delay" begin
    delays = [[p.cum_delay for p in simulate_projects(10, run).projects] for run in 0:3]
    means, longest = sum.(delays) ./ 10, maximum.(delays)
    output = printed(() -> run_model(10; runs = 4))
    for (title, values) in ("Mean project delay, in days" => means,
                            "Longest project delay, in days" => longest)
        @test printed_stat(output, title, "n") == 4
        @test printed_stat(output, title, "min") ≈ minimum(values)
        @test printed_stat(output, title, "max") ≈ maximum(values)
        @test printed_stat(output, title, "mean") ≈ sum(values) / 4
    end
    @test !occursin("Project delay, in days", output)
end

@testset "run_model returns the delays, with their histories to plot: $runs runs" for runs in (1, 4)
    each = [[p.cum_delay for p in simulate_projects(10, run).projects] for run in 0:(runs - 1)]
    local results
    printed(() -> results = run_model(10; runs))
    @test history_data(results.delays).values == reduce(vcat, each)
    @test history_data(results.mean_delays).values ≈ sum.(each) ./ 10
    @test history_data(results.longest_delays).values == maximum.(each)
end

@testset "with a min_utilization of 0, unlimited staff means no delays" begin
    local results
    printed(() -> results = run_model(30; runs = 3, min_utilization = 0))
    @test results.delays.stats.n == 90
    @test results.delays.stats.max ≈ 0 atol = 1e-6
end

@testset "the default min_utilization is 0.95" begin
    delays(; options...) = [p.cum_delay for p in simulate_projects(20, 1; options...).projects]
    @test delays() == delays(; min_utilization = 0.95)
    @test delays() != delays(; min_utilization = 0.5)
end

@testset "a min_utilization outside 0 to 1 is an error: $bad" for bad in (-0.1, 1.1, 95, NaN)
    @test_throws ArgumentError run_model(5; min_utilization = bad)
end
