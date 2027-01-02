local StringEncoder = {}
local Source = require("Parser/Source")

local function generateRandomName(len)
    len = len or math.random(8, 12)
    local charset = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
    local name = ""
    for _ = 1, len do
        local index = math.random(1, #charset)
        name = name .. charset:sub(index, index)
    end
    return name
end

local function isValidChar(byte)
    return (byte >= 48 and byte <= 57) or (byte >= 65 and byte <= 90) or (byte >= 97 and byte <= 122)
end

local function caesarCipher(data, offset)
    local result = {}
    local i = 1
    while i <= #data do
        local byte = data:byte(i)
        if isValidChar(byte) then
            local new_byte
            if byte >= 48 and byte <= 57 then
                new_byte = ((byte - 48 + offset) % 10) + 48
            elseif byte >= 65 and byte <= 90 then
                new_byte = ((byte - 65 + offset) % 26) + 65
            elseif byte >= 97 and byte <= 122 then
                new_byte = ((byte - 97 + offset) % 26) + 97
            end
            table.insert(result, string.char(new_byte))
        else
            table.insert(result, string.char(byte))
        end
        i = i + 1
    end
    return table.concat(result)
end

function StringEncoder.process(code)
    local root = Source.parse(code)
    if not root then return code end
    local names = Source.names(root)
    local function unique_name()
        local name
        repeat name = generateRandomName() until not names[name]
        names[name] = true
        return name
    end
    local random_decrypt_name = unique_name()
    local random_isvalidchar_name = unique_name()
    local random_result_name = unique_name()
    local random_code_name = unique_name()
    local random_offset_name = unique_name()
    local random_byte_name = unique_name()
    local random_new_byte_name = unique_name()

    local decode_function = [[
local function ]] .. random_isvalidchar_name .. [[(]] .. random_byte_name .. [[)
    return (]] .. random_byte_name .. [[ >= 48 and ]] .. random_byte_name .. [[ <= 57) or (]] .. random_byte_name .. [[ >= 65 and ]] .. random_byte_name .. [[ <= 90) or (]] .. random_byte_name .. [[ >= 97 and ]] .. random_byte_name .. [[ <= 122)
end

local function ]] .. random_decrypt_name .. [[(]] .. random_code_name .. [[, ]] .. random_offset_name .. [[)
    local ]] .. random_result_name .. [[ = {}
    for i = 1, #]] .. random_code_name .. [[ do
        local ]] .. random_byte_name .. [[ = ]] .. random_code_name .. [[:byte(i)
        if ]] .. random_isvalidchar_name .. [[(]] .. random_byte_name .. [[) then
            local ]] .. random_new_byte_name .. [[
            if ]] .. random_byte_name .. [[ >= 48 and ]] .. random_byte_name .. [[ <= 57 then
                ]] .. random_new_byte_name .. [[ = ((]] .. random_byte_name .. [[ - 48 - ]] .. random_offset_name .. [[ + 10) % 10) + 48
            elseif ]] .. random_byte_name .. [[ >= 65 and ]] .. random_byte_name .. [[ <= 90 then
                ]] .. random_new_byte_name .. [[ = ((]] .. random_byte_name .. [[ - 65 - ]] .. random_offset_name .. [[ + 26) % 26) + 65
            elseif ]] .. random_byte_name .. [[ >= 97 and ]] .. random_byte_name .. [[ <= 122 then
                ]] .. random_new_byte_name .. [[ = ((]] .. random_byte_name .. [[ - 97 - ]] .. random_offset_name .. [[ + 26) % 26) + 97
            end
            table.insert(]] .. random_result_name .. [[, string.char(]] .. random_new_byte_name .. [[))
        else
            table.insert(]] .. random_result_name .. [[, string.char(]] .. random_byte_name .. [[))
        end
    end
    return table.concat(]] .. random_result_name .. [[)
end
]]

    local lines, edits, literals = Source.offsets(code), {}, {}
    Source.walk(root, function(node, parent, field)
        if node.kind ~= "ExprConstantString" or (parent and parent.kind == "Record" and field == "key") then return end
        local first, last = Source.span(code, lines, node)
        if not first then return end
        literals[#literals + 1] = { first = first, last = last, value = node.value }
    end)
    table.sort(literals, function(a, b) return a.first < b.first end)
    for _, literal in ipairs(literals) do
        local offset = 1
        for i = 1, #literal.value do
            local byte = literal.value:byte(i)
            if isValidChar(byte) and (byte < 48 or byte > 57) then
                offset = math.max(offset, math.random(1, 25))
            end
        end
        Source.edit(edits, literal.first, literal.last, "(" .. random_decrypt_name .. "(" .. string.format("%q", caesarCipher(literal.value, offset)) .. ", " .. offset .. "))")
    end
    return decode_function .. "\n" .. Source.apply(code, edits)
end

return StringEncoder
