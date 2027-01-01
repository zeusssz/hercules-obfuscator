local Wrapper = {}

function Wrapper.process(code)
    local header, start = {}, 1
    while start <= #code do
        local newline = code:find("\n", start, true)
        local last = newline or #code
        local line = code:sub(start, last)
        local first = 1
        while line:sub(first, first) == " " or line:sub(first, first) == "\t" do first = first + 1 end
        local text = line:sub(first)
        if text:sub(1, 3) == "--[" then break end
        if text == "" or text == "\n" or text == "\r\n" or text:sub(1, 2) == "--"
            or (start == 1 and text:sub(1, 2) == "#!") then
            header[#header + 1] = line
            if not newline then
                header[#header + 1] = "\n"
                start = #code + 1
                break
            end
            start = newline + 1
        else
            break
        end
    end
    return table.concat(header) .. "(function(...)\n" .. code:sub(start) .. "\nend)()"
end

return Wrapper
