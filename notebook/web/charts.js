// The charts of the lessons, for the web page of the teaching notebook. They look like those that
// notebook/teaching.jl draws with Makie, with the same titles.
"use strict"

const Lessons = (() => {

const { activityPlan, mean, meanDelay, runData, shareFull, simulate } =
    typeof Model === "undefined" ? require("./model.js") : Model

const BLUE = "#4682b4", GREY = "#bfbfbf", RED = "#b22222"
const MIN_UTILIZATION = 0.95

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

const px = x => String(Math.round(x * 100) / 100)

const text = (x, y, content, { anchor = "middle", color = "black", size = 13, extra = "" } = {}) =>
    `<text x="${px(x)}" y="${px(y)}" text-anchor="${anchor}" dominant-baseline="central" ` +
    `fill="${color}" font-size="${size}" ${extra}>${content}</text>`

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
function axes({ box: [left, top, right, bottom], title, xLabel, yLabel, xLimits, yLimits,
                xTicks = ticks(...xLimits, 6), yTicks, wide = false }, draw) {
    const x = v => left + (v - xLimits[0]) / (xLimits[1] - xLimits[0]) * (right - left)
    const y = v => bottom - (v - yLimits[0]) / (yLimits[1] - yLimits[0]) * (bottom - top)
    const parts = [
        text((left + right) / 2, top - 14, title, { size: 14, extra: 'font-weight="bold"' })
            .replace("<text", '<text class="title"')]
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
    return parts.join("")
}

function figure(width, height, parts) {
    const drawing = parts.join("")
    const titles = [...drawing.matchAll(/class="title"[^>]*>([^<]*)</g)].map(m => m[1])
    return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}" ` +
        `width="${width}" role="img" aria-label="${titles.join(". ")}" ` +
        `font-family="Helvetica, Arial, sans-serif" ` +
        `style="display: block; max-width: 100%; height: auto; background: white">` +
        `${drawing}</svg>`
}

// The names of the activities, from the top down
const activityTicks = plan => plan.map((a, i) => [-i, readable(a.activity)])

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

function planChart(plan) {
    const days = plan.reduce((sum, a) => sum + a.idealDays, 0)
    const work = plan.reduce((sum, a) => sum + a.needed * a.idealDays, 0) / 20
    return figure(700, 300, [axes({
        box: [190, 34, 684, 246],
        title: `${round(work)} person-months of work, in ${round(days)} working days`,
        xLabel: "Working days", xLimits: [0, 1.04 * days],
        yLimits: [-plan.length + 0.4, 0.6], yTicks: activityTicks(plan),
    }, (x, y) => {
        let start = 0
        return plan.map((a, i) => {
            const end = start + a.idealDays
            const bar = rectangle(x(start), y(-i - 0.4), x(end), y(-i + 0.4), BLUE) +
                text((x(start) + x(end)) / 2, y(-i), oneDigit(a.needed), { color: "white" })
            start = end
            return bar
        }).join("")
    })])
}

function delayChart(plan) {
    const late = plan.reduce((sum, a) => sum + a.actualDays - a.idealDays, 0)
    const longest = Math.max(...plan.map(a => a.actualDays))
    return figure(700, 340, [axes({
        box: [190, 34, 684, 286], title: `The project is ${daysLate(late)}`,
        xLabel: "Working days", xLimits: [0, 1.5 * longest],
        yLimits: [-plan.length + 0.4, 0.6], yTicks: activityTicks(plan),
    }, (x, y) => plan.map((a, i) =>
        rectangle(x(0), y(-i + 0.39), x(a.idealDays), y(-i + 0.01), GREY) +
        rectangle(x(0), y(-i - 0.01), x(a.actualDays), y(-i - 0.39), BLUE) +
        text(x(a.actualDays + longest / 60), y(-i - 0.2),
             `${people(a.staff)} (needs ${oneDigit(a.needed)})`, { anchor: "start" })
    ).join(""))])
}

function timelineChart(projects, { segments, delays }) {
    const most = Math.max(...segments.map(s => s.staff))
    const end = Math.max(...segments.map(s => s.to))
    // The shortest wait that the word fits in
    const room = 0.09 * end
    const step = Math.max(1, Math.ceil(most / 6))
    const yTicks = []
    for (let n = 0; n <= Math.max(1, most); n += step) yTicks.push([n, String(n)])
    return figure(700, 420, projects.map(({ name, category }, i) => axes({
        box: [60, 34 + 190 * i, 684, 174 + 190 * i],
        title: `${name} project, ${category}: ${daysLate(delays[i])}`,
        xLabel: i === projects.length - 1 ? "Working days" : "", yLabel: "People",
        xLimits: [0, 1.03 * end], yLimits: [0, most + 0.5], yTicks,
    }, (x, y) => segments.filter(s => s.project === name).map(s => s.staff === 0 ?
        rectangle(x(s.from), y(0), x(s.to), y(most + 0.5), GREY) +
            (s.to - s.from < room ? "" : text((x(s.from) + x(s.to)) / 2, y(most / 2), "waiting")) :
        rectangle(x(s.from), y(0), x(s.to), y(s.staff), BLUE, 'stroke="white"')
    ).join(""))))
}

const AREA_TITLES = ["Project management", "Development", "Testing"]

function organizationChart({ delays, histories }, limits) {
    const end = histories[0].times[histories[0].times.length - 1]
    const charts = histories.map((history, i) => {
        const { times, values } = history
        const limit = limits[i], most = Math.max(...values)
        const showLimit = limit <= 1.5 * most
        const top = 1.06 * Math.max(1, most, showLimit ? limit : 0)
        const full = round(100 * shareFull(history, limit))
        return axes({
            box: [74, 34 + 178 * i, 684, 160 + 178 * i],
            title: `${AREA_TITLES[i]}: nobody free ${full}% of the time`,
            xLabel: i === 2 ? "Working days" : "", yLabel: "People", wide: true,
            xLimits: [0, 1.03 * end], yLimits: [0, top], yTicks: ticks(0, top, 4, true),
        }, (x, y) => {
            const points = [[x(0), y(values[0])]]
            for (let k = 1; k < times.length; k++)
                points.push([x(times[k]), y(values[k - 1])], [x(times[k]), y(values[k])])
            return path(points, `stroke="${BLUE}" stroke-width="1.5"`) + (showLimit ?
                path([[x(0), y(limit)], [x(1.03 * end), y(limit)]],
                     `stroke="${RED}" stroke-width="1.5" stroke-dasharray="6 4"`) : "")
        })
    })
    return figure(700, 780, [...charts, histogram(delays, binEdges(delays), {
        box: [74, 600, 684, 726], title: `Mean project delay: ${round(mean(delays))} days`,
        xLabel: "Delay, in working days", yLabel: "Projects", wide: true })])
}

function chanceChart(delays) {
    let total = 0
    const averages = delays.map((delay, i) => (total += delay) / (i + 1))
    const last = Math.max(10, delays.length) + 1
    const top = 1.1 * Math.max(...averages) || 1
    return figure(700, 320, [
        histogram(delays, binEdges([0, ...delays]), {
            box: [56, 34, 336, 266], title: "Each run", yLabel: "Runs",
            xLabel: "Mean delay, in working days" }),
        axes({
            box: [416, 34, 688, 266],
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

// Each lesson has the names of its controls, and draw(values, data), which returns the HTML of
// its result for the values of the controls and the random projects
return [
    { controls: ["project_type", "lines_of_code"],
      draw: v => planChart(activityPlan(v.project_type, v.lines_of_code, 0)) },
    { controls: ["project_type", "lines_of_code", "min_utilization"],
      draw: v => delayChart(activityPlan(v.project_type, v.lines_of_code, v.min_utilization)) },
    { controls: ["managers", "criticality_1", "criticality_2", "second_start"],
      draw: v => {
          const first = category(v.criticality_1), second = category(v.criticality_2)
          return timelineChart(
              [{ name: "First", category: first.name }, { name: "Second", category: second.name }],
              simulate([["First", 0, 10000, first.number, 0],
                        ["Second", 0, 10000, second.number, v.second_start]],
                       [v.managers, Infinity, Infinity], MIN_UTILIZATION))
      } },
    { controls: ["projects", "run_number", "org_management", "org_development", "org_testing"],
      draw: (v, data) => {
          const staff = [v.org_management, v.org_development, v.org_testing]
          const projects = data.organization[v.run_number].slice(0, v.projects)
          return organizationChart(runData(projects, staff, MIN_UTILIZATION), staff)
      } },
    { controls: ["runs"],
      draw: (v, data) =>
          chanceChart(Array.from({ length: v.runs }, (_, run) => chanceDelay(run, data))) },
    { controls: ["my_management", "my_development", "my_testing"],
      draw: (v, data) => {
          const staff = [v.my_management, v.my_development, v.my_testing]
          return exerciseMessage(staff, mean(data.chance.slice(0, 10).map(
              projects => meanDelay(projects, staff, MIN_UTILIZATION))))
      } },
]

})()

if (typeof module !== "undefined") module.exports = Lessons
