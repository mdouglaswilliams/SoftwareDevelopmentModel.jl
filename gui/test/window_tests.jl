# Tests of gui/window.jl, in a window that isn't shown.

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

close(window.screen)
close(window_runner)
