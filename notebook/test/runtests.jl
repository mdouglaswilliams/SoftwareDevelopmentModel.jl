# Tests of the teaching notebook and its web page. They run all of it. From the project's
# folder:
#
#     julia --project=notebook notebook/test/runtests.jl
#
# Those of the web page need Node.js and Chrome. Its copy of the model has its own tests, in
# web_tests.jl.

using Base64: base64decode
using EventLoom: @schedule
using Pluto
using SoftwareDevelopmentModel: project_generator
using Test

L = include("../lessons.jl")
include("../web_data.jl")
include("ask.jl")

session = Pluto.ServerSession()
# A test never changes the notebook
session.options.server.disable_writing_notebook_files = true
notebook = Pluto.SessionActions.open(session, joinpath(@__DIR__, "..", "teaching.jl");
                                     run_async = false)

in_notebook(code) = Pluto.WorkspaceManager.eval_fetch_in_workspace((session, notebook), code)

"Return what the browser sends when the control `name` is set to `value`."
function sent(name, value)
    # Sliders and lists send the place of the value in them
    for choice in Pluto.possible_bond_values(session, notebook, name)
        transformed = :(Main.PlutoRunner.transform_bond_value($(QuoteNode(name)), $choice))
        in_notebook(:($transformed == $(QuoteNode(value)))) && return choice
    end
    error("$name can't be set to $value")
end

"Move the controls, as `name = value`, and wait for the cells that use them."
function set!(; values...)
    for (name, value) in values
        notebook.bonds[name] = Pluto.BondValue(sent(name, value))
    end
    Pluto.set_bond_values_reactive(; session, notebook, run_async = false,
                                   bound_sym_names = collect(keys(values)))
    for (name, value) in values
        in_notebook(name) == value || error("$name is still $(in_notebook(name))")
    end
end

"The code of the cells that failed, with their errors."
red_cells() = [first(cell.code, 80) => cell.output.body[:msg]
               for cell in notebook.cells if cell.errored]

@testset "Teaching notebook" begin

@testset "the notebook opens with no red cells" begin
    @test isempty(red_cells())
end

# Pluto saves the notebook when it is opened, with the cells in the order they run
@testset "opening the notebook doesn't change its file" begin
    text = read(joinpath(@__DIR__, "..", "teaching.jl"), String)
    @test sprint(Pluto.save_notebook, notebook) == replace(text, "\r\n" => "\n")
end

# If one of these fails after an update of Julia or a package, the answers need new numbers
@testset "the numbers in the answers are the model's" begin
    mean(values) = sum(values) / length(values)
    staffing(managers, developers, testers) =
        L.make_staffing(project_management = managers, development = developers,
                        testing = testers)

    # Lesson 4
    delay(staff...) = round(Int, mean(L.run_data(50, 3, staffing(staff...), 0.95).delays))
    @test delay(100, 500, 250) == 1729
    @test delay(100, 1000, 250) == 359
    @test delay(200, 500, 250) > 1400 && delay(100, 500, 500) > 1400
    @test delay(100, 1000, 500) == 343
    @test delay(200, 1000, 250) == 180
    data = L.run_data(50, 3, staffing(100, 1000, 250), 0.95)
    @test argmax(L.share_full.(data.histories, (100, 1000, 250))) == 3
    # The part of the 359 days that is in planning
    (; segments, result) = L.staff_timeline(staffing(100, 1000, 250);
                                            min_utilization = 0.95) do develop
        @schedule at 0.0 project_generator(50, 3, develop)
    end
    planned = sum(first(L.activity_plan(p; min_utilization = 0.95)).ideal_days
                  for p in result.projects)
    taken = sum(s.to - s.from for s in segments if s.activity == :planning_and_requirements)
    @test round(Int, (taken - planned) / 50) == 325

    # Lesson 5
    delays = L.many_runs(20, 100, staffing(200, 1000, 500)).mean_delays
    @test [round(Int, mean(delays[1:n])) for n in (4, 5, 50, 100)] == [17, 165, 44, 102]
    @test count(<(30), delays) == 90

    # Lesson 6
    delays = L.many_runs(20, 10, staffing(180, 900, 250)).mean_delays
    @test round(Int, mean(delays)) == 192
    @test sum(sort(delays)[9:10]) > 0.9 * sum(delays)
