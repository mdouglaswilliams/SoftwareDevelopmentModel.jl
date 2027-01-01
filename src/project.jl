# The analytical project model, ported from project.rkt. A project has a type, a size, a
# number of lines of code and a criticality. Its effort and development time are estimated
# with the formulas from Boehm's COCOMO model, taken from Richard E. Fairley's "Software
# Engineering Concepts" (McGraw-Hill, 1985).

# Project types

"""
    ProjectType

A general classification of a project, with its COCOMO coefficients: the effort is
`effort_coefficient * KDSI^effort_exponent` programmer months, and the development time is
`2.5 * effort^time_exponent` months.
"""
struct ProjectType
    name::Symbol
    effort_coefficient::Float64
    effort_exponent::Float64
    time_exponent::Float64
end

"The project types, in the order the project generator draws them."
const PROJECT_TYPES = (
    ProjectType(:applications, 2.4, 1.05, 0.38),
    ProjectType(:utility, 3.0, 1.12, 0.35),
    ProjectType(:systems, 3.6, 1.20, 0.32),
)

# Project sizes

"""
    ProjectSize

A classification of a project by its lines of code, from `minimum` to `maximum`.
"""
struct ProjectSize
    name::Symbol
    minimum::Int
    maximum::Int
end

"The project sizes, smallest first."
const PROJECT_SIZES = (
    ProjectSize(:trivial, 1, 1000),
    ProjectSize(:small, 1001, 5000),
    ProjectSize(:medium, 5001, 50_000),
    ProjectSize(:large, 50_001, 100_000),
    ProjectSize(:very_large, 100_001, 1_000_000),
    ProjectSize(:extremely_large, 1_000_001, 10_000_000),
)

# Project criticality

"""
    CriticalityCategory

A qualitative name for a range of criticalities. Criticality itself is a number from 0.0
(least critical) to 10.0 (most critical). The `ordinal` orders the categories, so that the
staffing rules can compare them as numbers.
"""
struct CriticalityCategory
    name::Symbol
    minimum::Float64
    maximum::Float64
    ordinal::Int
end

"The criticality categories, least critical first."
const CRITICALITY_CATEGORIES = (
    CriticalityCategory(:routine, 0.0, 5.0, 0),
    CriticalityCategory(:important, 5.0, 8.0, 1),
    CriticalityCategory(:critical, 8.0, 10.0, 2),
)

"""
    find_criticality_category(criticality)

Return the category of a criticality from 0.0 to 10.0. A criticality on the boundary of two
categories belongs to the lower one.
"""
function find_criticality_category(criticality::Real)
    for category in CRITICALITY_CATEGORIES
        category.minimum <= criticality <= category.maximum && return category
    end
    throw(ArgumentError("there is no category with a criticality of $criticality"))
end

# Projects

"""
    Project(name, type, size, lines_of_code, criticality)

A software project. Its `category` comes from its criticality, and `cum_delay` accumulates
its delay as it is developed.
"""
mutable struct Project
    const name::Symbol
    const type::ProjectType
    const size::ProjectSize
    const lines_of_code::Int
    const criticality::Float64
    const category::CriticalityCategory
    cum_delay::Float64
end

Project(name, type, size, lines_of_code, criticality) =
    Project(name, type, size, lines_of_code, criticality,
            find_criticality_category(criticality), 0.0)

"""
    description(project)

Return a string that describes the project.
"""
description(project::Project) =
    "$(project.name) is a $(project.category.name), $(project.size.name) " *
    "($(project.lines_of_code) lines of code) $(project.type.name) program"

"""
    programmer_months(project)

Return the estimated effort of the project, in programmer months.
"""
function programmer_months(project::Project)
    kdsi = project.lines_of_code / 1000
    project.type.effort_coefficient * kdsi^project.type.effort_exponent
end

"""
    development_time(project)

Return the estimated development time of the project, in months.
"""
development_time(project::Project) =
    2.5 * programmer_months(project)^project.type.time_exponent
