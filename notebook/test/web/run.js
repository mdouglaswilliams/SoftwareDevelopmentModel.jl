// Runs the web page's copy of the model for the tests. It reads JSON from standard input, with the
// random projects of the page and a list of requests, and writes the list of the answers.
const model = require("../../web/model.js")

// JSON has no infinity
const unlimited = staff => staff.map(n => n ?? Infinity)

const answers = {
    organization: ({ projects, run, staff }, data) =>
        model.runData(data.organization[run].slice(0, projects), unlimited(staff), 0.95),
    chance: ({ run, staff }, data) => model.meanDelay(data.chance[run], unlimited(staff), 0.95),
    timeline: ({ managers, categories, start }) => model.simulate(
        [["First", 0, 10000, categories[0], 0], ["Second", 0, 10000, categories[1], start]],
        [managers, Infinity, Infinity], 0.95),
    plan: ({ type, lines, minUtilization }) => model.activityPlan(type, lines, minUtilization),
}

const { data, requests } = JSON.parse(require("fs").readFileSync(0, "utf8"))
process.stdout.write(JSON.stringify(requests.map(r => answers[r.what](r, data))))
