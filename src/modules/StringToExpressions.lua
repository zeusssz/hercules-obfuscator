local Source = require("Parser/Source")

local StringToExpressions = {}

function StringToExpressions.process(code)
    local root = Source.parse(code)
    if not root then return code end
    local lines, edits = Source.offsets(code), {}
    Source.walk(root, function(node, parent, field)
        if node.kind ~= "ExprConstantString" or node.value == "" then return end
        if parent and parent.kind == "Record" and field == "key" then return end
        local first, last = Source.span(code, lines, node)
        if not first then return end
        local parts = {}
        for i = 1, #node.value, 64 do
            local bytes = {}
            for j = i, math.min(i + 63, #node.value) do
                bytes[#bytes + 1] = tostring(node.value:byte(j))
            end
            parts[#parts + 1] = "string.char(" .. table.concat(bytes, ", ") .. ")"
        end
        local function concat(first, last)
            if first == last then return parts[first] end
            local middle = math.floor((first + last) / 2)
            return "(" .. concat(first, middle) .. " .. " .. concat(middle + 1, last) .. ")"
        end
        Source.edit(edits, first, last, "(" .. concat(1, #parts) .. ")")
    end)
    return Source.apply(code, edits)
end

return StringToExpressions
