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

"The default of `min_utilization`, which is the Racket model's value."
const MIN_UTILIZATION = 0.95

"""
    activity_staffing(activity, project; min_utilization = $MIN_UTILIZATION)

Return the desired staffing of an activity of the project, and the utilization of that
staff, from 0.0 to 1.0.

The staffing is the most people, up to the number needed to finish on time, whose
utilization is at least `min_utilization`, and at least one. When rounding up would leave
people less used than that, it is rounded down instead. The activity then takes longer than
its estimated development time, even if it gets all the staff it asks for. A
`min_utilization` of 0 always rounds up, and 1 rounds down unless the staffing is exact.
"""
function activity_staffing(activity::Activity, project::Project;
                           min_utilization::Real = MIN_UTILIZATION)
    effort = programmer_months(activity, project)
    time = development_time(activity, project)
    staffing = ceil(Int, effort / time)
    while staffing > 1 && effort / (staffing * time) < min_utilization
        staffing -= 1
    end
    staffing, min(1.0, effort / (staffing * time))
end

# The project development process

"The number of working days in a month."
const DAYS_PER_MONTH = 20.0

"Print a line of the detailed trace, with the current time, if `trace` is true."
project_trace(trace::Bool, line) = trace && println("$(current_time()): $line")

"""
    project_development(project, areas, min_utilization, trace)

The process that develops a project, going through its activities in order. `areas` maps the
name of each functional area to its [`FunctionalArea`](@ref), and `min_utilization` is as for
[`activity_staffing`](@ref). If `trace` is true, it prints
what happens to the project.

For each activity, it asks the activity's area for the desired staff and works until the
activity is complete, however often its staff changes meanwhile. It keeps its staff for the
next activity if that is in the same area, and releases them if not. The project's
`cum_delay` accumulates the time its activities take beyond their estimates.
"""
@process project_development(project::Project, areas, min_utilization::Real,
                             trace::Bool) begin
    project_trace(trace, "$(project.name) development started")
    staff = Variable(0)
    for activity in ACTIVITIES
        area = areas[activity.area]
        label = "$(project.name) $(activity.name)"
        effort = programmer_months(activity, project)
        ideal_end = current_time() + DAYS_PER_MONTH * development_time(activity, project)
        desired, utilization = activity_staffing(activity, project; min_utilization)
        project_trace(trace, "$label desired staffing is $desired with $utilization utilization")
        @send area.process request_staffing(project, desired - staff[])
        # Work with the staff the area assigns, which it can change at any time
        completion = 0.0
        last_change = current_time()
        while completion < 1.0
            # Without staff, the activity would take for ever
            months_left = staff[] == 0 ? Inf :
                          (1.0 - completion) * effort / (staff[] * utilization)
            @select begin
                @accept caller staffing_change(new_staff) begin
                    project_trace(trace, "$label assigned $new_staff people")
                    months = (current_time() - last_change) / DAYS_PER_MONTH
                    completion += staff[] * utilization * months / effort
                    last_change = current_time()
                    staff[] = new_staff
                    nothing
                end
                @else in DAYS_PER_MONTH * months_left begin
                    completion = 1.0
                end
            end
        end
        # Rounding errors can't make the total delay negative
        delay = current_time() - ideal_end
        project.cum_delay = max(0.0, project.cum_delay + delay)
        project_trace(trace, "$label completed with $delay delay")
        following = next_activity(activity)
        if isnothing(following) || following.area != activity.area
            @send area.process request_staffing(project, -staff[])
            @accept caller staffing_change(new_staff) begin
                new_staff == 0 || error("$label expected zero staffing, got $new_staff")
                staff[] = 0
                nothing
            end
        end
    end
    project_trace(trace, "$(project.name) development completed with " *
                         "$(project.cum_delay) total delay")
    trace && print_stats(staff; title = description(project))
end
