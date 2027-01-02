import re
from dataclasses import dataclass


@dataclass
class Token:
    text: str
    kind: str


OPERATORS = set((
    "...", "..=", "//=", "<<=", ">>=", "+=", "-=", "*=", "/=", "%=", "^=",
    "&=", "|=", "::", "->", "..", "//", "<<", ">>", "==", "~=", "<=", ">=",
))
COMPOUND = {op: op[:-1] for op in OPERATORS if op.endswith("=") and op not in ("==", "~=", "<=", ">=")}
PAIRS = {"(": ")", "[": "]", "{": "}"}
KEYWORDS = set("and break do else elseif end false for function goto if in local nil not or repeat return then true until while".split())


def tokens(source):
    result = []
    i = 0
    while i < len(source):
        start = i
        c = source[i]
        if c.isspace():
            i += 1
            while i < len(source) and source[i].isspace():
                i += 1
            kind = "space"
        elif source.startswith("--", i):
            match = re.match(r"--\[(=*)\[", source[i:])
            if match:
                close = "]" + match[1] + "]"
                end = source.find(close, i + len(match[0]))
                i = len(source) if end < 0 else end + len(close)
            else:
                end = source.find("\n", i)
                i = len(source) if end < 0 else end
            kind = "comment"
        elif c in "\"'":
            i += 1
            while i < len(source):
                if source[i] == "\\":
                    i += 2
                elif source[i] == c:
                    i += 1
                    break
                else:
                    i += 1
            kind = "string"
        elif c == "[" and re.match(r"\[(=*)\[", source[i:]):
            match = re.match(r"\[(=*)\[", source[i:])
            close = "]" + match[1] + "]"
            end = source.find(close, i + len(match[0]))
            i = len(source) if end < 0 else end + len(close)
            kind = "string"
        elif c == "`":
            i += 1
            while i < len(source):
                if source[i] == "\\":
                    i += 2
                elif source[i] == "`":
                    i += 1
                    break
                elif source[i] == "{":
                    i = interpolation_end(source, i)
                else:
                    i += 1
            kind = "interpolation"
        elif c.isalpha() or c == "_":
            i += 1
            while i < len(source) and (source[i].isalnum() or source[i] == "_"):
                i += 1
            kind = "word"
        elif c.isdigit():
            i += 1
            while i < len(source) and (source[i].isalnum() or source[i] in "_."):
                i += 1
            kind = "number"
        else:
            i += 1
            for length in (3, 2):
                if source[start:start + length] in OPERATORS:
                    i = start + length
                    break
            kind = "symbol"
        result.append(Token(source[start:i], kind))
    return result


def interpolation_end(source, i):
    depth = 1
    i += 1
    while i < len(source) and depth:
        if source[i] in "\"'":
            end = tokens(source[i:])[0].text
            i += len(end)
        elif source.startswith("--", i):
            end = source.find("\n", i)
            i = len(source) if end < 0 else end
        elif source[i] == "{":
            depth += 1
            i += 1
        elif source[i] == "}":
            depth -= 1
            i += 1
        else:
            i += 1
    return i


def significant(items):
    return [i for i, token in enumerate(items) if token.kind not in ("space", "comment")]


def matching(items, indices, start):
    stack = [PAIRS[items[start].text]]
    pos = indices.index(start) + 1
    for i in indices[pos:]:
        text = items[i].text
        if text in PAIRS:
            stack.append(PAIRS[text])
        elif text == stack[-1]:
            stack.pop()
            if not stack:
                return i
    raise ValueError("Unclosed delimiter: " + items[start].text)


