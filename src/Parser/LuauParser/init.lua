local Raw = require("Parser/LuauParser/Raw")

local Parser = {}

Parser.Syntax = require("Parser/LuauParser/Syntax")
Parser.Confusables = require("Parser/LuauParser/Confusables")
Parser.BraceType = Raw.BraceType
Parser.QuoteStyle = Raw.QuoteStyle
Parser.UnaryOp = Raw.UnaryOp
Parser.BinaryOp = Raw.BinaryOp
Parser.CstQuotes = Raw.CstQuotes
Parser.tokenize = Raw.tokenize
Parser.parse = Raw.parse

function Parser.Parse(source, options)
    assert(type(source) == "string", "Source must be a string")
    local ok, result = Raw.parse(source, {
        storeCstData = options == nil or options.StoreCstData ~= false,
    })
    if not ok then
        local messages = {}
        for _, err in ipairs(result.errors) do
            messages[#messages + 1] = err.message
        end
        error("Parser.Parse failed:\n" .. table.concat(messages, "\n"), 0)
    end
    return result
end

return Parser
