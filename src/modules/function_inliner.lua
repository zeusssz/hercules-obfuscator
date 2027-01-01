local Ast = require("Parser/Ast")
local Parser = require("Parser")
local config = require("config")

local FunctionInliner = {}

function FunctionInliner.process(code, options)
    if type(code) ~= "string" then return code end
    local root = config._ast
    if not root then
        local ok, parsed = Parser.parse(code, options)
        if not ok then return code end
        root = parsed.root
    end

    local definitions, called, call_refs = {}, {}, {}
    Ast.each(root, function(node)
        if node.kind == "StatLocalFunction" and node.name and node.func then
            definitions[node.name] = node
        elseif node.kind == "ExprCall" and node.func and node.func.kind == "ExprLocal" then
            called[node.func["local"]] = true
            call_refs[node.func] = true
        end
    end)
    local referenced = {}
    Ast.each(root, function(node)
        if node.kind == "ExprLocal" and not call_refs[node] then
            referenced[node["local"]] = true
        end
    end)

    local inline = {}
    for binding, definition in pairs(definitions) do
        local recursive = Ast.find(definition.func.body, function(node)
            return node.kind == "ExprCall" and node.func and node.func.kind == "ExprLocal"
                and node.func["local"] == binding
        end)
        if called[binding] and not recursive then inline[binding] = definition end
    end

    local removed = {}
    Ast.rewrite(root, function(node)
        if node.kind == "ExprCall" and node.func and node.func.kind == "ExprLocal" then
            local binding = node.func["local"]
            local definition = inline[binding]
            if definition then
                node.func = Ast.group(definition.func)
                if not referenced[binding] then
                    removed[definition] = true
                end
            end
        end
    end)

    local seen = {}
    local function strip(value)
        if type(value) ~= "table" or seen[value] then return end
        seen[value] = true
        if value[1] ~= nil then
            for i = #value, 1, -1 do
                if removed[value[i]] then table.remove(value, i) end
            end
        end
        for _, child in pairs(value) do strip(child) end
    end
    strip(root)

    local target = options and options.target or config.target or "lua"
    return Ast.render(root, { lower_compound = target ~= "luau" })
end

return FunctionInliner
