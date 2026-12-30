### A Pluto.jl notebook ###
# v1.1.2

#> [frontmatter]
#> title = "Why are software projects late?"
#> description = "Six short lessons with a model of an organization that develops software"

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

# ╔═╡ 952f60d0-0458-11f2-b2b6-4782c5a29eb2
begin
	import Pkg
	Pkg.activate(@__DIR__; io = devnull)
	using CairoMakie
	# Not `using`, as Makie has a Slider too
	import PlutoUI
	L = include(joinpath(@__DIR__, "lessons.jl"))
end;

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

# ╔═╡ 952f60d0-0458-11f2-9660-3199be195c97
md"""
**Question:** double the lines of code, from 10,000 to 20,000. Does the time double too?
"""

# ╔═╡ 952f60d0-0458-11f2-83d6-efddad54214e
PlutoUI.details("Show the answer", md"""
No. The work a little more than doubles, but the time grows by only about a third. The larger project gets more people instead.

Look at the numbers of people, though. Many of them aren't whole numbers, and nobody can assign 2.6 people. That is the next lesson.
""")

# ╔═╡ 545e4302-045d-11f2-b6ce-f961d7557052
md"""
## 2. Late with unlimited staff

Suppose there are always enough people. Can a project still be late? In this model it can.

A project may only ask for whole people, and the organization doesn't like them to be idle. **Utilization** is the share of their time that people are busy. If one more person would bring it below the minimum, the project must do with fewer people, and takes longer.

This is the project from lesson 1, so set that back to an application of 10,000 lines. Grey is the time planned for each activity, and blue is the time it takes.
"""

# ╔═╡ 952f60d0-0458-11f2-add7-a79b27d36488
md"""
Minimum utilization: $(@bind min_utilization PlutoUI.Slider(0:0.05:1; default = 0.95, show_value = true))
"""

# ╔═╡ 952f60d0-0458-11f2-81e7-77942842772d
md"""
**Question:** with 10,000 lines of code, architectural design has work for 2.6 people. Why does it take longer than planned? And what does it cost to be on time?
"""

# ╔═╡ 952f60d0-0458-11f2-ad37-25da883fd72f
PlutoUI.details("Show the answer", md"""
Three people would be busy for only 86% of their time. That is below the minimum of 95%, so the project asks for two. They need about 30% longer.

Move the minimum down to 0.85 and the design is on time, with three people. At 0.7 or lower every activity is on time. The cost is people who are partly idle, which is the choice that a manager has to make.
""")

# ╔═╡ 78ba5bb0-045f-11f2-a27f-a514fde27648
md"""
## 3. Competing for staff

Now two projects of 10,000 lines share the same project managers, who do the first activity, planning. Developers and testers are still unlimited. From here on, the minimum utilization is always 0.95.

A project's **criticality** says how much the organization depends on it: up to 5 is routine, up to 8 is important, and above that is critical. If there aren't enough people, a project in a higher category takes them from one in a lower category, even in the middle of the work. The chart is grey where a project waits.
"""

# ╔═╡ 952f60d0-0458-11f2-a3c5-394b5c2d5493
md"""
Project managers: $(@bind managers PlutoUI.Slider(1:3; default = 1, show_value = true))

Criticality of the first project: $(@bind criticality_1 PlutoUI.Slider(1:10; default = 1, show_value = true))

Criticality of the second project: $(@bind criticality_2 PlutoUI.Slider(1:10; default = 9, show_value = true))

The second project starts on day: $(@bind second_start PlutoUI.Slider(0:40; default = 5, show_value = true))
"""

# ╔═╡ 952f60d0-0458-11f2-9e6b-adc63285d366
md"""
**Question:** when does the first project lose its manager, and what does the second project gain from that? Try to help the first project without hurting the second.
"""

# ╔═╡ d701a8b0-0458-11f2-ba40-613af773da3f
PlutoUI.details("Show the answer", md"""
It loses its manager on day 5, when the critical project starts, and waits for 32 days. The second project gains only 27: with equal criticality it would have waited that long for the first one to finish planning. So the delay hasn't gone away. It has moved to the project that matters less, and grown a little.

A second manager helps the first project without hurting the second. Nobody waits, and both are late only because of lesson 2.
""")

# ╔═╡ 545e4302-045d-11f2-87f4-67f7a198e644
md"""
## 4. A whole organization

Now random projects arrive, about one every ten days, and every area has a limited number of people. Most projects are small, but a few are enormous.

The charts show how many people of each area are working. The dashed line is all of them: when an area reaches it, nobody is free, and projects wait. (If the line is missing, the area never comes near it.) Each **run** is another random list of projects.

A project's **delay** is the time that its activities take beyond their plan, including the time they wait for people.
"""

