local Source = require("Parser/Source")

local DynamicCodeGenerator = {}

function DynamicCodeGenerator.process(code)
    local root = Source.parse(code)
    if not root then return code end
    local edits = {}
    for _, statement in ipairs(Source.statements(code, root)) do
        if not statement.vararg then
            local text = code:sub(statement.first, statement.last)
            Source.edit(edits, statement.first, statement.last, "do (function() " .. text .. " end)() end")
        end
    end
    return Source.apply(code, edits)
end

return DynamicCodeGenerator
