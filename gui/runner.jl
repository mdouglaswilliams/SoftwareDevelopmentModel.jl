# Doing the window's runs in worker processes, so that the window never has to wait for one.

using Distributed: addprocs, interrupt, procs, remote_do, remotecall_eval, remotecall_fetch,
    rmprocs

include("settings.jl")
include("results.jl")
include("worker.jl")

"""
    Job

The runs of one click of the Run button. `next` is the place of the next run to do. The jobs
of a runner are numbered from 1.
"""
mutable struct Job
    const number::Int
    const results::Results
    const on_run::Any
    const on_done::Any
    next::Int
end

"""
    Runner(; workers)

Worker processes that do runs of the model, `workers` of them. Making it takes some seconds,
as each worker loads the model. The workers then compile it in the background, so the first
runs take longer to start. Use [`start!`](@ref), [`stop!`](@ref) and [`isrunning`](@ref), and
`close` it at the end.
"""
mutable struct Runner
    # A worker does one run at a time, as EventLoom allows one simulation in a process
    const locks::Dict{Int, ReentrantLock}
    job::Union{Nothing, Job}
    jobs::Int                # how many there have been
end

function Runner(; workers = min(4, max(1, Sys.CPU_THREADS - 1)))
    project = dirname(Base.active_project())
    ids = addprocs(workers; exeflags = `--project=$project --startup-file=no`)
    files = [joinpath(@__DIR__, file) for file in ("settings.jl", "results.jl", "worker.jl")]
    remotecall_eval(Main, ids, :(foreach(include, $files)))
    runner = Runner(Dict(id => ReentrantLock() for id in ids), nothing, 0)
    for id in ids
        # If this fails, the first run will too, and report it
        @async try
            on_worker(runner, id, 5, 0, UNLIMITED_STAFFING, MIN_UTILIZATION)
        catch
        end
    end
    runner
end

"Do a run on a worker, once it is free, and return its data."
on_worker(runner::Runner, id, arguments...) =
    lock(() -> remotecall_fetch(run_data, id, arguments...), runner.locks[id])

isrunning(runner::Runner) = !isnothing(runner.job)

"Return how many of the worker processes haven't ended."
workers_left(runner::Runner) = count(in(procs()), keys(runner.locks))

"""
    start!(runner, settings; on_run, on_done)

Start the runs of `settings`, and return their [`Results`](@ref) at once. The runs are added
to it as they finish, and `on_run(results)` is called after each one. `on_done(results, error)`
is called once, when all of them have finished, they are stopped, or there is an error;
otherwise `error` is `nothing`.
"""
function start!(runner::Runner, settings::Settings; on_run, on_done)
    isrunning(runner) && error("the runner is already running")
    filter!(((id, _),) -> id in procs(), runner.locks)
    isempty(runner.locks) && error("the worker processes have ended")
    runner.jobs += 1
    job = Job(runner.jobs, Results(settings), on_run, on_done, 1)
    runner.job = job
    for id in keys(runner.locks)
        @async try
            do_runs(runner, job, id)
        catch e
            finish!(runner, job, e)
        end
    end
    job.results
end

"Do runs of the job on a worker until none are left, or the job has ended."
function do_runs(runner::Runner, job::Job, id)
    (; projects, runs, first_run, min_utilization, staffing) = job.results.settings
    while true
        # The worker may still be ending a run of a job that was stopped
        data, run = lock(runner.locks[id]) do
            (runner.job === job && job.next <= runs) || return nothing, 0
            run = first_run + job.next - 1
            job.next += 1
            remotecall_fetch(do_run, id, job.number, projects, run, staffing,
                             min_utilization), run
        end
        # The job may have ended meanwhile
        (isnothing(data) || runner.job !== job) && return
        add_run!(job.results, run, data)
        job.on_run(job.results)
        isfull(job.results) && finish!(runner, job, nothing)
    end
end

"End the job, unless it has already ended."
function finish!(runner::Runner, job::Job, error)
    runner.job === job || return
    runner.job = nothing
    isfull(job.results) || for id in keys(runner.locks)
        # If the worker has ended, there is nothing to stop
        @async try
            remote_do(stop_runs!, id, job.number)
        catch
        end
    end
    job.on_done(job.results, error)
    nothing
end

"""
    stop!(runner)

End the runs now, keeping those that have finished. The workers are told to end those that
they are still doing. If nothing is running, do nothing.
"""
stop!(runner::Runner) = isrunning(runner) && finish!(runner, runner.job, nothing)

"Stop the runs and end the worker processes, even if they are busy."
function Base.close(runner::Runner)
    stop!(runner)
    ids = collect(keys(runner.locks))
    try
        rmprocs(ids; waitfor = 1)
    catch
        # A worker that is compiling or simulating doesn't answer until it has finished
        for id in ids
            try
                interrupt(id)
            catch e
                e isa KeyError || rethrow()        # it has ended already
            end
        end
    end
    empty!(runner.locks)
    nothing
end
