local StringEncoder = {}

-- Return the final byte of a Lua long bracket (including its delimiters),
-- or nil if there is no opener at pos. Preserve incomplete literals to EOF.
local function longBracketEnd(code, pos)
    local equals = code:match("^%[(=*)%[", pos)
    if equals == nil then return nil end
    local close = "]" .. equals .. "]"
    local _, finish = code:find(close, pos + #equals + 2, true)
    return finish or #code
end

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
        if byte == 92 and i < #data then
            local next_byte = data:byte(i + 1)
            table.insert(result, string.char(byte))
            table.insert(result, string.char(next_byte))
            i = i + 1
        elseif isValidChar(byte) then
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

local function findStringEnd(code, pos, quote)
    pos = pos + 1
    while pos <= #code do
        local c = code:sub(pos, pos)
        if c == "\\" then
            pos = pos + 2
        elseif c == quote then
            return pos + 1
        else
            pos = pos + 1
        end
    end
    return pos
end

function StringEncoder.process(code)
    local random_decrypt_name = generateRandomName()
    local random_isvalidchar_name = generateRandomName()
    local random_result_name = generateRandomName()
    local random_code_name = generateRandomName()
    local random_offset_name = generateRandomName()
    local random_byte_name = generateRandomName()
    local random_new_byte_name = generateRandomName()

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

    local parts = {}
    local pos = 1

    while pos <= #code do
        local ch = code:sub(pos, pos)

        -- Long strings and comments are opaque, even with = delimiters.
        local long_end = ch == "[" and longBracketEnd(code, pos)
        if long_end then
            table.insert(parts, code:sub(pos, long_end))
            pos = long_end + 1
            goto continue
        end

        if ch == "-" and code:sub(pos + 1, pos + 1) == "-" then
            local comment_end = longBracketEnd(code, pos + 2) or code:find("\n", pos) or #code
            table.insert(parts, code:sub(pos, comment_end))
            pos = comment_end + 1
            goto continue
        end

        if ch == '"' or ch == "'" then
            local quote = ch
            local end_pos = findStringEnd(code, pos, quote)
            local str_content = code:sub(pos + 1, end_pos - 2)
            local offset = 0
            for i = 1, #str_content do
                local b = str_content:byte(i)
                if isValidChar(b) then
                    if b >= 48 and b <= 57 then
                        offset = math.max(offset, 1)
                    else
                        offset = math.max(offset, math.random(1, 25))
                    end
                end
            end
            if offset == 0 then offset = 1 end
            local encoded_str = caesarCipher(str_content, offset)
            table.insert(parts, random_decrypt_name .. "(" .. quote .. encoded_str .. quote .. ", " .. offset .. ")")
            pos = end_pos
            goto continue
        end

        table.insert(parts, ch)
        pos = pos + 1
        ::continue::
    end

    return decode_function .. "\n" .. table.concat(parts)
end

StringEncoder.longBracketEnd = longBracketEnd

return StringEncoder
