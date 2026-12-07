-- Serializable fixed-step phase clocks. Contact effects commit once, never from rendering.
local Clock = {}

function Clock.New(kind, phases)
    assert(type(kind) == 'string' and #phases > 0)
    for _, phase in ipairs(phases) do
        assert(type(phase.name) == 'string' and type(phase.ticks) == 'number'
            and phase.ticks >= 1 and phase.ticks % 1 == 0, 'invalid task phase')
        if phase.contact then assert(phase.contact >= 1 and phase.contact <= phase.ticks and phase.contact % 1 == 0) end
    end
    local copy = {}
    for i, p in ipairs(phases) do copy[i] = { name = p.name, ticks = p.ticks, contact = p.contact } end
    return { kind = kind, phases = copy, index = 1, elapsed = 0, committed = false, done = false }
end

function Clock.Step(task, effect)
    if task.done then return false end
    local p = task.phases[task.index]
    task.elapsed = task.elapsed + 1
    if p.contact and not task.committed and task.elapsed >= p.contact then
        -- The callback must itself be atomic. Rejected effects hold this phase;
        -- replay does not skip or fabricate the contact event.
        local okay = effect(p.name)
        if not okay then task.elapsed = p.contact - 1; return false end
        task.committed = true
    end
    if task.elapsed >= p.ticks then
        task.index, task.elapsed, task.committed = task.index + 1, 0, false
        task.done = task.index > #task.phases
    end
    return true
end

return Clock