end

@testset "lessons 1 to 3 work at both ends of their controls" begin
    set!(project_type = :applications, lines_of_code = 2_000, min_utilization = 0.0,
         managers = 1, criticality_1 = 1, criticality_2 = 1, second_start = 0)
    @test isempty(red_cells())
    set!(project_type = :systems, lines_of_code = 500_000, min_utilization = 1.0,
         managers = 3, criticality_1 = 10, criticality_2 = 10, second_start = 40)
    @test isempty(red_cells())
end

"How many waits have a label in lesson 3's chart, if the second project starts on a day."
wait_labels(day) = in_notebook(quote
    timeline = L.staff_timeline(L.make_staffing(project_management = 1);
                                min_utilization = 0.95) do develop
        develop(L.make_project(:First, :applications, 10_000, 1))
        develop(L.make_project(:Second, :applications, 10_000, 1); at = $day)
    end
    axes = filter(block -> block isa Axis, timeline_chart(timeline).content)
    sum(count(plot -> plot isa CairoMakie.Text, ax.scene.plots) for ax in axes)
end)

# The first project has the manager until day 32
@testset "a wait has a label only if there is room for it" begin
    @test wait_labels(5) == 1
    @test wait_labels(30) == 0
end

# Each lesson has its own controls, so a student waits for one lesson at a time
@testset "$lesson works at both ends of its controls, in time to feel live" for
        (lesson, lowest, highest) in (
    ("lesson 4",
     (projects = 10, run_number = 0, org_management = 20, org_development = 100,
      org_testing = 50),
     (projects = 100, run_number = 20, org_management = 400, org_development = 2_000,
      org_testing = 1_000)),
    ("lesson 5", (runs = 1,), (runs = 100,)),
    ("lesson 6",
     (my_management = 20, my_development = 100, my_testing = 50),
     (my_management = 400, my_development = 2_000, my_testing = 1_000)))
    for values in (lowest, highest)              # the first time also compiles
        set!(; values...)
        @test isempty(red_cells())
    end
    # The faster of two tries, as other programs can slow one of them down
    tries = [(@elapsed(set!(; lowest...)), @elapsed(set!(; highest...))) for _ in 1:2]
    @info "$lesson, in seconds, at the lowest and the highest" tries
    @test minimum(first, tries) < 5
    @test minimum(last, tries) < 5
end

"The text of the cell that shows the result of the exercise."
exercise_output() = only(cell for cell in notebook.cells
                         if startswith(cell.code, "exercise_message(")).output.body

@testset "the exercise says whether the target is met" begin
    set!(my_management = 200, my_development = 1_000, my_testing = 500)
    @test occursin("Target met", exercise_output())
    set!(my_management = 100, my_development = 500, my_testing = 250)
    @test occursin("Not yet", exercise_output())
end

"The titles of the charts that a live cell of the notebook draws now."
chart_titles(cell) = in_notebook(quote
    [block.title[] for block in $(Meta.parse(cell.code)).content if block isa Axis]
end)

plain_text(html) = strip(replace(html, r"<[^>]*>" => ""))