def type_end(items, indices, start):
    i = indices.index(start)
    def value(i):
        if i >= len(indices):
            return i
        pos = indices[i]
        text = items[pos].text
        if text in ("{", "(", "["):
            end = matching(items, indices, pos)
            i = indices.index(end) + 1
        elif items[pos].kind in ("word", "number", "string") or text in ("...", "?", "true", "false"):
            i += 1
            while i < len(indices) and items[indices[i]].text == ".":
                i += 2
        else:
            return i
        while i < len(indices) and items[indices[i]].text == "?":
            i += 1
        while i < len(indices) and items[indices[i]].text in ("|", "&"):
            next_i = value(i + 1)
            if next_i == i + 1:
                break
            i = next_i
        if i < len(indices) and items[indices[i]].text == "->":
            next_i = value(i + 1)
            if next_i != i + 1:
                i = next_i
        return i
    return indices[value(i) - 1] + 1


def strip_types(items):
    indices = significant(items)
    erased = set()
    for n, pos in enumerate(indices):
        token = items[pos]
        text = token.text
        prev = indices[n - 1] if n else -1
        nxt = indices[n + 1] if n + 1 < len(indices) else -1
        if text == "type" and nxt >= 0 and items[nxt].kind == "word":
            following = indices[n + 2] if n + 2 < len(indices) else -1
            line_start = pos == 0 or "\n" in "".join(t.text for t in items[(prev + 1) if prev >= 0 else 0:pos])
            if following >= 0 and items[following].text == "=" and (line_start or prev >= 0 and items[prev].text == "export"):
                if prev >= 0 and items[prev].text == "export":
                    erased.add(prev)
                end = type_end(items, indices, indices[n + 3])
                erased.update(range(pos, end))
        elif text == "::":
            if nxt >= 0:
                erased.update(range(pos, type_end(items, indices, nxt)))
        elif text == ":" and prev >= 0 and nxt >= 0:
            function_return = False
            if items[prev].text == ")":
                depth = 1
                before = -1
                for j in reversed(indices[:n - 1]):
                    if items[j].text == ")":
                        depth += 1
                    elif items[j].text == "(":
                        depth -= 1
                        if depth == 0:
                            before = indices[indices.index(j) - 1]
                            break
                if before < 0:
                    continue
                if items[before].text == "function":
                    function_return = True
                elif items[before].kind == "word" and indices.index(before) > 0:
                    function_return = items[indices[indices.index(before) - 1]].text == "function"
            if function_return or items[prev].text == "..." or items[prev].kind == "word":
                after = indices[n + 2] if n + 2 < len(indices) else -1
                if items[nxt].kind == "word" and after >= 0 and items[after].text == "(":
                    continue
                if items[nxt].text in ("{", "(", "[") or items[nxt].kind == "word":
                    end = type_end(items, indices, nxt)
                    erased.update(range(pos, end))
    for i in erased:
        if items[i].kind not in ("space", "comment"):
            items[i].text = ""


def render_string(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "\\r") + '"'


def interpolate(token):
    value = token.text[1:-1]
    parts = []
    literal = ""
    i = 0
    while i < len(value):
        if value[i] == "\\" and i + 1 < len(value) and value[i + 1] in "\\`{}":
            literal += value[i + 1]
            i += 2
        elif value[i] == "{":
            if literal:
                parts.append(render_string(literal))
                literal = ""
            end = interpolation_end(value, i)
            parts.append("tostring(" + value[i + 1:end - 1] + ")")
            i = end
        else:
            literal += value[i]
            i += 1
    if literal or not parts:
        parts.append(render_string(literal))
    return "(" + " .. ".join(parts) + ")"


