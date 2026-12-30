# The window's settings: what is typed in its boxes, checked.

using SoftwareDevelopmentModel: UNLIMITED_STAFFING

"""
The functional areas the window shows, in the order of `UNLIMITED_STAFFING`. Maintenance is
left out, as no activity uses it.
"""
const GUI_AREAS = (:project_management, :development, :testing)

"The names of the functional areas, as the window shows them."
const AREA_TITLES = (project_management = "Project management", development = "Development",
                     testing = "Testing")

# Larger models can take many seconds for one run when staff are very short
const MAX_PROJECTS = 200
const MAX_RUNS = 2000

"""
    Settings

What the window runs: `runs` runs of the model, numbered from `first_run`, each with
`projects` projects. `staffing` and `min_utilization` are as for `run_model`.
"""
struct Settings
    projects::Int
    runs::Int
    first_run::Int
    min_utilization::Float64
    staffing::Vector{Pair{Symbol, Float64}}
end

"""
    parse_settings(; projects, runs, first_run, min_utilization, project_management,
                   development, testing)

Return the `Settings` for what is typed in the window's boxes. All of the arguments are
strings, except for the number `min_utilization`. Throw an `ArgumentError` that says what is
wrong if one of them isn't valid.
"""
function parse_settings(; projects, runs, first_run, min_utilization, staff...)
    0 <= min_utilization <= 1 ||
        throw(ArgumentError("Min. utilization must be from 0 to 1"))
    Settings(parse_whole("Projects", projects, 1, MAX_PROJECTS),
             parse_whole("Runs", runs, 1, MAX_RUNS),
             parse_whole("First run", first_run, 0, typemax(Int32)),
             min_utilization,
             [area => area in GUI_AREAS ? parse_staff(AREA_TITLES[area], staff[area]) : Inf
              for (area, _) in UNLIMITED_STAFFING])
end

"Return the whole number typed in the box `name`, which must be from `low` to `high`."
function parse_whole(name, text, low, high)
    number = tryparse(Int, strip(text); base = 10)
    !isnothing(number) && low <= number <= high ||
        throw(ArgumentError("$name must be a whole number from $low to $high"))
    number
end

"Return the staff typed in the box of the area `name`: a number, or `Inf` for unlimited."
function parse_staff(name, text)
    lowercase(strip(text)) in ("", "unlimited") && return Inf
    number = tryparse(Int, strip(text); base = 10)
    !isnothing(number) && number >= 1 ||
        throw(ArgumentError("$name staff must be blank, unlimited, or a whole number of 1 " *
                            "or more"))
    Float64(number)
end
