// Makes the controls work on the web page of the teaching notebook. Pluto draws the page as the
// notebook was when it was exported. This puts its own result in the place of each lesson's, and
// draws it again when one of the lesson's controls is moved.
//
// notebook/export.jl puts these in the page, in the element with the id web-data:
//   projects    the random projects, from web_projects in notebook/web_data.jl
//   controls    for each control, its values by what its element has as its value
//   cells       the ids of the cells with the results, one for each lesson
"use strict"

;(() => {

const { projects, controls, cells } = JSON.parse(document.getElementById("web-data").textContent)

const element = name => document.querySelector(`bond[def="${name}"] :is(input, select)`)

function draw(lesson, i) {
    const values = {}
    for (const name of lesson.controls) values[name] = controls[name][element(name).value]
    const result = document.querySelector(`#live-result-${i + 1}`)
    const { paddingLeft, paddingRight } = getComputedStyle(result)
    const room = result.clientWidth - parseFloat(paddingLeft) - parseFloat(paddingRight)
    try {
        // At least 280, so that a chart always has room for its labels
        const width = Math.round(Math.min(700, Math.max(280, room)))
        result.innerHTML = lesson.draw(values, projects, width)
    } catch (error) {
        result.textContent = "This result couldn't be drawn."
        throw error
    }
}

function start() {
    cells.forEach((id, i) => {
        const cell = document.getElementById(id)
        // Pluto's own kind of element, so that it looks like the rest of the page
        const result = document.createElement("pluto-output")
        result.id = `live-result-${i + 1}`
        result.className = "rich_output live-result"
        cell.querySelector("pluto-output").after(result)
        draw(Lessons[i], i)
        cell.dataset.live = ""          // hides Pluto's own result
    })
    // Draw at most once for each frame, however fast a slider moves
    const moved = new Set()
    document.addEventListener("input", event => {
        const name = event.target.closest?.("bond")?.getAttribute("def")
        if (!name) return
        if (moved.size === 0) requestAnimationFrame(() => {
            const names = [...moved]
            moved.clear()
            Lessons.forEach((lesson, i) => {
                if (names.some(name => lesson.controls.includes(name))) draw(lesson, i)
            })
        })
        moved.add(name)
    })
    // The charts are laid out for the width of the page, which changes when a phone is turned
    let width = innerWidth
    addEventListener("resize", () => {
        if (innerWidth === width) return
        width = innerWidth
        requestAnimationFrame(() => Lessons.forEach(draw))
    })
}

// Pluto takes a moment to build the page
const waiting = setInterval(() => {
    if (!cells.every(id => document.getElementById(id)?.querySelector("pluto-output")) ||
        !Object.keys(controls).every(element)) return
    clearInterval(waiting)
    start()
}, 100)

})()
