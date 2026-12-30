# Tests of gui/window.jl, in a window that isn't shown.

using Distributed: Distributed
using SoftwareDevelopmentModel: UNLIMITED_STAFFING
using Test

isdefined(Main, :show_window) || include("../window.jl")

wait_for(f; seconds = 60) = timedwait(f, seconds; pollint = 0.02) == :ok

"Type in the boxes, as `name = text`. Enter isn't pressed."
type!(window; boxes...) =
    foreach(((name, text),) -> window.controls[name].displayed_string[] = text, pairs(boxes))
click!(button) = (button.clicks[] += 1; nothing)

"Click Run, and wait for the runs to finish."
function run_all!(window)
    click!(window.controls.run)
    wait_for(() -> !isrunning(window.runner)) || error("the runs didn't finish")
end

"The plots of a type in an axis, in the order they are drawn."
plots(ax, T) = filter(p -> p isa T, ax.scene.plots)
"The corners of a staircase."
steps(plot) = Point2f.(plot[1][])

window_runner = Runner(; workers = 2)
window = show_window(window_runner; visible = false)

@testset "the window starts with the starting values, and nothing running" begin
    @test window.status.text[] == "Click Run to start"
    @test !isrunning(window_runner)
    @test window.controls.min_utilization.value[] == 0.95
end

"The color of the text in a box."
text_color(box) = to_color(only(filter(p -> p isa Makie.Text, box.editor.plots)).color[])

@testset "what is typed doesn't look like a placeholder" begin
    for name in (:projects, :testing)
        box = window.controls[name]
        Makie.focus!(box)
        type!(window; name => "30")
        Makie.defocus!(box)
        @test text_color(box) == to_color(box.textcolor[]) != to_color(box.textcolor_placeholder[])
    end
    type!(window; testing = "")
end

@testset "one run draws the staff of each area over time, and the delays" begin
    type!(window; projects = "20")
    run_all!(window)
    @test window.status.text[] == "Done: 1 run"
    data = run_data(20, 0, UNLIMITED_STAFFING, 0.95)
    for (area, history) in zip(GUI_AREAS, data.histories)
        @test steps(only(plots(window.axes[area], Stairs))) ==
              Point2f.(history.times, history.values)
        @test isempty(plots(window.axes[area], HLines))      # no limit
    end
    @test only(plots(window.axes.delays, Hist))[1][] ≈ data.delays
    @test occursin("Mean delay", window.summary.text[])
end

@testset "a limited staff is drawn as a line" begin
    type!(window; development = "200")
    run_all!(window)
    @test only(plots(window.axes.development, HLines))[1][] == 200
    @test isempty(plots(window.axes.testing, HLines))
    type!(window; development = "")
end

@testset "a box that isn't valid is explained, and nothing runs" begin
    before = window.summary.text[]
    type!(window; projects = "ten")
    click!(window.controls.run)
    @test window.status.text[] == "Projects must be a whole number from 1 to 200"
    @test !isrunning(window_runner)
    type!(window; projects = "20", testing = "0")
    click!(window.controls.run)
    @test startswith(window.status.text[], "Testing staff must be blank")
    @test !isrunning(window_runner)
    @test window.summary.text[] == before
    type!(window; testing = "")
end

@testset "Run does nothing during a run, and Stop nothing when idle" begin
    run_all!(window)
    before = window.status.text[]
    click!(window.controls.stop)
    @test window.status.text[] == before
    type!(window; projects = "100", runs = "10")
    click!(window.controls.run)
    job = window_runner.job
    click!(window.controls.run)
    @test window_runner.job === job
    @test wait_for(() -> !isrunning(window_runner))
    type!(window; projects = "20", runs = "1")
end

"The edges of a histogram's bins."
bins(plot) = plot.bins[]
@testset "many runs draw histograms of the runs" begin
    type!(window; projects = "20", runs = "1")
    run_all!(window)
    type!(window; runs = "20")
    run_all!(window)
    @test window.status.text[] == "Done: 20 runs"
    results = window.shown()
    for area in GUI_AREAS
        @test isempty(plots(window.axes[area], Stairs))
        @test last(plots(window.axes[area], Hist))[1][] == most_staff(results, area)
    end
    @test last(plots(window.axes.delays, Hist))[1][] == mean_delays(results)
    # The results before it were of one run, so they aren't behind it
    @test length(plots(window.axes.delays, Hist)) == 1
    @test !occursin("Previous", window.summary.text[])
end

@testset "the previous result of many runs is behind the new one, with the same bins" begin
    before = window.shown()
    set_close_to!(window.controls.min_utilization, 0)
    run_all!(window)
    results = window.shown()
    @test results.settings.min_utilization == 0
    for (ax, values) in ((window.axes.delays, mean_delays),
                         (window.axes.testing, r -> most_staff(r, :testing)))
        behind, front = plots(ax, Hist)
        @test behind[1][] == values(before)
        @test front[1][] == values(results)
        @test bins(behind) == bins(front) == bin_edges(values(before), values(results))
    end
    @test occursin("Previous (grey)", window.summary.text[])
    set_close_to!(window.controls.min_utilization, 0.95)
end

@testset "one run after many has nothing behind it, and another one does" begin
    type!(window; runs = "1")
    run_all!(window)
    @test length(plots(window.axes.testing, Stairs)) == 1
    @test isempty(plots(window.axes.testing, Hist))
    type!(window; testing = "10")
    run_all!(window)
    @test length(plots(window.axes.testing, Stairs)) == 2
    type!(window; testing = "")
end

