### A Pluto.jl notebook ###
# v1.1.2

using Markdown
using InteractiveUtils

# This Pluto notebook uses @bind for interactivity. When running this notebook outside of Pluto, the following 'mock version' of @bind gives bound variables a default value (instead of an error).
macro bind(def, element)
    #! format: off
    return quote
        local iv = try Base.loaded_modules[Base.PkgId(Base.UUID("6e696c72-6542-2067-7265-42206c756150"), "AbstractPlutoDingetjes")].Bonds.initial_value catch; b -> missing; end
        local el = $(esc(element))
        global $(esc(def)) = Core.applicable(Base.get, el) ? Base.get(el) : iv(el)
        el
    end
    #! format: on
end

# ╔═╡ 952b6930-0458-11f2-ac66-15978beed2c2
md"""
# Why are software projects late?

This notebook is a small laboratory. It has a model of an organization that develops software: projects arrive, ask for people, and wait if there aren't enough. You change something, and see what happens.

There are six short lessons. Each one has **controls** to move, a **chart** that follows them, and a **question** to try before you open the answer. You don't need to know any programming.

If the charts are still missing, wait a little. The first time takes a minute or two.
"""

# ╔═╡ 952f60d0-0458-11f2-96e8-53cf8e2794be
PlutoUI.TableOfContents(title = "Lessons")

# ╔═╡ 09942190-0459-11f2-8d55-9d7d938de574
md"""
## 1. One project

How much work is a project, and how long should it take? The model estimates both from the **lines of code**, with formulas that Barry Boehm made from real projects. It splits the project into five activities, one after the other. Each has its share of the work and of the time.

Work is measured in **person-months**: what one person does in a month. An activity's work divided by its time gives the number of people it needs, which is the number in each bar.
"""

# ╔═╡ 952f60d0-0458-11f2-8dae-ad039d98e7ea
md"""
Type of project: $(@bind project_type PlutoUI.Select([:applications => "Application", :utility => "Utility", :systems => "System software"]))

Lines of code: $(@bind lines_of_code PlutoUI.Slider([2_000, 5_000, 10_000, 20_000, 50_000, 100_000, 500_000]; default = 10_000, show_value = true))
"""

# ╔═╡ 952f60d0-0458-11f2-b3e4-b9ef48cba637
let
	project = L.make_project(:A, project_type, lines_of_code, 5)
	plan = L.activity_plan(project; min_utilization = 0)
	days = sum(a.ideal_days for a in plan)
	work = sum(a.needed * a.ideal_days for a in plan) / 20
	plan_chart(plan, "$(round(Int, work)) person-months of work, in $(round(Int, days)) working days")
end

# ╔═╡ 952f60d0-0458-11f2-9660-3199be195c97
md"""
**Question:** double the lines of code, from 10,000 to 20,000. Does the time double too?
"""

# ╔═╡ 952f60d0-0458-11f2-83d6-efddad54214e
PlutoUI.details("Show the answer", md"""
No. The work a little more than doubles, but the time grows by only about a third. The larger project gets more people instead.

Look at the numbers of people, though. Many of them aren't whole numbers, and nobody can assign 2.6 people. That is the next lesson.
""")

# ╔═╡ 952f60d0-0458-11f2-b53e-0bd3569e4b30
md"""
## 2. Late with unlimited staff

Suppose there are always enough people. Can a project still be late? In this model it can.

A project may only ask for whole people, and the organization doesn't like them to be idle. **Utilization** is the share of their time that people are busy. If one more person would bring it below the minimum, the project must do with fewer people, and takes longer.

This is the project from lesson 1. Grey is the time planned for each activity, and blue is the time it takes.
"""

# ╔═╡ 952f60d0-0458-11f2-add7-a79b27d36488
md"""
Minimum utilization: $(@bind min_utilization PlutoUI.Slider(0:0.05:1; default = 0.95, show_value = true))
"""

# ╔═╡ 952f60d0-0458-11f2-a3b8-5398fe9044e1
let
	project = L.make_project(:A, project_type, lines_of_code, 5)
	delay_chart(L.activity_plan(project; min_utilization))
end