# ╔═╡ 978bd1f0-0459-11f2-9456-d3aac4865ed6
md"""
Projects: $(@bind projects PlutoUI.Slider(10:10:100; default = 50, show_value = true))

Run: $(@bind run_number PlutoUI.Slider(0:20; default = 3, show_value = true))

Project managers: $(@bind org_management PlutoUI.Slider(20:20:400; default = 100, show_value = true))

Developers: $(@bind org_development PlutoUI.Slider(100:100:2_000; default = 500, show_value = true))

Testers: $(@bind org_testing PlutoUI.Slider(50:50:1_000; default = 250, show_value = true))
"""

# ╔═╡ 978bd1f0-0459-11f2-8677-bfd0f031b2b4
md"""
**Question:** which area is the bottleneck in run 3, the one that holds up the projects most? Double its people. Which area would you help next?
"""

# ╔═╡ 545e4302-045d-11f2-80d2-07f31de4dded
PlutoUI.details("Show the answer", md"""
It is development. With 1,000 developers instead of 500, the mean delay falls from 1,729 days to 359. Doubling the managers or the testers instead leaves it above 1,400.

The next step is a surprise. Now the testers are the ones who are most often all busy, but doubling them only brings the delay down to 343 days. Doubling the managers brings it to 180. What counts isn't how busy people are, but how long projects wait for them: about 325 of the 359 days of delay were in planning.
""")

# ╔═╡ 978bd1f0-0459-11f2-ba4c-9bdd82213b6e
md"""
## 5. Chance

In lesson 4, the result depended a lot on the run. So how far can you trust one run, or ten?

Here every run has 20 projects, 200 managers, 1,000 developers and 500 testers. Only the random projects differ. The left chart shows the mean delay of the projects in each run. The right one shows the average of all the runs so far.
"""

# ╔═╡ 978bd1f0-0459-11f2-8726-adea94dc7c52
md"""
Runs: $(@bind runs PlutoUI.Slider(1:100; default = 1, show_value = true))
"""

# ╔═╡ 978bd1f0-0459-11f2-9793-873ba4a806b1
md"""
**Question:** move the slider slowly from 1 to 100. After how many runs does the average settle down?
"""

# ╔═╡ 978bd1f0-0459-11f2-bc0d-b96c5da3eacb
PlutoUI.details("Show the answer", md"""
It doesn't, not in 100 runs. After four runs the average is 17 days, and after the fifth it is 165. At 50 runs it is down to 44, and at 100 it is back up to 102.

In 90 of the 100 runs the mean delay is under 30 days. In a few, one enormous project takes everyone, and the delay is hundreds or even thousands of days. Those few runs decide the average. So the average alone hides what usually happens, and a handful of runs can hide what sometimes happens.
""")

# ╔═╡ 978bd1f0-0459-11f2-89c4-6b098f935179
md"""
## 6. Your turn

Choose the staff of the organization. It has to do the first ten runs of lesson 5, of 20 projects each, with a mean delay of **200 days or less**. Use as few people as you can.
"""

# ╔═╡ 978bd1f0-0459-11f2-a41e-cb419e77f988
md"""
Project managers: $(@bind my_management PlutoUI.Slider(20:20:400; default = 100, show_value = true))

Developers: $(@bind my_development PlutoUI.Slider(100:100:2_000; default = 500, show_value = true))

Testers: $(@bind my_testing PlutoUI.Slider(50:50:1_000; default = 250, show_value = true))
"""

# ╔═╡ 545e4302-045d-11f2-9b2a-6b0ba3a5d509
PlutoUI.details("Show a good answer", md"""
180 managers, 900 developers and 250 testers do it, with 1,330 people and a mean delay of 192 days. No other position of these sliders does it with that few.

Most of the delay comes from two of the ten runs, as lesson 5 would lead you to expect. Is it worth hiring for them? That question has no answer in the model.
""")

# ╔═╡ 545e4302-045d-11f2-8912-15d4df350b0e
md"""
## Behind the scenes

The rest of the notebook loads the model and draws the charts. The numbers come from `lessons.jl`, and the model itself is in the `src` folder of the project.

The numbers in the answers were made with Julia 1.13. A later version may draw other random projects, and then the charts of lessons 4 to 6 won't match them exactly.
"""

