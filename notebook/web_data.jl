# What the web page of the notebook needs besides its JavaScript, in notebook/web: the random
# projects of Julia's runs, so that a run on the page is the same run as in the notebook.

using SoftwareDevelopmentModel: PROJECT_TYPES, current_time, project_generator, simulate
using EventLoom: @schedule

"""
    random_projects(n, run)

Return the `n` random projects of a run, in the order they start, as a list of
`(type, lines_of_code, category, start)`: the number of the type in `PROJECT_TYPES`, from 0, the
ordinal of the criticality category, and the time in days.
"""
function random_projects(n::Int, run::Int)
    projects = Tuple{Int, Int, Int, Float64}[]
    simulate() do _
        # The projects are only listed, not developed
        @schedule at 0.0 project_generator(n, run, p ->
            push!(projects, (findfirst(==(p.type), PROJECT_TYPES) - 1, p.lines_of_code,
                             p.category.ordinal, current_time())))
    end
    projects
end

"""
    web_projects(; most_projects, last_run, most_runs)

Return the random projects of the lessons by the number of the run: `organization` has the
`most_projects` projects of runs 0 to `last_run`, for lesson 4, and `chance` the 20 projects of
each of the first `most_runs` runs, for lessons 5 and 6. A run with fewer projects has the first
ones of these.
"""
web_projects(; most_projects, last_run, most_runs) =
    (organization = [random_projects(most_projects, run) for run in 0:last_run],
     chance = [random_projects(20, run) for run in 0:(most_runs - 1)])
