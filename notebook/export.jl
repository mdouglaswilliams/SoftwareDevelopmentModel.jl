# Runs the teaching notebook, and writes it as a web page that needs neither Julia nor the
# internet. Its controls work, with the copy of the model in notebook/web. From the project's
# folder:
#
#     julia --project=notebook notebook/export.jl [page] [notebook]
#
# page is the file to write (notebook/teaching.html), and notebook the one to run.

using Pluto

include("web_data.jl")

const NOTICE = """
<noscript><p>This page needs JavaScript. The sliders don't work without it. You can also
<a href="https://github.com/mdouglaswilliams/SoftwareDevelopmentModel.jl#the-teaching-notebook">run
the notebook</a> on your computer.</p></noscript>
"""

# What is only true in Pluto, and what the page says instead
const REWORDED = (
    # Julia has to start first
    "<p>If the charts are still missing, wait a little. " *
    "The first time takes a minute or two.</p>" => "",
    # On a phone, they are below each other
    "The left chart shows" => "The first chart shows",
    "The right one shows" => "The second one shows")

"Change the text `old` in the output of the one cell that has it to `new`."
function reword!(notebook, (old, new))
    has_it(cell) = cell.output.body isa String && occursin(old, cell.output.body)
    cells = filter(has_it, notebook.cells)
    length(cells) == 1 || error("$(length(cells)) cells have the text to change: $old")
    cell = only(cells)
    (; output) = cell
    fields = NamedTuple(name => getfield(output, name) for name in fieldnames(typeof(output)))
    cell.output = Pluto.CellOutput(; fields..., body = replace(output.body, old => new))
end

page = get(ARGS, 1, joinpath(@__DIR__, "teaching.html"))
path = get(ARGS, 2, joinpath(@__DIR__, "teaching.jl"))

session = Pluto.ServerSession()
session.options.server.disable_writing_notebook_files = true
notebook = Pluto.SessionActions.open(session, path; run_async = false)
try
    for cell in notebook.cells
        cell.errored && error("a cell of the notebook failed: $(cell.output.body[:msg])")
    end
    foreach(change -> reword!(notebook, change), REWORDED)
    # The page doesn't need to say which folder the notebook was in
    notebook.path = basename(path)
    # Without the link to run it on a public server, which can't find the model
    html = Pluto.generate_html(notebook; offline_bundle = true, binder_url_js = "undefined")
    # The last </body> is the page's own, as the ones before it are in Pluto's scripts
    ending = findlast("</body>", html)
    isnothing(ending) && error("Pluto's page has no </body>")
    write(page, SubString(html, 1, prevind(html, first(ending))), NOTICE,
          live_html(session, notebook), SubString(html, first(ending)))
finally
    Pluto.SessionActions.shutdown(session, notebook)
end
println("Wrote $page")