# ╔═╡ ca627fc0-0459-11f2-ba91-6f92f672f613
begin
	const BLUE, GREY = :steelblue, :gray75
	people(n) = n == 1 ? "1 person" : "$n people"
	readable(name) = uppercasefirst(replace(string(name), '_' => ' '))
	# Numbers on the axes: 10000 rather than 1×10⁴, and nothing at fractions
	whole(values) = [isinteger(v) ? string(Int(v)) : "" for v in values]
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

# ╔═╡ 952f60d0-0458-11f2-b3e4-b9ef48cba637
let
	project = L.make_project(:A, project_type, lines_of_code, 5)
	plan = L.activity_plan(project; min_utilization = 0)
	days = sum(a.ideal_days for a in plan)
	work = sum(a.needed * a.ideal_days for a in plan) / 20
	plan_chart(plan, "$(round(Int, work)) person-months of work, in $(round(Int, days)) working days")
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

# ╔═╡ 952f60d0-0458-11f2-a3b8-5398fe9044e1
let
	project = L.make_project(:A, project_type, lines_of_code, 5)
	delay_chart(L.activity_plan(project; min_utilization))
end

# ╔═╡ 78ba5bb0-045f-11f2-9172-b3dbec28e7f4
"Draw the staff of each project over time, with grey where it waits for people."
function timeline_chart((; segments, result))
	figure = Figure(size = (700, 420))
	most = maximum(s.staff for s in segments)
	# The shortest wait that the word fits in
	room = 0.09 * maximum(s.to for s in segments)
	axes = map(enumerate(result.projects)) do (i, project)
		ax = Axis(figure[i, 1]; ylabel = "People", yticks = 0:max(1, most),
		          title = "$(project.name) project, $(project.category.name): " *
		                  days_late(project.cum_delay))
		for s in segments
			s.project == project.name || continue
			if s.staff == 0
				vspan!(ax, s.from, s.to; color = GREY)
				s.to - s.from < room ||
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

# ╔═╡ 952f60d0-0458-11f2-85e0-5f51c9171eb2
let
	staffing = L.make_staffing(project_management = managers)
	timeline = L.staff_timeline(staffing; min_utilization = 0.95) do develop
		develop(L.make_project(:First, :applications, 10_000, criticality_1))
		develop(L.make_project(:Second, :applications, 10_000, criticality_2); at = second_start)
	end
	timeline_chart(timeline)
end

# ╔═╡ ca627fc0-0459-11f2-afa3-ed8d63c3adbf
"Draw the staff at work in each area over time, and the delays of the projects."
function organization_chart(data, limits)
	figure = Figure(size = (700, 760))
	axes = map(enumerate(L.GUI_AREAS)) do (i, area)
		history = data.histories[i]
		full = round(Int, 100 * L.share_full(history, limits[i]))
		ax = Axis(figure[i, 1]; ylabel = "People", xtickformat = whole, ytickformat = whole,
		          title = "$(L.AREA_TITLES[area]): nobody free $full% of the time")
		stairs!(ax, history.times, history.values; step = :post, color = BLUE)
		hlines!(ax, limits[i]; color = :firebrick, linestyle = :dash,
		        yautolimits = limits[i] <= 1.5 * maximum(history.values))
		ax
	end
	axes[end].xlabel = "Working days"
	linkxaxes!(axes...)
	average = sum(data.delays) / length(data.delays)
	ax = Axis(figure[4, 1]; xlabel = "Delay, in working days", ylabel = "Projects",
	          xtickformat = whole, ytickformat = whole,
	          title = "Mean project delay: $(round(Int, average)) days")
	hist!(ax, data.delays; bins = L.bin_edges(data.delays), color = BLUE)
	figure
end

# ╔═╡ 978bd1f0-0459-11f2-bc39-0be19b8c5074
let
	limits = (org_management, org_development, org_testing)
	staffing = L.make_staffing(project_management = org_management,
	                           development = org_development, testing = org_testing)
	organization_chart(L.run_data(projects, run_number, staffing, 0.95), limits)
end

# ╔═╡ ca627fc0-0459-11f2-b41b-134dfc884cdd
"Draw the mean delay in each run, and the average of the runs so far."
function chance_chart(delays)
	figure = Figure(size = (700, 320))
	left = Axis(figure[1, 1]; title = "Each run", xlabel = "Mean delay, in working days",
	            ylabel = "Runs", xtickformat = whole, ytickformat = whole)
	hist!(left, delays; bins = L.bin_edges([0.0; delays]), color = BLUE)
	averages = cumsum(delays) ./ eachindex(delays)
	right = Axis(figure[1, 2]; title = "Average so far: $(round(Int, averages[end])) days",
	             xlabel = "Runs", ylabel = "Working days", xtickformat = whole)
	scatterlines!(right, averages; color = BLUE, markersize = 6)
	limits!(right, 0, max(10, length(delays)) + 1, 0, 1.1 * maximum(averages))
	figure
