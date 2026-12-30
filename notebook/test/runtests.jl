# Tests of the teaching notebook. They run all of it, without a browser. From the project's
# folder:
#
#     julia --project=notebook notebook/test/runtests.jl

using Pluto
using Test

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

@testset "lessons 1 to 3 work at both ends of their controls" begin
    set!(project_type = :applications, lines_of_code = 2_000, min_utilization = 0.0,
         managers = 1, criticality_1 = 1, criticality_2 = 1, second_start = 0)
    @test isempty(red_cells())
    set!(project_type = :systems, lines_of_code = 500_000, min_utilization = 1.0,
         managers = 3, criticality_1 = 10, criticality_2 = 10, second_start = 40)
    @test isempty(red_cells())
end

@testset "lessons 4 to 6 work at both ends of their controls, in time to feel live" begin
    lowest = (projects = 10, run_number = 0, org_management = 20, org_development = 100,
              org_testing = 50, runs = 1, my_management = 20, my_development = 100,
              my_testing = 50)
    highest = (projects = 100, run_number = 20, org_management = 400,
               org_development = 2_000, org_testing = 1_000, runs = 100, my_management = 400,
               my_development = 2_000, my_testing = 1_000)
    for values in (lowest, highest)              # the first time also compiles
        set!(; values...)
        @test isempty(red_cells())
    end
    @test (@elapsed set!(; lowest...)) < 5
    @test (@elapsed set!(; highest...)) < 5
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
        @test occursin("<title>Why are software projects late?", read(page, String))
        worked, output = fetch(bad)
        @test !worked
        @test occursin("on purpose", output)
        @test !isfile(no_page)
    end
end

end

Pluto.SessionActions.shutdown(session, notebook)
