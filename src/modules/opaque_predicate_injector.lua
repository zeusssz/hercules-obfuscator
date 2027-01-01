local Source = require("Parser/Source")

local OpaquePredicateInjector = {}

local TRUE_PREDICATES = {
    function()
        local n = math.random(10, 100)
        return string.format("%d %% %d == 0", n, n)
    end,
    function()
        local n = math.random(1, 100)
        return string.format("%d - %d == 0", n, n)
    end,
    function()
        local n = math.random(1, 100)
        return string.format("%d * 0 + %d == %d", n, n, n)
    end,
    function()
        local a = math.random(1, 50)
        local b = math.random(51, 100)
        return string.format("(not (%d >= %d)) == (%d < %d)", a, b, a, b)
    end,
    function() return "true" end,
    function()
        local n = math.random(1, 100)
        return string.format("%d >= %d", n, n)
    end,
    function()
        local n = math.random(1, 100)
        return string.format("not (%d ~= %d)", n, n)
    end,
    function()
        local a = math.random(1, 50)
        local b = a + math.random(1, 50)
        return string.format("%d + %d == %d", a, b - a, b)
    end,
}

local FALSE_PREDICATES = {
    function()
        local n = math.random(10, 100)
        return string.format("%d %% %d ~= 0", n, n)
    end,
    function()
        local n = math.random(1, 100)
        return string.format("%d ~= %d", n, n)
    end,
    function()
        local n = math.random(1, 100)
        return string.format("%d > %d", n, n)
    end,
    function()
        local a = math.random(1, 50)
        local b = a + math.random(1, 50)
        return string.format("(not (%d < %d)) == (%d >= %d)", a, b, a, b)
    end,
    function() return "false" end,
    function()
        local n = math.random(1, 100)
        return string.format("not (%d == %d)", n, n)
    end,
    function()
        local a = math.random(1, 50)
        local b = a + math.random(1, 50)
        return string.format("%d + %d ~= %d", a, b - a, b)
    end,
}

local function random_true_predicate()
    return TRUE_PREDICATES[math.random(#TRUE_PREDICATES)]()
end

local function random_false_predicate()
    return FALSE_PREDICATES[math.random(#FALSE_PREDICATES)]()
end

function OpaquePredicateInjector.process(code)
    local root = Source.parse(code)
    if not root then return code end
    local edits = {}
    for count, statement in ipairs(Source.statements(code, root)) do
        local condition = random_true_predicate()
        local replacement = "if " .. condition .. " then\n" .. code:sub(statement.first, statement.last) .. "\n"
        if count % 3 == 0 then
            replacement = replacement .. "elseif " .. random_false_predicate() .. " then\n"
        end
        Source.edit(edits, statement.first, statement.last, replacement .. "end")
    end
    return Source.apply(code, edits)
end

return OpaquePredicateInjector
