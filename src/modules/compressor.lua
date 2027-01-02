local Parser = require("Parser")
local Source = require("Parser/Source")

local Compressor = {}

local keywords = {
    ["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true,
    ["elseif"] = true, ["end"] = true, ["false"] = true, ["for"] = true,
    ["function"] = true, ["goto"] = true, ["if"] = true, ["in"] = true,
    ["local"] = true, ["nil"] = true, ["not"] = true, ["or"] = true,
    ["repeat"] = true, ["return"] = true, ["then"] = true, ["true"] = true,
    ["until"] = true, ["while"] = true,
}

local closing = { ["end"] = true, ["else"] = true, ["elseif"] = true, ["until"] = true }
local open_block = { ["then"] = true, ["do"] = true, ["else"] = true, ["repeat"] = true }

local function is_word(token)
    return token.type == 280 or token.type == 281 or keywords[token.text]
end

local function is_comment(token)
    return token.type == 282 or token.type == 283 or token.type == 287
end

local function separator(previous, current, starts, function_bodies, newline)
    if previous.text == ";" then return "" end
    if current.text == ";" then return "" end
    if newline and starts[current.first] and not function_bodies[current.first] and not closing[current.text] and
        not open_block[previous.text] and not closing[previous.text] and
        previous.text ~= "function" and previous.text ~= "return" and
        previous.text ~= "break" and previous.text ~= "continue" then
        return ";"
    end
    if is_word(previous) and is_word(current) then return " " end
    if previous.type == 284 and is_word(current) then return " " end
    if keywords[previous.text] and (current.type == 278 or current.type == 279) then return " " end
    if previous.text == "return" and current.text == "(" then return " " end
    if closing[current.text] and is_word(previous) then return " " end
    if closing[previous.text] and is_word(current) then return " " end
    if previous.text == "-" and current.text == "-" then return " " end
    if previous.type == 280 and current.text:sub(1, 1) == "." then return " " end
    if previous.text:sub(-1) == "." and current.text:sub(1, 1) == "." then return " " end
    if previous.text == "<" and current.text == "<" or previous.text == ">" and current.text == ">" then return " " end
    if (previous.text == "<" or previous.text == ">" or previous.text == "~") and current.text == "=" then return " " end
    return ""
end

function Compressor.process(code)
    if type(code) ~= "string" then error("Input code must be a string.", 2) end
    local root = Source.parse(code)
    if not root then return code end
    local lines, starts, function_bodies = Source.offsets(code), {}, {}
    Source.walk(root, function(node)
        if node.kind and node.kind:sub(1, 4) == "Stat" and node.kind ~= "StatBlock" then
            local first = Source.span(code, lines, node)
            if first then starts[first] = true end
        end
        if node.kind == "ExprFunction" and node.body and node.body.body[1] then
            local first = Source.span(code, lines, node.body.body[1])
            if first then function_bodies[first] = true end
        end
    end)

    local tokens = {}
    for _, token in ipairs(Parser.LuauParser.tokenize(code)) do
        if not is_comment(token) then
            local first = Source.offset(lines, token.begin)
            local last = Source.offset(lines, token.end_) - 1
            if first > 0 and last >= first and last <= #code then
                tokens[#tokens + 1] = {
                    type = token.type, text = code:sub(first, last),
                    first = first, last = last, line = token.begin.x,
                }
            end
        end
    end

    local parts, previous = {}, nil
    for _, token in ipairs(tokens) do
        if previous then
            parts[#parts + 1] = separator(previous, token, starts, function_bodies, token.line > previous.line)
        end
        parts[#parts + 1] = token.text
        previous = token
    end
    return table.concat(parts)
end

return Compressor
