# Runs the teaching notebook, and writes it as a web page that needs neither Julia nor the
# internet. The controls on it don't work. From the project's folder:
#
#     julia --project=notebook notebook/export.jl [page] [notebook]
#
# page is the file to write (notebook/teaching.html), and notebook the one to run.

using Pluto

page = get(ARGS, 1, joinpath(@__DIR__, "teaching.html"))
path = get(ARGS, 2, joinpath(@__DIR__, "teaching.jl"))

session = Pluto.ServerSession()
session.options.server.disable_writing_notebook_files = true
notebook = Pluto.SessionActions.open(session, path; run_async = false)
try
    for cell in notebook.cells
        cell.errored && error("a cell of the notebook failed: $(cell.output.body[:msg])")
    end
    # Without the link to run it on a public server, which can't find the model
    write(page, Pluto.generate_html(notebook; offline_bundle = true,
                                    binder_url_js = "undefined"))
finally
    Pluto.SessionActions.shutdown(session, notebook)
end
println("Wrote $page")