def conditional(items):
    indices = significant(items)
    positions = {pos: n for n, pos in enumerate(indices)}
    groups = {}
    stack = []
    for pos in indices:
        text = items[pos].text
        if text in PAIRS:
            stack.append(pos)
        elif stack and text == PAIRS[items[stack[-1]].text]:
            groups[stack.pop()] = pos

    def at(i):
        return items[indices[i]].text if 0 <= i < len(indices) else ""

    def expression_if(i):
        prev = at(i - 1)
        if prev not in ("=", ",", "(", "return", "then", "else", "elseif", "and", "or", "+", "-", "*", "/", "//", "%", "^", "..", "==", "~=", "<", ">", "<=", ">=", "not"):
            return False
        if prev in ("return", "then", "else", "elseif"):
            return "\n" not in "".join(t.text for t in items[indices[i - 1] + 1:indices[i]])
        return True

    def boundary(i):
        if i >= len(indices):
            return True
        text = at(i)
        if text in (",", ";", ")", "}", "]", "end", "else", "elseif", "until"):
            return True
        if i and "\n" in "".join(t.text for t in items[indices[i - 1] + 1:indices[i]]):
            if text in ("local", "if", "return", "while", "for", "repeat", "do", "break", "continue", "function"):
                return True
            if items[indices[i]].kind == "word" and at(i - 1) not in (
                "+", "-", "*", "/", "//", "%", "^", "..", "and", "or", "==", "~=", "<", ">", "<=", ">=", ".", ":", "=", ",",
            ):
                return True
        return False

    def expression(i):
        if at(i) == "if":
            return conditional_expr(i)[0]
        while i < len(indices) and not boundary(i):
            if at(i) in PAIRS and indices[i] in groups:
                i = positions[groups[indices[i]]] + 1
            elif at(i) == "if" and expression_if(i):
                i = conditional_expr(i)[0]
            else:
                i += 1
        return i

    def conditional_expr(i):
        start = i
        branches = []
        while True:
            condition = i + 1
            i = condition
            while i < len(indices) and at(i) != "then":
                if at(i) == "if" and expression_if(i):
                    i = conditional_expr(i)[0]
                elif at(i) in PAIRS and indices[i] in groups:
                    i = positions[groups[indices[i]]] + 1
                else:
                    i += 1
            if at(i) != "then":
                raise ValueError("Unclosed conditional expression")
            then = i
            i += 1
            end = expression(i)
            branches.append((condition, then, i, end))
            if at(end) == "elseif":
                i = end
                continue
            if at(end) != "else":
                line = sum(t.text.count("\n") for t in items[:indices[start]]) + 1
                context = " ".join(at(j) for j in range(max(start, end - 4), min(end + 4, len(indices))))
                raise ValueError(f"Conditional expression without else on line {line}: {context}")
            i = end + 1
            end = expression(i)
            branches.append((i, end))
            break
        return end, (start, branches)

    edits = {}
    def rewrite(i):
        end, parsed = conditional_expr(i)
        start, branches = parsed
        def part(a, b):
            stop = indices[b - 1] + 1 if b > a else indices[a]
            j = indices[a]
            result = []
            while j < stop:
                if j in edits and edits[j] == "":
                    j += 1
                elif j in edits:
                    result.append(edits[j])
                    j += 1
                else:
                    result.append(items[j].text)
                    j += 1
            return "".join(result)
        for j in range(i + 1, end):
            if at(j) == "if" and expression_if(j) and indices[j] not in edits:
                rewrite(j)
        output = part(branches[-1][0], branches[-1][1])
        for b in range(len(branches) - 2, -1, -1):
            condition, then, a, z = branches[b]
            true_part = part(a, z)
            condition_text = part(condition, then)
            output = "(" + condition_text + " and {" + true_part + "} or {" + output + "})[1]"
        edits[indices[start]] = output
        for j in range(indices[start] + 1, indices[end - 1] + 1):
            edits[j] = ""
        return end

    i = 0
    while i < len(indices):
        if at(i) == "if" and expression_if(i):
            i = rewrite(i)
        else:
            i += 1
    for pos, text in edits.items():
        items[pos].text = text


def compounds(items):
    indices = significant(items)
    for n, pos in enumerate(indices):
        token = items[pos]
        if token.text not in COMPOUND:
            continue
        end = n - 1
        start = end
        while start > 0:
            if items[indices[start]].text in ("]", ")"):
                closing = items[indices[start]].text
                opening = "[" if closing == "]" else "("
                depth = 1
                start -= 1
                while start >= 0 and depth:
                    text = items[indices[start]].text
                    if text == closing:
                        depth += 1
                    elif text == opening:
                        depth -= 1
                    if depth:
                        start -= 1
                if start > 0 and items[indices[start - 1]].kind == "word":
                    start -= 1
            elif start >= 2 and items[indices[start - 1]].text in (".", ":"):
                start -= 2
            else:
                break
        lhs = "".join(t.text for t in items[indices[start]:indices[end] + 1])
        token.text = "= " + lhs + " " + COMPOUND[token.text]