# ╔═╡ 952f60d0-0458-11f2-81e7-77942842772d
md"""
**Question:** with 10,000 lines of code, architectural design has work for 2.6 people. Why does it take longer than planned? And what does it cost to be on time?
"""

# ╔═╡ 952f60d0-0458-11f2-ad37-25da883fd72f
PlutoUI.details("Show the answer", md"""
Three people would be busy for only 86% of their time. That is below the minimum of 95%, so the project asks for two. They need about 30% longer.

Move the minimum down to 0.85 and the design is on time, with three people. At 0.7 or lower every activity is on time. The cost is people who are partly idle, which is the choice that a manager has to make.
""")

# ╔═╡ 952f60d0-0458-11f2-9471-31098176d8c7
md"""
## 3. Competing for staff

Now two projects of 10,000 lines share the same project managers, who do the first activity, planning. Developers and testers are still unlimited.

A project's **criticality** says how much the organization depends on it: up to 5 is routine, up to 8 is important, and above that is critical. If there aren't enough people, a project in a higher category takes them from one in a lower category, even in the middle of the work.
"""

# ╔═╡ 952f60d0-0458-11f2-a3c5-394b5c2d5493
md"""
Project managers: $(@bind managers PlutoUI.Slider(1:3; default = 1, show_value = true))

Criticality of the first project: $(@bind criticality_1 PlutoUI.Slider(1:10; default = 1, show_value = true))

Criticality of the second project: $(@bind criticality_2 PlutoUI.Slider(1:10; default = 9, show_value = true))

The second project starts on day: $(@bind second_start PlutoUI.Slider(0:40; default = 5, show_value = true))
"""

# ╔═╡ 952f60d0-0458-11f2-85e0-5f51c9171eb2
let
	staffing = L.make_staffing(project_management = managers)
	timeline = L.staff_timeline(staffing; min_utilization = 0.95) do develop
		develop(L.make_project(:First, :applications, 10_000, criticality_1))
		develop(L.make_project(:Second, :applications, 10_000, criticality_2); at = second_start)
	end
	timeline_chart(timeline)
end

# ╔═╡ 952f60d0-0458-11f2-9e6b-adc63285d366
md"""
**Question:** when does the first project lose its manager, and what does the second project gain from that? Try to help the first project without hurting the second.
"""

# ╔═╡ d701a8b0-0458-11f2-ba40-613af773da3f
PlutoUI.details("Show the answer", md"""
It loses its manager on day 5, when the critical project starts, and waits for 32 days. The second project gains only 27: with equal criticality it would have waited that long for the first one to finish planning. So the delay hasn't gone away. It has moved to the project that matters less, and grown a little.

A second manager helps the first project without hurting the second. Nobody waits, and both are late only because of lesson 2.
""")

# ╔═╡ 952f60d0-0458-11f2-9bcc-5760ddfb9715
md"""
## Behind the scenes

The rest of the notebook loads the model and draws the charts. The numbers come from `lessons.jl`, and the model itself is in the `src` folder of the project.
"""

# ╔═╡ 952f60d0-0458-11f2-b2b6-4782c5a29eb2
begin
	import Pkg
	Pkg.activate(@__DIR__; io = devnull)
	using CairoMakie
	# Not `using`, as Makie has a Slider too
	import PlutoUI
	L = include(joinpath(@__DIR__, "lessons.jl"))
end;

# ╔═╡ 952f60d0-0458-11f2-b877-437539d61cd5
begin
	const BLUE, GREY = :steelblue, :gray75
	people(n) = n == 1 ? "1 person" : "$n people"
	readable(name) = uppercasefirst(replace(string(name), '_' => ' '))
	days_late(days) = days < 0.5 ? "on time" : "$(round(Int, days)) days late"
end;

# ╔═╡ 09942190-0459-11f2-92aa-95e0d5b1a1dc
"Draw the planned activities one after the other, with the people that each one needs."
function plan_chart(plan, title)
	figure = Figure(size = (700, 300))
	ax = Axis(figure[1, 1]; title, xlabel = "Working days", yreversed = true,
	          yticks = (1:length(plan), [readable(a.activity) for a in plan]))
	ends = cumsum(a.ideal_days for a in plan)
	for (i, a) in enumerate(plan)
		start = ends[i] - a.ideal_days
		barplot!(ax, [i], [ends[i]]; fillto = start, direction = :x, color = BLUE)
		text!(ax, start + a.ideal_days / 2, i; text = string(round(a.needed; digits = 1)),
		      align = (:center, :center), color = :white, fontsize = 13)
	end
	figure
