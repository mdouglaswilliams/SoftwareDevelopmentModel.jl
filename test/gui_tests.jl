# Tests of the parts of the window in gui/ that don't need GLMakie.

using EventLoom: history_data
using SoftwareDevelopmentModel: UNLIMITED_STAFFING, run_model, simulate_projects

include("../gui/settings.jl")
include("../gui/results.jl")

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
    s = settings(projects = "200", runs = "2000", min_utilization = 1)
    @test (s.projects, s.runs, s.min_utilization) == (200, 2000, 1.0)
    s = settings(projects = "1", testing = "1", min_utilization = 0)
    @test (s.projects, s.staffing[3], s.min_utilization) == (1, :testing => 1.0, 0.0)
end

@testset "anything else is an error: $box = $value" for (box, value) in (
        :projects => "0", :projects => "201", :projects => "ten", :projects => "",
        :runs => "0", :runs => "2001", :first_run => "-1", :first_run => "1.5",
        :project_management => "-3", :development => "0", :testing => "2.5",
        :min_utilization => 1.5)
    @test_throws ArgumentError settings(; box => value)
end

@testset "an error names the box and says what it needs" begin
    @test_throws "Projects must be a whole number from 1 to 200" settings(projects = "ten")
    @test_throws "Development staff must be blank, unlimited, or a whole number of 1 or more" (
        settings(development = "0"))
end

@testset "numbers are only decimal: $text" for text in ("0x10", "0b11", "0o17")
    @test_throws ArgumentError settings(projects = text)
    @test_throws ArgumentError settings(testing = text)
end

# The results of the settings, with their runs added in the given order.
function results_of(settings, order = 1:settings.runs)
    results = Results(settings)
    for i in order
        run = settings.first_run + i - 1
        add_run!(results, run, run_data(settings.projects, run, settings.staffing,
                                        settings.min_utilization))
    end
    results
end

@testset "results are the same as run_model's, in whatever order the runs finish" begin
    results = results_of(settings(projects = "10", runs = "3", development = "30"), (3, 1, 2))
    model = redirect_stdout(devnull) do
        run_model(10; runs = 3, staffing = results.settings.staffing)
    end
    @test mean_delays(results) ≈ history_data(model.mean_delays).values
    @test longest_delays(results) == history_data(model.longest_delays).values
    @test delays(results) == history_data(model.delays).values
    for (i, area) in enumerate(GUI_AREAS)
        @test most_staff(results, area) == history_data(last(model.maximums[i])).values
    end
end

@testset "a run that is stopped ends early, and has no data" begin
    checks = Ref(0)
    count_checks(limit) = () -> (checks[] += 1) > limit
    whole = run_data(100, 0, UNLIMITED_STAFFING, 0.95; stopped = count_checks(Inf))
    @test whole == run_data(100, 0, UNLIMITED_STAFFING, 0.95)
    @test checks[] > 100
    checks[] = 0
    @test isnothing(run_data(100, 0, UNLIMITED_STAFFING, 0.95; stopped = count_checks(50)))
    @test checks[] == 51
end

@testset "min_utilization and the first run are used" begin
    results = results_of(settings(projects = "10", first_run = "5", min_utilization = 0))
    @test maximum(delays(results)) < 1e-6
    results = results_of(settings(projects = "10", first_run = "5"))
    @test delays(results) == [p.cum_delay for p in simulate_projects(10, 5).projects]
end

@testset "a run's data has each area's staff over time" begin
    data = run_data(10, 0, UNLIMITED_STAFFING, 0.95)
    areas = simulate_projects(10, 0).areas
    @test length(data.histories) == length(data.most_staff) == 3
    for i in 1:3
        @test data.histories[i] == history_data(areas[i].assigned)
        @test maximum(data.histories[i].values) == data.most_staff[i]
    end
end

@testset "results can be read while runs are missing" begin
    empty_results = Results(settings(runs = "3"))
    @test runs_done(empty_results) == 0
    @test mean_delays(empty_results) == longest_delays(empty_results) == []
    @test delays(empty_results) == most_staff(empty_results, :testing) == []
    partial = results_of(settings(projects = "5", runs = "3"), (2,))
    @test runs_done(partial) == 1
    @test !isfull(partial)
    @test length(delays(partial)) == 5
    @test isfull(results_of(settings(projects = "5", runs = "2")))
end

@testset "one run is comparable with one run, and many with many" begin
    one_run, many_runs = Results(settings()), Results(settings(runs = "2"))
    @test is_single(one_run) && !is_single(many_runs)
    @test comparable(one_run, one_run) && comparable(many_runs, Results(settings(runs = "9")))
    @test !comparable(one_run, many_runs)
end

@testset "bin edges cover every value, and are the same for all of the vectors" begin
    edges = bin_edges([1.0, 5.0], [3.0, 9.0])
    @test length(edges) == 31
    @test first(edges) <= 1 && last(edges) > 9
    @test length(bin_edges([1.0, 5.0]; bins = 10)) == 11
    for values in ([0.0, 0.0], [476, 476], Float64[], [1e6, 1e6])
        edges = bin_edges(values)
        @test issorted(edges; lt = <=)
        @test all(first(edges) .<= values .< last(edges))
    end
end

# Otherwise some bins would hold more whole numbers than others, and look like peaks
@testset "every bin of whole numbers holds as many of them: $low to $high" for (low, high) in
        ((15, 50), (1, 5), (7, 7), (0, 30), (200, 5758))
    edges = bin_edges([low, high], [low])
    held = [count(n -> a <= n < b, low:(high + 10_000)) for (a, b) in zip(edges, edges[2:end])]
    @test allequal(held) && held[1] >= 1
    @test length(held) <= 30
    @test first(edges) < low && high < last(edges)
end

@testset "the summary has the numbers, beside those of the previous result" begin
    @test summary_text(Results(settings())) == "No runs yet"
    results = results_of(settings(projects = "10", runs = "2", development = "30"))
    text = summary_text(results)
    @test occursin("Mean delay", text)
    @test occursin(string(round(sum(delays(results)) / 20; digits = 1)), text)
    @test occursin("2 of 2", text)
    @test occursin(r"Development staff +30\b", text)
    @test !occursin("Previous", text)
    before = results_of(settings(projects = "10", runs = "2", min_utilization = 0))
    text = summary_text(results, before)
    @test occursin("Previous", text)
    @test occursin(r"Min. utilization +0.95 +0.0\b", text)
    @test occursin(r"Development staff +30 +unlimited\b", text)
    @test allequal(length.(split(text, '\n')))
end
