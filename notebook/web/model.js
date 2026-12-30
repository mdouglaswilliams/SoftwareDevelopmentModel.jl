// The model in JavaScript, for the web page of the teaching notebook, which has no Julia.
//
// This is a copy of src/project.jl, src/development.jl and src/management.jl. A change to the
// model there needs the same change here: notebook/test/web_tests.jl compares the two.
//
// It also copies the order in which Retiform fires rules and EventLoom runs what is due at the
// same time, as the results depend on them when projects are equally important.
"use strict"

const Model = (() => {

// ---- Rules, as in Retiform ----

// A rule has a list of conditions and an action. A condition is { kind, joins, no }: it matches
// the facts of its kind for which joins(fact, ...earlier) is true, where `earlier` are the facts
// that matched the conditions before it, or, with `no`, the absence of any.
//
// Each condition remembers what matched before it (left) and the facts that could match it
// (right). Rules are matched in the same order as in Retiform, and the newest match fires first.

class Condition {
    constructor({ kind, is = () => true, joins = () => true, no = false }) {
        Object.assign(this, { kind, is, joins, no })
        this.left = new Map()       // each earlier match, with what it leads to
        this.right = new Set()
    }

    addFact(fact) {
        if (!this.is(fact)) return
        this.right.add(fact)
        for (const [match, found] of this.left) {
            if (!this.joins(fact, ...match)) continue
            if (this.no) {
                if (++found.count === 1) this.next.remove(match)
            } else {
                this.pass(match, found, fact)
            }
        }
    }

    removeFact(fact) {
        if (!this.right.delete(fact)) return
        for (const [match, found] of this.left) {
            if (this.no) {
                if (this.joins(fact, ...match) && --found.count === 0) this.next.add(match)
            } else {
                const joined = found.get(fact)
                if (!joined) continue
                found.delete(fact)
                this.next.remove(joined)
            }
        }
    }

    add(match) {
        const found = this.no ? { count: 0 } : new Map()
        this.left.set(match, found)
        for (const fact of this.right) {
            if (!this.joins(fact, ...match)) continue
            if (this.no) found.count++
            else this.pass(match, found, fact)
        }
        if (this.no && found.count === 0) this.next.add(match)
    }

    remove(match) {
        const found = this.left.get(match)
        this.left.delete(match)
        if (!this.no) for (const joined of found.values()) this.next.remove(joined)
        else if (found.count === 0) this.next.remove(match)
    }

    pass(match, found, fact) {
        const joined = [...match, fact]
        found.set(fact, joined)
        this.next.add(joined)
    }
}

class Inference {
    constructor(rules) {
        this.agenda = []
        this.started = false
        this.conditions = []
        this.first = rules.map(({ conditions, action }) => {
            const nodes = conditions.map(c => new Condition(c))
            const waiting = new Map()
            const end = {
                add: match => {
                    const instance = { match, action, waiting }
                    waiting.set(match, instance)
                    this.agenda.push(instance)
                },
                remove: match => waiting.delete(match),
            }
            nodes.forEach((node, i) => { node.next = nodes[i + 1] ?? end })
            this.conditions.push(...nodes)
            return nodes[0]
        })
    }

    posit(fact) {
        for (const c of this.conditions) if (c.kind === fact.kind) c.addFact(fact)
        return fact
    }

    retract(fact) {
        for (const c of this.conditions) if (c.kind === fact.kind) c.removeFact(fact)
    }

    replace(fact, changes) {
        this.retract(fact)
        return this.posit({ ...fact, ...changes })
    }

    run() {
        if (!this.started) for (const condition of this.first) condition.add([])
        this.started = true
        while (this.agenda.length > 0) {
            const instance = this.agenda.pop()
            const { match, action, waiting } = instance
            // It isn't waiting any more if one of its facts has gone
            if (waiting.get(match) !== instance) continue
            waiting.delete(match)
            action(this, ...match)
        }
    }
}

// ---- The staffing rules, as in src/management.jl ----

// A functional area has the facts
//   request { name, category, delta }                     a request that hasn't been handled
//   development { name, category, desired, current }      a development's staffing
//   staffing { assigned, unassigned }                     the area's staffing

const isShort = d => d.current < d.desired
const hasStaff = d => d.current > 0

const staffingRules = changes => [
    {   // initial_request
        conditions: [
            { kind: "request" },
            { kind: "development", no: true, joins: (d, request) => d.name === request.name },
        ],
        action: (facts, request) => {
            facts.retract(request)
            facts.posit({ kind: "development", name: request.name, category: request.category,
                          desired: request.delta, current: 0 })
        },
    },
    {   // subsequent_request
        conditions: [
            { kind: "request" },
            { kind: "development", joins: (d, request) => d.name === request.name },
        ],
        action: (facts, request, d) => {
            facts.retract(request)
            facts.replace(d, { desired: d.current + request.delta })
        },
    },
    {   // assign_staff, to the largest, most critical development
        conditions: [
            { kind: "staffing", is: s => s.unassigned > 0 },
            { kind: "development", is: isShort },
            { kind: "development", is: isShort, no: true,
              joins: (other, _, d) => other.category > d.category ||
                  (other.category === d.category && other.desired > d.desired) },
        ],
        action: (facts, staffing, d) => {
            const use = Math.min(d.desired - d.current, staffing.unassigned)
            facts.replace(d, { current: d.current + use })
            facts.replace(staffing, { assigned: staffing.assigned + use,
                                      unassigned: staffing.unassigned - use })
            changes.push([d.name, d.current + use])
        },
    },
    {   // reassign_staff, from the largest, least critical development
        conditions: [
            { kind: "staffing", is: s => s.unassigned === 0 },
            { kind: "development", is: isShort },
            { kind: "development", is: hasStaff,
              joins: (from, _, to) => from.category < to.category },
            { kind: "development", is: hasStaff, no: true,
              joins: (other, _, to, from) => other.category < to.category &&
                  (other.category < from.category ||
                   (other.category === from.category && other.desired > from.desired)) },
        ],
        action: (facts, _, to, from) => {
            const use = Math.min(to.desired - to.current, from.current)
            facts.replace(to, { current: to.current + use })
            facts.replace(from, { current: from.current - use })
            changes.push([from.name, from.current - use])
            changes.push([to.name, to.current + use])
        },
    },
    {   // release_staff
        conditions: [
            { kind: "staffing" },
            { kind: "development", is: d => d.current > d.desired },
        ],
        action: (facts, staffing, d) => {
            const excess = d.current - d.desired
            facts.replace(d, { current: d.desired })
            facts.replace(staffing, { assigned: staffing.assigned - excess,
                                      unassigned: staffing.unassigned + excess })
            changes.push([d.name, d.desired])
        },
    },
    {   // remove_completed_development
        conditions: [{ kind: "development", is: d => d.desired === 0 && d.current === 0 }],
        action: (facts, d) => facts.retract(d),
    },
]

// ---- Processes and events, as in EventLoom ----

// A process is a generator that yields when it waits. Each process accepts only one kind of
// message, so messages have no names.

class Simulation {
    constructor() {
        this.time = 0
        this.now = []               // processes that run before the time moves on
        this.future = []            // { time, process } or { time, timer }, latest first
        this.expired = []           // timers that are due, but wait until nothing else is
    }

    process(body) {
        const process = { messages: [], accepting: false, scheduled: false, sending: null }
        process.steps = body(process)
        return process
    }

    schedule(entry) {
        // Of those at the same time, the first one scheduled runs first
        let low = 0, high = this.future.length
        while (low < high) {
            const middle = (low + high) >> 1
            if (this.future[middle].time > entry.time) low = middle + 1
            else high = middle
        }
        this.future.splice(low, 0, entry)
        if (entry.process) entry.process.scheduled = true
    }

    immediately(process) {
        this.now.unshift(process)
        process.scheduled = true
    }

    nextTime() {
        while (this.future.length > 0) {
            const next = this.future[this.future.length - 1]
            if (!next.timer || next.timer.live) return next.time
            this.future.pop()
        }
        return Infinity
    }

    expire() {
        while (this.expired.length > 0) {
            const timer = this.expired.shift()
            if (!timer.live) continue
            timer.live = false
            const { process } = timer
            if (!process.accepting || process.scheduled) continue
            this.now.push(process)
            process.scheduled = true
            return
        }
    }

    run() {
        while (true) {
            if (this.now.length === 0 && this.nextTime() > this.time) this.expire()
            let process
            if (this.now.length > 0) {
                process = this.now.shift()
            } else {
                if (this.nextTime() === Infinity) return
                const next = this.future.pop()
                this.time = next.time
                if (next.timer) {
                    this.expired.push(next.timer)
                    continue
                }
                process = next.process
            }
            process.scheduled = false
            process.accepting = false
            process.steps.next()
        }
    }

    // Send a message, and wait until it has been accepted
    *send(from, to, content) {
        const message = { from, content }
        to.messages.push(message)
        from.sending = message
        if (to.accepting && !to.scheduled) this.immediately(to)
        yield
    }

    reply(message) {
        if (message.from.sending !== message) return
        message.from.sending = null
        this.immediately(message.from)
    }

    // Wait for a message until the deadline, and return it, or null if there is none
    *receive(process, deadline = Infinity) {
        let timer = null
        while (process.messages.length === 0) {
            if (this.time >= deadline) break
            if (!timer && deadline < Infinity) {
                timer = { process, live: true }
                this.schedule({ time: deadline, timer })
            }
            process.accepting = true
            yield
        }
        if (timer) timer.live = false
        return process.messages.shift() ?? null
    }
}

// ---- Projects and their development, as in src/project.jl and src/development.jl ----

const TYPES = [
    { name: "applications", effort: 2.4, exponent: 1.05, timeExponent: 0.38 },
    { name: "utility", effort: 2.0, exponent: 1.12, timeExponent: 0.35 },
    { name: "systems", effort: 3.6, exponent: 1.20, timeExponent: 0.32 },
]

const AREAS = ["project_management", "development", "testing"]

const ACTIVITIES = [
    { name: "planning_and_requirements", area: 0, effort: 0.06, schedule: 0.13 },
    { name: "architectural_design", area: 1, effort: 0.16, schedule: 0.19 },
    { name: "detailed_design", area: 1, effort: 0.23, schedule: 0.20 },
    { name: "coding_and_unit_test", area: 1, effort: 0.36, schedule: 0.31 },
    { name: "system_test", area: 2, effort: 0.25, schedule: 0.30 },
]

const DAYS_PER_MONTH = 20

// What a project asks for in each of its activities. Effort is in person-months, and time in months
function requirements(type, lines, minUtilization) {
    const programmerMonths = type.effort * (lines / 1000) ** type.exponent
    const developmentTime = 2.5 * programmerMonths ** type.timeExponent
    return ACTIVITIES.map(activity => {
        const effort = activity.effort * programmerMonths
        const time = activity.schedule * developmentTime
        let staff = Math.ceil(effort / time)
        while (staff > 1 && effort / (staff * time) < minUtilization) staff--
        return { activity, effort, time, staff,
                 utilization: Math.min(1, effort / (staff * time)) }
    })
}

function activityPlan(typeName, lines, minUtilization) {
    const type = TYPES.find(t => t.name === typeName)
    return requirements(type, lines, minUtilization).map(r => ({
        activity: r.activity.name,
        needed: r.effort / r.time,
        staff: r.staff,
        idealDays: DAYS_PER_MONTH * r.time,
        actualDays: DAYS_PER_MONTH * r.effort / (r.staff * r.utilization),
    }))
}

// The staff assigned over time, without the values that lasted no time
class History {
    constructor() {
        this.values = [0]
        this.durations = [0]
        this.current = 0
        this.last = 0
    }

    advance(time) {
        const duration = time - this.last
        if (duration <= 0) return
        this.last = time
        const { values, durations } = this
        if (values.length === 1 && durations[0] === 0) values[0] = this.current
        if (values[values.length - 1] === this.current) {
            durations[durations.length - 1] += duration
        } else {
            values.push(this.current)
            durations.push(duration)
        }
    }

    set(value, time) {
        this.advance(time)
        this.current = value
    }

    // The times at which the values start, and the last value again at the end. The current value
    // counts even if it has only just been set, as when the last project releases its staff.
    data() {
        const values = [...this.values]
        const durations = [...this.durations]
        if (values[values.length - 1] !== this.current) {
            values.push(this.current)
            durations.push(0)
        }
        const times = [0]
        for (const duration of durations) times.push(times[times.length - 1] + duration)
        return { times, values: [...values, this.current] }
    }
}

// Develop the projects, a list of [name, type, lines, category, start], with the staff of each
// of AREAS. Return each project's delay, the staff at work in each area over time, and who
// worked on what as segments { project, activity, from, to, staff }, in the order they end.
function simulate(projects, staff, minUtilization) {
    const simulation = new Simulation()
    const histories = AREAS.map(() => new History())
    const delays = projects.map(() => 0)
    const segments = []
    let finished = 0

    const areas = AREAS.map((_, i) => simulation.process(function* (self) {
        const changes = []
        const facts = new Inference(staffingRules(changes))
        let staffing = facts.posit({ kind: "staffing", assigned: 0, unassigned: staff[i] })
        const developments = new Map()
        while (true) {
            const message = yield* simulation.receive(self)
            const { name, category, delta } = message.content
            developments.set(name, message.from)
            simulation.reply(message)
            changes.length = 0
            facts.posit({ kind: "request", name, category, delta })
            facts.run()
            for (const c of facts.conditions)
                if (c.kind === "staffing") for (const fact of c.right) staffing = fact
            histories[i].set(staffing.assigned, simulation.time)
            for (const [development, people] of [...changes])
                yield* simulation.send(self, developments.get(development), people)
        }
    }))

    const development = (index, [name, type, lines, category]) => function* (self) {
        const activities = requirements(TYPES[type], lines, minUtilization)
        let people = 0
        let since = simulation.time
        const note = activity => {
            const to = simulation.time
            if (to > since) segments.push({ project: name, activity: activity.name,
                                            from: since, to, staff: people })
            since = to
        }
        for (const [i, { activity, effort, time, staff, utilization }] of activities.entries()) {
            const area = areas[activity.area]
            const idealEnd = simulation.time + DAYS_PER_MONTH * time
            yield* simulation.send(self, area, { name, category, delta: staff - people })
            let completion = 0
            let lastChange = simulation.time
            while (completion < 1) {
                // Without staff, the activity would take for ever
                const monthsLeft = people === 0 ? Infinity :
                    (1 - completion) * effort / (people * utilization)
                const message = yield* simulation.receive(
                    self, simulation.time + DAYS_PER_MONTH * monthsLeft)
                if (!message) break
                const months = (simulation.time - lastChange) / DAYS_PER_MONTH
                completion += people * utilization * months / effort
                lastChange = simulation.time
                note(activity)
                people = message.content
                simulation.reply(message)
            }
            note(activity)
            delays[index] = Math.max(0, delays[index] + (simulation.time - idealEnd))
            // Staff stay for the next activity if it is in the same area
            if (activities[i + 1]?.activity.area !== activity.area) {
                yield* simulation.send(self, area, { name, category, delta: -people })
                simulation.reply(yield* simulation.receive(self))
                people = 0
            }
        }
        finished++
    }

    for (const area of areas) simulation.now.push(area)
    projects.forEach((project, i) => simulation.schedule(
        { time: project[4], process: simulation.process(development(i, project)) }))
    simulation.run()
    if (finished < projects.length) throw new Error("some developments are stuck")
    for (const history of histories) history.advance(simulation.time)
    return { delays, segments, histories: histories.map(h => h.data()) }
}

// A run of random projects, a list of [type, lines, category, start]
const runData = (projects, staff, minUtilization) =>
    simulate(projects.map((p, i) => [`PROJECT_${i}`, ...p]), staff, minUtilization)

const mean = values => values.reduce((a, b) => a + b, 0) / values.length

const meanDelay = (projects, staff, minUtilization) =>
    mean(runData(projects, staff, minUtilization).delays)

// The share of the time that all of an area's people are assigned
function shareFull({ times, values }, limit) {
    let full = 0
    for (let i = 0; i + 1 < times.length; i++)
        if (values[i] >= limit) full += times[i + 1] - times[i]
    return full === 0 ? 0 : full / (times[times.length - 1] - times[0])
}

return { ACTIVITIES, AREAS, activityPlan, mean, meanDelay, runData, shareFull, simulate }

})()

if (typeof module !== "undefined") module.exports = Model
