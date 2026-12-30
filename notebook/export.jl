# Runs the teaching notebook, and writes it as a web page that needs neither Julia nor the
# internet. The controls on it don't work. From the project's folder:
#
#     julia --project=notebook notebook/export.jl [page] [notebook]
#
# page is the file to write (notebook/teaching.html), and notebook the one to run.

using Pluto

const NOTICE = """
<p style="font-family: system-ui, sans-serif; max-width: 650px; margin: 1em 35px 0;
          border: 1px solid gray; border-radius: 6px; padding: 0.8em">
<b>The sliders don't work on this page.</b> It shows each lesson as it starts. To move the
sliders, <a href="https://github.com/mdouglaswilliams/SoftwareDevelopmentModel.jl#the-teaching-notebook">run
the notebook</a> on your computer.</p>
"""

page = get(ARGS, 1, joinpath(@__DIR__, "teaching.html"))
path = get(ARGS, 2, joinpath(@__DIR__, "teaching.jl"))

session = Pluto.ServerSession()
session.options.server.disable_writing_notebook_files = true
notebook = Pluto.SessionActions.open(session, path; run_async = false)
try
    for cell in notebook.cells
        cell.errored && error("a cell of the notebook failed: $(cell.output.body[:msg])")
    end
    # The page doesn't need to say which folder the notebook was in
    notebook.path = basename(path)
    # Without the link to run it on a public server, which can't find the model
    write(page, Pluto.generate_html(notebook; offline_bundle = true,
                                    binder_url_js = "undefined",
                                    preamble_html_js = repr(NOTICE)))
finally
    Pluto.SessionActions.shutdown(session, notebook)
end
println("Wrote $page")
