"""
SoftwareDevelopmentModel is a knowledge-based simulation of a matrix software development
organization. It is a Julia port of a 2011 Racket model, using EventLoom for the simulation
and Retiform for the staffing rules.
"""
module SoftwareDevelopmentModel

export run_model

using Distributions: Categorical, Exponential
using EventLoom: Process, Variable, @accept, @process, @schedule, @select, @send,
    @simulation, current_time, hold, print_stats, start_simulation, waiting_processes
using Random: AbstractRNG, Xoshiro
using Retiform: Inference, Ruleset, @inference, @posit, @replace, @rule, activate, retract,
    start_inference

include("project.jl")
include("development.jl")
include("management.jl")
include("generator.jl")
include("run.jl")

end # module SoftwareDevelopmentModel
