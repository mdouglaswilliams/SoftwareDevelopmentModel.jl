// Opens the exported page in Chrome, without a window, and moves its controls:
//
//     node browser.js page.html [picture.png [width [dark]]]
//
// It fails if a lesson isn't drawn, if a control doesn't change the lessons it should, if the text
// of a chart is too small to read or doesn't fit, or if the page has an error. It can also save a picture of the page. CHROME can name the browser to use.
"use strict"

const { spawn } = require("child_process")
const fs = require("fs"), os = require("os"), path = require("path")
const { pathToFileURL } = require("url")

const [page, picture, width = "1000", scheme = "light"] = process.argv.slice(2)

const chrome = [process.env.CHROME,
                "C:/Program Files/Google/Chrome/Application/chrome.exe",
                "C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe",
                "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
                "/usr/bin/google-chrome", "/usr/bin/chromium"]
    .find(file => file && fs.existsSync(file))
if (!chrome) throw new Error("There is no Chrome. Set CHROME to the file of the browser.")

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms))

// What each control is moved to, and the lessons that follow it
const moves = [["project_type", "last", [1, 2]], ["lines_of_code", "first", [1, 2]],
               ["min_utilization", "first", [2]], ["managers", "last", [3]],
               ["criticality_1", "last", [3]], ["criticality_2", "first", [3]],
               ["second_start", "last", [3]], ["projects", "last", [4]],
               ["run_number", "last", [4]], ["org_management", "last", [4]],
               ["org_development", "last", [4]], ["org_testing", "last", [4]],
               ["runs", "last", [5]], ["my_management", "last", [6]],
               ["my_development", "last", [6]], ["my_testing", "last", [6]]]

