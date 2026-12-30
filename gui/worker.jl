# What a worker process does for the window.

"The number of the last job whose runs were stopped. Those before it have ended too."
const STOPPED_JOB = Ref(0)

"Stop the runs of a job, given by its number, including the one that this worker is doing."
stop_runs!(job) = (STOPPED_JOB[] = max(STOPPED_JOB[], job); nothing)

"Do a run of a job, as [`run_data`](@ref) does. Return `nothing` if the job is stopped."
do_run(job, arguments...) = run_data(arguments...; stopped = () -> STOPPED_JOB[] >= job)