def loops(items):
    indices = significant(items)
    stack = []
    loop_info = {}
    for pos in indices:
        text = items[pos].text
        if text == "function":
            stack.append(("function", pos))
        elif text in ("while", "for", "repeat"):
            stack.append((text, pos))
        elif text == "if":
            n = indices.index(pos)
            prev = items[indices[n - 1]].text if n else ""
            same_line = n and "\n" not in "".join(t.text for t in items[indices[n - 1] + 1:pos])
            if prev not in ("=", ",", "(", "return", "then", "else", "elseif", "and", "or") or (
                prev in ("return", "then", "else", "elseif") and not same_line
            ):
                stack.append(("if", pos))
        elif text == "do" and stack and stack[-1][0] in ("while", "for") and "body" not in loop_info.get(stack[-1][1], {}):
            loop_info.setdefault(stack[-1][1], {})["body"] = pos
        elif text == "do":
            stack.append(("do", pos))
        elif text == "end" and stack:
            kind, start = stack.pop()
            if kind in ("while", "for"):
                loop_info.setdefault(start, {})["end"] = pos
        elif text == "until" and stack and stack[-1][0] == "repeat":
            kind, start = stack.pop()
            loop_info.setdefault(start, {})["end"] = pos
        elif text == "continue":
            for kind, start in reversed(stack):
                if kind == "function":
                    break
                if kind in ("while", "for", "repeat"):
                    loop_info.setdefault(start, {}).setdefault("continues", []).append(pos)
                    break
        elif text == "break":
            for kind, start in reversed(stack):
                if kind == "function":
                    break
                if kind in ("while", "for", "repeat"):
                    loop_info.setdefault(start, {}).setdefault("breaks", []).append(pos)
                    break
    for n, (start, data) in enumerate(loop_info.items()):
        if "continues" not in data:
            continue
        kind = items[start].text
        if kind == "repeat":
            raise ValueError("repeat loops with continue are not supported by the parser source")
        flag = "__hercules_loop_" + str(n)
        body = data["body"]
        end = data["end"]
        items[body].text += " local " + flag + " = false; repeat"
        items[end].text = "until true; if " + flag + " then break end " + items[end].text
        for pos in data["continues"]:
            items[pos].text = "break"
        for pos in data.get("breaks", []):
            if pos < end:
                items[pos].text = flag + " = true; break"


