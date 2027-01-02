local Parser = require("Parser")
local config = require("config")

local Source = {}

function Source.parse(code)
    if config._ast and config._ast_code == code then return config._ast end
    local ok, parsed = Parser.parse(code)
    if not ok then
        if config._pipeline_active then
            config._ast = nil
            config._ast_code = nil
        end
        return nil, parsed
    end
    if config._pipeline_active then
        config._ast = parsed.root
        config._ast_code = code
    end
    return parsed.root
end

function Source.offsets(code)
    local lines = { 1 }
    for i = 1, #code do
        if code:byte(i) == 10 then lines[#lines + 1] = i + 1 end
    end
    return lines
end

function Source.offset(lines, position)
    return lines[position.x + 1] + position.y
end

function Source.span(code, lines, node)
    local location = node.location
    if not location or not location.begin or not location.end_ then return nil end
    local first = Source.offset(lines, location.begin)
    local last = Source.offset(lines, location.end_) - 1
    if first < 1 or last < first or last > #code then return nil end
    return first, last
end

function Source.walk(root, visit)
    local seen = {}
    local function walk(value, parent, field)
        if type(value) ~= "table" or seen[value] then return end
        seen[value] = true
        if value.kind then visit(value, parent, field) end
        if value[1] ~= nil then
            for key, child in ipairs(value) do
                if type(child) == "table" then walk(child, value, key) end
            end
            return
        end
        if value.kind == "StatIf" then
            walk(value.condition, value, "condition")
            walk(value.thenbody, value, "thenbody")
            walk(value.elsebody, value, "elsebody")
        else
            for key, child in pairs(value) do
                if type(child) == "table" and key ~= "location" and key ~= "cstNode" and key ~= "local" then
                    walk(child, value, key)
                end
            end
        end
    end
    walk(root)
end

function Source.statements(code, root)
    local lines, statements, seen = Source.offsets(code), {}, {}
    local function walk(value)
        if value.kind then
            if seen[value] ~= nil then return seen[value][1], seen[value][2] end
            seen[value] = { false, false }
        end
        local has_function = value.kind == "ExprFunction"
        local has_vararg = value.kind == "ExprVarargs" or value.kind == "ExprVararg"
        if value[1] ~= nil then
            for _, child in ipairs(value) do
                if type(child) == "table" then
                    local child_function, child_vararg = walk(child)
                    if child_function then has_function = true end
                    if child_vararg then has_vararg = true end
                end
            end
        else
            for key, child in pairs(value) do
                if type(child) == "table" and key ~= "location" and key ~= "cstNode" and key ~= "local" then
                    local child_function, child_vararg = walk(child)
                    if child_function then has_function = true end
                    if child_vararg then has_vararg = true end
                end
            end
        end
        if (value.kind == "StatExpr" or value.kind == "StatAssign" or value.kind == "StatCompoundAssign")
            and not has_function then
            local first, last = Source.span(code, lines, value)
            if first then
                if value.hasSemicolon and code:byte(last) == 59 then last = last - 1 end
                statements[#statements + 1] = { first = first, last = last, vararg = has_vararg }
            end
        end
        if value.kind then seen[value] = { has_function, has_vararg } end
        return has_function, has_vararg
    end
    walk(root)
    table.sort(statements, function(a, b) return a.first < b.first end)
    return statements
end

function Source.names(root)
    local names = {}
    local function add(value)
        if type(value) == "string" then names[value] = true end
    end
    Source.walk(root, function(node)
        add(node.name)
        if type(node.name) == "table" then add(node.name.name) end
        if type(node["local"]) == "table" then add(node["local"].name) end
        if node.kind == "StatLocal" or node.kind == "StatForIn" then
            for _, binding in ipairs(node.vars) do add(binding.name) end
        elseif node.kind == "ExprFunction" then
            for _, binding in ipairs(node.args) do add(binding.name) end
        elseif node.kind == "StatFor" and node.var then
            add(node.var.name)
        end
    end)
    return names
end

function Source.edit(edits, first, last, replacement)
    if first and last then
        edits[#edits + 1] = { first = first, last = last, text = replacement }
    end
end

function Source.apply(code, edits)
    table.sort(edits, function(a, b) return a.first < b.first end)
    local parts, position = {}, 1
    local function ident(byte)
        return byte and ((byte >= 48 and byte <= 57) or (byte >= 65 and byte <= 90)
            or (byte >= 97 and byte <= 122) or byte == 95 or byte >= 128)
    end
    local function last_byte()
        for i = #parts, 1, -1 do
            if #parts[i] > 0 then return parts[i]:byte(#parts[i]) end
        end
    end
    for _, edit in ipairs(edits) do
        if edit.first < position then
            error("Overlapping parser source edits", 2)
        end
        parts[#parts + 1] = code:sub(position, edit.first - 1)
        if ident(last_byte()) and ident(edit.text:byte(1)) then parts[#parts + 1] = " " end
        parts[#parts + 1] = edit.text
        if ident(edit.text:byte(#edit.text)) and ident(code:byte(edit.last + 1)) then
            parts[#parts + 1] = " "
        end
        position = edit.last + 1
    end
    parts[#parts + 1] = code:sub(position)
    return table.concat(parts)
end

return Source
