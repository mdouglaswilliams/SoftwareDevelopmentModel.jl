"""
The numbers behind the lessons of the teaching notebook, `teaching.jl`. This part needs none of
the notebook's packages for controls and charts.
"""
module Lessons

using SoftwareDevelopmentModel: ACTIVITIES, DAYS_PER_MONTH, PROJECT_SIZES, PROJECT_TYPES,
    Project, activity_staffing, development_time, next_activity, programmer_months, simulate

# How the window gathers the results of a run: run_data, GUI_AREAS and AREA_TITLES
include("../gui/settings.jl")
include("../gui/results.jl")

"""
    make_project(name, type, lines_of_code, criticality)

Return a project of the type named `type`, with the size that its lines of code give it.
"""
make_project(name::Symbol, type::Symbol, lines_of_code::Int, criticality::Real) =
    Project(name, only(filter(t -> t.name == type, PROJECT_TYPES)),
            only(filter(s -> s.minimum <= lines_of_code <= s.maximum, PROJECT_SIZES)),
            lines_of_code, criticality)

"Return the staff of each functional area, as `simulate` takes it. `Inf` is unlimited."
make_staffing(; project_management = Inf, development = Inf, testing = Inf) =
    [:project_management => project_management, :development => development,
     :testing => testing, :maintenance => Inf]

"""
    activity_plan(project; min_utilization)

Return what the project asks for in each of its activities, and how long they take if it gets
it, as a list of `(; activity, area, needed, staff, ideal_days, actual_days)`. `needed` is the
number of people that would finish exactly on time, such as 2.6, and `staff` is the whole
number that the project asks for.
"""
function activity_plan(project::Project; min_utilization::Real)
    map(collect(ACTIVITIES)) do activity
        effort = programmer_months(activity, project)
        time = development_time(activity, project)
        staff, utilization = activity_staffing(activity, project; min_utilization)
        (; activity = activity.name, activity.area, needed = effort / time, staff,
           ideal_days = DAYS_PER_MONTH * time,
           actual_days = DAYS_PER_MONTH * effort / (staff * utilization))
    end
end

"""
    staff_timeline(start, staffing; min_utilization)

Simulate the projects that `start(develop)` starts, as [`simulate`](@ref) does. Return what it
returns as `result`, and the staff of each project over time as `segments`, a list of
`(; project, activity, from, to, staff)`, in the order they end.
"""
function staff_timeline(start, staffing; min_utilization::Real)
    # The model says who has which staff only in its trace
    mktemp() do path, io
        result = redirect_stdout(io) do
            simulate(start, staffing; min_utilization, trace = true)
        end
        close(io)
        (; segments = read_trace(eachline(path)), result)
    end
end

"Return the segments of [`staff_timeline`](@ref) from the lines of a trace."
function read_trace(lines)
    segments = @NamedTuple{project::Symbol, activity::Symbol, from::Float64, to::Float64,
                           staff::Int}[]
    # What each project has been doing since its last line
    now = Dict{Symbol, @NamedTuple{activity::Symbol, from::Float64, staff::Int}}()
    for line in lines
        parts = match(r"^(\S+): (\S+) (\S+) (started|assigned|completed)(?: (\d+) people)?", line)
        isnothing(parts) && continue
        time, project, name = parse(Float64, parts[1]), Symbol(parts[2]), Symbol(parts[3])
        if parts[4] == "started"
            now[project] = (; activity = first(ACTIVITIES).name, from = time, staff = 0)
            continue
        end
        i = findfirst(a -> a.name == name, ACTIVITIES)
        isnothing(i) && continue                 # the whole development has been completed
        (; from, staff) = now[project]
        time > from && push!(segments, (; project, activity = name, from, to = time, staff))
        if parts[4] == "assigned"
            now[project] = (; activity = name, from = time, staff = parse(Int, parts[5]))
        else
            following = next_activity(ACTIVITIES[i])
            isnothing(following) && continue
            # Staff stay for the next activity if it is in the same area
            stays = following.area == ACTIVITIES[i].area
            now[project] = (; activity = following.name, from = time, staff = stays ? staff : 0)
        end
    end
    segments
end

"""
    many_runs(projects, runs, staffing; min_utilization = 0.95)

Run the model `runs` times, each with `projects` random projects. Return
`(; mean_delays, most_staff)`: the mean project delay in each run, and, for each area by name,
the most staff assigned in each run.
"""
function many_runs(projects::Int, runs::Int, staffing; min_utilization::Real = MIN_UTILIZATION)
    data = [run_data(projects, run, staffing, min_utilization) for run in 0:(runs - 1)]
    (; mean_delays = [sum(d.delays) / length(d.delays) for d in data],
       most_staff = NamedTuple(area => [d.most_staff[i] for d in data]
                               for (i, area) in enumerate(GUI_AREAS)))
end

"""
    share_full(history, limit)

Return the share of the time, from 0 to 1, that all of an area's `limit` people are assigned.
`history` is the staff assigned over time, from [`run_data`](@ref).
"""
function share_full((; times, values), limit)
    days = diff(times)
    full = sum((days[i] for i in eachindex(days) if values[i] >= limit); init = 0.0)
    full == 0 ? 0.0 : full / sum(days)
end

"Return the number of people in the areas whose staff is limited."
total_staff(staffing) = Int(sum(staff for (_, staff) in staffing if isfinite(staff); init = 0))

end # module Lessons
