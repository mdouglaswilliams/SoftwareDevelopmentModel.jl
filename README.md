# Software Development Model

[![CI](https://github.com/mdouglaswilliams/SoftwareDevelopmentModel.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/mdouglaswilliams/SoftwareDevelopmentModel.jl/actions/workflows/CI.yml)
[![Coverage](https://codecov.io/gh/mdouglaswilliams/SoftwareDevelopmentModel.jl/branch/main/graph/badge.svg)](https://codecov.io/gh/mdouglaswilliams/SoftwareDevelopmentModel.jl)

A simulation of a software development organization, in Julia. Projects of random type,
size and criticality arrive, and each one goes through planning, design, coding and testing.
The organization is a matrix: each activity is staffed by a functional area, such as
development or testing, and each area decides with a set of rules which projects get its
people.

With unlimited staff, the model answers the question: how many people would each area need
for no project ever to wait for staff? With limited staff, it shows how projects compete for
them.

The primary source of the model is M. Douglas Williams's 1990 dissertation on knowledge-based
simulation: see [Origins](#origins). This version is a port of one written in Racket in 2011. It uses
[EventLoom.jl](https://github.com/mdouglaswilliams/EventLoom.jl) for the simulation and
[Retiform.jl](https://github.com/mdouglaswilliams/Retiform.jl) for the staffing rules.

## Running it

It needs Julia 1.10 or later, and is tested on 1.10 and the latest release. `Manifest.toml`
pins the package versions for Julia 1.13: with an earlier version, delete it first.

From this folder, install the packages it uses, and then run
the model:

```
julia --project -e 'using Pkg; Pkg.instantiate()'
julia --project run.jl
```

This runs the model once with 100 projects, and prints the statistics of each functional
area and of the projects' delays. It then runs it 500 times, and prints the statistics of the
most staff each area needed in a run, and of the mean and the longest project delay. To choose the numbers of projects and runs, add them:
`julia --project run.jl 50 200`.

Or use it from the Julia prompt, started with `julia --project`:

```julia
using SoftwareDevelopmentModel

run_model(100)               # one run of 100 projects
run_model(100; runs = 500)   # many runs
run_model(10; trace = true)  # print what happens to each project

# Limited staff. Give every functional area.
run_model(100; staffing = [:project_management => 50, :development => 200,
                           :testing => 100, :maintenance => 10])

# Always ask for enough people to finish on time, however busy they would be.
run_model(100; min_utilization = 0)
```

The run number seeds the random numbers, so the results are the same every time with the
same versions of Julia and the packages.

`run_model` returns its results: the most staff each area needed in each run, the delay of
every project, and the mean and the longest delay in each run. If
[Plots.jl](https://github.com/JuliaPlots/Plots.jl) is installed in your main Julia
environment, you can plot histograms of them:

```julia
using EventLoom, Plots

results = run_model(100; runs = 500)

area, staff = results.maximums[2]
plot_history(staff; title = "Most $area staff needed")

plot_history(results.delays; title = "Project delays, in days")
plot_history(results.mean_delays; title = "Mean project delay in a run, in days")
plot_history(results.longest_delays; title = "Longest project delay in a run, in days")
```

## The window

A window sets the options, runs the model, and draws the results:

- **One run** draws the staff assigned in each area over time, with a line at the staff limit,
  and a histogram of the projects' delays.
- **Many runs** draw histograms of the most staff each area needed in a run and of the mean
  delay in a run, which fill in as the runs finish.
- The result before is behind the new one in grey, if both are of one run or both of many, and
  their numbers are side by side.

Click Run or press Enter to start. If you zoom a chart while the runs finish, it stays that
way until the next time you start.

It needs a display, and Julia 1.11 or later. It has its own packages, so install them first:

```
julia --project=gui -e 'using Pkg; Pkg.instantiate()'
julia --project=gui gui/gui.jl
```

Installing takes some minutes, as GLMakie is large. The window does its runs in up to four
worker processes, which start with it, so the first run takes longer. It allows up to 200
projects and 2,000 runs. A blank staff box means unlimited staff.

## The teaching notebook

A [Pluto](https://plutojl.org) notebook teaches the ideas in the model with six short lessons:
one project, late with unlimited staff, competing for staff, a whole organization, chance, and
an exercise. Each one has sliders, a chart that follows them, and a question with its answer.
It needs no knowledge of the model or of Julia.

It needs Julia 1.11 or later. Download this repository, and in its folder install the
notebook's packages, once, which takes some minutes. Then start it:

```
julia --project=notebook -e 'using Pkg; Pkg.instantiate()'
julia --project=notebook notebook/start.jl
```

It opens in the browser. The charts take a minute or two to appear the first time. Moving a
slider changes nothing in the notebook's file, but Pluto saves any change to its text or code.

People without Julia can
[use it as a web page](https://mdouglaswilliams.github.io/SoftwareDevelopmentModel.jl/). GitHub
publishes it again after each change to `main` that passes the tests. This writes the page to
`notebook/teaching.html`:

```
julia --project=notebook notebook/export.jl
```

The sliders on the page work with a copy of the model in JavaScript, in
[notebook/web](notebook/web), and with the random projects of Julia's runs, so a run is the same
on the page as in the notebook. A change to the model in `src` needs the same change in
[notebook/web/model.js](notebook/web/model.js), and a change to a chart in the notebook needs one
in [notebook/web/charts.js](notebook/web/charts.js). The tests compare them.

## The model

### Projects

| | |
|---|---|
| Arrivals | Exponential times between projects, with a mean of 10 days |
| Type | Applications 50%, utility 35%, systems 15% |
| Size | From 1,001 to 10,000,000 lines of code, with a mix that depends on the type |
| Criticality | Uniform from 0 to 10: routine up to 5, important up to 8, and critical above that |

The effort and development time of a project come from its lines of code, with the formulas
of Boehm's COCOMO model for each type, as given by Fairley: see [Origins](#origins).

### Activities

Each activity takes a share of the project's effort and development time:

| Activity | Functional area | Effort | Time |
|---|---|---|---|
| Planning and requirements | Project management | 6% | 13% |
| Architectural design | Development | 16% | 19% |
| Detailed design | Development | 23% | 20% |
| Coding and unit test | Development | 36% | 31% |
| System test | Testing | 25% | 30% |

Planning and requirements is on top of the COCOMO estimates, so the shares add up to more
than 100%. No activity uses the fourth area, maintenance.

An activity asks for the people it needs to finish on time, as long as they would be at
least 95% busy, which the `min_utilization` setting changes. If not, it asks for fewer, and takes longer. So **projects can be late even
with unlimited staff**. For example, work for 2.6 people gets 2.

### Staffing rules

When a project asks a functional area for staff, or releases them, the area's rules run:

- **Assign** free staff to the most critical project that is short of them, and the largest
  of those.
- **Reassign** staff, if none are free, from the least critical project that has any to a
  more critical one that is short of them.
- **Release** the staff that a project no longer needs.

A project works with the staff it has, and its remaining time changes whenever they do.

## Results

The most staff each area needed at once, with 100 projects and unlimited staff, over 500
runs:

| Functional area | Mean | Lowest | Highest |
|---|---|---|---|
| Project management | 396 | 36 | 1,760 |
| Development | 1,244 | 219 | 5,758 |
| Testing | 719 | 95 | 3,899 |
| Maintenance | 0 | 0 | 0 |

The range is wide because a few systems projects are very large. Utilization is always 0
with unlimited staff, as it is the share of the staff that is assigned.

A project's delay is the time its activities took beyond their estimated development times.
In the same 500 runs, the delays come only from asking for fewer people than the work needs:

| Project delay in a run, in days | Mean | Lowest | Highest |
|---|---|---|---|
| Mean of the projects | 16.3 | 11.7 | 23.4 |
| Longest | 72.0 | 48.8 | 85.7 |

With the limited staff in the example above, the mean delay in one run rises from 19 days to
384, and the longest from 68 days to 1,705.

### Always asking for enough people

With `min_utilization = 0`, activities always round up the people they ask for. This compares
it with the default of 0.95, for the same projects as above and unlimited staff:

| Mean over 500 runs | 0.95 | 0 |
|---|---|---|
| Mean project delay, in days | 16.3 | 0 |
| Longest project delay, in days | 72.0 | 0 |
| Staff time, as a share of the work | 100.8% | 101.9% |
| Most development staff needed | 1,244 | 1,247 |

With limited staff it matters less, as most of the delay is then waiting for staff.

## Origins

The primary source of this model is:

> Williams, M. Douglas. *Construction of Dynamic Stochastic Simulation Models Using
> Knowledge-Based Techniques*. Ph.D. dissertation, The University of Alabama in Huntsville,
> 1990. UMI Order No. ADG90-32146.

The equations for a project's effort and development time were taken from:

> Fairley, Richard E. *Software Engineering Concepts*. McGraw-Hill, 1985.

They are in turn from Barry Boehm's COCOMO model, which Boehm published in a book, and later
described in a paper with the same title:

> Boehm, Barry W. *Software Engineering Economics*. Prentice-Hall, 1981.
>
> Boehm, Barry W. "Software Engineering Economics". *IEEE Transactions on Software
> Engineering*, SE-10(1), 4–21, January 1984.
> [doi:10.1109/TSE.1984.5010193](https://doi.org/10.1109/TSE.1984.5010193)

The model uses the coefficients of the basic COCOMO model: 2.4, 3.0 and 3.6. The equations in
the paper are those of the intermediate model, whose effort coefficients are 3.2, 3.0 and 2.8.

A general reference for the model, from which nothing specific is cited, was:

> Widman, Lawrence E., Kenneth A. Loparo, and Norman R. Nielsen, eds. *Artificial Intelligence,
> Simulation, and Modeling*. John Wiley & Sons, 1989.

M. Douglas Williams wrote the Racket version in 2011, and this is a port of it.

## Differences from the Racket model

The projects, formulas, activities and rules are the same. These are different:

- The effort of a utility project has the coefficient that Boehm published, 3.0. In Racket, it is 2.0, which was a typo.
- The random numbers, so the results of a run aren't the same as in Racket. The two versions
  haven't been compared side by side.
- The staffing rules make a list of the staffing changes, and the functional area sends them
  to the projects after the rules have finished. In Racket, the rules call the projects
  themselves.
- The utilization at which staffing rounds up is a setting. In Racket, it is always 95%.
- `run_model` prints the projects' delays. The Racket model only shows them in its trace.
- A run in which some projects never finish, for example because an area has no staff, is an
  error.

## The code

| File | Racket original | What it has |
|---|---|---|
| [src/project.jl](src/project.jl) | `project.rkt` | Projects, and the COCOMO formulas |
| [src/generator.jl](src/generator.jl) | `project-generator.rkt` | Random projects, and the process that generates them |
| [src/development.jl](src/development.jl) | `development-model.rkt` | The activities, and the process that develops a project |
| [src/management.jl](src/management.jl) | `management-model.rkt` | The staffing rules, and the process of a functional area |
| [src/run.jl](src/run.jl) | `main.rkt` | Running the model and printing the results |
| [gui/](gui) | | The window |
| [notebook/](notebook) | | The teaching notebook |

Run the tests from this folder:

```
julia --project -e 'using Pkg; Pkg.test()'
```

The tests of the window need a display, so they are separate:

```
julia --project=gui gui/test/runtests.jl
```

Those of the notebook need its packages, but no display. The first command tests the notebook and
its web page, and needs Node.js 22 or later and Chrome. The second compares the page's copy of the
model with the model itself, and needs Node.js:

```
julia --project=notebook notebook/test/runtests.jl
julia --project=notebook notebook/test/web_tests.jl
```

## Use of AI

M. Douglas Williams wrote the original Racket model and directed this port.
[Claude Code](https://claude.com/claude-code), an AI coding tool, wrote the Julia code, the
tests and this README. The commits name it as a co-author.

## License

Released under the MIT License. See [LICENSE.md](LICENSE.md).
