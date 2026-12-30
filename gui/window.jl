# The window: its controls, and the charts of the results.

using GLMakie

using Distributed: ProcessExitedException

include("runner.jl")

const COLOR = :steelblue
const PREVIOUS_COLOR = (:gray, 0.5)
"The longest time between drawings while runs finish, in seconds."
const DRAW_INTERVAL = 0.1

"""
    show_window(runner; visible = true)

Show the window, which does its runs with `runner`. Return its parts as
`(; figure, screen, runner, controls, status, axes, summary, shown)`, where `shown()` is the
[`Results`](@ref) in the charts, or `nothing`.
"""
function show_window(runner::Runner; visible = true)
    figure = Figure(size = (1200, 850))
    controls = add_controls!(figure[1, 1:2])
    status = Label(figure[2, 1:2], "Click Run to start"; halign = :left, tellwidth = false)
    left, right = GridLayout(figure[3, 1]), GridLayout(figure[3, 2])
    axes = (; (area => Axis(left[i, 1]) for (i, area) in enumerate(GUI_AREAS))...,
            delays = Axis(right[1, 1]))
    summary = Label(right[2, 1], ""; font = "DejaVu Sans Mono", fontsize = 13,
                    justification = :left, halign = :left, valign = :top, tellwidth = false)
    colsize!(figure.layout, 1, Relative(0.55))
    draw!(axes, summary, nothing, nothing)
    screen = display(GLMakie.Screen(; visible, title = "Software Development Model"), figure)
    shown = nothing          # the results in the charts
    last_drawn = 0.0

    function run!()
        isrunning(runner) && return
        settings = try
            read_settings(controls)
        catch e
            e isa ArgumentError || rethrow()
            status.text[] = e.msg
            return
        end
        previous = shown
        drawn = false        # whether any of these runs have been drawn
        status.text[] = isnothing(previous) ?
            "Running. The first run takes longer, as the model has to be compiled" : "Running"
        function on_run(results)
            isopen(screen) || return stop!(runner)
            (isfull(results) || time() - last_drawn < DRAW_INTERVAL) && return
            status.text[] = "$(runs_done(results)) of $(settings.runs) runs"
            draw!(axes, summary, results, previous; keep_zoom = drawn)
            drawn = true
            last_drawn = time()
        end
        function on_done(results, error)
            isopen(screen) || return
            done = runs_done(results)
            # Stop calls this in the task that draws the window, which an error would end
            try
                if done > 0
                    draw!(axes, summary, results, previous; keep_zoom = drawn)
                    shown = results
                end
            catch e
                error = something(error, e)
            end
            isnothing(error) || println(stderr, sprint(showerror, error))
            status.text[] = error isa ProcessExitedException ?
                "Error: $(workers_message(workers_left(runner)))" :
                !isnothing(error) ? "Error: $(short_message(error))" :
                isfull(results) ? "Done: $done $(done == 1 ? "run" : "runs")" :
                done == 0 ? "Stopped before a run finished" *
                    (isnothing(shown) ? "" : ". The charts still show the result before") :
                "Stopped after $done of $(settings.runs) runs"
        end
        try
            start!(runner, settings; on_run, on_done)
        catch e
            status.text[] = "Error: $(short_message(e))"
        end
        nothing
    end

    on(_ -> run!(), controls.run.clicks)
    on(_ -> stop!(runner), controls.stop.clicks)
    # Before the boxes, which use up the Enter key
    on(events(figure).keyboardbutton; priority = 100) do event
        event.action == Keyboard.press && event.key in (Keyboard.enter, Keyboard.kp_enter) &&
            run!()
        Consume(false)
    end
    (; figure, screen, runner, controls, status, axes, summary, shown = () -> shown)
end

"Add the boxes, the slider and the buttons at a place in the figure, and return them by name."
function add_controls!(place)
    grid = GridLayout(place; tellwidth = false, halign = :left)
    options, staff = GridLayout(grid[1, 1]; halign = :left), GridLayout(grid[2, 1]; halign = :left)
    function box!(row, i, label; options...)
        Label(row[1, 2i - 1], label)
        box = Textbox(row[1, 2i]; width = 90, options...)
        # Text that isn't stored looks like a placeholder, until Enter is pressed
        on(text -> box.stored_string[] = text, box.displayed_string)
        box
    end
    projects = box!(options, 1, "Projects"; stored_string = "100")
    runs = box!(options, 2, "Runs"; stored_string = "1")
    first_run = box!(options, 3, "First run"; stored_string = "0")
    Label(options[1, 7], "Min. utilization")
    min_utilization = Slider(options[1, 8]; range = 0:0.05:1, startvalue = 0.95, width = 200)
    Label(options[1, 9], lift(string, min_utilization.value); width = 35, halign = :left)
    boxes = (; (area => box!(staff, i, "$(AREA_TITLES[area]) staff"; placeholder = "unlimited")
                for (i, area) in enumerate(GUI_AREAS))...)
    run = Button(staff[1, 7]; label = "Run", width = 80)
    stop = Button(staff[1, 8]; label = "Stop", width = 80)
    (; projects, runs, first_run, min_utilization, boxes..., run, stop)
