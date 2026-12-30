# Tests of src/management.jl: the staffing rules of a functional area, without a simulation.
# Criticalities here are category ordinals: 0 routine, 1 important, 2 critical.

using Random: Xoshiro
using SoftwareDevelopmentModel: StaffManager, request_staffing!, assigned_staff,
    unassigned_staff

# The developments a manager knows about: name => (criticality, desired, current).
developments(manager) =
    Dict(a.fact.arguments[1] => a.fact.arguments[2:4]
         for a in values(manager.inference.working_memory) if a.fact.predicate == :development)

# A manager that has already handled the requests, each (name, criticality, delta).
function manager_after(staff, requests...)
    manager = StaffManager(staff)
    foreach(r -> request_staffing!(manager, r...), requests)
    manager
end

@testset "a new manager has all of its staff unassigned" begin
    manager = StaffManager(5)
    @test assigned_staff(manager) == 0
    @test unassigned_staff(manager) == 5
end

@testset "with unlimited staff, an initial request is met in full" begin
    manager = StaffManager(Inf)
    @test request_staffing!(manager, :A, 1, 3) == [:A => 3]
    @test developments(manager) == Dict(:A => (1, 3, 3))
    @test assigned_staff(manager) == 3
    @test unassigned_staff(manager) == Inf
end

@testset "a subsequent request changes the staff by its delta: $delta" for (delta, changes) in
        (2 => [:A => 5], -1 => [:A => 2], 0 => [])
    manager = manager_after(Inf, (:A, 1, 3))
    @test request_staffing!(manager, :A, 1, delta) == changes
    @test developments(manager) == Dict(:A => (1, 3 + delta, 3 + delta))
    @test assigned_staff(manager) == 3 + delta
end

@testset "releasing all of a development's staff removes it" begin
    manager = manager_after(5, (:A, 1, 3))
    @test request_staffing!(manager, :A, 1, -3) == [:A => 0]
    @test isempty(developments(manager))
    @test (assigned_staff(manager), unassigned_staff(manager)) == (0, 5)
end

@testset "with too few staff, a development gets those there are" begin
    manager = StaffManager(2)
    @test request_staffing!(manager, :A, 1, 5) == [:A => 2]
    @test developments(manager) == Dict(:A => (1, 5, 2))
    @test unassigned_staff(manager) == 0
end

@testset "released staff go to the most critical development first" begin
    manager = manager_after(3, (:A, 2, 3), (:B, 0, 2), (:C, 1, 2))
    @test request_staffing!(manager, :A, 2, -3) == [:A => 0, :C => 2, :B => 1]
end

@testset "among equally critical developments, released staff go to the largest first" begin
    manager = manager_after(3, (:A, 1, 3), (:B, 1, 1), (:C, 1, 2))
    @test request_staffing!(manager, :A, 1, -3) == [:A => 0, :C => 2, :B => 1]
end

@testset "a more critical development takes staff from a less critical one" begin
    manager = manager_after(3, (:A, 0, 3))
    @test request_staffing!(manager, :B, 2, 2) == [:A => 1, :B => 2]
    @test developments(manager) == Dict(:A => (0, 3, 1), :B => (2, 2, 2))
    @test (assigned_staff(manager), unassigned_staff(manager)) == (3, 0)
end

@testset "staff are taken from the least critical development first" begin
    manager = manager_after(4, (:A, 0, 2), (:B, 1, 2))
    @test request_staffing!(manager, :C, 2, 3) == [:A => 0, :C => 2, :B => 1, :C => 3]
end

@testset "among equally critical developments, staff are taken from the largest first" begin
    manager = manager_after(4, (:A, 0, 1), (:B, 0, 3))
    @test request_staffing!(manager, :C, 2, 2) == [:B => 1, :C => 2]
end

@testset "staff are not taken from an equally critical development" begin
    manager = manager_after(3, (:A, 1, 3))
    @test request_staffing!(manager, :B, 1, 2) == []
    @test developments(manager) == Dict(:A => (1, 3, 3), :B => (1, 2, 0))
end

@testset "managers don't share staff or developments" begin
    first_manager = manager_after(3, (:A, 1, 3))
    second_manager = StaffManager(3)
    @test request_staffing!(second_manager, :B, 1, 2) == [:B => 2]
    @test assigned_staff(first_manager) == 3
    @test developments(second_manager) == Dict(:B => (1, 2, 2))
end

# After any request: staff are neither lost nor made up, nobody is idle while a development
# is short of staff, and none is short while a less critical one has staff. The changes
# returned lead from the staffing before the request to the staffing after it.
@testset "the staffing policy holds after random requests" begin
    ok = true
    for run in 1:20
        rng = Xoshiro(run)
        manager = StaffManager(12)
        criticality = Dict{Symbol, Int}()
        staffing = Dict{Symbol, Int}()
        for _ in 1:60
            name = Symbol("PROJECT_", rand(rng, 1:8))
            order = get!(() -> rand(rng, 0:2), criticality, name)
            now = get(staffing, name, 0)
            delta = rand(rng, Bool) && now > 0 ? -now : rand(rng, 1:6)
            merge!(staffing, Dict(request_staffing!(manager, name, order, delta)))
            known = developments(manager)
            foreach(n -> haskey(known, n) || delete!(criticality, n), collect(keys(criticality)))
            facts = collect(values(known))
            assigned = assigned_staff(manager)
            ok &= assigned + unassigned_staff(manager) == 12
            ok &= sum(last, facts; init = 0) == assigned
            ok &= all(0 <= current <= desired for (_, desired, current) in facts)
            ok &= all(get(staffing, n, 0) == f[3] for (n, f) in known)
            short = [c for (c, desired, current) in facts if current < desired]
            staffed = [c for (c, _, current) in facts if current > 0]
            ok &= isempty(short) || unassigned_staff(manager) == 0
            ok &= isempty(short) || isempty(staffed) || maximum(short) <= minimum(staffed)
        end
    end
    @test ok
end
