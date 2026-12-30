# Running the model, ported from main.rkt.

"""
The staff of each functional area for an open-loop run, in which every request for staff is
met. The maximum staff assigned then shows how many people the area needs.
"""
const UNLIMITED_STAFFING = [
    :project_management => Inf,
    :development => Inf,
    :testing => Inf,
    :maintenance => Inf,
]

"""
    simulate(start, staffing = UNLIMITED_STAFFING; trace = false)

Run one simulation of the functional areas in `staffing`, a list of `name => staff` pairs.
`start(develop)` is called at time 0 to schedule the projects: `develop(project; at)` starts
the development of a project at time `at`, which is the current time by default.

Return the functional areas, the projects in the order `develop` was called for them, and
the time the simulation ended, as `(; areas, projects, end_time)`. Throw an error if some
developments never finish because they are stuck.
"""
function simulate(start, staffing = UNLIMITED_STAFFING; trace::Bool = false)
    projects = Project[]
    areas, end_time, stuck = @simulation begin
        areas = [FunctionalArea(name, staff) for (name, staff) in staffing]
        for area in areas
            area.process = @schedule now functional_area(area)
        end
        by_name = Dict(area.name => area for area in areas)
        function develop(project; at = current_time())
            push!(projects, project)
            project_trace(trace, description(project))
            @schedule at at project_development(project, by_name, trace)
        end
        start(develop)
        start_simulation()
        processes = [area.process for area in areas]
        areas, current_time(), filter(p -> !(p in processes), waiting_processes())
    end
    isempty(stuck) ||
        error("$(length(stuck)) of $(length(projects)) developments are stuck, waiting for " *
              "staff or for their functional area")
    (; areas, projects, end_time)
end

"""
    simulate_projects(n, run, staffing = UNLIMITED_STAFFING; trace = false)

Run one simulation of `n` random projects, and return what [`simulate`](@ref) does. The run
number seeds the random numbers.
"""
simulate_projects(n::Int, run::Int, staffing = UNLIMITED_STAFFING; trace::Bool = false) =
    simulate(staffing; trace) do develop
        @schedule at 0.0 project_generator(n, run, develop)
    end

"""
    run_model(n; runs = 1, staffing = UNLIMITED_STAFFING, trace = false)

Run the model with `n` random projects, `runs` times, and print the results. If there is one
run, they start with the statistics of each functional area and of the projects' delays. Then
come the statistics, over the runs, of each area's maximum assigned staff, and of the mean and
the longest project delay in a run. `trace = true` also prints what happens to each project,
which is a lot of output.

A project's delay is the time its activities took beyond their estimated development times.

Return the maximum assigned staff, as a list of `name => variable` pairs with one observation
for each run.
"""
function run_model(n::Int; runs::Int = 1, staffing = UNLIMITED_STAFFING, trace::Bool = false)
    maximums = [name => Variable{Int}(; data = :tally, history = true)
                for (name, _) in staffing]
    mean_delay = Variable{Float64}(; data = :tally)
    longest_delay = Variable{Float64}(; data = :tally)
    for run in 0:(runs - 1)
        (; areas, projects) = simulate_projects(n, run, staffing; trace)
        for ((_, maximum), area) in zip(maximums, areas)
            maximum[] = area.assigned.stats.max
        end
        delays = delay_variable(projects)
        mean_delay[] = delays.stats.mean
        longest_delay[] = delays.stats.max
        if runs == 1
            print_area_stats(areas)
            print_stats(delays; title = "Project delay, in days")
        else
            print_progress(run)
        end
    end
    println("\nModel results after $runs run", runs == 1 ? "" : "s")
    for (name, maximum) in maximums
        print_stats(maximum; title = "Functional area: $name")
    end
    print_stats(mean_delay; title = "Mean project delay, in days")
    print_stats(longest_delay; title = "Longest project delay, in days")
    maximums
end

"Return a variable with the delay of each project as an observation."
function delay_variable(projects)
    delays = Variable{Float64}(; data = :tally)
    for project in projects
        delays[] = project.cum_delay
    end
    delays
end

"Print the statistics of each functional area."
function print_area_stats(areas)
    for area in areas
        print_stats(area.assigned; title = "Functional area: $(area.name), assigned staff")
        print_stats(area.utilization;
                    title = "Functional area: $(area.name), staff utilization")
    end
end

"Print a dot for a run, or a bar for every tenth one, with fifty runs on a line."
function print_progress(run)
    run % 50 == 0 && println()
    print(run % 10 == 9 ? '|' : '.')
end
