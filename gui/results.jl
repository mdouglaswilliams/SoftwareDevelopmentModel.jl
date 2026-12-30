# The results of the runs the window makes, and the numbers and text it shows for them.

using EventLoom: @schedule, history_data, monitor!, stop_simulation
using SoftwareDevelopmentModel: MIN_UTILIZATION, project_generator, simulate

"""
    run_data(projects, run, staffing, min_utilization; stopped = () -> false)

Do one run of the model, and return what the window needs from it as
`(; delays, most_staff, histories)`: the delay of each project, and, for each of `GUI_AREAS`,
the most staff assigned and the staff assigned over time, as `(; times, values)`. This is
plain data, so that it can be sent from a worker process.

`stopped()` is called after each event of the simulation. Once it returns `true`, the run ends
early, and `nothing` is returned. Other tasks get a turn during the run, so one of them can
stop it.
"""
function run_data(projects, run, staffing, min_utilization; stopped = () -> false)
    ended_early = false
    last_turn = time()
    function check()
        if time() - last_turn > 0.01
            yield()
            last_turn = time()
        end
        stopped() || return
        ended_early = true
        stop_simulation()
    end
    result = try
        simulate(staffing; min_utilization) do develop
            monitor!(check)
            @schedule at 0.0 project_generator(projects, run, develop)
        end
    catch
        # The developments that hadn't finished look stuck
        ended_early || rethrow()
    end
    ended_early && return nothing
    areas = [only(filter(a -> a.name == name, result.areas)) for name in GUI_AREAS]
    (; delays = [p.cum_delay for p in result.projects],
       most_staff = [a.assigned.stats.max for a in areas],
       histories = [history_data(a.assigned) for a in areas])
end

"""
    Results(settings)

The results of the runs of `settings` that have finished. `runs` has a place for the data of
each run, in order, which is `nothing` until it is added with [`add_run!`](@ref).
"""
struct Results
    settings::Settings
    runs::Vector{Any}
end

Results(settings::Settings) = Results(settings, fill!(Vector{Any}(undef, settings.runs), nothing))

"Add the data that `run_data` returned for a run, given by its number."
add_run!(results::Results, run, data) =
    (results.runs[run - results.settings.first_run + 1] = data; results)

"Return the data of the runs that have finished, in the order of their numbers."
finished(results::Results) = filter(!isnothing, results.runs)

runs_done(results::Results) = count(!isnothing, results.runs)
isfull(results::Results) = runs_done(results) == results.settings.runs

"Return whether the results are of one run, which the window shows in more detail."
is_single(results::Results) = results.settings.runs == 1

"Return whether the window can show the results in the same charts."
comparable(a::Results, b::Results) = is_single(a) == is_single(b)

"Return the delay of every project in every run."
delays(results::Results) = Float64[delay for run in finished(results) for delay in run.delays]

"Return the mean delay in each run."
mean_delays(results::Results) =
    Float64[sum(run.delays) / length(run.delays) for run in finished(results)]

"Return the longest delay in each run."
longest_delays(results::Results) = Float64[maximum(run.delays) for run in finished(results)]

"Return the most staff that the functional area `area` had assigned in each run."
function most_staff(results::Results, area::Symbol)
    i = findfirst(==(area), GUI_AREAS)
    Int[run.most_staff[i] for run in finished(results)]
end

"""
    bin_edges(vectors...; bins = 30)

Return the edges of the bins of histograms of the vectors, which are the same for all of them.
Every value is in a bin, even if there are none, or they are all equal. If the values are whole
numbers, there may be fewer bins, and every bin holds as many whole numbers as the others.
"""
function bin_edges(vectors...; bins = 30)
    values = reduce(vcat, vectors)
    if eltype(values) <: Integer && !isempty(values)
        low, high = extrema(values)
        width = cld(high - low + 1, bins)
        return collect(range(low - 0.5; step = width, length = cld(high - low + 1, width) + 1))
    end
    low, high = isempty(values) ? (0.0, 1.0) : Float64.(extrema(values))
    # A bin has its lower edge but not its upper one, so go a little past the highest value
    width = high > low ? (high - low) * 1.001 : 1.0
    collect(range(low, low + width; length = bins + 1))
end

"""
    summary_text(results, previous = nothing)

Return the settings and the main numbers of the results as lines of text in columns, with
those of the previous results beside them if they are given. For many runs, the longest delay
and the most staff are the mean over the runs, with the highest in brackets.
"""
function summary_text(results::Results, previous = nothing)
    runs_done(results) == 0 && return "No runs yet"
    shown = isnothing(previous) || runs_done(previous) == 0 ? [results] : [results, previous]
    columns = summary_column.(shown)
    headings = ["This result", "Previous (grey)"][1:length(shown)]
    labels = first.(columns[1])
    label_width = maximum(length, labels)
    widths = [maximum(length, [h; last.(c)]) for (h, c) in zip(headings, columns)]
    line(label, cells) = rpad(label, label_width) *
                         join("  " .* lpad.(cells, widths))
    join([line("", headings);
          [line(label, [last(c[i]) for c in columns]) for (i, label) in enumerate(labels)]], '\n')
end

"Return the lines of one column of the summary, as `label => text` pairs."
function summary_column(results::Results)
    s = results.settings
    staff = Dict(s.staffing)
    all_delays = delays(results)
    ["Runs" => "$(runs_done(results)) of $(s.runs)",
     "First run" => string(s.first_run),
     "Projects" => string(s.projects),
     "Min. utilization" => string(s.min_utilization),
     ("$(AREA_TITLES[a]) staff" => isinf(staff[a]) ? "unlimited" : string(Int(staff[a]))
      for a in GUI_AREAS)...,
     "Mean delay, days" => string(round(sum(all_delays) / length(all_delays); digits = 1)),
     "Longest delay, days" => over_runs(longest_delays(results), 1),
     "Over a day late" => "$(round(Int, 100 * count(>(1), all_delays) / length(all_delays)))%",
     ("Most $(lowercase(AREA_TITLES[a]))" => over_runs(most_staff(results, a), 0)
      for a in GUI_AREAS)...]
end

"Return the mean of the values, and the highest in brackets if there is more than one."
function over_runs(values, digits)
    show_number(x) = digits == 0 ? string(round(Int, x)) : string(round(x; digits))
    average = show_number(sum(values) / length(values))
    length(values) == 1 ? average : "$average ($(show_number(maximum(values))))"
end
