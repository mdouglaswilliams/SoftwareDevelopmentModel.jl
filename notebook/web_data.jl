# What makes the controls work on the web page of the notebook, which has no Julia: a copy of the
# model in JavaScript, in notebook/web, and the data it needs. The random projects are those of
# Julia's runs, so that a run on the page is the same run as in the notebook.

using JSON
using Pluto
using SoftwareDevelopmentModel: PROJECT_TYPES, current_time, project_generator, simulate
using EventLoom: @schedule

"""
    random_projects(n, run)

Return the `n` random projects of a run, in the order they start, as a list of
`(type, lines_of_code, category, start)`: the number of the type in `PROJECT_TYPES`, from 0, the
ordinal of the criticality category, and the time in days.
"""
function random_projects(n::Int, run::Int)
    projects = Tuple{Int, Int, Int, Float64}[]
    simulate() do _
        # The projects are only listed, not developed
        @schedule at 0.0 project_generator(n, run, p ->
            push!(projects, (findfirst(==(p.type), PROJECT_TYPES) - 1, p.lines_of_code,
                             p.category.ordinal, current_time())))
    end
    projects
end

"""
    web_projects(; most_projects, last_run, most_runs)

Return the random projects of the lessons by the number of the run: `organization` has the
`most_projects` projects of runs 0 to `last_run`, for lesson 4, and `chance` the 20 projects of
each of the first `most_runs` runs, for lessons 5 and 6. A run with fewer projects has the first
ones of these.
"""
web_projects(; most_projects, last_run, most_runs) =
    (organization = [random_projects(most_projects, run) for run in 0:last_run],
     chance = [random_projects(20, run) for run in 0:(most_runs - 1)])

# Part of the code of the cell that shows the result of each lesson
const LIVE_CODE = ("plan_chart(plan, \"", "delay_chart(L.", "timeline_chart(timeline)",
                   "organization_chart(L.", "chance_chart(L.", "exercise_message(my_result)")

"Return the cells of the notebook whose results the web page draws itself, one for each lesson."
live_cells(notebook) =
    [only(filter(cell -> occursin(code, cell.code), notebook.cells)) for code in LIVE_CODE]

"""
    control_values(session, notebook)

Return the values of each control of the notebook, by its name and by what its element in the
page has as its value.
"""
function control_values(session, notebook)
    in_notebook(code) = Pluto.WorkspaceManager.eval_fetch_in_workspace((session, notebook), code)
    Dict(name => Dict(string(sent) => in_notebook(
             :(Main.PlutoRunner.transform_bond_value($(QuoteNode(name)), $sent)))
                      for sent in Pluto.possible_bond_values(session, notebook, name))
         for name in Pluto.get_bond_names(session, notebook))
end

"""
    live_html(session, notebook)

Return the HTML to add at the end of the page of the notebook, to make its controls work.
"""
function live_html(session, notebook)
    controls = control_values(session, notebook)
    most(name) = maximum(values(controls[name]))
    data = (projects = web_projects(most_projects = most(:projects),
                                    last_run = most(:run_number), most_runs = most(:runs)),
            controls, cells = [string(cell.cell_id) for cell in live_cells(notebook)])
    scripts = [read(joinpath(@__DIR__, "web", file), String)
               for file in ("model.js", "charts.js", "page.js")]
    any(contains("</script"), [scripts; JSON.json(data)]) &&
        error("the scripts of the page can't contain </script")
    """
    <style>
    pluto-cell[data-live] > pluto-output:not(.live-result) { display: none; }
    </style>
    <script id="web-data" type="application/json">$(JSON.json(data))</script>
    $(join("<script>\n$script</script>\n" for script in scripts))"""
end