end

# ╔═╡ 978bd1f0-0459-11f2-a5ef-bd420aafef62
let
	staffing = L.make_staffing(project_management = 200, development = 1_000, testing = 500)
	chance_chart(L.many_runs(20, runs, staffing).mean_delays)
end

# ╔═╡ 978bd1f0-0459-11f2-8928-979486f76a0b
my_result = let
	staffing = L.make_staffing(project_management = my_management,
	                           development = my_development, testing = my_testing)
	delays = L.many_runs(20, 10, staffing).mean_delays
	mean_delay = sum(delays) / length(delays)
	(; people = L.total_staff(staffing), mean_delay, met = mean_delay <= 200)
end;

# ╔═╡ 978bd1f0-0459-11f2-a306-1d0993b9f808
"Say whether the target of the exercise is met."
function exercise_message((; people, mean_delay, met))
	delay = round(Int, mean_delay)
	Markdown.parse(met ? "**Target met with $people people.** The mean delay is $delay days." :
	                     "**Not yet.** With $people people the mean delay is $delay days, " *
	                     "and the target is 200.")
end

# ╔═╡ 978bd1f0-0459-11f2-90eb-9db95f91cee8
exercise_message(my_result)

# ╔═╡ Cell order:
# ╟─952b6930-0458-11f2-ac66-15978beed2c2
# ╟─952f60d0-0458-11f2-96e8-53cf8e2794be
# ╟─09942190-0459-11f2-8d55-9d7d938de574
# ╟─952f60d0-0458-11f2-8dae-ad039d98e7ea
# ╟─952f60d0-0458-11f2-b3e4-b9ef48cba637
# ╟─952f60d0-0458-11f2-9660-3199be195c97
# ╟─952f60d0-0458-11f2-83d6-efddad54214e
# ╟─545e4302-045d-11f2-b6ce-f961d7557052
# ╟─952f60d0-0458-11f2-add7-a79b27d36488
# ╟─952f60d0-0458-11f2-a3b8-5398fe9044e1
# ╟─952f60d0-0458-11f2-81e7-77942842772d
# ╟─952f60d0-0458-11f2-ad37-25da883fd72f
# ╟─78ba5bb0-045f-11f2-a27f-a514fde27648
# ╟─952f60d0-0458-11f2-a3c5-394b5c2d5493
# ╟─952f60d0-0458-11f2-85e0-5f51c9171eb2
# ╟─952f60d0-0458-11f2-9e6b-adc63285d366
# ╟─d701a8b0-0458-11f2-ba40-613af773da3f
# ╟─545e4302-045d-11f2-87f4-67f7a198e644
# ╟─978bd1f0-0459-11f2-9456-d3aac4865ed6
# ╟─978bd1f0-0459-11f2-bc39-0be19b8c5074
# ╟─978bd1f0-0459-11f2-8677-bfd0f031b2b4
# ╟─545e4302-045d-11f2-80d2-07f31de4dded
# ╟─978bd1f0-0459-11f2-ba4c-9bdd82213b6e
# ╟─978bd1f0-0459-11f2-8726-adea94dc7c52
# ╟─978bd1f0-0459-11f2-a5ef-bd420aafef62
# ╟─978bd1f0-0459-11f2-9793-873ba4a806b1
# ╟─978bd1f0-0459-11f2-bc0d-b96c5da3eacb
# ╟─978bd1f0-0459-11f2-89c4-6b098f935179
# ╟─978bd1f0-0459-11f2-a41e-cb419e77f988
# ╟─978bd1f0-0459-11f2-90eb-9db95f91cee8
# ╟─545e4302-045d-11f2-9b2a-6b0ba3a5d509
# ╟─545e4302-045d-11f2-8912-15d4df350b0e
# ╠═952f60d0-0458-11f2-b2b6-4782c5a29eb2
# ╠═ca627fc0-0459-11f2-ba91-6f92f672f613
# ╠═09942190-0459-11f2-92aa-95e0d5b1a1dc
# ╠═09942190-0459-11f2-862e-492e6506af0b
# ╠═78ba5bb0-045f-11f2-9172-b3dbec28e7f4
# ╠═ca627fc0-0459-11f2-afa3-ed8d63c3adbf
# ╠═ca627fc0-0459-11f2-b41b-134dfc884cdd
# ╠═978bd1f0-0459-11f2-8928-979486f76a0b
# ╠═978bd1f0-0459-11f2-a306-1d0993b9f808
