# The project generator, ported from project-generator.rkt: a stochastic process that
# generates random software projects.

"The time between project arrivals, in days."
const INTERARRIVAL_TIME = Exponential(10.0)

"The distribution of project types, in the order of `PROJECT_TYPES`."
const PROJECT_TYPE_DISTRIBUTION = Categorical([0.50, 0.35, 0.15])

"The distribution of project sizes for each project type, in the order of `PROJECT_SIZES`."
const PROJECT_SIZE_DISTRIBUTIONS = (
    applications = Categorical([0.00, 0.60, 0.35, 0.05, 0.00, 0.00]),
    utility = Categorical([0.00, 0.05, 0.75, 0.20, 0.00, 0.00]),
    systems = Categorical([0.00, 0.00, 0.35, 0.55, 0.05, 0.05]),
)

"Return a random project type."
random_project_type(rng::AbstractRNG) = PROJECT_TYPES[rand(rng, PROJECT_TYPE_DISTRIBUTION)]

"Return a random project size for a project of the given type."
random_project_size(rng::AbstractRNG, type::ProjectType) =
    PROJECT_SIZES[rand(rng, PROJECT_SIZE_DISTRIBUTIONS[type.name])]

"""
Return a random number of lines of code for a project of the given size. As in the Racket
model, the size's maximum itself is never drawn.
"""
random_lines_of_code(rng::AbstractRNG, size::ProjectSize) =
    rand(rng, size.minimum:(size.maximum - 1))

"Return a random criticality, uniform from 0.0 to 10.0."
random_criticality(rng::AbstractRNG) = 10.0 * rand(rng)

"Return a random project with the given name."
function random_project(rng::AbstractRNG, name::Symbol)
    type = random_project_type(rng)
    size = random_project_size(rng, type)
    lines_of_code = random_lines_of_code(rng, size)
    criticality = random_criticality(rng)
    Project(name, type, size, lines_of_code, criticality)
end

"""
    project_generator(n, run, start)

A process that generates `n` random projects, `PROJECT_0` onwards, with exponential times
between their arrivals. It calls `start(project)` as each one arrives. The run number seeds
the random numbers, so a run always has the same projects and arrival times.
"""
@process project_generator(n::Int, run::Int, start) begin
    rng = Xoshiro(run)
    for i in 0:(n - 1)
        start(random_project(rng, Symbol("PROJECT_", i)))
        hold(rand(rng, INTERARRIVAL_TIME))
    end
end