# The titles have the numbers of the charts
@testset "the web page's charts have the titles of the notebook's" begin
    data = web_projects(most_projects = 100, last_run = 20, most_runs = 100)
    cells = live_cells(notebook)
    lesson_1 = [(project_type = :applications, lines_of_code = 10_000),
                (project_type = :utility, lines_of_code = 2_000),
                (project_type = :systems, lines_of_code = 500_000)]
    positions = [
        1 => lesson_1,
        2 => [(; controls..., min_utilization) for controls in lesson_1
              for min_utilization in (0.0, 0.85, 0.95, 1.0)],
        3 => [(managers = 1, criticality_1 = 1, criticality_2 = 9, second_start = 5),
              (managers = 1, criticality_1 = 5, criticality_2 = 5, second_start = 0),
              (managers = 1, criticality_1 = 8, criticality_2 = 6, second_start = 30),
              (managers = 3, criticality_1 = 10, criticality_2 = 1, second_start = 40)],
        4 => [(projects = 50, run_number = 3, org_management = 100, org_development = 500,
               org_testing = 250),
              (projects = 10, run_number = 0, org_management = 20, org_development = 100,
               org_testing = 50),
              (projects = 100, run_number = 20, org_management = 400,
               org_development = 2_000, org_testing = 1_000)],
        5 => [(runs = n,) for n in (1, 5, 100)],
        6 => [(my_management = 180, my_development = 900, my_testing = 250),
              (my_management = 20, my_development = 100, my_testing = 50)]]
    requests = [(; lesson, values) for (lesson, list) in positions for values in list]
    for ((; lesson, values), drawn) in zip(requests, ask("draw.js", requests; data))
        set!(; values...)
        if lesson == 6
            @test plain_text(drawn) == plain_text(cells[6].output.body)
        else
            titles = [m[1] for m in eachmatch(r"data-title=\"([^\"]*)\"", drawn)]
            @test titles == chart_titles(cells[lesson])
        end
    end
end

"Run export.jl, and return whether it succeeded and what it printed."
function export_page(arguments...)
    output = IOBuffer()
    script = joinpath(@__DIR__, "..", "export.jl")
    command = `$(Base.julia_cmd()) --project=$(Base.active_project()) --startup-file=no
               $script $arguments`
    process = run(pipeline(ignorestatus(command); stdout = output, stderr = output))
    success(process), String(take!(output))
end

@testset "exporting makes a web page of the notebook, unless a cell fails" begin
    mktempdir() do folder
        page, no_page = joinpath(folder, "page.html"), joinpath(folder, "none.html")
        failing = joinpath(folder, "failing.jl")
        Pluto.save_notebook(Pluto.Notebook([Pluto.Cell("error(\"on purpose\")")], failing))
        good = @async export_page(page)
        bad = @async export_page(no_page, failing)
        worked, output = fetch(good)
        @test worked
        @test filesize(page) > 100_000
        html = read(page, String)
        @test occursin("<title>Why are software projects late?", html)
        # The visitor only reads that the sliders don't work if they don't
        @test occursin(r"<noscript>.*The sliders don't work"s, html)
        @test count("The sliders don't work", html) == 1
        data = match(r"<script id=\"web-data\"[^>]*>(.*?)</script>"s, html)[1]
        @test JSON.parse(data)["cells"] == [string(c.cell_id) for c in live_cells(notebook)]
        @test !occursin("Users", data) && !occursin("home", data)
        # Moves the sliders in a browser as wide as a computer's, a tablet's and a phone's
        browser = joinpath(@__DIR__, "web", "browser.js")
        for width in (1000, 650, 360)
            picture = joinpath(folder, "page.png")
            report = IOBuffer()
            works = success(pipeline(ignorestatus(`$NODE $browser $page $picture $width`);
                                     stdout = report, stderr = report))
            works || print("At a width of $width: ", String(take!(report)))
            @test works
        end
        # The page can be shared, so it doesn't say where on the computer the notebook is
        state = match(r"pluto_statefile = \"data:;base64,([^\"]+)\"", html)[1]
        state = String(base64decode(state))
        @test occursin("teaching.jl", state)
        @test !occursin(dirname(dirname(@__DIR__)), state)
        worked, output = fetch(bad)
        @test !worked
        @test occursin("on purpose", output)
        @test !isfile(no_page)
    end
end

end

Pluto.SessionActions.shutdown(session, notebook)
