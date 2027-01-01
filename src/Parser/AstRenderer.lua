local AstRenderer = {}
AstRenderer.indent = "    "

local table_concat = table.concat
local string_format = string.format

local BINARY_PREC = {
    [15] = 1,
    [14] = 2,
    [9] = 3, [8] = 3, [10] = 3, [11] = 3, [12] = 3, [13] = 3,
    [17] = 4,
    [18] = 5,
    [16] = 6,
    [19] = 7, [20] = 7,
    [7] = 8,
    [0] = 9, [1] = 9,
    [2] = 10, [3] = 10, [4] = 10, [5] = 10,
    [6] = 12,
}
local UNARY_PREC = 11
local POW_PREC = 12

local RIGHT_ASSOC = { [7] = true, [6] = true }

local BINARY_TEXT = {
    [15] = "or", [14] = "and",
    [9] = "==", [8] = "~=", [10] = "<", [11] = "<=", [12] = ">", [13] = ">=",
    [17] = "|", [18] = "~", [16] = "&", [19] = "<<", [20] = ">>",
    [7] = "..", [0] = "+", [1] = "-", [2] = "*", [3] = "/", [4] = "//", [5] = "%",
    [6] = "^",
}
local UNARY_TEXT = { [0] = "not", [1] = "-", [2] = "#", [3] = "~" }
local COMPOUND_TEXT = {
    [0] = "+=", [1] = "-=", [2] = "*=", [3] = "/=", [4] = "//=", [5] = "%=",
    [6] = "^=", [7] = "..=", [19] = "<<=", [20] = ">>=", [16] = "&=", [17] = "|=",
}

local function num_to_literal(value)
    if type(value) ~= "number" then return tostring(value) end

    return string_format("%.17g", value):gsub("e%+", "e")
end

local function str_to_literal(value)
    return string_format("%q", value)
end

