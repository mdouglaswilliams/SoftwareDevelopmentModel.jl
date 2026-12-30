# Opens the window of the software development model. From the project's folder:
#
#     julia --project=gui gui/gui.jl
#
# It ends when the window is closed.

include("window.jl")

println("Starting the worker processes")
runner = Runner()
try
    window = show_window(runner)
    wait(window.screen)
finally
    close(runner)
end
