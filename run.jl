# Runs the software development model, as main.rkt did: once, printing the statistics of each
# functional area, and then many times, printing those of the most staff each area needed.
#
#     julia --project run.jl [projects] [runs]
#
# projects is the number of projects in each run (100), and runs the number of runs (500).

using SoftwareDevelopmentModel

projects = parse(Int, get(ARGS, 1, "100"))
runs = parse(Int, get(ARGS, 2, "500"))

@time run_model(projects)
@time run_model(projects; runs)
