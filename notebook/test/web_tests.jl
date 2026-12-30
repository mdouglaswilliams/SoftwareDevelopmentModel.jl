# Tests that the copy of the model in notebook/web gives the same results as the model itself.
# They need Node.js. From the project's folder:
#
#     julia --project=notebook notebook/test/web_tests.jl

using JSON
using Random: Xoshiro
using Test

isdefined(@__MODULE__, :L) || (L = include("../lessons.jl"))
include("../web_data.jl")

const NODE = something(Sys.which("node"), "node")

"Ask the page's JavaScript, with the script `script`, for the answers to the requests."
function ask(script, requests; data = nothing)
    input = JSON.json((; data, requests))
    JSON.parse(read(pipeline(`$NODE $(joinpath(@__DIR__, "web", script))`;
                             stdin = IOBuffer(input)), String))
end

close(a, b) = length(a) == length(b) && all(isapprox.(a, b; atol = 1e-6, rtol = 1e-9))
staff_list(staff) = [isfinite(n) ? n : nothing for n in staff]
staffing((managers, developers, testers)) =
    L.make_staffing(project_management = managers, development = developers, testing = testers)

@testset "The web page's model" begin

data = web_projects(most_projects = 100, last_run = 20, most_runs = 100)

@testset "a run has the same projects however many it has" begin
    @test random_projects(10, 3) == data.organization[4][1:10]
end

@testset "lessons 1 and 2: the plan of a project" begin
    requests = [(; what = "plan", type, lines, minUtilization)
                for type in (:applications, :utility, :systems)
                for lines in (2_000, 5_000, 10_000, 20_000, 50_000, 100_000, 500_000)
                for minUtilization in 0:0.05:1]
    wrong = filter(collect(zip(requests, ask("run.js", requests)))) do (r, plan)
        project = L.make_project(:A, r.type, r.lines, 5)
        expected = L.activity_plan(project; min_utilization = r.minUtilization)
        !([a["activity"] for a in plan] == [string(a.activity) for a in expected] &&
          [a["staff"] for a in plan] == [a.staff for a in expected] &&
          close([a["needed"] for a in plan], [a.needed for a in expected]) &&
          close([a["idealDays"] for a in plan], [a.ideal_days for a in expected]) &&
          close([a["actualDays"] for a in plan], [a.actual_days for a in expected]))
    end
    @test isempty(first.(wrong))
end

# A project's category is all that matters of its criticality, so this is every position
@testset "lesson 3: who has the managers, at every position of the controls" begin
    requests = [(; what = "timeline", managers, categories, start) for managers in 1:3
                for categories in Iterators.product(0:2, 0:2) for start in 0:40]
    criticality = (1, 6, 9)
    row(s) = (string(s.project), string(s.activity), s.staff)
    row(s::AbstractDict) = (s["project"], s["activity"], s["staff"])
    wrong = filter(collect(zip(requests, ask("run.js", requests)))) do (r, got)
        (; segments, result) = L.staff_timeline(staffing((r.managers, Inf, Inf));
                                                min_utilization = 0.95) do develop
            for (name, category, at) in zip((:First, :Second), r.categories, (0, r.start))
                develop(L.make_project(name, :applications, 10_000, criticality[category + 1]); at)
            end
        end
        !(row.(segments) == row.(got["segments"]) &&
          close([s.from for s in segments], [s["from"] for s in got["segments"]]) &&
          close([s.to for s in segments], [s["to"] for s in got["segments"]]) &&
          close([p.cum_delay for p in result.projects], got["delays"]))
    end
    @test isempty(first.(wrong))
end

rng = Xoshiro(1)
random_staff() = (rand(rng, 20:20:400), rand(rng, 100:100:2_000), rand(rng, 50:50:1_000))
corners = vec(collect(Iterators.product((20, 400), (100, 2_000), (50, 1_000))))

@testset "lesson 4: the delays and the staff at work" begin
    requests = [[(; what = "organization", projects, run, staff)
                 for staff in corners for (projects, run) in ((10, 0), (100, 20))];
                [(; what = "organization", projects = rand(rng, 10:10:100),
                    run = rand(rng, 0:20), staff = random_staff()) for _ in 1:150]]
    wrong = filter(collect(zip(requests, ask("run.js", requests; data)))) do (r, got)
        expected = L.run_data(r.projects, r.run, staffing(r.staff), 0.95)
        !(close(expected.delays, got["delays"]) &&
          all(zip(expected.histories, got["histories"])) do (a, b)
              close(a.times, b["times"]) && a.values == b["values"]
          end)
    end
    @test isempty(first.(wrong))
end

@testset "lessons 5 and 6: the mean delay of a run" begin
    requests = [[(; what = "chance", run, staff = (200, 1_000, 500)) for run in 0:99];
                [(; what = "chance", run, staff) for staff in corners for run in 0:9];
                [(; what = "chance", run, staff) for staff in [random_staff() for _ in 1:40]
                 for run in 0:9]]
    wrong = filter(collect(zip(requests, ask("run.js", requests; data)))) do (r, got)
        delays = L.run_data(20, r.run, staffing(r.staff), 0.95).delays
        !close(sum(delays) / length(delays), got)
    end
    @test isempty(first.(wrong))
end

end