end

"""
Return the `Settings` in the controls, or throw an `ArgumentError`. A box counts as it is
typed, even if Enter wasn't pressed.
"""
function read_settings(controls)
    boxes = (:projects, :runs, :first_run, GUI_AREAS...)
    typed = (; (name => something(controls[name].displayed_string[], "") for name in boxes)...)
    parse_settings(; typed..., min_utilization = controls.min_utilization.value[])
end

"Return what to say when a worker process has ended, and `left` of them haven't."
workers_message(left) = left == 0 ? "the worker processes have ended" :
    "a worker process has ended; $left $(left == 1 ? "remains" : "remain")"

"Return the first line of what an error in a run says, without the processes it came through."
function short_message(error)
    text = replace(sprint(showerror, error), r"^On worker \d+:\s*" => "")
    first(first(split(text, '\n')), 150)
end

"""
    draw!(axes, summary, results, previous; keep_zoom = false)

Draw the results, and the previous ones behind them if both are of one run or both of many.
Either can be `nothing`. The charts are fitted to what is drawn, except for those that have
been zoomed or moved, if `keep_zoom` is true.
"""
function draw!(axes, summary, results, previous; keep_zoom = false)
    zoomed = [ax => ax.targetlimits[] for ax in axes if keep_zoom && is_zoomed(ax)]
    foreach(empty!, axes)
    isnothing(results) || isnothing(previous) || comparable(results, previous) ||
        (previous = nothing)
    single = isnothing(results) || is_single(results)
    for (i, area) in enumerate(GUI_AREAS)
        ax = axes[area]
        ax.title = AREA_TITLES[area] * (single ? ": staff assigned" : ": most staff in a run")
        ax.xlabel = single ? "Days" : "People"
        ax.ylabel = single ? "People" : "Share of runs"
        isnothing(results) && continue
        if single
            staff_over_time!(ax, i, results, previous)
        else
            histograms!(ax, r -> most_staff(r, area), results, previous)
        end
    end
    axes.delays.title = single ? "Project delays" : "Mean project delay in a run"
    axes.delays.xlabel = "Days"
    axes.delays.ylabel = single ? "Share of projects" : "Share of runs"
    isnothing(results) && return
    histograms!(axes.delays, single ? delays : mean_delays, results, previous)
    foreach(autolimits!, axes)
    for (ax, limits) in zoomed
        ax.targetlimits[] = limits
    end
    summary.text[] = summary_text(results, previous)
    nothing
end

"Return whether a chart shows something else than what fits its plots."
function is_zoomed(ax)
    shown = ax.targetlimits[]
    fitted = (Makie.xautolimits(ax), Makie.yautolimits(ax))
    !all(isapprox(minimum(shown)[i], fitted[i][1]; atol = 1e-6 * widths(shown)[i]) &&
         isapprox(maximum(shown)[i], fitted[i][2]; atol = 1e-6 * widths(shown)[i]) for i in 1:2)
end

"""
Draw the staff of the `i`th area over time in one run, and its limit, in front of those of
the previous run. The title has the limit too, as one far above the staff is out of view.
"""
function staff_over_time!(ax, i, results, previous)
    parts = [(r, only(finished(r)), Dict(r.settings.staffing)[GUI_AREAS[i]], colors...)
             for (r, colors...) in ((previous, PREVIOUS_COLOR, PREVIOUS_COLOR),
                                    (results, COLOR, :firebrick)) if !isnothing(r)]
    most = maximum(data.most_staff[i] for (_, data) in parts)
    for (_, data, limit, color, limit_color) in parts
        history = data.histories[i]
        stairs!(ax, Point2f.(history.times, history.values); step = :post, color)
        isinf(limit) || hlines!(ax, limit; color = limit_color, linestyle = :dash,
                                yautolimits = limit <= 1.5 * most)
    end
    limit = parts[end][3]
    isinf(limit) || (ax.title = "$(ax.title[]), of $(Int(limit))")
    nothing
end

"Draw a histogram of `values(results)`, in front of the previous one, with the same bins."
function histograms!(ax, values, results, previous)
    shown = isnothing(previous) ? [values(results)] : [values(previous), values(results)]
    colors = isnothing(previous) ? [COLOR] : [PREVIOUS_COLOR, (COLOR, 0.7)]
    bins = bin_edges(shown...)
    for (data, color) in zip(shown, colors)
        hist!(ax, data; bins, normalization = :probability, color)
    end
end
