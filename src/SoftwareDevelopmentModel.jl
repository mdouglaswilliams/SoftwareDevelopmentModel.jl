"""
SoftwareDevelopmentModel is a knowledge-based simulation of a matrix software development
organization. It is a Julia port of a 2011 Racket model, using EventLoom for the simulation
and Retiform for the staffing rules.
"""
module SoftwareDevelopmentModel

using Distributions: Categorical, Exponential
using EventLoom: @process, hold
using Random: AbstractRNG, Xoshiro

include("project.jl")
include("development.jl")
include("generator.jl")

end # module SoftwareDevelopmentModel