async function main() {
    const folder = fs.mkdtempSync(path.join(os.tmpdir(), "notebook-page-"))
    const browser = spawn(chrome, ["--headless=new", "--remote-debugging-port=0", "--no-sandbox",
                                   "--no-first-run", `--user-data-dir=${folder}`, "about:blank"],
                          { stdio: ["ignore", "ignore", "pipe"] })
    const errors = []
    try {
        const address = await new Promise((resolve, reject) => {
            let output = ""
            browser.stderr.on("data", data => {
                output += data
                const found = output.match(/listening on (ws:\S+)/)
                if (found) resolve(found[1])
            })
            browser.on("exit", () => reject(new Error(`Chrome ended: ${output}`)))
            setTimeout(() => reject(new Error(`Chrome didn't start: ${output}`)), 30000)
        })
        const socket = new WebSocket(address)
        await new Promise((resolve, reject) => {
            socket.onopen = resolve
            socket.onerror = reject
        })
        let last = 0
        const waiting = new Map()
        socket.onmessage = ({ data }) => {
            const message = JSON.parse(data)
            if (message.id) {
                waiting.get(message.id)(message)
            } else if (message.method === "Runtime.exceptionThrown") {
                const { exceptionDetails: e } = message.params
                errors.push(`error in the page: ${e.exception?.description ?? e.text}`)
            }
        }
        let sessionId
        const call = async (method, params = {}) => {
            const id = ++last
            const answer = new Promise(resolve => waiting.set(id, resolve))
            socket.send(JSON.stringify({ id, method, params, sessionId }))
            const { result, error } = await answer
            if (error) throw new Error(`${method}: ${error.message}`)
            return result
        }
        const run = async expression => {
            const { result, exceptionDetails } = await call(
                "Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true })
            if (exceptionDetails) throw new Error(exceptionDetails.exception.description)
            return result.value
        }

        const { targetId } = await call("Target.createTarget", { url: "about:blank" })
        sessionId = (await call("Target.attachToTarget", { targetId, flatten: true })).sessionId
        await call("Runtime.enable")
        await call("Emulation.setDeviceMetricsOverride",
                   { width: Number(width), height: 900, deviceScaleFactor: 1, mobile: false })
        await call("Emulation.setEmulatedMedia",
                   { features: [{ name: "prefers-color-scheme", value: scheme }] })
        await call("Page.navigate", { url: pathToFileURL(path.resolve(page)).href })

        const results = () => run(
            '[1, 2, 3, 4, 5, 6].map(i => document.getElementById("live-result-" + i)?.innerHTML)')
        let before = []
        for (let i = 0; i < 300 && !(before.length === 6 && before.every(Boolean)); i++) {
            await sleep(100)
            before = await results()
        }
        before.forEach((html, i) => { if (!html) errors.push(`lesson ${i + 1} isn't drawn`) })
        const shown = await run(
            `[...document.querySelectorAll(".live-result")].map(result => [
                result.getBoundingClientRect().height > 10,
                result.parentElement.querySelector("pluto-output").getBoundingClientRect().height])`)
        shown.forEach(([visible, original], i) => {
            if (!visible) errors.push(`lesson ${i + 1} isn't visible`)
            if (original > 0) errors.push(`lesson ${i + 1} still shows Pluto's result`)
        })

        // In Pluto the charts take long the first time, but not here
        if (await run('document.body.innerText.includes("minute or two")'))
            errors.push("the page says that the charts take a minute or two")
        // Lesson 5's are below each other on a narrow page
        if (await run('/left chart|right one/.test(document.body.innerText)'))
            errors.push("the page says that charts are on the left and right")

        // The problems with the text of the charts, at most two for each lesson
        const checkText = async when => {
            const problems = await run(`[...document.querySelectorAll(".live-result")].flatMap(
                (result, i) => {
                    const chart = result.querySelector("svg")
                    if (!chart) return []
                    const box = chart.getBoundingClientRect()
                    const scale = box.width / chart.viewBox.baseVal.width
                    const wrong = [...chart.querySelectorAll("text")].flatMap(text => {
                        const { left, right, top, bottom } = text.getBoundingClientRect()
                        const size = scale * parseFloat(getComputedStyle(text).fontSize)
                        return [
                            ...(size < 11 ? ["is only " + size.toFixed(1) + " pixels high"] : []),
                            ...(left < box.left - 1 || right > box.right + 1 ||
                                top < box.top - 1 || bottom > box.bottom + 1 ? ["is cut off"] : []),
                        ].map(problem => "lesson " + (i + 1) + ": '" + text.textContent + "' " +
                                         problem)
                    })
                    const boxes = [...chart.querySelectorAll("text")].map(text =>
                        [text.textContent, text.getBoundingClientRect()])
                    boxes.forEach(([a, p], j) => boxes.slice(j + 1).forEach(([b, q]) => {
                        // Lines of text have some space above and below them
                        if (p.left < q.right && q.left < p.right &&
                            p.top + 3 < q.bottom && q.top + 3 < p.bottom)
                            wrong.push("lesson " + (i + 1) + ": '" + a + "' overlaps '" + b + "'")
                    }))
                    for (const group of chart.querySelectorAll("[data-title]")) {
                        const title = [...group.querySelectorAll(".title")]
                            .map(line => line.textContent).join(" ")
                        if (title !== group.dataset.title)
                            wrong.push("lesson " + (i + 1) + ": the title '" +
                                       group.dataset.title + "' isn't complete")
                    }
                    return wrong.slice(0, 2)
                })`)
            errors.push(...problems.map(problem => `${problem} (${when})`))
        }
        await checkText("at the start")

        if (picture && errors.length === 0) {
            const height = await run("document.documentElement.scrollHeight")
            const { data } = await call("Page.captureScreenshot", {
                captureBeyondViewport: true,
                clip: { x: 0, y: 0, width: Number(width), height, scale: 1 } })
            fs.writeFileSync(picture, Buffer.from(data, "base64"))
        }

        for (const [name, end, lessons] of errors.length === 0 ? moves : []) {
            await run(`new Promise(resolve => {
                const control = document.querySelector('bond[def="${name}"] :is(input, select)')
                if (control.disabled) throw new Error("${name} is disabled")
                if (control.options) control.selectedIndex =
                    ${end === "last" ? "control.options.length - 1" : "0"}
                else control.value = ${end === "last" ? "control.max" : "control.min"}
                control.dispatchEvent(new Event("input", { bubbles: true }))
                requestAnimationFrame(() => setTimeout(resolve))
            })`)
            const after = await results()
            const changed = [1, 2, 3, 4, 5, 6].filter(i => after[i - 1] !== before[i - 1])
            // Moving a control needn't change the numbers, but nothing else may change
            const wrong = changed.filter(i => !lessons.includes(i))
            if (wrong.length > 0) errors.push(`${name} changes lesson ${wrong}`)
            if (changed.length === 0) errors.push(`${name} changes nothing`)
            before = after
            await checkText(`${name} at its ${end}`)
        }
        // The charts are laid out again when a phone is turned
        if (errors.length === 0) {
            const chartWidth = () => run(
                'document.querySelector("#live-result-1 svg").viewBox.baseVal.width')
            const old = await chartWidth()
            await call("Emulation.setDeviceMetricsOverride",
                       { width: Number(width) < 600 ? 800 : 360, height: 900,
                         deviceScaleFactor: 1, mobile: false })
            await sleep(500)
            if (await chartWidth() === old) errors.push("the charts keep the width of the old page")
            await checkText("after the page changed its width")
        }
        await call("Target.closeTarget", { targetId })
        sessionId = undefined
        await call("Browser.close").catch(() => {})
        socket.close()
    } finally {
        browser.removeAllListeners("exit")
        if (browser.exitCode === null) {
            const ended = new Promise(resolve => browser.once("exit", resolve))
            await Promise.race([ended, sleep(3000)])
            if (browser.exitCode === null) browser.kill()
        }
        // Windows can hold on to the files for a moment
        try {
            fs.rmSync(folder, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 })
        } catch { /* it is only a temporary folder */ }
    }
    if (errors.length > 0) throw new Error(errors.join("\n"))
    console.log("The page works.")
}

main().then(() => process.exit(0), error => {
    console.error(error.message)
    process.exit(1)
})
