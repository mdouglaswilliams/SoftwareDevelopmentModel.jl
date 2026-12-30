# The model of the (personnel) management of a functional area in a matrix organization,
# ported from management-model.rkt.
#
# The rules work on three kinds of facts:
#
#   request_staffing(development, criticality, delta)    a request that hasn't been handled
#   development(development, criticality, desired, current)       a development's staffing
#   staffing(assigned, unassigned)                                      the area's staffing
#
# A development is the name of its project, and a criticality is a category's ordinal.

"""
    functional_area_ruleset(changes)

Return the staffing rules of a functional area. Each time a rule changes the staff of a
development, it adds `development => staff` to `changes`.

The Racket rules call the development's process instead. Here a rule can't, because that
would let other processes run in the middle of the inference, and Retiform has only one
current inference.
"""
function functional_area_ruleset(changes::Vector{Pair{Symbol, Int}})
    ruleset = Ruleset(:functional_area)

    # Create the development with the desired staffing, but none assigned.
    @rule (initial_request, ruleset) begin
        _request = request_staffing(_development, _criticality, _initial)
        no(development(_development, __))
      =>
        retract(_request)
        @posit development(_development, _criticality, _initial, 0)
    end

    # Update the desired staffing. The assigned staff is not changed.
    @rule (subsequent_request, ruleset) begin
        _request = request_staffing(_development, _, _delta)
        _fact = development(_development, _criticality, _desired, _current)
      =>
        retract(_request)
        @replace(_fact, development(_development, _criticality, $(_current + _delta), _current))
    end

    # Assign available staff to the largest, most critical development.
    @rule (assign_staff, ruleset) begin
        _staffing = staffing(_assigned, _unassigned > 0)
        _fact = development(_development, _criticality, _desired, _current < _desired)
        no(development(_, _criticality_2,
                       _desired_2:(_criticality_2 > _criticality ||
                                   (_criticality_2 == _criticality && _desired_2 > _desired)),
                       _current_2 < _desired_2))
      =>
        use = Int(min(_desired - _current, _unassigned))
        @replace(_fact, development(_development, _criticality, _desired, $(_current + use)))
        @replace(_staffing, staffing($(_assigned + use), $(_unassigned - use)))
        push!(changes, _development => _current + use)
    end

    # Reassign staff from the largest, least critical development.
    @rule (reassign_staff, ruleset) begin
        staffing(_, 0)
        _fact_1 = development(_development_1, _criticality_1, _desired_1,
                              _current_1 < _desired_1)
        _fact_2 = development(_development_2, _criticality_2 < _criticality_1, _desired_2,
                              _current_2 > 0)
        no(development(_, _criticality_3 < _criticality_1,
                       _desired_3:(_criticality_3 < _criticality_2 ||
                                   (_criticality_3 == _criticality_2 &&
                                    _desired_3 > _desired_2)),
                       _current_3 > 0))
      =>
        use = min(_desired_1 - _current_1, _current_2)
        @replace(_fact_1, development(_development_1, _criticality_1, _desired_1,
                                      $(_current_1 + use)))
        @replace(_fact_2, development(_development_2, _criticality_2, _desired_2,
                                      $(_current_2 - use)))
        push!(changes, _development_2 => _current_2 - use)
        push!(changes, _development_1 => _current_1 + use)
    end

    # Release excess staff from a development.
    @rule (release_staff, ruleset) begin
        _staffing = staffing(_assigned, _unassigned)
        _fact = development(_development, _criticality, _desired, _current > _desired)
      =>
        excess = _current - _desired
        @replace(_fact, development(_development, _criticality, _desired, _desired))
        @replace(_staffing, staffing($(_assigned - excess), $(_unassigned + excess)))
        push!(changes, _development => _desired)
    end

    # Remove a completed development: one with no desired staff and no current staff.
    @rule (remove_completed_development, ruleset) begin
        _fact = development(_, _, 0, 0)
      =>
        retract(_fact)
    end

    ruleset
end

"""
    StaffManager(staff)

The management of the staff of one functional area, which has `staff` people. Use `Inf` for
as many as are asked for. It keeps the area's staffing in an inference of its own.
"""
struct StaffManager
    inference::Inference
    changes::Vector{Pair{Symbol, Int}}
end

function StaffManager(staff::Real)
    manager = StaffManager(Inference(), Pair{Symbol, Int}[])
    @inference manager.inference begin
        activate(functional_area_ruleset(manager.changes))
        @posit staffing(0, $staff)
    end
    manager
end

"""
    request_staffing!(manager, development, criticality, delta)

Ask for `delta` more people for a development, or fewer if it is negative, and run the
staffing rules. `criticality` is the ordinal of the project's criticality category.

Return the changes of staff this leads to, as `development => staff` pairs, in the order the
rules made them. They can include other developments, and more than one change for the same
one.
"""
function request_staffing!(manager::StaffManager, development::Symbol, criticality::Int,
                           delta::Int)
    empty!(manager.changes)
    @inference manager.inference begin
        @posit request_staffing($development, $criticality, $delta)
        start_inference()
    end
    copy(manager.changes)
end

"Return the arguments of the manager's `staffing` fact: the assigned and unassigned staff."
staffing(manager::StaffManager) =
    only(a.fact.arguments for a in values(manager.inference.working_memory)
         if a.fact.predicate == :staffing)

"Return the number of the area's people who are assigned to a development."
assigned_staff(manager::StaffManager) = staffing(manager)[1]

"Return the number of the area's people who aren't assigned to a development."
unassigned_staff(manager::StaffManager) = staffing(manager)[2]

# The functional area process

"""
    FunctionalArea(name, staff)

A functional area with `staff` people, or `Inf` for as many as are asked for. Its variables
`assigned` and `utilization` record the staff assigned to developments, and the share of the
staff that is assigned. Create it in the simulation it belongs to, and set `process` to its
scheduled [`functional_area`](@ref) process.
"""
mutable struct FunctionalArea
    const name::Symbol
    const manager::StaffManager
    const assigned::Variable{Int}
    const utilization::Variable{Float64}
    process::Process
    FunctionalArea(name::Symbol, staff::Real) =
        new(name, StaffManager(staff), Variable{Int}(0; history = true),
            Variable{Float64}(0.0; history = true))
end

# EventLoom shows a process's arguments in errors. An area's rule network is far too big.
Base.show(io::IO, area::FunctionalArea) = print(io, "FunctionalArea(:", area.name, ")")

"""
    functional_area(area)

The process of a functional area. It accepts the message `request_staffing(project, delta)`
from a development, runs the staffing rules, and then sends `staffing_change(staff)` to each
development whose staff they change, in order.

It sends them after the rules have finished, as other processes run while it waits for each
one to be accepted.
"""
@process functional_area(area::FunctionalArea) begin
    developments = Dict{Symbol, Process}()
    while true
        local name::Symbol, criticality::Int, delta::Int
        @accept caller request_staffing(project, change) begin
            name = project.name
            developments[name] = caller
            criticality = project.category.ordinal
            delta = change
            nothing
        end
        changes = request_staffing!(area.manager, name, criticality, delta)
        assigned, unassigned = staffing(area.manager)
        area.assigned[] = assigned
        area.utilization[] = assigned / (assigned + unassigned)
        for (development, staff) in changes
            @send developments[development] staffing_change(staff)
        end
    end
end
