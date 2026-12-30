// Draws the results of lessons on the web page for the tests. It reads JSON from standard input,
// with the random projects and a list of { lesson, values }, and writes the list of the results.
const lessons = require("../../web/charts.js")

const { data, requests } = JSON.parse(require("fs").readFileSync(0, "utf8"))
process.stdout.write(JSON.stringify(
    requests.map(({ lesson, values }) => lessons[lesson - 1].draw(values, data))))
