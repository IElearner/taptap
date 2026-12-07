-- Original resource ownership and reservation ledger for the new project.
-- No engine API, old-project code, or KaM implementation is imported here.
local Book = {}

local function positive(value)
    return type(value) == 'number' and value == value and value < math.huge
        and value >= 1 and value % 1 == 0
end

local function add(map, key, amount)
    map[key] = (map[key] or 0) + amount
end

local function account(book, id)
    return book.accounts[id]
end

local function log(book, kind, claim)
    book.events[#book.events + 1] = {
        kind = kind, claimId = claim.id, ware = claim.ware,
        count = claim.count, source = claim.source, destination = claim.destination,
        carrier = claim.carrier,
    }
end

function Book.New()
    return { accounts = {}, claims = {}, nextClaim = 1, introduced = {}, consumed = {}, events = {} }
end

function Book.Open(book, id, kind)
    if type(id) ~= 'string' or id == '' or book.accounts[id] then return false, 'account identity' end
    book.accounts[id] = { id = id, kind = kind, stock = {}, outgoing = {}, incoming = {} }
    return true
end

function Book.Introduce(book, id, ware, count, reason)
    local a = account(book, id)
    if not a or type(ware) ~= 'string' or ware == '' or not positive(count)
        or type(reason) ~= 'string' or reason == '' then return false, 'invalid introduction' end
    add(a.stock, ware, count)
    add(book.introduced, ware, count)
    book.events[#book.events + 1] = { kind = 'introduced', account = id, ware = ware, count = count, reason = reason }
    return true
end

function Book.Available(book, id, ware)
    local a = account(book, id)
    if not a then return 0 end
    return (a.stock[ware] or 0) - (a.outgoing[ware] or 0)
end

function Book.Reserve(book, source, destination, ware, count)
    local s, d = account(book, source), account(book, destination)
    if not s or not d or s == d or type(ware) ~= 'string' or not positive(count)
        or Book.Available(book, source, ware) < count then return nil, 'insufficient unreserved stock' end
    local id = book.nextClaim
    local claim = { id = id, source = source, destination = destination,
        ware = ware, count = count, state = 'reserved' }
    book.claims[id] = claim
    book.nextClaim = id + 1
    add(s.outgoing, ware, count)
    add(d.incoming, ware, count)
    log(book, 'reserved', claim)
    return id
end

function Book.Pickup(book, id, carrier)
    local c = book.claims[id]
    local a = account(book, carrier)
    if not c or c.state ~= 'reserved' or not a or a.kind ~= 'cargo'
        or next(a.stock) ~= nil then return false, 'pickup state or nonempty hands' end
    local s = account(book, c.source)
    if not s or (s.stock[c.ware] or 0) < c.count then return false, 'source missing' end
    add(s.stock, c.ware, -c.count)
    add(s.outgoing, c.ware, -c.count)
    if s.stock[c.ware] == 0 then s.stock[c.ware] = nil end
    a.stock[c.ware] = c.count
    c.carrier, c.state = carrier, 'carried'
    log(book, 'pickedUp', c)
    return true
end

function Book.Deliver(book, id)
    local c = book.claims[id]
    if not c or c.state ~= 'carried' then return false, 'delivery state' end
    local a, d = account(book, c.carrier), account(book, c.destination)
    if not a or not d or (a.stock[c.ware] or 0) ~= c.count then return false, 'cargo missing' end
    a.stock[c.ware] = nil
    add(d.stock, c.ware, c.count)
    add(d.incoming, c.ware, -c.count)
    c.state = 'delivered'
    log(book, 'delivered', c)
    return true
end

function Book.Retarget(book, id, destination)
    local c, d = book.claims[id], account(book, destination)
    if not c or not d or (c.state ~= 'reserved' and c.state ~= 'carried' and c.state ~= 'stranded')
        or destination == c.source and c.state == 'reserved'
        or destination == c.carrier then return false, 'retarget state' end
    if c.state ~= 'stranded' then add(account(book, c.destination).incoming, c.ware, -c.count) end
    c.destination = destination
    add(d.incoming, c.ware, c.count)
    if c.state == 'stranded' then c.state = 'carried' end
    log(book, 'retargeted', c)
    return true
end

function Book.Cancel(book, id)
    local c = book.claims[id]
    if not c or (c.state ~= 'reserved' and c.state ~= 'carried') then return false, 'cancel state' end
    add(account(book, c.destination).incoming, c.ware, -c.count)
    if c.state == 'reserved' then
        add(account(book, c.source).outgoing, c.ware, -c.count)
        c.state = 'cancelled'
    else
        -- The same item stays in the same hands. Recovery chooses a real route later.
        c.state = 'stranded'
    end
    log(book, 'cancelled', c)
    return true
end

function Book.Drop(book, id, groundId)
    local c, g = book.claims[id], account(book, groundId)
    if not c or not g or g.kind ~= 'ground' or (c.state ~= 'carried' and c.state ~= 'stranded') then
        return false, 'drop state'
    end
    local a = account(book, c.carrier)
    if (a.stock[c.ware] or 0) ~= c.count then return false, 'drop cargo missing' end
    if c.state == 'carried' then add(account(book, c.destination).incoming, c.ware, -c.count) end
    a.stock[c.ware] = nil
    add(g.stock, c.ware, c.count)
    c.state = 'dropped'
    c.ground = groundId
    log(book, 'dropped', c)
    return true
end

function Book.Consume(book, id, ware, count, reason)
    local a = account(book, id)
    if not a or not positive(count) or Book.Available(book, id, ware) < count
        or type(reason) ~= 'string' or reason == '' then return false, 'consume unavailable' end
    add(a.stock, ware, -count)
    if a.stock[ware] == 0 then a.stock[ware] = nil end
    add(book.consumed, ware, count)
    book.events[#book.events + 1] = { kind = 'consumed', account = id, ware = ware, count = count, reason = reason }
    return true
end

function Book.Check(book)
    local stock, out, incoming, carriers = {}, {}, {}, {}
    for id in pairs(book.accounts) do out[id], incoming[id] = {}, {} end
    for _, c in pairs(book.claims) do
        if not positive(c.count) or not out[c.source] or not incoming[c.destination] then return false, 'invalid claim' end
        if c.state == 'reserved' then add(out[c.source], c.ware, c.count) end
        if c.state == 'reserved' or c.state == 'carried' then add(incoming[c.destination], c.ware, c.count) end
        if c.state == 'carried' or c.state == 'stranded' then
            if carriers[c.carrier] then return false, 'multiple cargo owners' end
            carriers[c.carrier] = c
        elseif c.state ~= 'reserved' and c.state ~= 'delivered' and c.state ~= 'cancelled' and c.state ~= 'dropped' then
            return false, 'unknown claim state'
        end
    end
    local function equal(a, b)
        for k, n in pairs(a) do if n ~= (b[k] or 0) then return false end end
        for k, n in pairs(b) do if n ~= (a[k] or 0) then return false end end
        return true
    end
    for id, a in pairs(book.accounts) do
        if not equal(a.outgoing, out[id]) or not equal(a.incoming, incoming[id]) then return false, 'orphan reservation: ' .. id end
        for ware, n in pairs(a.stock) do
            if not positive(n) or n < (a.outgoing[ware] or 0) then return false, 'invalid stock: ' .. id end
            add(stock, ware, n)
        end
        for ware, n in pairs(a.outgoing) do if n < 0 or n > (a.stock[ware] or 0) then return false, 'overreserved: ' .. id end end
        if a.kind == 'cargo' and next(a.stock) then
            local c = carriers[id]
            if not c or a.stock[c.ware] ~= c.count then return false, 'cargo without claim: ' .. id end
            for ware in pairs(a.stock) do if ware ~= c.ware then return false, 'multiple carried wares' end end
        end
    end
    for id, c in pairs(carriers) do
        local a = account(book, id)
        if not a or a.kind ~= 'cargo' or a.stock[c.ware] ~= c.count then return false, 'lost carried item' end
    end
    local balance = {}
    for ware, n in pairs(book.introduced) do balance[ware] = n - (book.consumed[ware] or 0) end
    for ware, n in pairs(book.consumed) do if n > (book.introduced[ware] or 0) then return false, 'excess consumption' end end
    if not equal(stock, balance) then return false, 'resource conservation' end
    return true
end

return Book