local function interp_literal(value)
    local parts = {}
    for i = 1, #value do
        local char = value:sub(i, i)
        if char == "\\" or char == "`" or char == "{" or char == "}" then
            parts[#parts + 1] = "\\" .. char
        elseif char == "\n" then
            parts[#parts + 1] = "\\n"
        elseif char == "\r" then
            parts[#parts + 1] = "\\r"
        elseif char == "\t" then
            parts[#parts + 1] = "\\t"
        else
            parts[#parts + 1] = char
        end
    end
    return table_concat(parts)
end

local render_expr
local render_type

local function render_type_list(list)
    local parts = {}
    for _, entry in ipairs(list or {}) do
        parts[#parts + 1] = render_type(entry.type or entry.typePack or entry)
    end
    return table_concat(parts, ", ")
end

render_type = function(node)
    if not node then return "" end
    local kind = node.kind
    if kind == "TypeReference" then
        local name = node.prefix and (node.prefix .. "." .. node.name) or node.name
        if node.hasParameterList then return name .. "<" .. render_type_list(node.parameters) .. ">" end
        return name
    elseif kind == "TypeUnion" or kind == "TypeIntersection" then
        local parts = {}
        for _, entry in ipairs(node.types) do
            if entry.kind == "TypeOptional" and #parts > 0 then
                parts[#parts] = parts[#parts] .. "?"
            else
                parts[#parts + 1] = render_type(entry)
            end
        end
        return table_concat(parts, kind == "TypeUnion" and " | " or " & ")
    elseif kind == "TypeOptional" then
        return "?"
    elseif kind == "TypeGroup" then
        return "(" .. render_type(node.type) .. ")"
    elseif kind == "TypeSingletonBool" then
        return node.value and "true" or "false"
    elseif kind == "TypeSingletonString" then
        return str_to_literal(node.value)
    elseif kind == "TypeTypeof" then
        return "typeof(" .. render_expr(node.expr) .. ")"
    elseif kind == "TypePackExplicit" then
        local text = render_type_list(node.types)
        if node.tailType then
            if text ~= "" then text = text .. ", " end
            text = text .. render_type(node.tailType)
        end
        return "(" .. text .. ")"
    elseif kind == "TypePackVariadic" then
        return "..." .. render_type(node.variadicType)
    elseif kind == "TypePackGeneric" then
        return node.genericName .. "..."
    elseif kind == "TypeTable" then
        local parts = {}
        for _, prop in ipairs(node.props or {}) do
            local name = prop.name and prop.name.value or (prop.key and prop.key.value) or ""
            parts[#parts + 1] = name .. ": " .. render_type(prop.type)
        end
        if node.indexer then
            parts[#parts + 1] = "[" .. render_type(node.indexer.indexType) .. "]: " .. render_type(node.indexer.resultType)
        end
        return "{ " .. table_concat(parts, ", ") .. " }"
    elseif kind == "TypeFunction" then
        return "(" .. render_type_list(node.argTypes.types) .. ") -> " .. render_type(node.returnTypes)
    end
    return ""
end

local function render_expr_at(e, context_prec, is_right)
    if type(e) ~= "table" then return "" end
    if e.kind ~= "ExprBinary" then
        local body = render_expr(e)
        if e.kind == "ExprUnary" and context_prec > UNARY_PREC then
            return "(" .. body .. ")"
        end
        return body
    end
    local child_prec = BINARY_PREC[e.op] or 0
    local need
    if child_prec < context_prec then
        need = true
    elseif child_prec == context_prec then

        need = is_right and (not RIGHT_ASSOC[child_prec])
    else
        need = false
    end
    if need then
        return "(" .. render_expr(e) .. ")"
    end
    return render_expr(e)
end

local function render_arguments(args)
    local parts = {}
    for _, a in ipairs(args) do
        parts[#parts + 1] = render_expr(a)
    end
    return table_concat(parts, ", ")
end

local function render_params(args, vararg)
    local parts = {}
    for _, a in ipairs(args) do
        parts[#parts + 1] = a.name or ""
    end
    if vararg then
        parts[#parts + 1] = "..."
    end
    return table_concat(parts, ", ")
end

local function render_local_bindings(names)
    local parts = {}
    for _, n in ipairs(names) do
        parts[#parts + 1] = n.name or ""
    end
    return table_concat(parts, ", ")
end

local function starts_with_group(statement)
    local expr
    if statement.kind == "StatExpr" then
        expr = statement.expr
    elseif statement.kind == "StatAssign" then
        expr = statement.vars[1]
    elseif statement.kind == "StatCompoundAssign" then
        expr = statement.var
    end
    while expr and (expr.kind == "ExprIndexExpr" or expr.kind == "ExprIndexName") do
        expr = expr.expr
    end
    return expr and expr.kind == "ExprCall" and expr.func and expr.func.kind == "ExprGroup"
end

local function render_block_lines(block, indent_line)

    local stmts = (type(block) == "table" and block.body) or block or {}
    local lines = {}
    for i, st in ipairs(stmts) do
        local s = AstRenderer.render_stat(st, indent_line)
        if s ~= "" then
            local previous = stmts[i - 1]
            if #lines > 0 and previous and
                (previous.kind == "StatExpr" or previous.kind == "StatAssign" or
                 previous.kind == "StatCompoundAssign" or previous.kind == "StatLocal") and
                starts_with_group(st) then
                lines[#lines] = lines[#lines] .. ";"
            end
            lines[#lines + 1] = s
        end
    end
    return lines
end

local render_function

render_function = function(fn, ind)
    local head = "function(" .. render_params(fn.args, fn.vararg) .. ")"
    local child = AstRenderer.indent .. ind
    local inner = table_concat(render_block_lines(fn.body, child), "\n")
    if #inner == 0 then
        return head .. " end"
    end
    return head .. "\n" .. inner .. "\n" .. ind .. "end"
end

local function render_table_item(item)
    local kind = item.kind
    if kind == "List" then
        return render_expr(item.value)
    elseif kind == "Record" then
        local key_name
        if type(item.key) == "table" and item.key.kind == "ExprConstantString" then
            key_name = item.key.value
        else
            key_name = render_expr(item.key)
        end
        if key_name and key_name:match("^[%a_][%w_]*$") then
            return key_name .. " = " .. render_expr(item.value)
        end
        return "[" .. str_to_literal(key_name) .. "] = " .. render_expr(item.value)
    elseif kind == "General" then
        return "[" .. render_expr(item.key) .. "] = " .. render_expr(item.value)
    elseif kind == "Map" then
        return "[" .. render_expr(item.key) .. "] = " .. render_expr(item.value)
    else
        return render_expr(item.value)
    end
end

local function render_table(tbl)
    local parts = {}
    for _, it in ipairs(tbl.items) do
        parts[#parts + 1] = render_table_item(it)
    end
    if #parts == 0 then
        return "{}"
    end
    return "{ " .. table_concat(parts, ", ") .. " }"
end

render_expr = function(e)
    local kind = e.kind
    if kind == "ExprGlobal" then
        return e.name
    elseif kind == "ExprLocal" then
        return e["local"] and e["local"].name or ""
    elseif kind == "ExprConstantNumber" then
        return num_to_literal(e.value)
    elseif kind == "ExprConstantInteger" then
        if e.low == nil then return e.cstNode and e.cstNode.value or "" end
        return string_format("%.0f", e.low + e.high * 4294967296)
    elseif kind == "ExprConstantString" then
        return str_to_literal(e.value)
    elseif kind == "ExprConstantBool" then
        return e.value and "true" or "false"
    elseif kind == "ExprConstantNil" then
        return "nil"
    elseif kind == "ExprVarargs" or kind == "ExprVararg" then
        return "..."
    elseif kind == "ExprFunction" then
        return render_function(e, "")
    elseif kind == "ExprBinary" then
        local prec = BINARY_PREC[e.op] or 0
        local left = render_expr_at(e.left, prec, false)
        local right = render_expr_at(e.right, prec + (RIGHT_ASSOC[prec] and 0 or 1), true)
        return left .. " " .. BINARY_TEXT[e.op] .. " " .. right
    elseif kind == "ExprUnary" then
        local op = UNARY_TEXT[e.op]
        local arg = render_expr_at(e.expr, UNARY_PREC, true)
        if op == "not" then
            return "not " .. arg
        end
        if op == "-" and e.expr.kind == "ExprUnary" and e.expr.op == 1 then
            return "- " .. arg
        end
        return op .. arg
    elseif kind == "ExprGroup" then
        return "(" .. render_expr(e.expr) .. ")"
    elseif kind == "ExprCall" then
        return render_expr(e.func) .. "(" .. render_arguments(e.args) .. ")"
    elseif kind == "ExprIndexName" then
        if e.op == 58 then
            return render_expr(e.expr) .. ":" .. (e.index or "")
        end
        return render_expr(e.expr) .. "." .. (e.index or "")
    elseif kind == "ExprIndexExpr" then
        return render_expr(e.expr) .. "[" .. render_expr(e.index) .. "]"
    elseif kind == "ExprTable" then
        return render_table(e)
    elseif kind == "ExprIfElse" then
        return "(if " .. render_expr(e.condition) .. " then "
            .. render_expr(e.trueExpr) .. " else " .. render_expr(e.falseExpr) .. ")"
    elseif kind == "ExprInterpString" then
        local parts = { "`" }
        for i, text in ipairs(e.strings) do
            parts[#parts + 1] = interp_literal(text)
            if e.expressions[i] then
                parts[#parts + 1] = "{" .. render_expr(e.expressions[i]) .. "}"
            end
        end
        parts[#parts + 1] = "`"
        return table_concat(parts)
    elseif kind == "ExprTypeof" then
        return "typeof(" .. render_expr(e.expr) .. ")"
    elseif kind == "ExprTypeAssertion" then
        local expr = render_expr(e.expr)
        if AstRenderer.lower_compound then return expr end
        return expr .. " :: " .. render_type(e.annotation)
    elseif kind == "ExprInstantiate" then
        return render_expr(e.expr) .. "<<" .. render_type_list(e.typeArguments) .. ">>"
    end
    return ""
end

function AstRenderer.render_stat(st, ind)
    ind = ind or ""
    local I = AstRenderer.indent
    local head = ind
    local kind = st.kind

    if kind == "StatLocal" then
        local vars = render_local_bindings(st.vars)
        local init = ""
        if st.values and #st.values > 0 then
            init = " = " .. render_arguments(st.values)
        end
        return head .. "local " .. vars .. init
    elseif kind == "StatLocalFunction" then
        local name = st.name and st.name.name or ""
        local fn = st.func
        local child = ind .. I
        local inner = table_concat(render_block_lines(fn.body, child), "\n")
        local s = head .. "local function " .. name .. "(" .. render_params(fn.args, fn.vararg) .. ")"
        if #inner == 0 then
            return s .. " end"
        end
        return s .. "\n" .. inner .. "\n" .. ind .. "end"
    elseif kind == "StatFunction" then
        local fname = render_expr(st.name)
        local fn = st.func
        local child = ind .. I
        local inner = table_concat(render_block_lines(fn.body, child), "\n")
        local s = head .. "function " .. fname .. "(" .. render_params(fn.args, fn.vararg) .. ")"
        if #inner == 0 then
            return s .. " end"
        end
        return s .. "\n" .. inner .. "\n" .. ind .. "end"
    elseif kind == "StatAssign" then
        return head .. render_arguments(st.vars) .. " = " .. render_arguments(st.values)
    elseif kind == "StatCompoundAssign" then
        local var = render_expr(st.var)
        if AstRenderer.lower_compound then

            return head .. var .. " = " .. var .. " " .. (BINARY_TEXT[st.op] or "") .. " " .. render_expr(st.value)
        end
        return head .. var .. " " .. (COMPOUND_TEXT[st.op] or "") .. " " .. render_expr(st.value)
    elseif kind == "StatExpr" then
        return head .. render_expr(st.expr)
    elseif kind == "StatBreak" then
        return head .. "break"
    elseif kind == "StatContinue" then
        return head .. "continue"
    elseif kind == "StatReturn" then
        if st.list and #st.list > 0 then
            return head .. "return " .. render_arguments(st.list)
        end
        return head .. "return"
    elseif kind == "StatIf" then
        return render_if_stat(st, ind)
    elseif kind == "StatWhile" then
        local child = ind .. I
        local inner = table_concat(render_block_lines(st.body, child), "\n")
        return head .. "while " .. render_expr(st.condition) .. " do\n"
            .. inner .. "\n" .. ind .. "end"
    elseif kind == "StatRepeat" then
        local child = ind .. I
        local inner = table_concat(render_block_lines(st.body, child), "\n")
        return head .. "repeat\n" .. inner .. "\n" .. ind .. "until " .. render_expr(st.condition)
    elseif kind == "StatFor" then
        local child = ind .. I
        local inner = table_concat(render_block_lines(st.body, child), "\n")
        local step = st.step and (", " .. render_expr(st.step)) or ""
        return head .. "for " .. (st.var and st.var.name or "") .. " = "
            .. render_expr(st.from) .. ", " .. render_expr(st.to) .. step .. " do\n"
            .. inner .. "\n" .. ind .. "end"
    elseif kind == "StatForIn" then
        local child = ind .. I
        local inner = table_concat(render_block_lines(st.body, child), "\n")
        return head .. "for " .. render_local_bindings(st.vars) .. " in "
            .. render_arguments(st.values) .. " do\n" .. inner .. "\n" .. ind .. "end"
    elseif kind == "StatBlock" then
        local child = ind .. I
        local inner = table_concat(render_block_lines(st.body, child), "\n")
        return head .. "do\n" .. inner .. "\n" .. ind .. "end"
    elseif kind == "StatGoto" then
        return head .. "goto " .. (st.label and st.label.name or "")
    elseif kind == "StatLabel" then
        return head .. "::" .. (st.label and st.label.name or "") .. "::"
    end
    return ""
end

function render_if_stat(st, ind)
    local I = AstRenderer.indent
    local out = {}
    local function emit_if(s)
        local child = ind .. I
        out[#out + 1] = ind .. "if " .. render_expr(s.condition) .. " then"
        out[#out + 1] = table_concat(render_block_lines(s.thenbody, child), "\n")
        return s.elsebody
    end
    local elsebody = emit_if(st)
    while type(elsebody) == "table" and elsebody.kind == "StatIf" do
        local child = ind .. I
        out[#out + 1] = ind .. "elseif " .. render_expr(elsebody.condition) .. " then"
        out[#out + 1] = table_concat(render_block_lines(elsebody.thenbody, child), "\n")
        elsebody = elsebody.elsebody
    end
    if type(elsebody) == "table" then
        local child = ind .. I
        out[#out + 1] = ind .. "else"
        out[#out + 1] = table_concat(render_block_lines(elsebody, child), "\n")
    end
    out[#out + 1] = ind .. "end"
    local parts = {}
    for _, l in ipairs(out) do
        if l ~= "" then parts[#parts + 1] = l end
    end
    return table_concat(parts, "\n")
end

function AstRenderer.render(ast, opts)
    opts = opts or {}
    AstRenderer.indent = opts.indent or "    "

    if opts.lower_compound ~= nil then
        AstRenderer.lower_compound = opts.lower_compound
    else
        AstRenderer.lower_compound = true
    end
    local lines = render_block_lines(ast, "")
    return table_concat(lines, "\n")
end

AstRenderer.render_expr = render_expr

return AstRenderer