@testset "stopped runs are kept, and compared with the next ones" begin
    type!(window; projects = "50", runs = "500")
    click!(window.controls.run)
    results = window_runner.job.results
    @test wait_for(() -> runs_done(results) >= 3)
    click!(window.controls.stop)
    done = runs_done(results)
    @test window.status.text[] == "Stopped after $done of 500 runs"
    @test only(plots(window.axes.delays, Hist))[1][] == mean_delays(results)
    type!(window; projects = "20", runs = "5")
    run_all!(window)
    @test first(plots(window.axes.delays, Hist))[1][] == mean_delays(results)
    type!(window; runs = "1")
end

@testset "an error is shown as its first line, without the worker it came from" begin
    @test short_message(ErrorException("too bad\nmore")) == "too bad"
    @test short_message(ErrorException("On worker 2:\ntoo bad\nmore")) == "too bad"
end

press_enter!(window) = (events(window.figure).keyboardbutton[] =
    Makie.KeyEvent(Keyboard.enter, Keyboard.press); nothing)

@testset "Enter starts the runs, with what is in the box being typed in" begin
    box = window.controls.projects
    Makie.focus!(box)
    type!(window; projects = "21")
    press_enter!(window)
    @test isrunning(window_runner)
    @test wait_for(() -> !isrunning(window_runner))
    @test window.shown().settings.projects == 21
    type!(window; projects = "20")
end

@testset "stopping before a run has finished says so, and what the charts show" begin
    before = window.shown()
    type!(window; projects = "200", runs = "500")
    click!(window.controls.run)
    click!(window.controls.stop)
    @test window.status.text[] ==
          "Stopped before a run finished. The charts still show the result before"
    @test window.shown() === before
    type!(window; projects = "20", runs = "1")
end

@testset "zooming lasts while the runs finish, and the next ones fit the chart again" begin
    type!(window; projects = "50", runs = "500")
    click!(window.controls.run)
    results, ax, other = window_runner.job.results, window.axes.delays, window.axes.testing
    drawn() = occursin("of 500 runs", window.status.text[])
    @test wait_for(drawn)
    zoomed = Rect2d(1, 0.05, 2, 0.1)
    ax.targetlimits[] = zoomed
    plot = last(plots(ax, Hist))
    @test wait_for(() -> last(plots(ax, Hist)) !== plot)
    @test ax.targetlimits[] == zoomed
    click!(window.controls.stop)
    @test ax.targetlimits[] == zoomed
    @test other.targetlimits[] != zoomed
    type!(window; projects = "20", runs = "5")
    run_all!(window)
    @test ax.targetlimits[] != zoomed
    type!(window; runs = "1")
end

"The highest value a chart shows."
top(ax) = maximum(ax.targetlimits[])[2]
@testset "a staff limit far above the staff doesn't squash the chart" begin
    type!(window; development = "5000", testing = "10")
    run_all!(window)
    most = only(finished(window.shown())).most_staff[2]
    @test top(window.axes.development) < 1.5 * most
    @test top(window.axes.testing) >= 10
    @test window.axes.development.title[] == "Development: staff assigned, of 5000"
    @test window.axes.project_management.title[] == "Project management: staff assigned"
end

@testset "the staff limit of the previous result is drawn behind the new one" begin
    type!(window; development = "", testing = "8")
    run_all!(window)
    behind, front = plots(window.axes.testing, HLines)
    @test (behind[1][], front[1][]) == (10, 8)
    @test to_color(behind.color[]) == to_color(PREVIOUS_COLOR)
    @test only(plots(window.axes.development, HLines))[1][] == 5000
    type!(window; testing = "")
end

"Call `f` while drawing the results is an error."
function with_broken_drawing(f)
    broken = on(_ -> error("can't draw"), window.summary.text)
    try
        f()
    finally
        off(broken)
    end
end

# An error in a button's callback would end the drawing of the window
@testset "an error while drawing is shown, after Stop and at the end of the runs" begin
    type!(window; projects = "50", runs = "500")
    click!(window.controls.run)
    results = window_runner.job.results
    @test wait_for(() -> runs_done(results) >= 1)
    with_broken_drawing(() -> click!(window.controls.stop))
    @test window.status.text[] == "Error: can't draw"
    type!(window; projects = "20", runs = "1")
    with_broken_drawing(() -> run_all!(window))
    @test window.status.text[] == "Error: can't draw"
    run_all!(window)
    @test window.status.text[] == "Done: 1 run"
end

@testset "closing the window ends its runs" begin
    other = show_window(window_runner; visible = false)
    type!(other; projects = "50", runs = "500")
    click!(other.controls.run)
    results = window_runner.job.results
    @test wait_for(() -> runs_done(results) >= 1)
    close(other.screen)
    @test wait_for(() -> !isrunning(window_runner); seconds = 10)
    @test !isfull(results)
end

"End a worker process while it is doing runs, and wait for the runs to end."
function end_worker_during_runs!()
    type!(window; projects = "50", runs = "500")
    click!(window.controls.run)
    results = window_runner.job.results
    wait_for(() -> runs_done(results) >= 1) || error("no run finished")
    kill(Distributed.worker_from_id(first(keys(window_runner.locks))).config.process)
    wait_for(() -> !isrunning(window_runner)) || error("the runs didn't end")
end

@testset "a worker that ends is explained, and the others go on" begin
    end_worker_during_runs!()
    @test window.status.text[] == "Error: a worker process has ended; 1 remains"
    type!(window; projects = "20", runs = "3")
    run_all!(window)
    @test window.status.text[] == "Done: 3 runs"
    end_worker_during_runs!()
    @test window.status.text[] == "Error: the worker processes have ended"
end

close(window_runner)

@testset "Run without any workers left says so" begin
    click!(window.controls.run)
    @test window.status.text[] == "Error: the worker processes have ended"
    @test !isrunning(window_runner)
end

close(window.screen)