end

# ╔═╡ 09942190-0459-11f2-862e-492e6506af0b
"Draw the planned and the actual time of each activity."
function delay_chart(plan)
	late = sum(a.actual_days - a.ideal_days for a in plan)
	figure = Figure(size = (700, 340))
	ax = Axis(figure[1, 1]; title = "The project is $(days_late(late))",
	          xlabel = "Working days", yreversed = true,
	          yticks = (1:length(plan), [readable(a.activity) for a in plan]))
	longest = maximum(a.actual_days for a in plan)
	for (i, a) in enumerate(plan)
		barplot!(ax, [i - 0.2, i + 0.2], [a.ideal_days, a.actual_days]; direction = :x,
		         width = 0.38, color = [GREY, BLUE])
		text!(ax, a.actual_days + longest / 60, i + 0.2; fontsize = 13,
		      text = "$(people(a.staff)) (needs $(round(a.needed; digits = 1)))",
		      align = (:left, :center))
	end
	xlims!(ax, 0, 1.5 * longest)
	figure
end

# ╔═╡ 952f60d0-0458-11f2-98d6-956da75c9432
"Draw the staff of each project over time, with grey where it waits for people."
function timeline_chart((; segments, result))
	figure = Figure(size = (700, 420))
	most = maximum(s.staff for s in segments)
	axes = map(enumerate(result.projects)) do (i, project)
		ax = Axis(figure[i, 1]; ylabel = "People", yticks = 0:max(1, most),
		          title = "$(project.name) project, $(project.category.name): " *
		                  days_late(project.cum_delay))
		for s in segments
			s.project == project.name || continue
			if s.staff == 0
				vspan!(ax, s.from, s.to; color = GREY)
				text!(ax, (s.from + s.to) / 2, most / 2; text = "waiting",
				      align = (:center, :center), fontsize = 13)
			else
				poly!(ax, Rect2(s.from, 0, s.to - s.from, s.staff); color = BLUE,
				      strokecolor = :white, strokewidth = 1)
			end
		end
		ylims!(ax, 0, most + 0.5)
		ax
	end
	axes[end].xlabel = "Working days"
	linkxaxes!(axes...)
	figure
end

# ╔═╡ Cell order:
# ╟─952b6930-0458-11f2-ac66-15978beed2c2
# ╟─952f60d0-0458-11f2-96e8-53cf8e2794be
# ╟─09942190-0459-11f2-8d55-9d7d938de574
# ╟─952f60d0-0458-11f2-8dae-ad039d98e7ea
# ╟─952f60d0-0458-11f2-b3e4-b9ef48cba637
# ╟─952f60d0-0458-11f2-9660-3199be195c97
# ╟─952f60d0-0458-11f2-83d6-efddad54214e
# ╟─952f60d0-0458-11f2-b53e-0bd3569e4b30
# ╟─952f60d0-0458-11f2-add7-a79b27d36488
# ╟─952f60d0-0458-11f2-a3b8-5398fe9044e1
# ╟─952f60d0-0458-11f2-81e7-77942842772d
# ╟─952f60d0-0458-11f2-ad37-25da883fd72f
# ╟─952f60d0-0458-11f2-9471-31098176d8c7
# ╟─952f60d0-0458-11f2-a3c5-394b5c2d5493
# ╟─952f60d0-0458-11f2-85e0-5f51c9171eb2
# ╟─952f60d0-0458-11f2-9e6b-adc63285d366
# ╟─d701a8b0-0458-11f2-ba40-613af773da3f
# ╟─952f60d0-0458-11f2-9bcc-5760ddfb9715
# ╠═952f60d0-0458-11f2-b2b6-4782c5a29eb2
# ╠═952f60d0-0458-11f2-b877-437539d61cd5
# ╠═09942190-0459-11f2-92aa-95e0d5b1a1dc
# ╠═09942190-0459-11f2-862e-492e6506af0b
# ╠═952f60d0-0458-11f2-98d6-956da75c9432
