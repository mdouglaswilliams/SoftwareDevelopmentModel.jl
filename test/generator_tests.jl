# Tests of src/generator.jl: random projects and the process that generates them.

using EventLoom: @simulation, @schedule, start_simulation, current_time
using Random: Xoshiro
using SoftwareDevelopmentModel: PROJECT_TYPES, PROJECT_SIZES, random_project_type,
    random_project_size, random_lines_of_code, random_criticality, random_project,
    project_generator

# The share of the draws that have each of the names, in order.
shares(draws, names) = [count(d -> d.name == name, draws) / length(draws) for name in names]

# Run the generator alone. Return the arrival times and the projects.
function generate(n, run)
    arrivals = []
    @simulation begin
        @schedule at 0.0 project_generator(n, run, p -> push!(arrivals, (current_time(), p)))
        start_simulation()
    end
    first.(arrivals), last.(arrivals)
end

characteristics(p) = (p.name, p.type, p.size, p.lines_of_code, p.criticality)

@testset "project types are 50% applications, 35% utility, 15% systems" begin
    rng = Xoshiro(1)
    draws = [random_project_type(rng) for _ in 1:20_000]
    @test shares(draws, [:applications, :utility, :systems]) ≈ [0.50, 0.35, 0.15] atol = 0.02
end

@testset "the mix of sizes depends on the type: $(type.name)" for (type, expected) in zip(
        PROJECT_TYPES,
        ([0.00, 0.60, 0.35, 0.05, 0.00, 0.00],
         [0.00, 0.05, 0.75, 0.20, 0.00, 0.00],
         [0.00, 0.00, 0.35, 0.55, 0.05, 0.05]))
    rng = Xoshiro(2)
    draws = [random_project_size(rng, type) for _ in 1:20_000]
    actual = shares(draws, [s.name for s in PROJECT_SIZES])
    @test actual ≈ expected atol = 0.02
    @test all(actual[expected .== 0] .== 0)
end

@testset "lines of code are spread over the size's range: $(size.name)" for size in PROJECT_SIZES
    rng = Xoshiro(3)
    draws = [random_lines_of_code(rng, size) for _ in 1:20_000]
    width = size.maximum - size.minimum
    # As in the Racket model, the maximum itself is never drawn.
    @test all(size.minimum .<= draws .< size.maximum)
    @test minimum(draws) < size.minimum + 0.01width
    @test maximum(draws) > size.maximum - 0.01width
    @test sum(draws) / length(draws) ≈ size.minimum + width / 2 atol = 0.02width
end

@testset "criticality is uniform from 0 to 10" begin
    rng = Xoshiro(4)
    draws = [random_criticality(rng) for _ in 1:20_000]
    @test all(0 .<= draws .<= 10)
    @test [count(<=(x), draws) / length(draws) for x in (2.5, 5.0, 8.0)] ≈
          [0.25, 0.5, 0.8] atol = 0.02
end

@testset "a random project has the name given and a size its type allows" begin
    project = random_project(Xoshiro(5), :PROJECT_7)
    @test project.name == :PROJECT_7
    @test project.type in PROJECT_TYPES
    @test project.size.minimum <= project.lines_of_code <= project.size.maximum
end

@testset "the generator makes n projects, named from PROJECT_0" begin
    times, projects = generate(3, 0)
    @test [p.name for p in projects] == [:PROJECT_0, :PROJECT_1, :PROJECT_2]
    @test times[1] == 0.0
    @test issorted(times; lt = <=)
end

@testset "arrivals are exponential with a mean of 10 days" begin
    times, _ = generate(5000, 1)
    gaps = diff(times)
    average = sum(gaps) / length(gaps)
    @test average ≈ 10 atol = 0.6
    # A share of 1 - 1/e of exponential draws is below the mean.
    @test count(<(10), gaps) / length(gaps) ≈ 1 - exp(-1) atol = 0.03
end

@testset "a run number always gives the same projects, and different runs differ" begin
    times, projects = generate(20, 3)
    same_times, same_projects = generate(20, 3)
    other_times, other_projects = generate(20, 4)
    @test times == same_times
    @test characteristics.(projects) == characteristics.(same_projects)
    @test times != other_times
    @test characteristics.(projects) != characteristics.(other_projects)
end
