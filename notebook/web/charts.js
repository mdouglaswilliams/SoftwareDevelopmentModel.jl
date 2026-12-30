// The charts of the lessons, for the web page of the teaching notebook. They look like those that
// notebook/teaching.jl draws with Makie, with the same titles. Each is laid out for the width it is
// given, so that its text has the same size on a phone.
"use strict"

const Lessons = (() => {

const { activityPlan, mean, meanDelay, runData, shareFull, simulate } =
    typeof Model === "undefined" ? require("./model.js") : Model

const BLUE = "#4682b4", GREY = "#bfbfbf", RED = "#b22222"
const MIN_UTILIZATION = 0.95
const WIDTH = 700                   // of the charts, where there is room

// ---- Text ----

// Round as Julia does: a half goes to the even number
function round(x) {
    const up = Math.round(x)
    return Math.abs(x % 1) === 0.5 && up % 2 !== 0 ? up - 1 : up
}

const oneDigit = x => (round(x * 10) / 10).toFixed(1)
const people = n => n === 1 ? "1 person" : `${n} people`
const daysLate = days => days < 0.5 ? "on time" : `${round(days)} days late`

function readable(name) {
    const words = name.replaceAll("_", " ")
    return words[0].toUpperCase() + words.slice(1)
}

// ---- Drawing ----

const isNarrow = width => width < 600
// The place of the first chart, below its title, which can need two lines on a narrow page
const topOf = width => isNarrow(width) ? 48 : 34

const px = x => String(Math.round(x * 100) / 100)

// Text around a place, with a line for each part between newlines
const text = (x, y, content, { anchor = "middle", color = "black", size = 13, extra = "" } = {}) =>
    content.split("\n").map((line, i, lines) =>
        `<text x="${px(x)}" y="${px(y + (i - (lines.length - 1) / 2) * 1.2 * size)}" ` +
        `text-anchor="${anchor}" dominant-baseline="central" fill="${color}" ` +
        `font-size="${size}" ${extra}>${line}</text>`).join("")

// About how wide a text is
const widthOf = (content, size = 13) => 0.56 * size * content.length

const rectangle = (x1, y1, x2, y2, color, extra = "") =>
    `<rect x="${px(Math.min(x1, x2))}" y="${px(Math.min(y1, y2))}" ` +
    `width="${px(Math.abs(x2 - x1))}" height="${px(Math.abs(y2 - y1))}" fill="${color}" ${extra}/>`

const path = (points, extra) =>
    `<path d="M${points.map(([x, y]) => `${px(x)} ${px(y)}`).join("L")}" fill="none" ${extra}/>`

// Round numbers from low to high, about `count` of them
function ticks(low, high, count, whole = false) {
    const rough = (high - low) / count
    const power = 10 ** Math.floor(Math.log10(rough))
    let step = power * [1, 2, 5, 10].find(m => m * power >= rough * 0.999)
    if (whole) step = Math.max(1, step)
    const list = []
    for (let i = Math.ceil(low / step); i * step <= high * (1 + 1e-9); i++)
        list.push([i * step, String(Number((i * step).toPrecision(12)))])
    return list
}

// Draw axes in the box from (left, top) to (right, bottom), and in them draw(x, y), where x and y
// give the place of a value. Ticks are [value, label] pairs, and limits [first, last] values.
// `across` is the width of the page if it is narrow, and the title can use all of it.
function axes({ box: [left, top, right, bottom], title, xLabel, yLabel, xLimits, yLimits,
                yTicks, across = 0, wide = false }, draw) {
    const x = v => left + (v - xLimits[0]) / (xLimits[1] - xLimits[0]) * (right - left)
    const y = v => bottom - (v - yLimits[0]) / (yLimits[1] - yLimits[0]) * (bottom - top)
    const xTicks = ticks(...xLimits, Math.min(6, (right - left) / 55))
    const parts = []
    const heading = { size: 14, extra: 'font-weight="bold" class="title"' }
    if (across && widthOf(title, 15) > across) {
        // In two lines, after the last comma or colon
        const lines = title.replace(/^(.*[,:]) /, "$1\n")
        parts.push(text(across / 2, top - 22, lines, heading))
    } else {
        parts.push(text(across ? across / 2 : (left + right) / 2, top - 14, title, heading))
    }
    for (const [value] of xTicks)
        parts.push(path([[x(value), top], [x(value), bottom]], 'stroke="#ebebeb"'))
    for (const [value] of yTicks)
        parts.push(path([[left, y(value)], [right, y(value)]], 'stroke="#ebebeb"'))
    parts.push(draw(x, y))
    parts.push(rectangle(left, top, right, bottom, "none", 'stroke="black"'))
    for (const [value, label] of xTicks) parts.push(text(x(value), bottom + 14, label))
    for (const [value, label] of yTicks)
        parts.push(text(left - 8, y(value), label, { anchor: "end" }))
    if (xLabel) parts.push(text((left + right) / 2, bottom + 35, xLabel, { size: 14 }))
    if (yLabel) {
        const place = left - (wide ? 58 : 46), middle = (top + bottom) / 2
        parts.push(text(place, middle, yLabel,
                        { size: 14, extra: `transform="rotate(-90 ${place} ${px(middle)})"` }))
    }
    return `<g data-title="${title}">${parts.join("")}</g>`
}

function figure(width, height, parts) {
    const drawing = parts.join("")
    const titles = [...drawing.matchAll(/data-title="([^"]*)"/g)].map(m => m[1])
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" ` +
        `width="${width}" role="img" aria-label="${titles.join(". ")}" ` +
        `font-family="Helvetica, Arial, sans-serif" ` +
        `style="display: block; max-width: 100%; height: auto; background: white">` +
        `${drawing}</svg>`
}

// The names of the activities, from the top down
const activityTicks = (plan, narrow) => plan.map((a, i) =>
    [-i, narrow ? readable(a.activity).replace(/ (\S+)$/, "\n$1") : readable(a.activity)])

// The edges of the bins, as bin_edges in gui/results.jl gives them
function binEdges(values, bins = 30) {
    const low = Math.min(...values), high = Math.max(...values)
    const width = high > low ? (high - low) * 1.001 : 1
    return Array.from({ length: bins + 1 }, (_, i) => low + width * i / bins)
}

function histogram(values, edges, options) {
    const counts = edges.slice(1).map((edge, i) =>
        values.filter(v => v >= edges[i] && v < edge).length)
    const last = edges.length - 1
    const margin = 0.03 * (edges[last] - edges[0])
    const most = 1.05 * Math.max(...counts)
    return axes({ ...options, xLimits: [edges[0] - margin, edges[last] + margin],
                  yLimits: [0, most], yTicks: ticks(0, most, 4, true) },
                (x, y) => counts.map((n, i) => n === 0 ? "" :
                    rectangle(x(edges[i]), y(0), x(edges[i + 1]), y(n), BLUE)).join(""))
}

// ---- The lessons ----

function planChart(plan, width) {
    const days = plan.reduce((sum, a) => sum + a.idealDays, 0)
    const work = plan.reduce((sum, a) => sum + a.needed * a.idealDays, 0) / 20
    const narrow = isNarrow(width), top = topOf(width)
    return figure(width, top + 266, [axes({
        box: [narrow ? 104 : 190, top, width - 16, top + 212], across: narrow && width,
        title: `${round(work)} person-months of work, in ${round(days)} working days`,
        xLabel: "Working days", xLimits: [0, 1.04 * days],
        yLimits: [-plan.length + 0.4, 0.6], yTicks: activityTicks(plan, narrow),
    }, (x, y) => {
        let start = 0
        return plan.map((a, i) => {
            const end = start + a.idealDays
            const needed = oneDigit(a.needed)
            // The number is in the bar if it fits, and else next to it
            const bar = rectangle(x(start), y(-i - 0.4), x(end), y(-i + 0.4), BLUE) +
                (x(end) - x(start) > widthOf(needed) + 2 ?
                    text((x(start) + x(end)) / 2, y(-i), needed, { color: "white" }) :
                    text(x(end) + 4, y(-i), needed, { anchor: "start" }))
            start = end
            return bar
        }).join("")
    })])
}

function delayChart(plan, width) {
    const late = plan.reduce((sum, a) => sum + a.actualDays - a.idealDays, 0)
    const longest = Math.max(...plan.map(a => a.actualDays))
    const narrow = isNarrow(width), top = topOf(width)
    const left = narrow ? 104 : 190, right = width - 16
    const labels = plan.map(a =>
        `${narrow ? a.staff : people(a.staff)} (needs ${oneDigit(a.needed)})`)
    // The labels are to the right of the longest bar
    const room = 12 + Math.max(...labels.map(label => widthOf(label)))
    const scale = Math.max(1.5, (right - left) / (right - left - room))
    return figure(width, top + 306, [axes({
        box: [left, top, right, top + 252], across: narrow && width,
        title: `The project is ${daysLate(late)}`,
        xLabel: "Working days", xLimits: [0, scale * longest],
        yLimits: [-plan.length + 0.4, 0.6], yTicks: activityTicks(plan, narrow),
    }, (x, y) => plan.map((a, i) =>
        rectangle(x(0), y(-i + 0.39), x(a.idealDays), y(-i + 0.01), GREY) +
        rectangle(x(0), y(-i - 0.01), x(a.actualDays), y(-i - 0.39), BLUE) +
        text(x(a.actualDays) + 6, y(-i - 0.2), labels[i], { anchor: "start" })
    ).join(""))])
}

function timelineChart(projects, { segments, delays }, width) {
    const most = Math.max(...segments.map(s => s.staff))
    const end = Math.max(...segments.map(s => s.to))
    const step = Math.max(1, Math.ceil(most / 6))
    const yTicks = []
    for (let n = 0; n <= Math.max(1, most); n += step) yTicks.push([n, String(n)])
    const top = topOf(width), next = isNarrow(width) ? 206 : 190
    return figure(width, top + next + 196, projects.map(({ name, category }, i) => axes({
        box: [60, top + next * i, width - 16, top + 140 + next * i],
        across: isNarrow(width) && width,
        title: `${name} project, ${category}: ${daysLate(delays[i])}`,
        xLabel: i === projects.length - 1 ? "Working days" : "", yLabel: "People",
        xLimits: [0, 1.03 * end], yLimits: [0, most + 0.5], yTicks,
    }, (x, y) => segments.filter(s => s.project === name).map(s => s.staff === 0 ?
        rectangle(x(s.from), y(0), x(s.to), y(most + 0.5), GREY) +
            (x(s.to) - x(s.from) < widthOf("waiting") ? "" : text((x(s.from) + x(s.to)) / 2, y(most / 2), "waiting")) :
        rectangle(x(s.from), y(0), x(s.to), y(s.staff), BLUE, 'stroke="white"')
    ).join(""))))
}

const AREA_TITLES = ["Project management", "Development", "Testing"]

function organizationChart({ delays, histories }, limits, width) {
    const across = isNarrow(width) && width
    const top = topOf(width), step = across ? 194 : 178
    const end = histories[0].times[histories[0].times.length - 1]
    const charts = histories.map((history, i) => {
        const { times, values } = history
        const limit = limits[i], most = Math.max(...values)
        const showLimit = limit <= 1.5 * most
        const highest = 1.06 * Math.max(1, most, showLimit ? limit : 0)
        const full = round(100 * shareFull(history, limit))
        return axes({
            box: [74, top + step * i, width - 16, top + 126 + step * i], across,
            title: `${AREA_TITLES[i]}: nobody free ${full}% of the time`,
            xLabel: i === 2 ? "Working days" : "", yLabel: "People", wide: true,
            xLimits: [0, 1.03 * end], yLimits: [0, highest],
            yTicks: ticks(0, highest, 4, true),
        }, (x, y) => {
            const points = [[x(0), y(values[0])]]
            for (let k = 1; k < times.length; k++)
                points.push([x(times[k]), y(values[k - 1])], [x(times[k]), y(values[k])])
            return path(points, `stroke="${BLUE}" stroke-width="1.5"`) + (showLimit ?
                path([[x(0), y(limit)], [x(1.03 * end), y(limit)]],
                     `stroke="${RED}" stroke-width="1.5" stroke-dasharray="6 4"`) : "")
        })
    })
    const last = top + 3 * step + 32
    return figure(width, last + 180, [...charts, histogram(delays, binEdges(delays), {
        box: [74, last, width - 16, last + 126], across, title: `Mean project delay: ${round(mean(delays))} days`,
        xLabel: "Delay, in working days", yLabel: "Projects", wide: true })])
}

function chanceChart(delays, width) {
    let total = 0
    const averages = delays.map((delay, i) => (total += delay) / (i + 1))
    const last = Math.max(10, delays.length) + 1
    const top = 1.1 * Math.max(...averages) || 1
    // Next to each other, or on a narrow page below each other
    const across = isNarrow(width) && width
    const top1 = topOf(width), top2 = across ? top1 + 320 : top1
    const middle = Math.round(width / 2)
    return figure(width, top2 + 286, [
        histogram(delays, binEdges([0, ...delays]), {
            box: [56, top1, across ? width - 16 : middle - 14, top1 + 232], across, title: "Each run", yLabel: "Runs",
            xLabel: "Mean delay, in working days" }),
        axes({
            box: [across ? 56 : middle + 66, top2, width - 16, top2 + 232], across,
            title: `Average so far: ${round(averages[averages.length - 1])} days`,
            xLabel: "Runs", yLabel: "Working days",
            xLimits: [0, last], yLimits: [0, top], yTicks: ticks(0, top, 5),
        }, (x, y) => {
            const points = averages.map((average, i) => [x(i + 1), y(average)])
            return path(points, `stroke="${BLUE}" stroke-width="1.5"`) + points.map(([cx, cy]) =>
                `<circle cx="${px(cx)}" cy="${px(cy)}" r="2.5" fill="${BLUE}"/>`).join("")
        }),
    ])
}

function exerciseMessage(staff, delay) {
    const total = people(staff.reduce((a, b) => a + b)), days = round(delay)
    return '<div class="markdown" aria-live="polite"><p>' + (delay <= 200 ?
        `<strong>Target met with ${total}.</strong> The mean delay is ${days} days.` :
        `<strong>Not yet.</strong> With ${total} the mean delay is ${days} days, ` +
        "and the target is 200.") + "</p></div>"
}

function category(criticality) {
    const number = criticality <= 5 ? 0 : criticality <= 8 ? 1 : 2
    return { number, name: ["routine", "important", "critical"][number] }
}

// Lesson 5 always has the same staff, so each of its runs is done only once
const chanceDelays = new Map()
function chanceDelay(run, data) {
    if (!chanceDelays.has(run))
        chanceDelays.set(run, meanDelay(data.chance[run], [200, 1000, 500], MIN_UTILIZATION))
    return chanceDelays.get(run)
}

// Each lesson has the names of its controls, and draw(values, data, width), which returns the HTML
// of its result for the values of the controls and the random projects, in a page of that width
return [
    { controls: ["project_type", "lines_of_code"],
      draw: (v, _, width = WIDTH) =>
          planChart(activityPlan(v.project_type, v.lines_of_code, 0), width) },
    { controls: ["project_type", "lines_of_code", "min_utilization"],
      draw: (v, _, width = WIDTH) => delayChart(
          activityPlan(v.project_type, v.lines_of_code, v.min_utilization), width) },
    { controls: ["managers", "criticality_1", "criticality_2", "second_start"],
      draw: (v, _, width = WIDTH) => {
          const first = category(v.criticality_1), second = category(v.criticality_2)
          return timelineChart(
              [{ name: "First", category: first.name }, { name: "Second", category: second.name }],
              simulate([["First", 0, 10000, first.number, 0],
                        ["Second", 0, 10000, second.number, v.second_start]],
                       [v.managers, Infinity, Infinity], MIN_UTILIZATION), width)
      } },
    { controls: ["projects", "run_number", "org_management", "org_development", "org_testing"],
      draw: (v, data, width = WIDTH) => {
          const staff = [v.org_management, v.org_development, v.org_testing]
          const projects = data.organization[v.run_number].slice(0, v.projects)
          return organizationChart(runData(projects, staff, MIN_UTILIZATION), staff, width)
      } },
    { controls: ["runs"],
      draw: (v, data, width = WIDTH) => chanceChart(
          Array.from({ length: v.runs }, (_, run) => chanceDelay(run, data)), width) },
    { controls: ["my_management", "my_development", "my_testing"],
      draw: (v, data) => {
          const staff = [v.my_management, v.my_development, v.my_testing]
          return exerciseMessage(staff, mean(data.chance.slice(0, 10).map(
              projects => meanDelay(projects, staff, MIN_UTILIZATION))))
      } },
]

})()

if (typeof module !== "undefined") module.exports = Lessons
