# Tests of gui/runner.jl, with real worker processes.

using Distributed: Distributed, nprocs
using SoftwareDevelopmentModel: UNLIMITED_STAFFING, run_model
using Test

isdefined(Main, :Runner) || include("../runner.jl")

run_settings(projects, runs; first_run = 0, min_utilization = 0.95, development = Inf) =
    Settings(projects, runs, first_run, min_utilization,
             [:project_management => Inf, :development => development, :testing => Inf,
              :maintenance => Inf])

# Start the settings, and return the results so far, a list that gets the arguments of
# on_done, and how many times on_run was called.
function started(runner, settings; on_run = results -> nothing)
    done, calls = [], Ref(0)
    results = start!(runner, settings; on_run = r -> (calls[] += 1; on_run(r)),
                     on_done = (r, error) -> push!(done, (r, error)))
    (; results, done, calls)
end

wait_until(f; seconds = 60) = timedwait(f, seconds; pollint = 0.01) == :ok

# The results of settings that are run alone.
function finished_results(runner, settings)
    job = started(runner, settings)
    wait_until(() -> !isempty(job.done)) || error("the runs didn't finish")
    job.results
end

runner = Runner(; workers = 2)

@testset "the workers' results are the same as run_model's" begin
    job = started(runner, run_settings(20, 6))
    @test isrunning(runner)
    @test wait_until(() -> !isempty(job.done))
    @test !isrunning(runner)
    model = redirect_stdout(() -> run_model(20; runs = 6), devnull)
    @test delays(job.results) == history_data(model.delays).values
    @test mean_delays(job.results) ≈ history_data(model.mean_delays).values
    @test job.calls[] == 6
    @test only(job.done) == (job.results, nothing)
end

@testset "starting doesn't wait for the runs" begin
    seconds = @elapsed job = started(runner, run_settings(100, 20))
    @test seconds < 0.5
    @test !isfull(job.results)
    @test wait_until(() -> !isempty(job.done))
end

@testset "starting while it is running is an error" begin
    job = started(runner, run_settings(50, 10))
    @test_throws ErrorException started(runner, run_settings(5, 1))
    @test wait_until(() -> !isempty(job.done))
    @test isfull(job.results)
end

@testset "stopping keeps the runs that have finished" begin
    job = started(runner, run_settings(50, 200))
    @test wait_until(() -> runs_done(job.results) >= 1)
    stop!(runner)
    @test !isrunning(runner)
    done = runs_done(job.results)
    @test 0 < done < 200
    sleep(1)
    @test runs_done(job.results) == done
    @test only(job.done) == (job.results, nothing)
    stop!(runner)                          # nothing is running, so nothing happens
    @test length(job.done) == 1
end

@testset "runs started just after stopping don't get those that were stopped" begin
    expected = finished_results(runner, run_settings(30, 4; first_run = 7))
    stopped = started(runner, run_settings(100, 200; min_utilization = 0))
    @test wait_until(() -> runs_done(stopped.results) >= 1)
    stop!(runner)
    results = finished_results(runner, run_settings(30, 4; first_run = 7))
    @test delays(results) == delays(expected)
end

# One of these runs takes some seconds
@testset "runs started just after stopping don't wait for slow ones to finish" begin
    stopped = started(runner, run_settings(200, 200; development = 12, min_utilization = 0.5))
    sleep(0.5)
    @test runs_done(stopped.results) == 0
    stop!(runner)
    seconds = @elapsed finished_results(runner, run_settings(5, 2))
    @test seconds < 0.5
end

@testset "an error in a run is reported once, and the next runs work" begin
    job = started(runner, run_settings(5, 20; development = 0))
    @test wait_until(() -> !isempty(job.done))
    @test !isrunning(runner)
    sleep(1)
    @test occursin("stuck", sprint(showerror, last(only(job.done))))
    @test isfull(finished_results(runner, run_settings(5, 2)))
end

@testset "an error in on_run is reported, and ends the runs" begin
    job = started(runner, run_settings(5, 20); on_run = r -> error("can't draw"))
    @test wait_until(() -> !isempty(job.done))
    @test occursin("can't draw", sprint(showerror, last(only(job.done))))
    @test !isrunning(runner)
end

"Return whether the process with an id of the operating system is running."
is_alive(pid) = ccall(:uv_kill, Cint, (Cint, Cint), pid, 0) == 0

# The workers are still compiling the model, and don't answer
@testset "closing just after starting ends the worker processes, without an error" begin
    other = Runner(; workers = 2)
    pids = [Distributed.worker_from_id(id).config.ospid for id in keys(other.locks)]
    @test all(is_alive, pids)
    seconds = @elapsed close(other)
    @test seconds < 5
    @test wait_until(() -> !any(is_alive, pids); seconds = 2)
    @test nprocs() == 3                    # the first runner's are left alone
end

@testset "closing removes the workers, even during a run" begin
    job = started(runner, run_settings(100, 200))
    seconds = @elapsed close(runner)
    @test seconds < 10
    @test nprocs() == 1
    @test !isrunning(runner)
end
