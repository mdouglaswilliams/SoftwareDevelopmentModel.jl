"""
SoftwareDevelopmentModel is a knowledge-based simulation of a matrix software development
organization. It is a Julia port of a 2011 Racket model, using EventLoom for the simulation
and Retiform for the staffing rules.
"""
module SoftwareDevelopmentModel

using Distributions: Categorical, Exponential
using EventLoom: @process, hold
using Random: AbstractRNG, Xoshiro
using Retiform: Inference, Ruleset, @inference, @posit, @replace, @rule, activate, retract,
    start_inference

include("project.jl")
include("development.jl")
include("management.jl")
include("generator.jl")

end # module SoftwareDevelopmentModel
