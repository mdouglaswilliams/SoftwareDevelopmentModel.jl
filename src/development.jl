# The analytical model of the development of a project, ported from development-model.rkt.

# Development activities

"""
    Activity

An activity in the development of a project, done by the functional area `area`. It takes
the fraction `effort` of the project's estimated effort, and the fraction `schedule` of its
estimated development time.
"""
struct Activity
    name::Symbol
    area::Symbol
    effort::Float64
    schedule::Float64
end

"""
The development activities, in order. Planning and requirements is on top of the project's
estimates, so the efforts sum to 1.06 and the schedules to 1.13.
"""
const ACTIVITIES = (
    Activity(:planning_and_requirements, :project_management, 0.06, 0.13),
    Activity(:architectural_design, :development, 0.16, 0.19),
    Activity(:detailed_design, :development, 0.23, 0.20),
    Activity(:coding_and_unit_test, :development, 0.36, 0.31),
    Activity(:system_test, :testing, 0.25, 0.30),
)

"""
    next_activity(activity)

Return the activity after the given one, or `nothing` if it is the last.
"""
function next_activity(activity::Activity)
    i = findfirst(==(activity), ACTIVITIES)
    isnothing(i) && throw(ArgumentError("activity $(activity.name) not found"))
    i == length(ACTIVITIES) ? nothing : ACTIVITIES[i + 1]
end

"""
    programmer_months(activity, project)

Return the estimated effort of an activity of the project, in programmer months.
"""
programmer_months(activity::Activity, project::Project) =
    activity.effort * programmer_months(project)

"""
    development_time(activity, project)

Return the estimated development time of an activity of the project, in months.
"""
development_time(activity::Activity, project::Project) =
    activity.schedule * development_time(project)

"""
    activity_staffing(activity, project)

Return the desired staffing of an activity of the project, and the utilization of that
staff, from 0.0 to 1.0.

The staffing is the most people, up to the number needed to finish on time, that are at
least 95% used, and at least one. When rounding up would leave people less used than that,
it is rounded down instead. The activity then takes longer than its estimated development
time, even if it gets all the staff it asks for.
"""
function activity_staffing(activity::Activity, project::Project)
    effort = programmer_months(activity, project)
    time = development_time(activity, project)
    staffing = ceil(Int, effort / time)
    while staffing > 1 && effort / (staffing * time) < 0.95
        staffing -= 1
    end
    staffing, min(1.0, effort / (staffing * time))
end