def namespace_locals(source):
    """Move module locals into a table so Lua's 200-local limit is not exceeded."""
    items = tokens(source)
    indices = significant(items)
    marker = "-- Parser module locals are namespaced to stay below Lua's 200-local limit."
    if any(token.kind == "comment" and token.text == marker for token in items):
        return source

    def ident(token):
        return token.kind == "word" and token.text not in KEYWORDS

    def walk():
        blocks = [set()]
        bindings = []
        references = []
        ctors = []
        pending_function = False
        function_parens = 0
        for_vars = []
        skip = set()
        for n, pos in enumerate(indices):
            token = items[pos]
            text = token.text
            prev = items[indices[n - 1]].text if n else ""
            nxt = n + 1

            def push(names=()):
                blocks.append(set(names))

            def pop():
                if len(blocks) > 1:
                    blocks.pop()

            if ident(token) or text in KEYWORDS:
                if function_parens:
                    if ident(token):
                        blocks[-1].add(text)
                    continue
                if text == "function":
                    pending_function = True
                elif text == "local":
                    if nxt < len(indices) and items[indices[nxt]].text == "function":
                        nxt += 1
                        if nxt < len(indices) and ident(items[indices[nxt]]):
                            name_pos = indices[nxt]
                            name = items[name_pos].text
                            bindings.append((name_pos, name, "function", len(blocks) == 1))
                            blocks[-1].add(name)
                            skip.add(name_pos)
                            pending_function = True
                    else:
                        while nxt < len(indices) and ident(items[indices[nxt]]):
                            name_pos = indices[nxt]
                            name = items[name_pos].text
                            bindings.append((name_pos, name, "variable", len(blocks) == 1))
                            blocks[-1].add(name)
                            nxt += 1
                            if nxt >= len(indices) or items[indices[nxt]].text != ",":
                                break
                            nxt += 1
                elif text == "for":
                    for_vars = []
                    while nxt < len(indices):
                        candidate = items[indices[nxt]]
                        if ident(candidate):
                            for_vars.append(candidate.text)
                            skip.add(indices[nxt])
                        elif candidate.text in ("=", "in"):
                            break
                        else:
                            break
                        nxt += 1
                elif text in ("then", "do"):
                    push(for_vars)
                    for_vars = []
                elif text == "repeat":
                    push()
                elif text == "else":
                    pop()
                    push()
                elif text == "elseif":
                    pop()
                elif text in ("end", "until"):
                    pop()
                elif ident(token) and pos not in skip:
                    is_key = prev in (".", ":")
                    if ctors and nxt < len(indices) and items[indices[nxt]].text == "=":
                        is_key = is_key or (prev == ctors[-1] and prev in ("{", ",", ";"))
                    if not is_key and not any(text in block for block in blocks[1:]):
                        references.append((pos, text))
            elif token.kind == "symbol":
                if text == "{":
                    ctors.append("{")
                elif text == "}":
                    if ctors:
                        ctors.pop()
                elif ctors and text in (",", ";"):
                    ctors[-1] = text
                elif text == "[" and ctors:
                    ctors[-1] = "["
                elif text == "(":
                    if pending_function:
                        pending_function = False
                        function_parens = 1
                        push()
                    else:
                        function_parens = 0
                elif text == ")" and function_parens:
                    function_parens -= 1
        return bindings, references

    bindings, references = walk()
    module = {name for _, name, _, top in bindings if top}
    namespace = "H"
    used = {token.text for token in items if ident(token)}
    while namespace in used:
        namespace += "_"
    edits = {}
    for pos, name in references:
        if name in module:
            edits[pos] = namespace + "." + name

    prev = {}
    following = {}
    for n, pos in enumerate(indices):
        if n:
            prev[pos] = indices[n - 1]
            following[indices[n - 1]] = pos

    top_bindings = [(pos, name, kind) for pos, name, kind, top in bindings if top]
    n = 0
    while n < len(top_bindings):
        pos, name, kind = top_bindings[n]
        if kind == "function":
            local_pos = prev[prev[pos]]
            edits[local_pos] = namespace + "." + name + " ="
            edits[pos] = ""
            n += 1
            continue
        names = [pos]
        while n + 1 < len(top_bindings):
            next_pos, _, next_kind = top_bindings[n + 1]
            after = following.get(names[-1])
            if next_kind != "variable" or after is None or items[after].text != "," or following.get(after) != next_pos:
                break
            names.append(next_pos)
            n += 1
        edits[prev[names[0]]] = ""
        for name_pos in names:
            edits[name_pos] = namespace + "." + items[name_pos].text
        after = following.get(names[-1])
        if after is None or items[after].text != "=":
            edits[names[-1]] += " = nil"
        n += 1

    header = "\n" + marker + "\nlocal " + namespace + " = {}\n\n"
    parts = []
    placed = False
    for pos, token in enumerate(items):
        if not placed and token.kind not in ("space", "comment"):
            if module:
                parts.append(header)
            placed = True
        parts.append(edits.get(pos, token.text))
    return "".join(parts)


def transpile(source):
    items = tokens(source)
    strip_types(items)
    for token in items:
        if token.kind == "interpolation":
            token.text = interpolate(token)
    conditional(items)
    compounds(items)
    loops(items)
    return "".join(token.text for token in items)
