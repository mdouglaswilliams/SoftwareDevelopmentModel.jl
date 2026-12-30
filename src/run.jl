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
    simulate(start, staffing = UNLIMITED_STAFFING; min_utilization = $MIN_UTILIZATION,
             trace = false)

Run one simulation of the functional areas in `staffing`, a list of `name => staff` pairs.
`start(develop)` is called at time 0 to schedule the projects: `develop(project; at)` starts
the development of a project at time `at`, which is the current time by default.
`min_utilization`, from 0 to 1, is as for [`activity_staffing`](@ref).

Return the functional areas, the projects in the order `develop` was called for them, and
the time the simulation ended, as `(; areas, projects, end_time)`. Throw an error if some
developments never finish because they are stuck.
"""
function simulate(start, staffing = UNLIMITED_STAFFING;
                  min_utilization::Real = MIN_UTILIZATION, trace::Bool = false)
    0 <= min_utilization <= 1 ||
        throw(ArgumentError("min_utilization must be from 0 to 1, given $min_utilization"))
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
            @schedule at at project_development(project, by_name, min_utilization, trace)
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
    simulate_projects(n, run, staffing = UNLIMITED_STAFFING; options...)

Run one simulation of `n` random projects, with the options of [`simulate`](@ref), and return
what it does. The run number seeds the random numbers.
"""
simulate_projects(n::Int, run::Int, staffing = UNLIMITED_STAFFING; options...) =
    simulate(staffing; options...) do develop
        @schedule at 0.0 project_generator(n, run, develop)
    end

"""
    run_model(n; runs = 1, staffing = UNLIMITED_STAFFING,
              min_utilization = $MIN_UTILIZATION, trace = false)

Run the model with `n` random projects, `runs` times, and print the results. If there is one
run, they start with the statistics of each functional area and of the projects' delays. Then
come the statistics, over the runs, of each area's maximum assigned staff, and of the mean and
the longest project delay in a run. `trace = true` also prints what happens to each project,
which is a lot of output.

`min_utilization`, from 0 to 1, is how busy people must be for a project to ask for enough of
them to finish on time. If they would be less busy, it asks for fewer, and is late. With 0,
projects always ask for enough people.

A project's delay is the time its activities took beyond their estimated development times.

Return the results as `(; maximums, delays, mean_delays, longest_delays)`. All of them are
variables that keep their history, so EventLoom's `plot_history` can plot them:

- `maximums`: the maximum assigned staff in each run, as a list of `name => variable` pairs
- `delays`: the delay of every project in every run
- `mean_delays` and `longest_delays`: the mean and the longest project delay in each run
"""
function run_model(n::Int; runs::Int = 1, staffing = UNLIMITED_STAFFING,
                   min_utilization::Real = MIN_UTILIZATION, trace::Bool = false)
    maximums = [name => Variable{Int}(; data = :tally, history = true)
                for (name, _) in staffing]
    delays, mean_delays, longest_delays =
        (Variable{Float64}(; data = :tally, history = true) for _ in 1:3)
    for run in 0:(runs - 1)
        (; areas, projects) = simulate_projects(n, run, staffing;
                                               min_utilization, trace)
        for ((_, most_staff), area) in zip(maximums, areas)
            most_staff[] = area.assigned.stats.max
        end
        for project in projects
            delays[] = project.cum_delay
        end
        mean_delays[] = sum(p.cum_delay for p in projects) / length(projects)
        longest_delays[] = maximum(p.cum_delay for p in projects)
        if runs == 1
            print_area_stats(areas)
            print_stats(delays; title = "Project delay, in days")
        else
            print_progress(run)
        end
    end
    println("\nModel results after $runs run", runs == 1 ? "" : "s")
    for (name, most_staff) in maximums
        print_stats(most_staff; title = "Functional area: $name")
    end
    print_stats(mean_delays; title = "Mean project delay, in days")
    print_stats(longest_delays; title = "Longest project delay, in days")
    (; maximums, delays, mean_delays, longest_delays)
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
