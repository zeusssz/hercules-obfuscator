--!optimize 2
--!strict
--!native

-- // Parser Settings

local LuauIntegerType2 = false
local LuauExportValueSyntax = false
local DebugLuauNoInline = false
local DebugLuauUserDefinedClasses = false
local LuauAllowGlobalDeclarationToBeCalledClass = false
local LuauDisallowExternClassInTypeDefinitions = false
local LuauTableEntriesDontNeedToMatchIndent = true
local LuauStoreConstKeywordBegin = true

local LuauParseErrorLimit = 100

-- // Requires modules

local Confusables = require("@self/Confusables")
local Syntax = require("@self/Syntax")

local EmptyArray = table.freeze({})

local hotcommentHeader = true

-- // String types

local BraceType = {
	InterpolatedString = 0,
	Normal = 1,
}

local QuoteStyle = {
	QuotedSimple = 0,
	QuotedSingle = 1,
	QuotedRaw = 2,
	Unquoted = 3,
}

local CstQuotes = {
	QuotedSingle = 0, -- ''
	QuotedDouble = 1, -- ""
	QuotedRaw = 2, -- [[]]
	QuotedInterp = 3, -- ``
}

-- // Lookup for keywords
local ReversedKeywords = {
	[291] = "and",
	[292] = "break",
	[293] = "do",
	[294] = "else",
	[295] = "elseif",
	[296] = "end",
	[297] = "false",
	[298] = "for",
	[299] = "function",
	[300] = "if",
	[301] = "in",
	[302] = "local",
	[303] = "nil",
	[304] = "not",
	[305] = "or",
	[306] = "repeat",
	[307] = "return",
	[308] = "then",
	[309] = "true",
	[310] = "until",
	[311] = "while",
}

local IdentifierCharacters = buffer.create(256)
buffer.writeu8(IdentifierCharacters, 95, 1)
for Byte = 65, 90 do
	buffer.writeu8(IdentifierCharacters, Byte, 1)
end
for Byte = 97, 122 do
	buffer.writeu8(IdentifierCharacters, Byte, 1)
end
for Byte = 48, 57 do
	buffer.writeu8(IdentifierCharacters, Byte, 2)
end

local SimpleTokens = buffer.create(512)
buffer.writeu16(SimpleTokens, 40 * 2, 40) -- (
buffer.writeu16(SimpleTokens, 41 * 2, 41) -- )
buffer.writeu16(SimpleTokens, 93 * 2, 93) -- ]
buffer.writeu16(SimpleTokens, 59 * 2, 59) -- ;
buffer.writeu16(SimpleTokens, 44 * 2, 44) -- ,
buffer.writeu16(SimpleTokens, 35 * 2, 35) -- #
buffer.writeu16(SimpleTokens, 63 * 2, 63) -- ?
buffer.writeu16(SimpleTokens, 38 * 2, 38) -- &
buffer.writeu16(SimpleTokens, 124 * 2, 124) -- |
buffer.writeu16(SimpleTokens, 61 * 2, 257) -- ==
buffer.writeu16(SimpleTokens, 60 * 2, 258) -- <=
buffer.writeu16(SimpleTokens, 62 * 2, 259) -- >=
buffer.writeu16(SimpleTokens, 126 * 2, 260) -- ~=
buffer.writeu16(SimpleTokens, 43 * 2, 270) -- +=
buffer.writeu16(SimpleTokens, 42 * 2, 272) -- *=
buffer.writeu16(SimpleTokens, 37 * 2, 275) -- %=
buffer.writeu16(SimpleTokens, 94 * 2, 276) -- ^=

-- // Lookup for operators

local BinaryOp = {
	Add = 0,
	Sub = 1,
	Mul = 2,
	Div = 3,
	FloorDiv = 4,
	Mod = 5,
	Pow = 6,
	Concat = 7,
	CompareNe = 8,
	CompareEq = 9,
	CompareLt = 10,
	CompareLe = 11,
	CompareGt = 12,
	CompareGe = 13,
	And = 14,
	Or = 15,
	BitAnd = 16,
	BitOr = 17,
	BitXor = 18,
	ShiftLeft = 19,
	ShiftRight = 20,
}

local BinaryPriority = {
	[BinaryOp.Add] = { 6, 6 },
	[BinaryOp.Sub] = { 6, 6 },
	[BinaryOp.Mul] = { 7, 7 },
	[BinaryOp.Div] = { 7, 7 },
	[BinaryOp.FloorDiv] = { 7, 7 },
	[BinaryOp.Mod] = { 7, 7 },
	[BinaryOp.Pow] = { 10, 9 },
	[BinaryOp.Concat] = { 5, 4 },
	[BinaryOp.CompareNe] = { 3, 3 },
	[BinaryOp.CompareEq] = { 3, 3 },
	[BinaryOp.CompareLt] = { 3, 3 },
	[BinaryOp.CompareLe] = { 3, 3 },
	[BinaryOp.CompareGt] = { 3, 3 },
	[BinaryOp.CompareGe] = { 3, 3 },
	[BinaryOp.And] = { 2, 2 },
	[BinaryOp.Or] = { 1, 1 },
	[BinaryOp.BitOr] = { 4, 4 },
	[BinaryOp.BitXor] = { 5, 5 },
	[BinaryOp.BitAnd] = { 6, 6 },
	[BinaryOp.ShiftLeft] = { 7, 7 },
	[BinaryOp.ShiftRight] = { 7, 7 },
}

local CompoundLookup = {
	[274] = BinaryOp.FloorDiv, -- FloorDivAssign
	[277] = BinaryOp.Concat, -- ConcatAssign
	[275] = BinaryOp.Mod, -- ModAssign
	[276] = BinaryOp.Pow, -- PowAssign
	[270] = BinaryOp.Add, -- AddAssign
	[271] = BinaryOp.Sub, -- SubAssign
	[272] = BinaryOp.Mul, -- MulAssign
	[273] = BinaryOp.Div, -- DivAssign
	[313] = BinaryOp.ShiftLeft,
	[314] = BinaryOp.ShiftRight,
	[315] = BinaryOp.BitAnd,
	[316] = BinaryOp.BitOr,
}

local BinaryOpLookup = {
	[43] = BinaryOp.Add,
	[45] = BinaryOp.Sub,
	[42] = BinaryOp.Mul,
	[47] = BinaryOp.Div,

	[265] = BinaryOp.FloorDiv, -- FloorDiv

	[37] = BinaryOp.Mod,
	[94] = BinaryOp.Pow,

	[261] = BinaryOp.Concat, -- Dot2
	[260] = BinaryOp.CompareNe, -- NotEqual
	[257] = BinaryOp.CompareEq, -- Equal

	[60] = BinaryOp.CompareLt,

	[258] = BinaryOp.CompareLe, -- LessEqual

	[62] = BinaryOp.CompareGt,

	[259] = BinaryOp.CompareGe, -- GreaterEqual
	[291] = BinaryOp.And, -- ReservedAnd
	[305] = BinaryOp.Or, -- ReservedOr
	[38] = BinaryOp.BitAnd,
	[124] = BinaryOp.BitOr,
	[126] = BinaryOp.BitXor,
	[290] = BinaryOp.ShiftLeft,
	[312] = BinaryOp.ShiftRight,
}

local UnaryOpLookup = {
	[304] = 0, -- ReservedNot
	[45] = 1, -- Minus
	[35] = 2, -- Len
}

local BlockFollow = {
	[295] = true, -- ReservedElseif
	[310] = true, -- ReservedUntil
	[294] = true, -- ReservedElse
	[296] = true, -- ReservedEnd
	[0] = true, -- Eof
}

local ConstantLiteral = {
	ExprConstantNil = true,
	ExprConstantBool = true,
	ExprConstantNumber = true,
	ExprConstantInteger = true,
	ExprConstantString = true,
}

local ExprLValues = {
	ExprLocal = true,
	ExprGlobal = true,
	ExprIndexExpr = true,
	ExprIndexName = true,
}

local AllowedClassMetamethods = {
	__call = true,
	__concat = true,
	__unm = true,
	__add = true,
	__sub = true,
	__mul = true,
	__div = true,
	__mod = true,
	__pow = true,
	__tostring = true,
	__eq = true,
	__lt = true,
	__le = true,
	__iter = true,
	__len = true,
	__idiv = true,
}

local DisallowedClassMetamethods = {
	__index = true,
	__newindex = true,
	__mode = true,
	__metatable = true,
	__type = true,
}

-- // Lookups for Lexer

local HexDigits: { [number]: boolean } = {}
local HexVal: { [number]: number } = {}
local Digits: { [number]: boolean } = {}
local Alpha: { [number]: boolean } = {}

local Spaces = {
	[09] = true, -- \t
	[10] = true, -- \n
	[11] = true, -- \v
	[12] = true, -- \f
	[13] = true, -- \r
	[32] = true, -- space
}

local Escapes = {
	[97] = 7,
	[98] = 8,
	[102] = 12,
	[110] = 10,
	[114] = 13,
	[116] = 9,
	[118] = 11,
}

for i = 48, 57 do -- '0' - '9'
	HexDigits[i] = true
	Digits[i] = true
end

for i = 65, 90 do
	if i <= 70 then
		HexDigits[i] = true
	end -- 'a' - 'f'
	Alpha[i] = true
end

for i = 97, 122 do
	if i <= 102 then
		HexDigits[i] = true
	end -- 'A' - 'F'
	Alpha[i] = true
end

for i = 48, 57 do
	HexVal[i] = i - 48
end -- '0'-'9'
for i = 65, 70 do
	HexVal[i] = i - 55
end -- 'A'-'F'
for i = 97, 102 do
	HexVal[i] = i - 87
end -- 'a'-'f'

-- // Lexer helper

local function fixupQuotedString(data: string): (boolean, string?)
	if #data == 0 or not string.find(data, "\\") then
		return true, data
	end

	local size = #data
	local src = buffer.fromstring(data)
	local buf = buffer.create(size)
	local write = 0
	local i = 0

	while i < size do
		local ch = buffer.readu8(src, i)

		if ch ~= 92 then -- not '\'
			buffer.writeu8(buf, write, ch)
			write += 1
			i += 1
			continue
		end

		if i + 1 == size then
			return false, nil -- Trailing backslash
		end

		local escape = buffer.readu8(src, i + 1)
		i += 2 -- skip \ and the escape char

		if escape == 10 then -- \n
			buffer.writeu8(buf, write, 10)
			write += 1
		elseif escape == 13 then -- \r
			buffer.writeu8(buf, write, 10)
			write += 1
			if i < size and buffer.readu8(src, i) == 10 then
				i += 1
			end
		elseif escape == 0 then
			return false, nil
		elseif escape == 120 then -- 'x'
			if i + 2 > size then
				return false, nil
			end

			local code = 0
			for j = 0, 1 do
				local c = buffer.readu8(src, i + j)
				if not HexDigits[c] then
					return false, nil
				end

				local hexVal = if Digits[c] then c - 48 else bit32.bor(c, 32) - 97 + 10
				code = 16 * code + hexVal
			end

			buffer.writeu8(buf, write, code)
			write += 1
			i += 2
		elseif escape == 122 then -- 'z'
			while i < size and Spaces[buffer.readu8(src, i)] do
				i += 1
			end
		elseif escape == 117 then -- 'u'
			if i + 3 > size then
				return false, nil
			end
			if buffer.readu8(src, i) ~= 123 then
				return false, nil
			end -- '{'
			i += 1

			if buffer.readu8(src, i) == 125 then
				return false, nil
			end

			local code = 0
			local ended = false

			for j = 0, 15 do
				if i == size then
					return false, nil
				end
				local c = buffer.readu8(src, i)

				if c == 125 then
					ended = true
					break
				end

				if not HexDigits[c] then
					return false, nil
				end

				local hexVal = if Digits[c] then c - 48 else bit32.bor(c, 32) - 97 + 10
				code = 16 * code + hexVal
				i += 1
			end

			if not ended then
				if i == size or buffer.readu8(src, i) ~= 125 then
					return false, nil
				end
			end
			i += 1 -- skip '}'

			if code < 0x80 then
				buffer.writeu8(buf, write, code)
				write += 1
			elseif code < 0x800 then
				buffer.writeu8(buf, write, bit32.bor(0xC0, bit32.rshift(code, 6)))
				buffer.writeu8(buf, write + 1, bit32.bor(0x80, bit32.band(code, 0x3F)))
				write += 2
			elseif code < 0x10000 then
				buffer.writeu8(buf, write, bit32.bor(0xE0, bit32.rshift(code, 12)))
				buffer.writeu8(buf, write + 1, bit32.bor(0x80, bit32.band(bit32.rshift(code, 6), 0x3F)))
				buffer.writeu8(buf, write + 2, bit32.bor(0x80, bit32.band(code, 0x3F)))
				write += 3
			elseif code < 0x110000 then
				buffer.writeu8(buf, write, bit32.bor(0xF0, bit32.rshift(code, 18)))
				buffer.writeu8(buf, write + 1, bit32.bor(0x80, bit32.band(bit32.rshift(code, 12), 0x3F)))
				buffer.writeu8(buf, write + 2, bit32.bor(0x80, bit32.band(bit32.rshift(code, 6), 0x3F)))
				buffer.writeu8(buf, write + 3, bit32.bor(0x80, bit32.band(code, 0x3F)))
				write += 4
			else
				return false, nil
			end
		else
			if Digits[escape] then
				local code = escape - 48

				for j = 0, 1 do
					if i == size then
						break
					end
					local c = buffer.readu8(src, i)
					if not Digits[c] then
						break
					end
					code = 10 * code + (c - 48)
					i += 1
				end

				if code > 255 then
					return false, nil
				end

				buffer.writeu8(buf, write, code)
				write += 1
			else
				buffer.writeu8(buf, write, Escapes[escape] or escape)
				write += 1
			end
		end
	end

	return true, buffer.readstring(buf, 0, write)
end

local function fixupMultilineString(data: string): string
	if #data == 0 then
		return data
	end

	data = string.gsub(data, "^\r?\n", "")
	data = string.gsub(data, "\r\n", "\n")

	return data
end

local function ToString(t: number, data: string?, codepoint: number?): string
	if t == 0 then
		return "<eof>"
	elseif t == 257 then
		return "'=='"
	elseif t == 258 then
		return "'<='"
	elseif t == 259 then
		return "'>='"
	elseif t == 260 then
		return "'~='"
	elseif t == 261 then
		return "'..'"
	elseif t == 262 then
		return "'...'"
	elseif t == 263 then
		return "'->'"
	elseif t == 264 then
		return "'::'"
	elseif t == 265 then
		return "'//'"
	elseif t == 270 then
		return "'+='"
	elseif t == 271 then
		return "'-='"
	elseif t == 272 then
		return "'*='"
	elseif t == 273 then
		return "'/='"
	elseif t == 274 then
		return "'//='"
	elseif t == 275 then
		return "'%='"
	elseif t == 276 then
		return "'^='"
	elseif t == 277 then
		return "'..='"
	elseif t == 290 then
		return "'<<'"
	elseif t == 312 then
		return "'>>'"
	elseif t == 313 then
		return "'<<='"
	elseif t == 314 then
		return "'>>='"
	elseif t == 315 then
		return "'&='"
	elseif t == 316 then
		return "'|='"
	elseif t == 278 or t == 279 then
		if data then
			return `"{data}"`
		else
			return "string"
		end
	elseif t == 266 then
		if data then
			return `\`{data}\{`
		else
			return "the beginning of an interpolated string"
		end
	elseif t == 267 then
		if data then
			return `\}{data}\{`
		else
			return "the middle of an interpolated string"
		end
	elseif t == 268 then
		if data then
			return `\}{data}\``
		else
			return "the end of an interpolated string"
		end
	elseif t == 269 then
		if data then
			return `\`{data}\``
		else
			return "interpolated string"
		end
	elseif t == 280 then
		if data then
			return `'{data}'`
		else
			return "number"
		end
	elseif t == 281 then
		if data then
			return `'{data}'`
		else
			return "identifier"
		end
	elseif t == 282 then
		return "comment"
	elseif t == 284 then
		if data then
			return `'{data}'`
		else
			return "attribute"
		end
	elseif t == 285 then
		return "'@['"
	elseif t == 286 then
		return "malformed string"
	elseif t == 287 then
		return "unfinished comment"
	elseif t == 289 then
		return "'{{', which is invalid (did you mean '\\{'?)"
	elseif t == 288 then
		if codepoint then
			local confusable = Confusables[codepoint]
			if confusable then
				return `Unicode character {string.format("U+%x", codepoint)} (did you mean '{confusable}'?)`
			end
			return string.format("Unicode character U+%x", codepoint)
		else
			return "invalid UTF-8 sequence"
		end
	else
		if t < 256 then
			return string.format("'%c'", t)
		elseif ReversedKeywords[t] then
			return `'{ReversedKeywords[t]}'`
		else
			return "<unknown>"
		end
	end
end

-- // Parser Helpers

local function isLiteralTable(expr: Syntax.AstExpr): boolean
	if expr.kind ~= "ExprTable" then
		return false
	end

	for _, item in ipairs(expr.items) do
		if item.kind == "General" then
			return false
		elseif item.kind == "Record" or item.kind == "List" then
			if not ConstantLiteral[item.value.kind] and not isLiteralTable(item.value) then
				return false
			end
		end
	end

	return true
end

-- // Attributes

local function deprecatedArgsValidator(attrLoc: Syntax.Location, args: { Syntax.AstExpr }): { Syntax.ParseError }
	local errors: { Syntax.ParseError } = {}
	if #args == 0 then
		return errors
	end
	if #args > 1 then
		table.insert(errors, {
			location = attrLoc,
			message = "@deprecated can be parametrized only by 1 argument",
		})
		return errors
	end

	local arg = args[1]
	if arg.kind ~= "ExprTable" then
		table.insert(errors, {
			location = arg.location,
			message = "Unknown argument type for @deprecated",
		})
		return errors
	end

	for _, item in ipairs(arg.items) do
		if item.key and item.kind == "Record" and item.key.kind == "ExprConstantString" then
			local keyString = item.key.value
			if keyString ~= "use" and keyString ~= "reason" then
				table.insert(errors, {
					location = item.key.location,
					message = `Unknown argument '{keyString}' for @deprecated. Only string constants for 'use' and 'reason' are allowed`,
				})
			elseif item.value.kind ~= "ExprConstantString" then
				table.insert(errors, {
					location = item.value.location,
					message = `Only constant string allowed as value for '{keyString}'`,
				})
			end
		else
			table.insert(errors, {
				location = item.value.location,
				message = "Only constants keys 'use' and 'reason' are allowed for @deprecated attribute",
			})
		end
	end
	return errors
end

local kAttributeEntries = {
	checked = { type = "Checked" },
	native = { type = "Native" },

	deprecated = {
		type = "Deprecated",
		argsValidator = deprecatedArgsValidator,
	},
}

local kDebugAttributeEntries = {
	debugnoinline = { type = "DebugNoinline" },
}

-- // Main

local options = {} :: Syntax.Options

-- // Settings init

local captureComments = options.captureComments
local storeCstData = options.storeCstData
local bitwise = false

-- // Lexer State & Buffer

local buff_data = buffer.create(0)
local size = 0

-- Current State
local offset = 0
local line = 0
local lineOffset = 0

local braceStack: { number } = {}
local braceStackSize = 0

-- // Current Token State

local token_type = 0 -- Eof

-- Locations
local token_start_line = 0
local token_start_col = 0
local token_end_line = 0
local token_end_col = 0

-- Previous Token Location (for errors/end mismatch)
local prev_start_line = 0
local prev_start_col = 0
local prev_end_line = 0
local prev_end_col = 0

-- Payload
local token_string: string? = nil
local token_aux: number? = nil
local token_codepoint: number? = nil

-- // Parser init

local recursionCounter = 0

local commentLocations: { Syntax.Comment } = {}
local hotcomments = {} :: { Syntax.HotComment }
local parseErrors: { Syntax.ParseError } = {}
local declaredExportBindings: { [string]: Syntax.Location } = {}
local hasModuleReturn = false
local classesWithinModule: { [string]: boolean } = {}

type TableIndexerResult = {
	node: Syntax.AstTableIndexer,
	indexerOpenPosition: Syntax.Position,
	indexerClosePosition: Syntax.Position,
	colonPosition: Syntax.Position?,
}

-- // Suspect State

local next_type = 0 -- Eof
local next_start_line = 0
local next_end_line = 0

local next_start_col = 0
local next_end_col = 0

local next_codepoint: number? = nil
local next_string: string? = nil
local next_aux: number? = nil

local suspect_type = 0 -- Eof sentinel

local suspect_line = 0

local matchRecovery = table.create(312, 0)
matchRecovery[0] = 1 -- Eof

-- // Stacks

local functionStack: { Syntax.FunctionState } = { { vararg = true, loopDepth = 0 } }

local localStack: { Syntax.AstLocal? } = {}
local localMap: { [string]: Syntax.AstLocal? } = {}

-- // Lexer // --

local function lex(skip_comments: boolean)
	local ptr = offset
	local cur_line = line
	local cur_line_offset = lineOffset

	local buff = buff_data
	local sourceSize = size
	local IdentifierCharactersLookup = IdentifierCharacters
	local SimpleTokensLookup = SimpleTokens

	while true do
		if ptr >= sourceSize then
			-- EOF Logic
			offset = ptr
			line = cur_line
			lineOffset = cur_line_offset

			next_type = 0 -- Eof
			next_end_line = cur_line
			next_end_col = ptr - cur_line_offset

			next_start_line = cur_line
			next_start_col = ptr - cur_line_offset
			return
		end

		local c = buffer.readu8(buff, ptr)

		if c == 32 or c == 9 then -- space or tab
			ptr += 1
		elseif c == 10 then -- \n
			cur_line += 1
			ptr += 1
			cur_line_offset = ptr
		elseif c == 13 then -- \r
			if ptr + 1 < sourceSize and buffer.readu8(buff, ptr + 1) == 10 then
				ptr += 2
				cur_line += 1
				cur_line_offset = ptr
			else
				ptr += 1
			end
		elseif c == 11 or c == 12 then -- \v, \f
			ptr += 1
		else
			break -- not whitespace
		end
	end

	next_start_line = cur_line
	next_start_col = ptr - cur_line_offset
	next_string = nil
	next_aux = nil
	next_codepoint = nil

	local ch = buffer.readu8(buff, ptr)
	local characterType = buffer.readu8(IdentifierCharactersLookup, ch)
	local start_ptr = ptr
	ptr += 1 -- Consume current char

	-- Identifiers / Keywords
	if characterType == 1 then
		while ptr < sourceSize do
			local c = buffer.readu8(buff, ptr)
			if buffer.readu8(IdentifierCharactersLookup, c) ~= 0 then
				ptr += 1
			else
				break
			end
		end

		local identifierLength = ptr - start_ptr
		local identifierType = 281

		if identifierLength == 2 then
			local bytes = buffer.readu16(buff, start_ptr)
			if bytes == 0x6f64 then -- do
				identifierType = 293
			elseif bytes == 0x6669 then -- if
				identifierType = 300
			elseif bytes == 0x6e69 then -- in
				identifierType = 301
			elseif bytes == 0x726f then -- or
				identifierType = 305
			end
		elseif identifierLength == 3 then
			local firstBytes = buffer.readu16(buff, start_ptr)
			local thirdByte = buffer.readu8(buff, start_ptr + 2)
			if firstBytes == 0x6e61 and thirdByte == 100 then -- and
				identifierType = 291
			elseif firstBytes == 0x6e65 and thirdByte == 100 then -- end
				identifierType = 296
			elseif firstBytes == 0x6f66 and thirdByte == 114 then -- for
				identifierType = 298
			elseif firstBytes == 0x696e and thirdByte == 108 then -- nil
				identifierType = 303
			elseif firstBytes == 0x6f6e and thirdByte == 116 then -- not
				identifierType = 304
			end
		elseif identifierLength == 4 then
			local bytes = buffer.readu32(buff, start_ptr)
			if bytes == 0x65736c65 then -- else
				identifierType = 294
			elseif bytes == 0x6e656874 then -- then
				identifierType = 308
			elseif bytes == 0x65757274 then -- true
				identifierType = 309
			end
		elseif identifierLength == 5 then
			local firstBytes = buffer.readu32(buff, start_ptr)
			local fifthByte = buffer.readu8(buff, start_ptr + 4)
			if firstBytes == 0x61657262 and fifthByte == 107 then -- break
				identifierType = 292
			elseif firstBytes == 0x736c6166 and fifthByte == 101 then -- false
				identifierType = 297
			elseif firstBytes == 0x61636f6c and fifthByte == 108 then -- local
				identifierType = 302
			elseif firstBytes == 0x69746e75 and fifthByte == 108 then -- until
				identifierType = 310
			elseif firstBytes == 0x6c696877 and fifthByte == 101 then -- while
				identifierType = 311
			end
		elseif identifierLength == 6 then
			local firstBytes = buffer.readu32(buff, start_ptr)
			local lastBytes = buffer.readu16(buff, start_ptr + 4)
			if firstBytes == 0x65736c65 and lastBytes == 0x6669 then -- elseif
				identifierType = 295
			elseif firstBytes == 0x65706572 and lastBytes == 0x7461 then -- repeat
				identifierType = 306
			elseif firstBytes == 0x75746572 and lastBytes == 0x6e72 then -- return
				identifierType = 307
			end
		elseif
			identifierLength == 8
			and buffer.readu32(buff, start_ptr) == 0x636e7566
			and buffer.readu32(buff, start_ptr + 4) == 0x6e6f6974
		then -- function
			identifierType = 299
		end

		next_type = identifierType
		if identifierType == 281 then
			next_string = buffer.readstring(buff, start_ptr, ptr - start_ptr)
		end
		-- Numbers (0-9)
	elseif characterType == 2 then
		while ptr < sourceSize do
			local numberChar = buffer.readu8(buff, ptr)
			local numberCharacterType = buffer.readu8(IdentifierCharactersLookup, numberChar)

			if numberCharacterType == 2 or numberChar == 46 or numberChar == 95 then
				ptr += 1
			elseif numberChar == 101 or numberChar == 69 then -- e / E
				ptr += 1

				if ptr < sourceSize then
					local exp_ch = buffer.readu8(buff, ptr)
					if exp_ch == 43 or exp_ch == 45 then -- + / -
						ptr += 1
					end
				end
			else
				break
			end
		end

		while ptr < sourceSize do
			local suffixChar = buffer.readu8(buff, ptr)

			if buffer.readu8(IdentifierCharactersLookup, suffixChar) ~= 0 then
				ptr += 1
			else
				break
			end
		end

		next_type = 280 -- Number
		next_string = buffer.readstring(buff, start_ptr, ptr - start_ptr)

		-- Strings (" or ')
	elseif ch == 34 or ch == 39 then -- " or '
		local delim = ch
		local content_start = ptr

		while ptr < sourceSize do
			local c = buffer.readu8(buff, ptr)
			if c == delim then
				break
			elseif c == 92 then -- \
				ptr += 1
				if ptr < sourceSize then
					local esc = buffer.readu8(buff, ptr)
					if esc == 10 then -- \n
						cur_line += 1
						cur_line_offset = ptr + 1
					elseif esc == 13 then -- \r
						if ptr + 1 < sourceSize and buffer.readu8(buff, ptr + 1) == 10 then
							cur_line += 1
							ptr += 1
							cur_line_offset = ptr + 1
						end
					elseif esc == 122 then -- z
						ptr += 1
						while ptr < sourceSize do
							local wc = buffer.readu8(buff, ptr)
							if wc == 32 or wc == 9 or wc == 10 or wc == 13 or wc == 11 or wc == 12 then
								if wc == 10 then
									cur_line += 1
									cur_line_offset = ptr + 1
								elseif wc == 13 then
									if ptr + 1 < sourceSize and buffer.readu8(buff, ptr + 1) == 10 then
										ptr += 1
										cur_line += 1
										cur_line_offset = ptr + 1
									end
								end
								ptr += 1
							else
								ptr -= 1
								break
							end
						end
					end
				end
			elseif c == 10 or c == 13 then -- \n / \r
				next_type = 286 -- BrokenString
				break
			end
			ptr += 1
		end

		if next_type == 286 then -- BrokenString
			-- handled
		elseif ptr >= sourceSize then
			next_type = 286 -- BrokenString
		else
			next_type = 279 -- QuotedString
			next_string = buffer.readstring(buff, content_start, ptr - content_start)
			next_aux = if delim == 39 then 0 else 1
			ptr += 1 -- consume closing delim
		end

		-- Operators & Punctuation
	elseif buffer.readu16(SimpleTokensLookup, ch * 2) ~= 0 then
		local directToken = buffer.readu16(SimpleTokensLookup, ch * 2)
		local next_ch = if ptr < sourceSize then buffer.readu8(buff, ptr) else 0
		if bitwise and (ch == 60 or ch == 62) and next_ch == ch then
			ptr += 1
			local third_ch = if ptr < sourceSize then buffer.readu8(buff, ptr) else 0
			if third_ch == 61 then
				ptr += 1
				next_type = if ch == 60 then 313 else 314
			else
				next_type = if ch == 60 then 290 else 312
			end
		elseif bitwise and (ch == 38 or ch == 124) and next_ch == 61 then
			ptr += 1
			next_type = if ch == 38 then 315 else 316
		elseif directToken > 255 and next_ch == 61 then
			ptr += 1
			next_type = directToken
		else
			next_type = ch
		end
	elseif ch == 45 then -- '-'
		local next_ch = if ptr < sourceSize then buffer.readu8(buff, ptr) else 0
		if next_ch == 62 then -- ->
			ptr += 1
			next_type = 263 -- SkinnyArrow
		elseif next_ch == 61 then -- -=
			ptr += 1
			next_type = 271 -- SubAssign
		elseif next_ch == 45 then -- -- Comment
			ptr += 1
			local comment_start = ptr

			-- Block Comment --[
			local is_block = false
			if ptr < sourceSize and buffer.readu8(buff, ptr) == 91 then
				local sep_start = ptr
				ptr += 1
				local count = 0
				while ptr < sourceSize and buffer.readu8(buff, ptr) == 61 do
					ptr += 1
					count += 1
				end

				if ptr < sourceSize and buffer.readu8(buff, ptr) == 91 then
					-- Found long comment
					is_block = true
					ptr += 1
					local found_end = false

					while ptr < sourceSize do
						local c = buffer.readu8(buff, ptr)
						if c == 93 then -- ]
							local c2_idx = ptr + 1
							local close_count = 0
							while c2_idx < sourceSize and buffer.readu8(buff, c2_idx) == 61 do
								c2_idx += 1
								close_count += 1
							end
							if close_count == count and c2_idx < sourceSize and buffer.readu8(buff, c2_idx) == 93 then
								ptr = c2_idx + 1
								found_end = true
								break
							end
						elseif c == 10 then -- \n
							cur_line += 1
							cur_line_offset = ptr + 1
						end
						ptr += 1
					end

					if not found_end then
						next_type = 287 -- BrokenComment
					else
						next_type = 283 -- BlockComment
					end
				else
					-- Not a block comment
					ptr = sep_start -- Backtrack
				end
			end

			if not is_block then
				-- Line Comment
				while ptr < sourceSize do
					local c = buffer.readu8(buff, ptr)
					if c == 10 or c == 13 then
						break
					end -- \n or \r
					ptr += 1
				end
				next_type = 282 -- Comment
			end

			if
				not skip_comments
				or (next_type == 282 and comment_start < ptr and buffer.readu8(buff, comment_start) == 33)
			then
				next_string = buffer.readstring(buff, comment_start, ptr - comment_start)
			end
		else
			next_type = 45 -- '-'
		end
	elseif ch == 46 then -- '.'
		local next_ch = if ptr < sourceSize then buffer.readu8(buff, ptr) else 0
		if next_ch == 46 then -- ..
			ptr += 1
			local third_ch = if ptr < sourceSize then buffer.readu8(buff, ptr) else 0
			if third_ch == 46 then -- ...
				ptr += 1
				next_type = 262 -- Dot3
			elseif third_ch == 61 then -- ..=
				ptr += 1
				next_type = 277 -- ConcatAssign
			else
				next_type = 261 -- Dot2
			end
		else
			if buffer.readu8(IdentifierCharactersLookup, next_ch) == 2 then
				ptr -= 1 -- Backtrack
				local n_start = ptr
				while ptr < sourceSize do
					local numberChar = buffer.readu8(buff, ptr)
					local numberCharacterType = buffer.readu8(IdentifierCharactersLookup, numberChar)

					if numberCharacterType == 2 or numberChar == 46 or numberChar == 95 then
						ptr += 1
					elseif numberChar == 101 or numberChar == 69 then -- e / E
						ptr += 1

						if ptr < sourceSize then
							local exp_ch = buffer.readu8(buff, ptr)
							if exp_ch == 43 or exp_ch == 45 then -- + / -
								ptr += 1
							end
						end
					else
						break
					end
				end

				while ptr < sourceSize do
					local suffixChar = buffer.readu8(buff, ptr)

					if buffer.readu8(IdentifierCharactersLookup, suffixChar) ~= 0 then
						ptr += 1
					else
						break
					end
				end

				next_type = 280 -- Number
				next_string = buffer.readstring(buff, n_start, ptr - n_start)
			else
				next_type = 46 -- '.'
			end
		end
	elseif ch == 47 then -- '/'
		local next_ch = if ptr < sourceSize then buffer.readu8(buff, ptr) else 0
		if next_ch == 61 then
			ptr += 1
			next_type = 273 -- DivAssign
		elseif next_ch == 47 then
			ptr += 1
			if ptr < sourceSize and buffer.readu8(buff, ptr) == 61 then
				ptr += 1
				next_type = 274 -- FloorDivAssign
			else
				next_type = 265 -- FloorDiv
			end
		else
			next_type = 47
		end
	elseif ch == 58 then -- ':'
		if ptr < sourceSize and buffer.readu8(buff, ptr) == 58 then
			ptr += 1
			next_type = 264 -- DoubleColon
		else
			next_type = 58
		end

		-- Single Char / Interp
	elseif ch == 123 or ch == 125 then
		if ch == 123 then
			if braceStackSize > 0 then
				braceStackSize += 1
				braceStack[braceStackSize] = BraceType.Normal
			end
			next_type = ch
		elseif ch == 125 then
			if braceStackSize == 0 then
				next_type = ch
			else
				local top = braceStack[braceStackSize]
				braceStack[braceStackSize] = nil
				braceStackSize -= 1
				if top ~= BraceType.InterpolatedString then
					next_type = ch
				else
					local sectionStart = ptr
					local sectionDone = false

					while ptr < sourceSize do
						local c = buffer.readu8(buff, ptr)

						if c == 96 then -- `
							next_type = 268 -- InterpStringEnd
							next_string = buffer.readstring(buff, sectionStart, ptr - sectionStart)
							ptr += 1
							sectionDone = true
							break
						elseif c == 13 or c == 10 then -- \r / \n
							next_type = 286 -- BrokenString
							sectionDone = true
							break
						elseif c == 92 then -- \
							-- Allow \u{...} without treating '{' as interpolation start.
							if
								ptr + 2 < sourceSize
								and buffer.readu8(buff, ptr + 1) == 117
								and buffer.readu8(buff, ptr + 2) == 123
							then
								ptr += 3
							else
								ptr += 1 -- consume '\'

								if ptr < sourceSize then
									local esc = buffer.readu8(buff, ptr)

									if esc == 13 then -- \r
										if ptr + 1 < sourceSize and buffer.readu8(buff, ptr + 1) == 10 then
											cur_line += 1
											ptr += 1
											cur_line_offset = ptr + 1
										end
									elseif esc == 122 then -- z
										ptr += 1
										while ptr < sourceSize do
											local wc = buffer.readu8(buff, ptr)
											if
												wc ~= 32
												and wc ~= 9
												and wc ~= 13
												and wc ~= 10
												and wc ~= 11
												and wc ~= 12
											then
												break
											end

											if wc == 10 then
												cur_line += 1
												cur_line_offset = ptr + 1
											elseif
												wc == 13
												and ptr + 1 < sourceSize
												and buffer.readu8(buff, ptr + 1) == 10
											then
												ptr += 1
												cur_line += 1
												cur_line_offset = ptr + 1
											end

											ptr += 1
										end
									elseif esc == 10 then -- \n
										cur_line += 1
										cur_line_offset = ptr + 1
										ptr += 1
									else
										ptr += 1
									end
								end
							end
						elseif c == 123 then -- {
							braceStackSize += 1
							braceStack[braceStackSize] = BraceType.InterpolatedString

							if ptr + 1 < sourceSize and buffer.readu8(buff, ptr + 1) == 123 then
								next_type = 289 -- BrokenInterpDoubleBrace
								next_string = buffer.readstring(buff, sectionStart, ptr - sectionStart)
								ptr += 2
								sectionDone = true
								break
							end

							next_type = 267 -- InterpStringMid
							next_string = buffer.readstring(buff, sectionStart, ptr - sectionStart)
							ptr += 1
							sectionDone = true
							break
						else
							ptr += 1
						end
					end

					if not sectionDone then
						next_type = 286 -- BrokenString
					end
				end
			end
		else
			next_type = ch
		end
	elseif ch == 96 then -- `
		local sectionStart = ptr
		local sectionDone = false

		while ptr < sourceSize do
			local c = buffer.readu8(buff, ptr)

			if c == 96 then -- `
				next_type = 269 -- InterpStringSimple
				next_string = buffer.readstring(buff, sectionStart, ptr - sectionStart)
				ptr += 1
				sectionDone = true
				break
			elseif c == 13 or c == 10 then -- \r / \n
				next_type = 286 -- BrokenString
				sectionDone = true
				break
			elseif c == 92 then -- \
				-- Allow \u{...} without treating '{' as interpolation start.
				if
					ptr + 2 < sourceSize
					and buffer.readu8(buff, ptr + 1) == 117
					and buffer.readu8(buff, ptr + 2) == 123
				then
					ptr += 3
				else
					ptr += 1 -- consume '\'
					if ptr < sourceSize then
						local esc = buffer.readu8(buff, ptr)

						if esc == 13 then -- \r
							if ptr + 1 < sourceSize and buffer.readu8(buff, ptr + 1) == 10 then
								cur_line += 1
								ptr += 1
								cur_line_offset = ptr + 1
							end
						elseif esc == 122 then -- z
							ptr += 1
							while ptr < sourceSize do
								local wc = buffer.readu8(buff, ptr)
								if wc ~= 32 and wc ~= 9 and wc ~= 13 and wc ~= 10 and wc ~= 11 and wc ~= 12 then
									break
								end

								if wc == 10 then
									cur_line += 1
									cur_line_offset = ptr + 1
								elseif wc == 13 and ptr + 1 < sourceSize and buffer.readu8(buff, ptr + 1) == 10 then
									ptr += 1
									cur_line += 1
									cur_line_offset = ptr + 1
								end

								ptr += 1
							end
						elseif esc == 10 then -- \n
							cur_line += 1
							cur_line_offset = ptr + 1
							ptr += 1
						else
							ptr += 1
						end
					end
				end
			elseif c == 123 then -- {
				braceStackSize += 1
				braceStack[braceStackSize] = BraceType.InterpolatedString

				if ptr + 1 < sourceSize and buffer.readu8(buff, ptr + 1) == 123 then
					next_type = 289 -- BrokenInterpDoubleBrace
					next_string = buffer.readstring(buff, sectionStart, ptr - sectionStart)
					ptr += 2
					sectionDone = true
					break
				end

				next_type = 266 -- InterpStringBegin
				next_string = buffer.readstring(buff, sectionStart, ptr - sectionStart)
				ptr += 1
				sectionDone = true
				break
			else
				ptr += 1
			end
		end

		if not sectionDone then
			next_type = 286 -- BrokenString
		end
	elseif ch == 91 then -- [
		local count = 0
		while ptr < sourceSize and buffer.readu8(buff, ptr) == 61 do
			ptr += 1
			count += 1
		end

		if ptr < sourceSize and buffer.readu8(buff, ptr) == 91 then
			ptr += 1
			-- Long String
			local ls_start = ptr
			local found = false

			while ptr < sourceSize do
				if buffer.readu8(buff, ptr) == 93 then
					local c2 = ptr + 1
					local cc = 0

					while c2 < sourceSize and buffer.readu8(buff, c2) == 61 do
						c2 += 1
						cc += 1
					end

					if cc == count and c2 < sourceSize and buffer.readu8(buff, c2) == 93 then
						next_type = 278 -- RawString
						next_string = buffer.readstring(buff, ls_start, ptr - ls_start)
						ptr = c2 + 1
						next_aux = count
						found = true
						break
					end
				elseif buffer.readu8(buff, ptr) == 10 then
					cur_line += 1
					cur_line_offset = ptr + 1
				end
				ptr += 1
			end
			if not found then
				next_type = 286 -- BrokenString
			end
		elseif count == 0 then
			next_type = 91 -- [
		else
			next_type = 286 -- BrokenString
		end
	elseif ch == 64 then -- @
		if ptr < sourceSize and buffer.readu8(buff, ptr) == 91 then
			ptr += 1
			next_type = 285 -- AttributeOpen
		else
			next_type = 284 -- Attribute
			if ptr < sourceSize then
				local first = buffer.readu8(buff, ptr)
				if buffer.readu8(IdentifierCharactersLookup, first) == 1 then
					local name_start = ptr
					ptr += 1
					while ptr < sourceSize do
						local c = buffer.readu8(buff, ptr)
						if buffer.readu8(IdentifierCharactersLookup, c) ~= 0 then
							ptr += 1
						else
							break
						end
					end
					next_string = buffer.readstring(buff, name_start, ptr - name_start)
				else
					next_string = ""
				end
			else
				next_string = ""
			end
		end
	else
		if bit32.btest(ch, 0x80) then
			local cp = 0
			local seq_len = 0
			if bit32.band(ch, 0xE0) == 0xC0 then
				seq_len = 1
				cp = bit32.band(ch, 0x1F)
			elseif bit32.band(ch, 0xF0) == 0xE0 then
				seq_len = 2
				cp = bit32.band(ch, 0x0F)
			elseif bit32.band(ch, 0xF8) == 0xF0 then
				seq_len = 3
				cp = bit32.band(ch, 0x07)
			else
				next_type = 288 -- BrokenUnicode
				seq_len = -1 -- signal fail
			end

			if seq_len ~= -1 then
				local ok = true
				for i = 1, seq_len do
					if ptr >= sourceSize then
						ok = false
						break
					end

					local c = buffer.readu8(buff, ptr)
					if bit32.band(c, 0xC0) ~= 0x80 then
						ok = false
						break
					end

					cp = bit32.lshift(cp, 6) + bit32.band(c, 0x3F)
					ptr += 1
				end

				if ok then
					next_type = 288 -- BrokenUnicode
					next_codepoint = cp
				else
					next_type = 288 -- BrokenUnicode
				end
			end
		else
			next_type = ch
		end
	end

	-- Sync State
	offset = ptr
	line = cur_line
	lineOffset = cur_line_offset
	next_end_line = cur_line
	next_end_col = ptr - cur_line_offset
end

-- // Parser Interface
local function fillNext()
	while true do
		lex(not captureComments) -- writes to next_*

		if next_type == 282 or next_type == 283 or next_type == 287 then -- Comment / BlockComment / BrokenComment
			if captureComments then
				if commentLocations == EmptyArray then
					commentLocations = {}
				end
				table.insert(commentLocations, {
					type = next_type,
					location = {
						begin = vector.create(next_start_line, next_start_col),
						end_ = vector.create(next_end_line, next_end_col),
					},
				})
			end

			if next_type == 282 and next_string and string.byte(next_string :: string, 1) == 33 then -- Comment and '!'
				if hotcomments == EmptyArray then
					hotcomments = {}
				end
				local text = next_string :: string
				local ending = #text

				while ending > 0 do
					local byte = string.byte(text, ending)
					if byte and Spaces[byte] then
						ending -= 1
					else
						break
					end
				end

				table.insert(
					hotcomments,
					{
						header = hotcommentHeader,
						location = {
							begin = vector.create(next_start_line, next_start_col),
							end_ = vector.create(next_end_line, next_end_col),
						},
						content = string.sub(text, 2, ending),
					} :: Syntax.HotComment
				)
			end

			if next_type == 287 then
				return
			end -- BrokenComment
			continue
		end

		break
	end
end

local function nextLexeme()
	-- Save previous current to prev
	prev_start_line = token_start_line
	prev_start_col = token_start_col
	prev_end_line = token_end_line
	prev_end_col = token_end_col

	-- Move NEXT to CURRENT
	token_type = next_type
	token_start_line = next_start_line
	token_start_col = next_start_col
	token_end_line = next_end_line
	token_end_col = next_end_col
	token_string = next_string
	token_aux = next_aux
	token_codepoint = next_codepoint

	-- Refill NEXT
	fillNext()
end

-- // Parser Commons

local function snapshot(): Syntax.Location
	return {
		begin = vector.create(token_start_line, token_start_col),
		end_ = vector.create(token_end_line, token_end_col),
	}
end

local function getprev(): Syntax.Location
	return {
		begin = vector.create(prev_start_line, prev_start_col),
		end_ = vector.create(prev_end_line, prev_end_col),
	}
end

-- // Error reports

local function positionsEqual(a: Syntax.Position, b: Syntax.Position): boolean
	return a.x == b.x and a.y == b.y
end

local function locationsEqual(a: Syntax.Location, b: Syntax.Location): boolean
	return positionsEqual(a.begin, b.begin) and positionsEqual(a.end_, b.end_)
end

local function report(loc: Syntax.Location, fmt: string, ...: unknown)
	if #parseErrors > 0 and locationsEqual(parseErrors[#parseErrors].location, loc) then
		return
	end

	local msg = string.format(fmt, ...)
	if parseErrors == EmptyArray then
		parseErrors = {}
	end
	table.insert(parseErrors, { location = loc, message = msg })

	if LuauParseErrorLimit == 1 then
		error(msg, 0)
	end

	if #parseErrors >= LuauParseErrorLimit and not options.noErrorLimit then
		error(`Reached error limit ({LuauParseErrorLimit})`, 0)
	end
end

local function expectAndConsumeFail(type_: number, context: string?)
	local typeString = ToString(type_)
	local lexString = ToString(token_type, token_string, token_codepoint)

	if context then
		report(snapshot(), "Expected %s when parsing %s, got %s", typeString, context, lexString)
	else
		report(snapshot(), "Expected %s, got %s", typeString, lexString)
	end
end

local function expectMatchAndConsumeFail(
	type_: number,
	begin_type: number,
	line: number,
	column: number,
	extra: string?
)
	local typeString = ToString(type_)
	local matchString = ToString(begin_type)
	local currString = ToString(token_type, token_string, token_codepoint)

	if token_start_line == line then
		report(
			snapshot(),
			"Expected %s (to close %s at column %d), got %s%s",
			typeString,
			matchString,
			column + 1,
			currString,
			extra or ""
		)
	else
		report(
			snapshot(),
			"Expected %s (to close %s at line %d), got %s%s",
			typeString,
			matchString,
			line + 1,
			currString,
			extra or ""
		)
	end
end

local function expectAndConsume(type_: number, context: string?): boolean
	if token_type ~= type_ then
		expectAndConsumeFail(type_, context)

		if next_type == type_ then
			nextLexeme()
			nextLexeme()
		end

		return false
	end

	nextLexeme()
	return true
end

local function expectMatchAndConsume(
	value: number,
	begin_type: number,
	line: number,
	column: number,
	searchForMissing: boolean?
): boolean
	if token_type ~= value then
		expectMatchAndConsumeFail(value, begin_type, line, column)

		if searchForMissing then
			local currentLine = prev_end_line
			local type_ = token_type

			while currentLine == token_start_line and type_ ~= value and matchRecovery[type_] == 0 do
				nextLexeme()
				type_ = token_type
			end

			if type_ == value then
				nextLexeme()
				return true
			end
		else
			if next_type == value then
				nextLexeme()
				nextLexeme()
				return true
			end
		end

		return false
	end

	nextLexeme()
	return true
end

local function expectMatchEndAndConsume(type_: number, begin_type: number, line: number, column: number): boolean
	if token_type ~= type_ then
		if suspect_type ~= 0 and suspect_line > line then
			expectMatchAndConsumeFail(
				type_,
				begin_type,
				line,
				column,
				string.format(
					"; did you forget to close %s at line %d?",
					ToString(suspect_type, token_string, token_codepoint),
					suspect_line + 1
				)
			)
		else
			expectMatchAndConsumeFail(type_, begin_type, line, column)
		end

		if next_type == type_ then
			nextLexeme()
			nextLexeme()
			return true
		end

		return false
	end

	if token_start_line ~= line and token_start_col ~= column and suspect_line < line then
		suspect_line = line
		suspect_type = begin_type
	end

	nextLexeme()
	return true
end

-- // Ast reports

local function reportStatError(
	location: Syntax.Location,
	exprs: { Syntax.AstExpr },
	stats: { Syntax.AstStat },
	fmt: string,
	...: unknown
): Syntax.AstStatError
	report(location, fmt, ...)

	return {
		kind = "StatError",
		location = location,
		expressions = exprs,
		statements = stats,
		messageIndex = #parseErrors,
	}
end

local function reportExprError(
	location: Syntax.Location,
	exprs: { Syntax.AstExpr },
	fmt: string,
	...: unknown
): Syntax.AstExprError
	report(location, fmt, ...)

	return {
		kind = "ExprError",
		location = location,
		expressions = exprs,
		messageIndex = #parseErrors,
	}
end

local function reportTypeError(
	location: Syntax.Location,
	types: { Syntax.AstType },
	fmt: string,
	...: unknown
): Syntax.AstTypeError
	report(location, fmt, ...)

	return {
		kind = "TypeError",
		location = location,
		types = types,
		isMissing = false,
		messageIndex = #parseErrors,
	}
end

local function reportMissingTypeError(
	parseErrorLocation: Syntax.Location,
	astErrorLocation: Syntax.Location,
	fmt: string,
	...: unknown
): Syntax.AstTypeError
	report(parseErrorLocation, fmt, ...)

	return {
		kind = "TypeError",
		location = astErrorLocation,
		types = EmptyArray :: { Syntax.AstType },
		isMissing = true,
		messageIndex = #parseErrors,
	}
end

local function reportNameError(context: string?)
	local currString = ToString(token_type, token_string, token_codepoint)
	if context then
		report(snapshot(), "Expected identifier when parsing %s, got %s", context, currString)
	else
		report(snapshot(), "Expected identifier, got %s", currString)
	end
end

-- // Locals Helpers

local function restoreLocals(offset: number)
	for i = #localStack, offset + 1, -1 do
		local l = localStack[i] :: Syntax.AstLocal
		localMap[l.name] = l.shadow
	end

	for i = #localStack, offset + 1, -1 do
		localStack[i] = nil
	end
end

local function pushLocal(binding: Syntax.Binding): Syntax.AstLocal
	local name = binding.name.value
	local shadow = localMap[name]

	local local_ = {
		name = name,
		location = binding.location,
		shadow = shadow,
		functionDepth = #functionStack - 1,
		loopDepth = functionStack[#functionStack].loopDepth,
		annotation = binding.annotation,
		isConst = binding.isConst == true,
		isExported = false,
	} :: Syntax.AstLocal

	localMap[name] = local_
	table.insert(localStack, local_)

	return local_
end

local function incrementRecursionCounter(context: string)
	recursionCounter += 1

	if recursionCounter > 1000 then
		local msg = `Exceeded allowed recursion depth; simplify your {context} to make the code compile`
		report(snapshot(), "%s", msg)
		error(msg, 0)
	end
end

local function isExprLValue(expr: Syntax.AstExpr): boolean
	if expr.kind == "ExprLocal" then
		local local_ = expr["local"]
		return local_.isConst ~= true
	end

	return ExprLValues[expr.kind] == true
end

local function reportLValueError(expr: Syntax.AstExpr): Syntax.AstExprError
	if expr.kind == "ExprLocal" and expr["local"].isConst == true then
		return reportExprError(
			expr.location,
			{ expr },
			"Variable '%s' is constant and may not be reassigned",
			expr["local"].name
		)
	end

	return reportExprError(expr.location, { expr }, "Assigned expression must be a variable or a field")
end

-- // The core of the code

local typeFunctionDepth = 0

type ParserFunctionTable = {
	parseStat: () -> Syntax.AstStat,
	parseReturnType: () -> Syntax.AstTypePack,
	parseSimpleType: (boolean, boolean) -> (Syntax.AstType?, Syntax.AstTypePack?),
	parseExpr: (number?) -> Syntax.AstExpr,
}

local ParserFunctions = {} :: ParserFunctionTable

local function parseNameScalars(context: string?): (string?, number, number, number, number)
	if token_type ~= 281 then
		reportNameError(context)
		return nil, token_start_line, token_start_col, token_end_line, token_end_col
	end

	local name = token_string :: string
	local startLine, startColumn = token_start_line, token_start_col
	local endLine, endColumn = token_end_line, token_end_col

	nextLexeme()
	return name, startLine, startColumn, endLine, endColumn
end

local function parseNameOptImpl(context: string?): Syntax.Binding?
	local name, startLine, startColumn, endLine, endColumn = parseNameScalars(context)
	if not name then
		return nil
	end

	local result = {
		name = { value = name },
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		},
	} :: Syntax.Binding

	return result
end

-- Type ::=
--      nil |
--      Name[`.' Name] [`<' namelist `>'] |
--      `{' [PropList] `}' |
--      `(' [TypeList] `)' `->` ReturnType
--      `typeof` Type
local function parseTypeSuffixImpl(type_: Syntax.AstType?, beginLine: number, beginColumn: number): Syntax.AstType
	local parts = {} :: { Syntax.AstType }
	if type_ then
		table.insert(parts, type_)
	end

	incrementRecursionCounter("type annotation")

	local isUnion = false
	local isIntersection = false
	local optionalCount = 0

	local separatorPositions: { Syntax.Position }? = if storeCstData then {} else nil
	local leadingPosition: Syntax.Position? = nil

	while true do
		local t = token_type
		local separatorLine, separatorColumn = token_start_line, token_start_col

		if t == 124 then
			nextLexeme()

			local oldRecursion = recursionCounter

			local typePart, _ = ParserFunctions.parseSimpleType(false, false)
			if typePart then
				table.insert(parts, typePart)
			end

			recursionCounter = oldRecursion

			isUnion = true

			if separatorPositions then
				local separatorPosition = vector.create(separatorLine, separatorColumn)
				if type_ == nil and not leadingPosition then
					leadingPosition = separatorPosition
				else
					table.insert(separatorPositions, separatorPosition)
				end
			end
		elseif t == 63 then
			local loc = snapshot()
			nextLexeme()

			table.insert(parts, { kind = "TypeOptional", location = loc } :: Syntax.AstTypeOptional)

			optionalCount += 1
			isUnion = true
		elseif t == 38 then
			nextLexeme()

			local oldRecursion = recursionCounter

			local typePart, _ = ParserFunctions.parseSimpleType(false, false)
			if typePart then
				table.insert(parts, typePart)
			end

			recursionCounter = oldRecursion

			isIntersection = true

			if separatorPositions then
				local separatorPosition = vector.create(separatorLine, separatorColumn)
				if type_ == nil and not leadingPosition then
					leadingPosition = separatorPosition
				else
					table.insert(separatorPositions, separatorPosition)
				end
			end
		elseif t == 262 then
			report(snapshot(), "Unexpected '...' after type annotation")
			nextLexeme()
		else
			break
		end

		if #parts > 1000 + optionalCount then
			local msg = "Exceeded allowed type length; simplify your type annotation to make the code compile"
			report(parts[#parts].location, "%s", msg)
			error(msg, 0)
		end
	end

	if #parts == 1 and not isUnion and not isIntersection then
		return parts[1]
	end

	if isUnion and isIntersection then
		return reportTypeError({
			begin = vector.create(beginLine, beginColumn),
			end_ = parts[#parts].location.end_,
		}, parts, "Mixing union and intersection types is not allowed; consider wrapping in parentheses.")
	end

	local loc = {
		begin = vector.create(beginLine, beginColumn),
		end_ = parts[#parts].location.end_,
	}

	if isUnion then
		local node = { kind = "TypeUnion", location = loc, types = parts } :: Syntax.AstTypeUnion
		if separatorPositions then
			node.cstNode = {
				kind = "CstTypeUnion",
				leadingPosition = leadingPosition,
				separatorPositions = separatorPositions,
			}
		end
		return node
	end

	if isIntersection then
		local node = { kind = "TypeIntersection", location = loc, types = parts } :: Syntax.AstTypeIntersection
		if separatorPositions then
			node.cstNode = {
				kind = "CstTypeIntersection",
				leadingPosition = leadingPosition,
				separatorPositions = separatorPositions,
			}
		end
		return node
	end

	return parts[1]
end

local function parseTypeImpl(inDeclarationContext: boolean?): Syntax.AstType
	local oldRec = recursionCounter
	-- recursion counter is incremented in parseSimpleType and/or parseTypeSuffix

	local beginLine, beginColumn = token_start_line, token_start_col

	local type_: Syntax.AstType? = nil

	if token_type ~= 124 and token_type ~= 38 then
		type_ = ParserFunctions.parseSimpleType(false, inDeclarationContext or false)
		recursionCounter = oldRec
	end

	local typeWithSuffix = parseTypeSuffixImpl(type_, beginLine, beginColumn)
	recursionCounter = oldRec

	return typeWithSuffix
end

local function parseOptionalTypeImpl(): Syntax.AstType?
	if token_type == 58 then
		nextLexeme()
		return parseTypeImpl(false)
	else
		return nil
	end
end
local function parseBinding(isConst: boolean?): Syntax.Binding
	local name, startLine, startColumn, endLine, endColumn = parseNameScalars("variable name")
	name = name or "%error-id%"

	local colonPos = if storeCstData and token_type == 58 then vector.create(token_start_line, token_start_col) else nil
	local annotation = parseOptionalTypeImpl()

	return {
		name = { value = name },
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		},
		annotation = annotation,
		colonPosition = colonPos,
		isConst = isConst == true,
	} :: Syntax.Binding
end

local function parseVariadicArgumentTypePackImpl(): Syntax.AstTypePackVariadic | Syntax.AstTypePackGeneric
	-- Generic: a...
	if token_type == 281 and next_type == 262 then
		local name, startLine, startColumn = parseNameScalars("generic name")
		local endStartLine, endStartColumn = token_start_line, token_start_col
		local endLine, endColumn = token_end_line, token_end_col

		-- This will not fail because of the lookahead guard.
		expectAndConsume(262, "generic type pack annotation")

		local node = {
			kind = "TypePackGeneric",
			location = {
				begin = vector.create(startLine, startColumn),
				end_ = vector.create(endLine, endColumn),
			},
			genericName = name :: string,
		} :: Syntax.AstTypePackGeneric

		if storeCstData then
			node.cstNode = {
				kind = "CstTypePackGeneric",
				ellipsisPosition = vector.create(endStartLine, endStartColumn),
			}
		end

		return node
	else -- Variadic: T
		local varTy = parseTypeImpl(false)

		return {
			kind = "TypePackVariadic",
			location = varTy.location,
			variadicType = varTy,
		}
	end
end

-- bindinglist ::= (binding | `...') [`,' bindinglist]
local function parseBindingList(
	result: { Syntax.Binding },
	allowDot3: boolean,
	commaPositions: { Syntax.Position }?,
	initialComma: Syntax.Position?,
	varargAnnotColonPos: { Syntax.Position? }?,
	isConst: boolean?
): (boolean, Syntax.Location?, Syntax.AstTypePack?)
	local localCommaPositions: { Syntax.Position }? = if commaPositions then {} else nil

	if localCommaPositions and initialComma then
		table.insert(localCommaPositions, initialComma)
	end

	while true do
		if token_type == 262 and allowDot3 then
			local varargLocation = snapshot()
			nextLexeme()

			local tailAnnotation: Syntax.AstTypePack? = nil
			if token_type == 58 then
				if varargAnnotColonPos then
					varargAnnotColonPos[1] = vector.create(token_start_line, token_start_col)
				end

				nextLexeme()
				tailAnnotation = parseVariadicArgumentTypePackImpl()
			end

			if commaPositions and localCommaPositions then
				for _, v in ipairs(localCommaPositions) do
					table.insert(commaPositions, v)
				end
			end

			return true, varargLocation, tailAnnotation
		end

		table.insert(result, parseBinding(isConst))

		if token_type ~= 44 then
			break
		end

		if localCommaPositions then
			table.insert(localCommaPositions, vector.create(token_start_line, token_start_col))
		end

		nextLexeme()
	end

	if commaPositions and localCommaPositions then
		for _, v in ipairs(localCommaPositions) do
			table.insert(commaPositions, v)
		end
	end

	return false, nil, nil
end

local function parseBlockNoScope(): Syntax.AstStatBlock
	local body: { Syntax.AstStat } = {}

	local prevPos = vector.create(prev_end_line, prev_end_col)

	while not BlockFollow[token_type] do
		local oldRecursion = recursionCounter
		incrementRecursionCounter("block")

		local stat = ParserFunctions.parseStat()

		recursionCounter = oldRecursion

		if token_type == 59 then
			nextLexeme()
			stat.hasSemicolon = true

			stat.location.end_ = vector.create(prev_end_line, prev_end_col)
		end

		table.insert(body, stat)

		if stat.kind == "StatBreak" or stat.kind == "StatContinue" or stat.kind == "StatReturn" then
			break
		end
	end

	return {
		kind = "StatBlock",
		location = {
			begin = prevPos,
			end_ = vector.create(token_start_line, token_start_col),
		},
		body = body,
		hasEnd = false,
	} :: Syntax.AstStatBlock
end

-- chunk ::= {stat [`;']} [laststat [`;']]
-- block ::= chunk
local function parseBlock(): Syntax.AstStatBlock
	local localsBegin = #localStack
	local result = parseBlockNoScope()
	restoreLocals(localsBegin)
	return result
end

-- if exp then block {elseif exp then block} [else block] end
local function parseIfImpl(): Syntax.AstStatIf
	local startLine, startColumn = token_start_line, token_start_col

	nextLexeme()

	local cond = ParserFunctions.parseExpr()

	local Then_start_line, Then_start_col = token_start_line, token_start_col
	local Then_end_line, Then_end_col = token_end_line, token_end_col

	local thenLocation: Syntax.Location? = nil
	if expectAndConsume(308, "if statement") then
		thenLocation = {
			begin = vector.create(Then_start_line, Then_start_col),
			end_ = vector.create(Then_end_line, Then_end_col),
		}
	end

	local thenbody = parseBlock()

	local elsebody: Syntax.AstStat? = nil
	local endLine, endColumn = token_end_line, token_end_col
	local elseLocation: Syntax.Location? = nil

	if token_type == 295 then
		thenbody.hasEnd = true
		local oldRecursionCount = recursionCounter
		incrementRecursionCounter("elseif")

		elseLocation = snapshot()
		elsebody = parseIfImpl()
		endLine, endColumn = elsebody.location.end_.x, elsebody.location.end_.y

		recursionCounter = oldRecursionCount
	else
		local ThenElse_type = token_type

		local ThenElse_start_line, ThenElse_start_col = token_start_line, token_start_col
		local ThenElse_end_line, ThenElse_end_col = token_end_line, token_end_col

		if token_type == 294 then
			thenbody.hasEnd = true
			elseLocation = snapshot()

			ThenElse_type = token_type

			ThenElse_start_line, ThenElse_start_col = token_start_line, token_start_col
			ThenElse_end_line, ThenElse_end_col = token_end_line, token_end_col

			nextLexeme()

			local body = parseBlock()
			body.location.begin = vector.create(ThenElse_end_line, ThenElse_end_col)
			elsebody = body
		end

		endLine, endColumn = token_end_line, token_end_col

		local hasEnd = expectMatchEndAndConsume(296, ThenElse_type, ThenElse_start_line, ThenElse_start_col)

		if elsebody then
			if elsebody.kind == "StatBlock" then
				elsebody.hasEnd = hasEnd
			end
		else
			thenbody.hasEnd = hasEnd
		end
	end

	return {
		kind = "StatIf",
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		},
		condition = cond,
		thenbody = thenbody,
		elsebody = elsebody,
		thenLocation = thenLocation,
		elseLocation = elseLocation,
	} :: Syntax.AstStatIf
end

-- while exp do block end
local function parseWhileImpl(): Syntax.AstStatWhile
	local startLine, startColumn = token_start_line, token_start_col
	nextLexeme()

	local cond = ParserFunctions.parseExpr()

	local Do_type = token_type

	local Do_start_line, Do_start_col = token_start_line, token_start_col
	local Do_end_line, Do_end_col = token_end_line, token_end_col

	local hasDo = expectAndConsume(293, "while loop")

	functionStack[#functionStack].loopDepth += 1

	local body = parseBlock()

	functionStack[#functionStack].loopDepth -= 1

	local endLine, endColumn = token_end_line, token_end_col
	local hasEnd = expectMatchEndAndConsume(296, Do_type, Do_start_line, Do_start_col)

	body.hasEnd = hasEnd

	return {
		kind = "StatWhile",
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		},
		condition = cond,
		body = body,
		hasDo = hasDo,
		doLocation = {
			begin = vector.create(Do_start_line, Do_start_col),
			end_ = vector.create(Do_end_line, Do_end_col),
		},
	} :: Syntax.AstStatWhile
end

-- repeat block until exp
local function parseRepeatImpl(): Syntax.AstStatRepeat
	local startLine, startColumn = token_start_line, token_start_col

	local Repeat_type = token_type
	local Repeat_start_line, Repeat_start_col = token_start_line, token_start_col

	nextLexeme() -- repeat

	local localsBegin = #localStack

	functionStack[#functionStack].loopDepth += 1

	local body = parseBlockNoScope()

	functionStack[#functionStack].loopDepth -= 1

	local untilLine, untilColumn = 0, 0
	local hasUntil = expectMatchEndAndConsume(310, Repeat_type, Repeat_start_line, Repeat_start_col)
	body.hasEnd = hasUntil
	if hasUntil then
		untilLine, untilColumn = prev_start_line, prev_start_col
	end

	local cond = ParserFunctions.parseExpr()

	restoreLocals(localsBegin)

	local node = {
		kind = "StatRepeat",
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = cond.location.end_,
		},
		condition = cond,
		body = body,
		hasUntil = hasUntil,
	} :: Syntax.AstStatRepeat

	if storeCstData then
		node.cstNode = {
			kind = "CstStatRepeat",
			untilPosition = vector.create(untilLine, untilColumn),
		}
	end

	return node
end

-- do block end
local function parseDoImpl(): Syntax.AstStatBlock
	local startLine, startColumn = token_start_line, token_start_col

	local Do_type = token_type
	local Do_start_line, Do_start_col = token_start_line, token_start_col

	nextLexeme() -- do

	local statsStartLine, statsStartColumn = token_start_line, token_start_col

	local body = parseBlock()
	body.location.begin = vector.create(startLine, startColumn)

	local endStartLine, endStartColumn = token_start_line, token_start_col
	local endLine, endColumn = token_end_line, token_end_col
	body.hasEnd = expectMatchEndAndConsume(296, Do_type, Do_start_line, Do_start_col)

	if body.hasEnd then
		body.location.end_ = vector.create(endLine, endColumn)
	end

	if storeCstData then
		body.cstNode = {
			kind = "CstStatDo",
			statsStart = vector.create(statsStartLine, statsStartColumn),
			endPosition = if body.hasEnd then vector.create(endStartLine, endStartColumn) else vector.create(0, 0),
		} :: Syntax.CstStatDo
	end

	return body
end

-- break
local function parseBreakImpl(): Syntax.AstStatBreak | Syntax.AstStatError
	local start = snapshot()
	nextLexeme() -- break

	if functionStack[#functionStack].loopDepth == 0 then
		return reportStatError(
			start,
			{},
			{ { kind = "StatBreak", location = start } },
			"break statement must be inside a loop"
		)
	end

	return {
		kind = "StatBreak",
		location = start,
	}
end

-- continue
local function parseContinueImpl(start: Syntax.Location): Syntax.AstStatContinue | Syntax.AstStatError
	if functionStack[#functionStack].loopDepth == 0 then
		return reportStatError(
			start,
			{},
			{ { kind = "StatContinue", location = start } },
			"continue statement must be inside a loop"
		)
	end

	-- note: the token is already parsed for us!

	return {
		kind = "StatContinue",
		location = start,
	}
end

local function extractAnnotationColonPositions(bindings: { Syntax.Binding }): { Syntax.Position? }
	local positions: { Syntax.Position? } = {}
	for i, binding in ipairs(bindings) do
		positions[i] = binding.colonPosition
	end
	return positions
end

-- explist ::= {exp `,'} exp
local function parseExprListImpl(result: { Syntax.AstExpr }, commaPositions: { Syntax.Position }?)
	table.insert(result, ParserFunctions.parseExpr())

	while token_type == 44 do
		if commaPositions then
			table.insert(commaPositions, vector.create(token_start_line, token_start_col))
		end

		nextLexeme()
		if token_type == 41 then
			report(snapshot(), "Expected expression after ',' but got ')' instead")

			break
		end

		table.insert(result, ParserFunctions.parseExpr())
	end
end

-- for binding `=' exp `,' exp [`,' exp] do block end |
-- for bindinglist in explist do block end |
local function parseForImpl(): Syntax.AstStatFor | Syntax.AstStatForIn
	local startLine, startColumn = token_start_line, token_start_col
	nextLexeme() -- for

	local varname = parseBinding()

	if token_type == 61 then
		local equalsPosition = if storeCstData then vector.create(token_start_line, token_start_col) else nil
		nextLexeme()

		local from = ParserFunctions.parseExpr()

		local endCommaPosition: Syntax.Position? = if storeCstData then vector.create(0, 0) else nil
		if expectAndConsume(44, "index range") then
			if endCommaPosition then
				endCommaPosition = vector.create(prev_start_line, prev_start_col)
			end
		end

		local to = ParserFunctions.parseExpr()

		local stepCommaPosition: Syntax.Position? = nil
		local step: Syntax.AstExpr? = nil

		if token_type == 44 then
			if storeCstData then
				stepCommaPosition = vector.create(token_start_line, token_start_col)
			end
			nextLexeme()
			step = ParserFunctions.parseExpr()
		end

		local Do_type = token_type

		local Do_start_line, Do_start_col = token_start_line, token_start_col
		local Do_end_line, Do_end_col = token_end_line, token_end_col

		local hasDo = expectAndConsume(293, "for loop")

		local localsBegin = #localStack
		functionStack[#functionStack].loopDepth += 1

		local var = pushLocal(varname)

		local body = parseBlock()

		functionStack[#functionStack].loopDepth -= 1
		restoreLocals(localsBegin)

		local end_ = vector.create(token_end_line, token_end_col)
		local hasEnd = expectMatchEndAndConsume(296, Do_type, Do_start_line, Do_start_col)
		body.hasEnd = hasEnd

		local node = {
			kind = "StatFor",
			location = {
				begin = vector.create(startLine, startColumn),
				end_ = end_,
			},
			var = var,
			from = from,
			to = to,
			step = step,
			body = body,
			hasDo = hasDo,
			doLocation = {
				begin = vector.create(Do_start_line, Do_start_col),
				end_ = vector.create(Do_end_line, Do_end_col),
			},
		} :: Syntax.AstStatFor

		if equalsPosition and endCommaPosition then
			node.cstNode = {
				kind = "CstStatFor",
				annotationColonPosition = varname.colonPosition,
				equalsPosition = equalsPosition,
				endCommaPosition = endCommaPosition,
				stepCommaPosition = stepCommaPosition,
			}
		end

		return node
	else
		local names = { varname }
		local varsCommaPosition: { Syntax.Position }? = if storeCstData then {} else nil

		if token_type == 44 then
			local initialCommaPos = if storeCstData then vector.create(token_start_line, token_start_col) else nil
			nextLexeme()
			parseBindingList(names, false, varsCommaPosition, initialCommaPos)
		end

		local inLocation = snapshot()
		local hasIn = expectAndConsume(301, "for loop")

		local values: { Syntax.AstExpr } = {}

		local valuesCommaPositions: { Syntax.Position }? = if storeCstData then {} else nil
		parseExprListImpl(values, valuesCommaPositions)

		local Do_type = token_type

		local Do_start_line, Do_start_col = token_start_line, token_start_col
		local Do_end_line, Do_end_col = token_end_line, token_end_col

		local hasDo = expectAndConsume(293, "for loop")

		local localsBegin = #localStack
		functionStack[#functionStack].loopDepth += 1

		local vars = {} :: { Syntax.AstLocal }
		for _, binding in ipairs(names) do
			table.insert(vars, pushLocal(binding))
		end

		local body = parseBlock()

		functionStack[#functionStack].loopDepth -= 1
		restoreLocals(localsBegin)

		local end_ = vector.create(token_end_line, token_end_col)

		local hasEnd = expectMatchEndAndConsume(296, Do_type, Do_start_line, Do_start_col)
		body.hasEnd = hasEnd

		local node = {
			kind = "StatForIn",
			location = {
				begin = vector.create(startLine, startColumn),
				end_ = end_,
			},
			vars = vars,
			values = values,
			body = body,
			hasIn = hasIn,
			inLocation = inLocation,
			hasDo = hasDo,
			doLocation = {
				begin = vector.create(Do_start_line, Do_start_col),
				end_ = vector.create(Do_end_line, Do_end_col),
			},
		} :: Syntax.AstStatForIn

		if varsCommaPosition and valuesCommaPositions then
			node.cstNode = {
				kind = "CstStatForIn",
				varsAnnotationColonPositions = extractAnnotationColonPositions(names),
				varsCommaPositions = varsCommaPosition,
				valuesCommaPositions = valuesCommaPositions,
			}
		end

		return node
	end
end

-- NAME
local function parseNameExprImpl(context: string): Syntax.AstExprLocal | Syntax.AstExprGlobal | Syntax.AstExprError
	local name, startLine, startColumn, endLine, endColumn = parseNameScalars(context)

	if not name then
		return {
			kind = "ExprError",
			location = snapshot(),
			expressions = {},
			messageIndex = #parseErrors,
		}
	end

	local nameLocation = {
		begin = vector.create(startLine, startColumn),
		end_ = vector.create(endLine, endColumn),
	}
	local local_ = localMap[name]

	if local_ then
		if local_.functionDepth < (typeFunctionDepth or 0) then
			return reportExprError(snapshot(), {}, "Type function cannot reference outer local '%s'", local_.name)
		end

		return {
			kind = "ExprLocal",
			location = nameLocation,
			["local"] = local_,
			upvalue = local_.functionDepth ~= (#functionStack - 1),
		}
	end

	return {
		kind = "ExprGlobal",
		location = nameLocation,
		name = name,
	}
end

-- funcname ::= Name {`.' Name} [`:' Name]
local function parseFunctionName(): (Syntax.AstExprIndexName, boolean, string?)
	local hasSelf = false
	local debugname = if token_type == 281 then token_string else nil

	-- parse funcname into a chain of indexing operators
	local expr = parseNameExprImpl("function name")

	local oldRecursionCount = recursionCounter

	while token_type == 46 do
		local opPosition = vector.create(token_start_line, token_start_col)
		nextLexeme()

		local name, startLine, startColumn, endLine, endColumn = parseNameScalars("field name")
		name = name or "%error-id%"
		local nameLocation = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		}

		-- while we could concatenate the name chain, for now let's just write the short name
		debugname = name

		expr = {
			kind = "ExprIndexName",
			location = {
				begin = expr.location.begin,
				end_ = nameLocation.end_,
			},
			expr = expr,
			index = name,
			indexLocation = nameLocation,
			opPosition = opPosition,
			op = 46,
		}

		-- note: while the parser isn't recursive here, we're generating recursive structures of unbounded depth
		incrementRecursionCounter("function name")
	end

	recursionCounter = oldRecursionCount

	-- finish with :
	if token_type == 58 then
		local opPosition = vector.create(token_start_line, token_start_col)
		nextLexeme()

		local name, startLine, startColumn, endLine, endColumn = parseNameScalars("method name")
		name = name or "%error-id%"
		local nameLocation = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		}

		-- while we could concatenate the name chain, for now let's just write the short name
		debugname = name

		expr = {
			kind = "ExprIndexName",
			location = {
				begin = expr.location.begin,
				end_ = nameLocation.end_,
			},
			expr = expr,
			index = name,
			indexLocation = nameLocation,
			opPosition = opPosition,
			op = 58,
		}

		hasSelf = true
	end

	return expr :: Syntax.AstExprIndexName, hasSelf, debugname
end

local function shouldParseTypePack()
	local t = token_type

	if t == 262 then
		return true
	end

	if t == 281 and next_type == 262 then
		return true
	end

	return false
end

local function parseTypePackImpl(): Syntax.AstTypePackVariadic | Syntax.AstTypePackGeneric
	-- Variadic: ...T
	if token_type == 262 then
		local startLine, startColumn = token_start_line, token_start_col
		nextLexeme()
		local varTy = parseTypeImpl(false)
		return {
			kind = "TypePackVariadic",
			location = {
				begin = vector.create(startLine, startColumn),
				end_ = varTy.location.end_,
			},
			variadicType = varTy,
		}

		-- Generic: a...
	elseif token_type == 281 and next_type == 262 then
		local name, startLine, startColumn = parseNameScalars("generic name")
		local endStartLine, endStartColumn = token_start_line, token_start_col
		local endLine, endColumn = token_end_line, token_end_col

		-- This will not fail because of the lookahead guard.
		expectAndConsume(262, "generic type pack annotation")

		local node = {
			kind = "TypePackGeneric",
			location = {
				begin = vector.create(startLine, startColumn),
				end_ = vector.create(endLine, endColumn),
			},
			genericName = name :: string,
		}

		if storeCstData then
			node.cstNode = {
				kind = "CstTypePackGeneric",
				ellipsisPosition = vector.create(endStartLine, endStartColumn),
			}
		end

		return node :: Syntax.AstTypePackGeneric
	end

	-- TODO: shouldParseTypePack can be removed and parseTypePack can be called unconditionally instead
	error("parseTypePack can't be called if shouldParseTypePack() returned false")
end

local function parseSimpleTypeOrPackImpl(): (Syntax.AstType?, Syntax.AstTypePack?)
	local oldRec = recursionCounter
	-- recursion counter is incremented in parseSimpleType

	local beginLine, beginColumn = token_start_line, token_start_col

	local type_, typePack = ParserFunctions.parseSimpleType(true, false)

	if typePack then
		return nil, typePack
	end

	recursionCounter = oldRec

	return parseTypeSuffixImpl(type_, beginLine, beginColumn), nil
end

local function parseGenericTypeListImpl(
	withDefaultValues: boolean,
	openPosRef: { Syntax.Position }?,
	commaPosRef: { Syntax.Position }?,
	closePosRef: { Syntax.Position }?
): ({ Syntax.AstGenericType }, { Syntax.AstGenericTypePack })
	if token_type ~= 60 then
		return EmptyArray :: { Syntax.AstGenericType }, EmptyArray :: { Syntax.AstGenericTypePack }
	end

	local names: { Syntax.AstGenericType } = {}
	local namePacks: { Syntax.AstGenericTypePack } = {}
	local localCommaPositions: { Syntax.Position }? = if commaPosRef then {} else nil

	if token_type == 60 then
		local begin_type = token_type
		local begin_start_line, begin_start_col = token_start_line, token_start_col

		if openPosRef then
			openPosRef[1] = vector.create(begin_start_line, begin_start_col)
		end

		nextLexeme()

		local seenPack = false
		local seenDefault = false

		while true do
			local nameLoc = snapshot()
			local name = parseNameScalars()
			name = name or "%error-id%"

			if token_type == 262 or seenPack then
				seenPack = true
				local ellipsisLine, ellipsisColumn = 0, 0

				if token_type ~= 262 then
					report(snapshot(), "Generic types come before generic type packs")
				else
					ellipsisLine, ellipsisColumn = token_start_line, token_start_col
					nextLexeme()
				end

				if withDefaultValues and token_type == 61 then
					seenDefault = true
					local equalsLine, equalsColumn = token_start_line, token_start_col
					nextLexeme()

					local typePack: Syntax.AstTypePack? = nil
					if shouldParseTypePack() then
						typePack = parseTypePackImpl()
					else
						local type_, pack_ = parseSimpleTypeOrPackImpl()
						if type_ then
							report(type_.location, "Expected type pack after '=', got type")
						end
						typePack = pack_
					end

					local node = {
						kind = "GenericTypePack",
						location = nameLoc,
						name = name,
						defaultValue = typePack,
					} :: Syntax.AstGenericTypePack

					if storeCstData then
						node.cstNode = {
							kind = "CstGenericTypePack",
							ellipsisPosition = vector.create(ellipsisLine, ellipsisColumn),
							defaultEqualsPosition = vector.create(equalsLine, equalsColumn),
						} :: Syntax.CstGenericTypePack
					end

					table.insert(namePacks, node)
				else
					if seenDefault then
						report(snapshot(), "Expected default type pack after type pack name")
					end

					local node = {
						kind = "GenericTypePack",
						location = nameLoc,
						name = name,
						defaultValue = nil,
					} :: Syntax.AstGenericTypePack

					if storeCstData then
						node.cstNode = {
							kind = "CstGenericTypePack",
							ellipsisPosition = vector.create(ellipsisLine, ellipsisColumn),
							defaultEqualsPosition = nil,
						} :: Syntax.CstGenericTypePack
					end

					table.insert(namePacks, node)
				end
			else
				if withDefaultValues and token_type == 61 then
					seenDefault = true
					local equalsLine, equalsColumn = token_start_line, token_start_col
					nextLexeme()

					local defaultType = parseTypeImpl()

					local node = {
						kind = "GenericType",
						location = nameLoc,
						name = name,
						defaultValue = defaultType,
					} :: Syntax.AstGenericType

					if storeCstData then
						node.cstNode = {
							kind = "CstGenericType",
							defaultEqualsPosition = vector.create(equalsLine, equalsColumn),
						} :: Syntax.CstGenericType
					end
					table.insert(names, node)
				else
					if seenDefault then
						report(snapshot(), "Expected default type after type name")
					end

					local node = {
						kind = "GenericType",
						location = nameLoc,
						name = name,
						defaultValue = nil,
					} :: Syntax.AstGenericType

					if storeCstData then
						node.cstNode = {
							kind = "CstGenericType",
							defaultEqualsPosition = nil,
						} :: Syntax.CstGenericType
					end
					table.insert(names, node)
				end
			end

			if token_type == 44 then
				if localCommaPositions then
					table.insert(localCommaPositions, vector.create(token_start_line, token_start_col))
				end
				nextLexeme()

				if token_type == 62 then
					report(snapshot(), "Expected type after ',' but got '>' instead")
					break
				end
			else
				break
			end
		end

		if expectMatchAndConsume(62, begin_type, begin_start_line, begin_start_col) and closePosRef then
			closePosRef[1] = vector.create(prev_start_line, prev_start_col)
		end
	end

	if commaPosRef and localCommaPositions then
		for _, v in ipairs(localCommaPositions) do
			table.insert(commaPosRef, v)
		end
	end

	return names, namePacks
end

local function parseOptionalReturnTypeImpl(returnSpecifierPosRef: { Syntax.Position }?): Syntax.AstTypePack?
	if token_type == 58 or token_type == 263 then
		if token_type == 263 then
			report(snapshot(), "Function return type annotations are written after ':' instead of '->'")
		end

		if returnSpecifierPosRef then
			returnSpecifierPosRef[1] = vector.create(token_start_line, token_start_col)
		end

		nextLexeme()

		local oldRecursion = recursionCounter
		local res = ParserFunctions.parseReturnType()
		recursionCounter = oldRecursion

		-- At this point, if we find a , character, it indicates that there are multiple return types
		-- in this type annotation, but the list wasn't wrapped in parentheses.
		if token_type == 44 then
			report(
				snapshot(),
				"Expected a statement, got ','; did you forget to wrap the list of return types in parentheses?"
			)
			nextLexeme()
		end

		return res
	end

	return nil
end

local function prepareFunctionArgumentsImpl(
	start: Syntax.Location,
	hasself: boolean,
	args: { Syntax.Binding }
): (Syntax.AstLocal?, { Syntax.AstLocal })
	local selfLocal: Syntax.AstLocal? = nil
	if hasself then
		selfLocal = pushLocal({
			name = { value = "self" },
			location = start,
			annotation = nil,
			colonPosition = nil,
		})
	end

	if #args == 0 then
		return selfLocal, EmptyArray :: { Syntax.AstLocal }
	end

	local vars: { Syntax.AstLocal } = {}
	for _, arg in ipairs(args) do
		table.insert(vars, pushLocal(arg))
	end

	return selfLocal, vars
end

-- funcbody ::= `(' [parlist] `)' [`:' ReturnType] block end
-- parlist ::= bindinglist [`,' `...'] | `...'
local function parseFunctionBodyImpl(
	hasself: boolean,
	matchFunctionType: number,
	matchFunctionLine: number,
	matchFunctionColumn: number,
	matchFunctionEndLine: number,
	matchFunctionEndColumn: number,
	debugname: string?,
	localName: string?,
	localNameLocation: Syntax.Location?,
	attributes: Syntax.Attrs,
	cstAttrLists: { Syntax.CstAttrList }?,
	isConst: boolean?
): (Syntax.AstExprFunction, Syntax.AstLocal?)
	local matchFunctionLocation = {
		begin = vector.create(matchFunctionLine, matchFunctionColumn),
		end_ = vector.create(matchFunctionEndLine, matchFunctionEndColumn),
	}
	local start = matchFunctionLocation
	if #attributes > 0 then
		start = attributes[1].location
	end

	local cstNode: Syntax.CstExprFunction? = nil
	if storeCstData then
		cstNode = {
			kind = "CstExprFunction",
			attrLists = cstAttrLists or {},
			functionKeywordPosition = matchFunctionLocation.begin,
			openGenericsPosition = vector.create(0, 0),
			genericsCommaPositions = {},
			closeGenericsPosition = vector.create(0, 0),
			argsAnnotationColonPositions = {},
			argsCommaPositions = {},
			varargAnnotationColonPosition = vector.create(0, 0),
			returnSpecifierPosition = vector.create(0, 0),
		} :: Syntax.CstExprFunction
	end

	local openGenPosRef = cstNode and { cstNode.openGenericsPosition } or nil
	local genCommaPosRef = cstNode and cstNode.genericsCommaPositions or nil
	local closeGenPosRef = cstNode and { cstNode.closeGenericsPosition } or nil

	local generics, genericPacks = parseGenericTypeListImpl(false, openGenPosRef, genCommaPosRef, closeGenPosRef)

	if cstNode and openGenPosRef then
		cstNode.openGenericsPosition = openGenPosRef[1]
	end
	if cstNode and closeGenPosRef then
		cstNode.closeGenericsPosition = closeGenPosRef[1]
	end

	local Paren_type = token_type
	local Paren_line = token_start_line
	local Paren_col = token_start_col

	expectAndConsume(40, "function")

	-- NOTE: This was added in conjunction with passing `searchForMissing` to
	-- `expectMatchAndConsume` inside `parseTableType` so that the behavior of
	-- parsing code like below (note the missing `}`):

	-- function (t: { a: number  ) end

	-- ... will still parse as (roughly):

	-- function (t: { a: number }) end

	matchRecovery[41] += 1

	local args = EmptyArray :: { Syntax.Binding }
	local vararg = false
	local varargLocation: Syntax.Location? = nil
	local varargAnnotation: Syntax.AstTypePack? = nil

	if token_type ~= 41 then
		args = {}
		local vaAnnotPosRef = cstNode and { cstNode.varargAnnotationColonPosition :: Syntax.Position? } or nil

		vararg, varargLocation, varargAnnotation =
			parseBindingList(args, true, if cstNode then cstNode.argsCommaPositions else nil, nil, vaAnnotPosRef, false)

		if cstNode and vaAnnotPosRef then
			cstNode.varargAnnotationColonPosition = vaAnnotPosRef[1]
		end
	end

	local argLocation: Syntax.Location? = nil
	if Paren_type == 40 and token_type == 41 then
		argLocation = {
			begin = vector.create(Paren_line, Paren_col),
			end_ = vector.create(token_end_line, token_end_col),
		}
	end

	expectMatchAndConsume(41, Paren_type, Paren_line, Paren_col, true)
	matchRecovery[41] -= 1

	local retSpecPosRef = cstNode and { cstNode.returnSpecifierPosition } or nil
	local typelist = parseOptionalReturnTypeImpl(retSpecPosRef)
	if cstNode and retSpecPosRef then
		cstNode.returnSpecifierPosition = retSpecPosRef[1]
	end

	local funLocal: Syntax.AstLocal? = nil
	if localName then
		local bindingLocation = localNameLocation or start
		funLocal = pushLocal({
			name = { value = localName },
			location = bindingLocation,
			annotation = nil,
			colonPosition = nil,
			isConst = isConst == true,
		} :: Syntax.Binding)
	end

	local localsBegin = #localStack

	local fun = { vararg = vararg, loopDepth = 0 } :: Syntax.FunctionState
	table.insert(functionStack, fun)

	local selfLocal, vars = prepareFunctionArgumentsImpl(start, hasself, args)

	local body = parseBlock()

	table.remove(functionStack)

	restoreLocals(localsBegin)

	local endPosition = vector.create(token_end_line, token_end_col)
	local hasEnd = expectMatchEndAndConsume(296, matchFunctionType, matchFunctionLine, matchFunctionColumn)
	body.hasEnd = hasEnd

	local node = {
		kind = "ExprFunction",
		location = { begin = start.begin, end_ = endPosition },
		attributes = attributes,
		generics = generics,
		genericPacks = genericPacks,
		self = selfLocal,
		args = vars,
		vararg = vararg,
		varargLocation = varargLocation,
		body = body,
		functionDepth = #functionStack,
		debugname = debugname,
		returnAnnotation = typelist,
		varargAnnotation = varargAnnotation,
		argLocation = argLocation,
	} :: Syntax.AstExprFunction

	if storeCstData and cstNode then
		cstNode.argsAnnotationColonPositions = extractAnnotationColonPositions(args)
		node.cstNode = cstNode
	end

	return node, funLocal
end

-- function funcname funcbody
local function parseFunctionStatImpl(
	attributes: Syntax.Attrs,
	attributeStartLocation: Syntax.Location?,
	cstAttrLists: { Syntax.CstAttrList }?
): Syntax.AstStatFunction
	local startPosition = vector.create(token_start_line, token_start_col)
	if attributeStartLocation ~= nil then
		startPosition = attributeStartLocation.begin
	elseif #attributes > 0 then
		startPosition = attributes[1].location.begin
	end

	local matchFunctionType = token_type
	local matchFunctionLine, matchFunctionColumn = token_start_line, token_start_col
	local matchFunctionEndLine, matchFunctionEndColumn = token_end_line, token_end_col
	nextLexeme()

	local expr: Syntax.AstExpr, hasSelf, debugname = parseFunctionName()

	if not isExprLValue(expr) then
		expr = if LuauExportValueSyntax
			then reportLValueError(expr)
			else reportExprError(expr.location, { expr }, "Assigned expression must be a variable or a field")
	end

	matchRecovery[296] += 1

	local body = parseFunctionBodyImpl(
		hasSelf,
		matchFunctionType,
		matchFunctionLine,
		matchFunctionColumn,
		matchFunctionEndLine,
		matchFunctionEndColumn,
		debugname,
		nil,
		nil,
		attributes,
		nil,
		false
	)

	matchRecovery[296] -= 1

	local node = {
		kind = "StatFunction",
		location = {
			begin = startPosition,
			end_ = body.location.end_,
		},
		name = expr,
		func = body,
	} :: Syntax.AstStatFunction

	if storeCstData then
		node.cstNode = {
			kind = "CstStatFunction",
			attrLists = cstAttrLists or {},
			functionKeywordPosition = vector.create(matchFunctionLine, matchFunctionColumn),
		}
	end

	return node
end

local function validateAttribute(
	loc: Syntax.Location,
	attributeName: string,
	attributes: Syntax.Attrs,
	args: { Syntax.AstExpr }
)
	-- check if the attribute name is valid
	local entry = kAttributeEntries[attributeName]
	local type_: string? = nil
	local argsValidator: ((Syntax.Location, { Syntax.AstExpr }) -> { Syntax.ParseError })? = nil

	if entry then
		type_ = entry.type
		argsValidator = entry.argsValidator
	elseif DebugLuauNoInline and kDebugAttributeEntries[attributeName] then
		type_ = kDebugAttributeEntries[attributeName].type
	else
		if #attributeName == 0 then
			report(loc, "Attribute name is missing")
		else
			report(loc, "Invalid attribute '@%s'", attributeName)
		end
	end

	if type_ then
		-- check that attribute is not duplicated
		for _, attr in ipairs(attributes) do
			if attr.type == type_ then
				report(loc, "Cannot duplicate attribute '@%s'", attributeName)
			end
		end

		if argsValidator then
			local validator = argsValidator :: (Syntax.Location, { Syntax.AstExpr }) -> { Syntax.ParseError }
			local errors = validator(loc, args)
			for _, err in ipairs(errors) do
				report(err.location, "%s", err.message)
			end
		end
	end

	return type_
end

local function tableSeparator(): number?
	if token_type == 44 then
		return 0
	elseif token_type == 59 then
		return 1
	else
		return nil
	end
end

local function cstSeparatorPosition(separator: number?): Syntax.Position
	return if separator == nil then vector.create(0, 0) else vector.create(token_start_line, token_start_col)
end

-- tableconstructor ::= `{' [fieldlist] `}'
-- fieldlist ::= field {fieldsep field} [fieldsep]
-- field ::= `[' exp `]' `=' exp | Name `=' exp | exp
-- fieldsep ::= `,' | `;'
local function parseTableConstructorImpl(): Syntax.AstExprTable
	local items = {} :: { Syntax.AstExprTableItem }
	local cstItems: { Syntax.CstExprTableItem }? = if storeCstData then {} else nil

	local startLine, startColumn = token_start_line, token_start_col

	local brace_type, brace_line, brace_col = token_type, token_start_line, token_start_col
	expectAndConsume(123, "table literal")

	local lastElementIndent = 0

	while token_type ~= 125 do
		if not LuauTableEntriesDontNeedToMatchIndent then
			lastElementIndent = token_start_col
		end

		local indexerOpenPos: Syntax.Position? = nil
		local indexerClosePos: Syntax.Position? = nil
		local equalsPos: Syntax.Position? = nil

		if token_type == 91 then
			if cstItems then
				indexerOpenPos = vector.create(token_start_line, token_start_col)
			end
			local bracket_type, bracket_line, bracket_col = token_type, token_start_line, token_start_col
			nextLexeme()

			local key = ParserFunctions.parseExpr()

			if expectMatchAndConsume(93, bracket_type, bracket_line, bracket_col) then
				if cstItems then
					indexerClosePos = vector.create(prev_start_line, prev_start_col)
				end
			end

			if expectAndConsume(61, "table field") then
				if cstItems then
					equalsPos = vector.create(prev_start_line, prev_start_col)
				end
			end

			local value = ParserFunctions.parseExpr()

			table.insert(
				items,
				{
					kind = "General",
					key = key,
					value = value,
				} :: Syntax.AstExprTableItem
			)

			if cstItems then
				local separator = tableSeparator()
				table.insert(
					cstItems,
					{
						kind = "General",
						indexerOpenPosition = indexerOpenPos,
						indexerClosePosition = indexerClosePos,
						equalsPosition = equalsPos,
						separator = separator,
						separatorPosition = cstSeparatorPosition(separator),
					} :: Syntax.CstExprTableItem
				)
			end
		elseif token_type == 281 and next_type == 61 then
			local name, nameStartLine, nameStartColumn, nameEndLine, nameEndColumn = parseNameScalars("table field")
			local fieldName = name :: string

			if expectAndConsume(61, "table field") then
				if cstItems then
					equalsPos = vector.create(prev_start_line, prev_start_col)
				end
			end

			local key = {
				kind = "ExprConstantString",
				location = {
					begin = vector.create(nameStartLine, nameStartColumn),
					end_ = vector.create(nameEndLine, nameEndColumn),
				},
				value = fieldName,
				quoteStyle = QuoteStyle.Unquoted,
			}

			local value = ParserFunctions.parseExpr()

			if value.kind == "ExprFunction" then
				value.debugname = fieldName
			end

			table.insert(
				items,
				{
					kind = "Record",
					key = key,
					value = value,
				} :: Syntax.AstExprTableItem
			)

			if cstItems then
				local separator = tableSeparator()
				table.insert(
					cstItems,
					{
						kind = "Record",
						equalsPosition = equalsPos,
						separator = separator,
						separatorPosition = cstSeparatorPosition(separator),
					} :: Syntax.CstExprTableItem
				)
			end
		else
			local expr = ParserFunctions.parseExpr()
			table.insert(
				items,
				{
					kind = "List",
					value = expr,
				} :: Syntax.AstExprTableItem
			)

			if cstItems then
				local separator = tableSeparator()
				table.insert(
					cstItems,
					{
						kind = "List",
						separator = separator,
						separatorPosition = cstSeparatorPosition(separator),
					} :: Syntax.CstExprTableItem
				)
			end
		end

		if token_type == 44 or token_type == 59 then
			nextLexeme()
		elseif
			(token_type == 91 or token_type == 281)
			and (LuauTableEntriesDontNeedToMatchIndent or token_start_col == lastElementIndent)
		then
			report(snapshot(), "Expected ',' after table constructor element")
		elseif token_type ~= 125 then
			break
		end
	end

	local endLine, endColumn = token_end_line, token_end_col
	if not expectMatchAndConsume(125, brace_type, brace_line, brace_col) then
		endLine, endColumn = prev_end_line, prev_end_col
	end

	local node = {
		kind = "ExprTable",
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		},
		items = items,
	} :: Syntax.AstExprTable

	if cstItems then
		node.cstNode = {
			kind = "CstExprTable",
			items = cstItems,
		} :: Syntax.CstExprTable
	end

	return node
end

local function extractStringDetails()
	local style = 0
	local depth = 0

	if token_type == 279 then
		style = token_aux == 0 and CstQuotes.QuotedSingle or CstQuotes.QuotedDouble
	elseif token_type == 269 then
		style = CstQuotes.QuotedInterp
	elseif token_type == 278 then
		style = CstQuotes.QuotedRaw
		depth = token_aux or 0
	end

	return style, depth
end

local function parseCharArrayImpl(): string?
	local t = token_type
	local data = token_string or ""

	if t == 279 or t == 269 then
		local ok, fixed = fixupQuotedString(data)
		if not ok then
			nextLexeme()
			return nil
		end
		data = fixed :: string
	else
		data = fixupMultilineString(data)
	end

	nextLexeme()
	return data
end

local function parseStringImpl(): Syntax.AstExprConstantString | Syntax.AstExprError
	local location = snapshot()
	local quoteStyle = QuoteStyle.QuotedSimple

	if token_type == 279 then
		if token_aux == 0 then
			quoteStyle = QuoteStyle.QuotedSingle
		else
			quoteStyle = QuoteStyle.QuotedSimple
		end
	elseif token_type == 269 then
		quoteStyle = QuoteStyle.QuotedSimple
	elseif token_type == 278 then
		quoteStyle = QuoteStyle.QuotedRaw
	end

	local fullStyle = 0
	local blockDepth = 0
	if storeCstData then
		fullStyle, blockDepth = extractStringDetails()
	end

	local originalString: string? = nil
	if storeCstData then
		originalString = token_string
	end

	local value = parseCharArrayImpl()

	if value then
		local node = {
			kind = "ExprConstantString",
			location = location,
			value = value,
			quoteStyle = quoteStyle,
		} :: Syntax.AstExprConstantString

		if storeCstData then
			node.cstNode = {
				kind = "CstExprConstantString",
				sourceString = originalString,
				quoteStyle = fullStyle,
				blockDepth = blockDepth,
			}
		end

		return node :: Syntax.AstExprConstantString
	else
		return reportExprError(location, {}, "String literal contains malformed escape sequence")
	end
end

local function parseCallListImpl(
	commaPositions: { Syntax.Position }?
): ({ Syntax.AstExpr }, Syntax.Location, Syntax.Location, Syntax.Position?)
	if token_type == 40 then
		local argStart = vector.create(token_end_line, token_end_col)
		local paren_type, paren_line, paren_col = token_type, token_start_line, token_start_col

		nextLexeme()

		local args: { Syntax.AstExpr } = {}

		if token_type ~= 41 then
			parseExprListImpl(args, commaPositions)
		end

		local endStartLine, endStartColumn = token_start_line, token_start_col
		local endLine, endColumn = token_end_line, token_end_col
		local closeParenPosition: Syntax.Position? = nil
		if expectMatchAndConsume(41, paren_type, paren_line, paren_col) then
			if commaPositions then
				closeParenPosition = vector.create(endStartLine, endStartColumn)
			end
		end

		return args,
			{
				begin = argStart,
				end_ = vector.create(endLine, endColumn),
			},
			{
				begin = vector.create(paren_line, paren_col),
				end_ = vector.create(prev_start_line, prev_start_col),
			},
			closeParenPosition
	elseif token_type == 123 then
		local argStart = vector.create(token_end_line, token_end_col)
		local expr = parseTableConstructorImpl()

		return { expr } :: { Syntax.AstExpr },
			{
				begin = argStart,
				end_ = vector.create(prev_end_line, prev_end_col),
			},
			expr.location,
			nil
	else
		local argLoc = snapshot()
		local expr = parseStringImpl()
		return { expr } :: { Syntax.AstExpr }, argLoc, expr.location, nil
	end
end

-- attribute ::= '@' NAME
local function parseAttribute(attributes: Syntax.Attrs): (Syntax.Location, Syntax.CstAttrList?)
	if token_type == 284 then
		local loc = snapshot()
		local name = token_string or ""
		local type_ = validateAttribute(loc, name, attributes, EmptyArray :: { Syntax.AstExpr })
		nextLexeme()
		local attr = {
			kind = "Attr",
			location = loc,
			type = type_ or "Unknown",
			args = EmptyArray :: { Syntax.AstExpr },
			name = name,
		} :: Syntax.AstAttr

		if storeCstData then
			attr.cstNode = {
				kind = "CstAttr",
				hasAt = true,
			}
		end

		table.insert(attributes, attr)

		return loc, nil
	else
		local open_type = token_type
		local open_start_line, open_start_col = token_start_line, token_start_col
		local openLocation = {
			begin = vector.create(open_start_line, open_start_col),
			end_ = vector.create(open_start_line, open_start_col),
		}
		local commaPositions: { Syntax.Position }? = if storeCstData then {} else nil

		nextLexeme()
		if token_type ~= 93 then
			while true do
				local attrName, nameStartLine, nameStartColumn, nameEndLine, nameEndColumn =
					parseNameScalars("attribute name")
				attrName = attrName or "%error-id%"
				local nameLoc = {
					begin = vector.create(nameStartLine, nameStartColumn),
					end_ = vector.create(nameEndLine, nameEndColumn),
				}
				local args: { Syntax.AstExpr } = {}
				local argsLocation = nameLoc
				local hasArgs = false
				local openParenLine, openParenColumn = 0, 0
				local closeParenLine, closeParenColumn = 0, 0
				local argsCommaPositions: { Syntax.Position }? = if storeCstData then {} else nil

				if token_type == 278 or token_type == 279 or token_type == 123 or token_type == 40 then
					local argOpenType = token_type
					if argOpenType == 40 then
						openParenLine, openParenColumn = token_start_line, token_start_col
					end

					local args_, argsLoc_, _, parsedCloseParenPosition = parseCallListImpl(argsCommaPositions)
					args = args_
					argsLocation = argsLoc_
					hasArgs = true
					if argOpenType == 40 and parsedCloseParenPosition then
						closeParenLine = parsedCloseParenPosition.x
						closeParenColumn = parsedCloseParenPosition.y
					end

					for _, arg in ipairs(args) do
						if not ConstantLiteral[arg.kind] and not isLiteralTable(arg) then
							report(argsLocation, "Only literals can be passed as arguments for attributes")
						end
					end
				end

				local type_ = validateAttribute(nameLoc, attrName, attributes, args)
				local attrLocation = nameLoc
				if hasArgs then
					attrLocation = {
						begin = nameLoc.begin,
						end_ = argsLocation.end_,
					}
				end

				local attr = {
					kind = "Attr",
					location = attrLocation,
					type = type_ or "Unknown",
					args = args,
					name = attrName,
				} :: Syntax.AstAttr

				if storeCstData then
					attr.cstNode = if hasArgs
						then {
							kind = "CstParametrizedAttr",
							openParenPosition = vector.create(openParenLine, openParenColumn),
							closeParenPosition = vector.create(closeParenLine, closeParenColumn),
							argsCommaPositions = argsCommaPositions :: { Syntax.Position },
						}
						else {
							kind = "CstAttr",
							hasAt = false,
						}
				end

				table.insert(attributes, attr)

				if token_type == 44 then
					if commaPositions then
						table.insert(commaPositions, vector.create(token_start_line, token_start_col))
					end
					nextLexeme()
				else
					break
				end
			end
		else
			local errorLocation = {
				begin = vector.create(open_start_line, open_start_col),
				end_ = vector.create(token_end_line, token_end_col),
			}

			report(errorLocation, "Attribute list cannot be empty")

			local attr = {
				kind = "Attr",
				location = errorLocation,
				type = "Unknown",
				args = EmptyArray :: { Syntax.AstExpr },
				name = "%error-id%",
			} :: Syntax.AstAttr

			if storeCstData then
				attr.cstNode = {
					kind = "CstAttr",
					hasAt = false,
				}
			end

			table.insert(attributes, attr)
		end

		local closeBracketLine = if token_type == 93 then token_start_line else 0
		local closeBracketColumn = if token_type == 93 then token_start_col else 0
		expectMatchAndConsume(93, open_type, open_start_line, open_start_col)

		local cstList: Syntax.CstAttrList? = if storeCstData
			then {
				kind = "CstAttrList",
				atBracketPosition = openLocation.begin,
				closeBracketPosition = vector.create(closeBracketLine, closeBracketColumn),
				commaPositions = commaPositions :: { Syntax.Position },
			}
			else nil

		return openLocation, cstList
	end
end

-- attributes ::= {attribute}
local function parseAttributes(): (Syntax.Attrs, Syntax.Location?, { Syntax.CstAttrList }?)
	local attributes: Syntax.Attrs = {}
	local startLocation: Syntax.Location? = nil
	local cstAttrLists: { Syntax.CstAttrList }? = if storeCstData then {} else nil

	while token_type == 284 or token_type == 285 do
		local attributeStart, cstAttrList = parseAttribute(attributes)
		if startLocation == nil then
			startLocation = attributeStart
		end
		if cstAttrLists and cstAttrList then
			table.insert(cstAttrLists, cstAttrList)
		end
	end

	return attributes, startLocation, cstAttrLists
end

local function isEnoughValues(values: { Syntax.AstExpr }, expected: number): boolean
	if #values > 0 then
		local last = values[#values]
		if last.kind == "ExprCall" or last.kind == "ExprVarargs" then
			return true
		end
	end

	return #values == expected
end

local function parseLocalImpl(
	start: Syntax.Location,
	keywordPosition: Syntax.Position,
	attributes: Syntax.Attrs?,
	cstAttrLists: { Syntax.CstAttrList }?,
	isConst: boolean
): Syntax.AstStatLocal | Syntax.AstStatLocalFunction | Syntax.AstStatError
	if not isConst then
		nextLexeme() -- local
	end

	if token_type == 299 then
		local matchFunctionType = token_type
		local matchFunctionLine = token_start_line
		local matchFunctionColumn = token_start_col
		local matchFunctionEndLine, matchFunctionEndColumn = token_end_line, token_end_col
		nextLexeme()

		-- matchFunction is only used for diagnostics; to make it suitable for detecting missed indentation between
		-- `local function` and `end`, we patch the token to begin at the column where `local` starts
		if matchFunctionLine == start.begin.x then
			matchFunctionColumn = start.begin.y
		end

		local name, nameStartLine, nameStartColumn, nameEndLine, nameEndColumn = parseNameScalars("variable name")
		name = name or "%error-id%"
		local nameLocation = {
			begin = vector.create(nameStartLine, nameStartColumn),
			end_ = vector.create(nameEndLine, nameEndColumn),
		}

		matchRecovery[296] += 1

		local body, var = parseFunctionBodyImpl(
			false,
			matchFunctionType,
			matchFunctionLine,
			matchFunctionColumn,
			matchFunctionEndLine,
			matchFunctionEndColumn,
			name,
			name,
			nameLocation,
			attributes or (EmptyArray :: Syntax.Attrs),
			nil,
			isConst
		)

		matchRecovery[296] -= 1

		local node = {
			kind = "StatLocalFunction",
			location = { begin = start.begin, end_ = body.location.end_ },
			name = var,
			func = body,
			isConst = isConst,
			constKeywordBegin = if isConst and LuauStoreConstKeywordBegin then keywordPosition else nil,
		} :: Syntax.AstStatLocalFunction

		if storeCstData then
			node.cstNode = {
				kind = "CstStatLocalFunction",
				attrLists = cstAttrLists or {},
				localKeywordPosition = keywordPosition,
				functionKeywordPosition = vector.create(matchFunctionLine, matchFunctionColumn),
			}
		end

		return node
	else
		if attributes and #attributes ~= 0 then
			return reportStatError(
				snapshot(),
				{},
				{},
				"Expected 'function' after local declaration with attribute, but got %s instead",
				ToString(token_type, token_string, token_codepoint)
			)
		end

		matchRecovery[61] += 1

		local names: { Syntax.Binding } = {}
		local varsCommaPositions: { Syntax.Position }? = if storeCstData then {} else nil
		parseBindingList(names, false, varsCommaPositions, nil, nil, isConst)

		matchRecovery[61] -= 1

		local vars: { Syntax.AstLocal } = {}
		local values: { Syntax.AstExpr } = {}
		local valuesCommaPositions: { Syntax.Position }? = if storeCstData then {} else nil
		local equalsSignLocation: Syntax.Location? = nil

		if token_type == 61 then
			equalsSignLocation = snapshot()
			nextLexeme()
			parseExprListImpl(values, valuesCommaPositions)
		end

		for _, binding in ipairs(names) do
			table.insert(vars, pushLocal(binding))
		end

		local end_
		if #values == 0 then
			end_ = vector.create(prev_end_line, prev_end_col)
		else
			end_ = values[#values].location.end_
		end

		if isConst and not isEnoughValues(values, #vars) then
			report({ begin = start.begin, end_ = end_ }, "Missing initializer in local declaration")
		end

		local node = {
			kind = "StatLocal",
			location = { begin = start.begin, end_ = end_ },
			vars = vars,
			values = values,
			equalsSignLocation = equalsSignLocation,
			isConst = isConst,
			isExported = false,
		} :: Syntax.AstStatLocal

		if varsCommaPositions and valuesCommaPositions then
			node.cstNode = {
				kind = "CstStatLocal",
				varsAnnotationColonPositions = extractAnnotationColonPositions(names),
				varsCommaPositions = varsCommaPositions,
				valuesCommaPositions = valuesCommaPositions,
			}
		end

		return node
	end
end

local function checkDuplicateExport(name: string, location: Syntax.Location): boolean
	if declaredExportBindings[name] then
		return false
	end

	if declaredExportBindings == EmptyArray then
		declaredExportBindings = {}
	end
	declaredExportBindings[name] = location
	return true
end

local function exportLocalStat(stat: Syntax.AstStat, keywordLocation: Syntax.Location): Syntax.AstStat
	if stat.kind == "StatLocal" then
		stat.isExported = true

		for _, local_ in ipairs(stat.vars) do
			if not checkDuplicateExport(local_.name, local_.location) then
				report(local_.location, "Duplicate exported identifier '%s'", local_.name)
			else
				local_.isExported = true
			end
		end

		stat.keywordLocation = keywordLocation
	end

	return stat
end

local function parseClassStatImpl(start: Syntax.Location, exported: boolean): Syntax.AstStatClass | Syntax.AstStatError
	local name = parseNameOptImpl("type name")

	if not name then
		name = {
			name = { value = "%error-id%" },
			location = snapshot(),
		} :: Syntax.Binding
	end
	local className = name :: Syntax.Binding

	local savedLocals = #localStack
	local nameLocal = pushLocal({
		name = className.name,
		location = className.location,
		annotation = nil,
		colonPosition = nil,
		isConst = true,
	} :: Syntax.Binding)

	local members = {} :: { Syntax.AstClassMember }
	local memberNames: { [string]: boolean } = {}

	while token_type ~= 296 and token_type ~= 0 do
		local qualifierLocation = nil :: Syntax.Location?
		if token_type == 281 and token_string == "public" then
			qualifierLocation = snapshot()
			nextLexeme()
		end

		if qualifierLocation and token_type ~= 299 then
			local propName = parseNameOptImpl("class property name")
			if not propName then
				continue
			end

			local propType = nil :: Syntax.AstType?
			local typeColonLocation = nil :: Syntax.Location?

			if token_type == 58 then
				typeColonLocation = snapshot()
				nextLexeme()
				propType = parseTypeImpl()
			end

			if string.sub(propName.name.value, 1, 2) == "__" then
				report(propName.location, "Class properties cannot start with '__'")
			end

			if memberNames[propName.name.value] then
				report(propName.location, "Duplicate class member '%s'", propName.name.value)
			else
				memberNames[propName.name.value] = true
				table.insert(
					members,
					{
						kind = "ClassProperty",
						qualifierLocation = qualifierLocation,
						name = propName.name,
						nameLocation = propName.location,
						typeColonLocation = typeColonLocation,
						type = propType,
					} :: Syntax.AstClassProperty
				)
			end
		elseif token_type == 299 then
			local matchFunctionType = token_type
			local matchFunctionLine, matchFunctionColumn = token_start_line, token_start_col
			local matchFunctionEndLine, matchFunctionEndColumn = token_end_line, token_end_col
			nextLexeme()

			local methodName, nameStartLine, nameStartColumn, nameEndLine, nameEndColumn =
				parseNameScalars("method name")
			methodName = methodName or "%error-id%"
			local methodNameLocation = {
				begin = vector.create(nameStartLine, nameStartColumn),
				end_ = vector.create(nameEndLine, nameEndColumn),
			}

			matchRecovery[296] += 1
			local body = parseFunctionBodyImpl(
				false,
				matchFunctionType,
				matchFunctionLine,
				matchFunctionColumn,
				matchFunctionEndLine,
				matchFunctionEndColumn,
				methodName,
				nil,
				nil,
				EmptyArray :: Syntax.Attrs,
				nil,
				false
			)
			matchRecovery[296] -= 1

			local selfAnnotation = if #body.args > 0 and body.args[1].name == "self"
				then body.args[1].annotation
				else nil
			if selfAnnotation then
				report(selfAnnotation.location, "The 'self' parameter cannot have a type annotation")
			end

			if string.sub(methodName, 1, 2) == "__" then
				if DisallowedClassMetamethods[methodName] then
					report(methodNameLocation, "Classes cannot define '%s' as a metamethod", methodName)
				elseif not AllowedClassMetamethods[methodName] then
					report(
						methodNameLocation,
						"Cannot use '%s' as a method name: names starting with '__' are reserved",
						methodName
					)
				end
			end

			if memberNames[methodName] then
				report(methodNameLocation, "Duplicate class member '%s'", methodName)
			else
				memberNames[methodName] = true
				table.insert(
					members,
					{
						kind = "ClassMethod",
						qualifierLocation = qualifierLocation,
						keywordLocation = {
							begin = vector.create(matchFunctionLine, matchFunctionColumn),
							end_ = vector.create(matchFunctionEndLine, matchFunctionEndColumn),
						},
						functionName = { value = methodName },
						nameLocation = methodNameLocation,
						func = body,
					} :: Syntax.AstClassMethod
				)
			end
		else
			report(snapshot(), "Only class properties and functions can be declared within a class")
			nextLexeme()
		end
	end

	local endLine, endColumn = token_end_line, token_end_col
	expectAndConsume(296, "class")

	local node = {
		kind = "StatClass",
		location = {
			begin = start.begin,
			end_ = vector.create(endLine, endColumn),
		},
		name = nameLocal,
		members = members,
		exported = exported,
	} :: Syntax.AstStatClass

	if recursionCounter > 1 then
		report(nameLocal.location, "Cannot declare class '%s' inside another statement or expression", nameLocal.name)
	end

	if classesWithinModule[nameLocal.name] then
		restoreLocals(savedLocals)
		return reportStatError(
			nameLocal.location,
			{},
			{ node },
			"A class named '%s' has already been declared in this module",
			nameLocal.name
		)
	end

	if classesWithinModule == EmptyArray then
		classesWithinModule = {}
	end
	classesWithinModule[nameLocal.name] = true
	return node
end

local function parseExportValueImpl(
	start: Syntax.Location,
	keywordPosition: Syntax.Position,
	attributes: Syntax.Attrs,
	cstAttrLists: { Syntax.CstAttrList }?
): Syntax.AstStat
	if #functionStack ~= 1 or recursionCounter ~= 1 then
		report(start, "'export' may only be applied to top-level statements")
	end

	if hasModuleReturn then
		report(start, "Exporting values is not compatible with top-level return (export/return conflict)")
	end

	if #attributes ~= 0 and token_type ~= 299 then
		report(
			snapshot(),
			"Expected 'function' after export declaration with attribute, but got %s instead",
			ToString(token_type, token_string, token_codepoint)
		)
	end

	if token_type == 302 then
		local localKeywordLocation = snapshot()

		if next_type == 299 then
			report(start, "'export' must be followed by an identifier or 'function'; try removing 'local'")
			return parseLocalImpl(start, localKeywordLocation.begin, nil, nil, true)
		end

		return exportLocalStat(parseLocalImpl(start, keywordPosition, nil, nil, false), localKeywordLocation)
	elseif token_type == 299 then
		local stat = parseLocalImpl(start, keywordPosition, attributes, cstAttrLists, true)

		if stat.kind == "StatLocalFunction" and stat.name then
			if not checkDuplicateExport(stat.name.name, stat.name.location) then
				report(stat.name.location, "Duplicate exported identifier '%s'", stat.name.name)
			end

			stat.name.isExported = true
			stat.name.isConst = true
		end

		return stat
	elseif token_type == 281 and token_string == "const" then
		local constKeywordLocation = snapshot()
		nextLexeme()

		if token_type == 299 then
			report(start, "'export' must be followed by an identifier or 'function'")
			return parseLocalImpl(start, constKeywordLocation.begin, nil, nil, true)
		end

		return exportLocalStat(parseLocalImpl(start, constKeywordLocation.begin, nil, nil, true), constKeywordLocation)
	elseif DebugLuauUserDefinedClasses and token_type == 281 and token_string == "class" then
		nextLexeme()
		local stat = parseClassStatImpl(start, true)

		if stat.kind == "StatClass" then
			if not checkDuplicateExport(stat.name.name, stat.name.location) then
				report(stat.name.location, "Duplicate exported class '%s'", stat.name.name)
			end

			stat.name.isExported = true
		end

		return stat
	end

	return reportStatError(start, {}, {}, "'export' must be followed by an identifier or 'function'")
end

-- prefixexp -> NAME | '(' expr ')'
local function parsePrefixExprImpl(): Syntax.AstExpr
	if token_type == 40 then
		local start = vector.create(token_start_line, token_start_col)
		local Paren_type = token_type
		local Paren_line = token_start_line
		local Paren_col = token_start_col
		nextLexeme()

		local expr = ParserFunctions.parseExpr()

		local end_ = vector.create(token_end_line, token_end_col)
		local closeLine, closeColumn = 0, 0
		if token_type ~= 41 then
			expectMatchAndConsumeFail(

				41,
				Paren_type,
				Paren_line,
				Paren_col,
				token_type == 61 and "; did you mean to use '{' when defining a table?" or nil
			)

			end_ = vector.create(prev_end_line, prev_end_col)
		else
			closeLine, closeColumn = token_start_line, token_start_col
			nextLexeme()
		end

		local node = {
			kind = "ExprGroup",
			location = {
				begin = start,
				end_ = end_,
			},
			expr = expr,
		} :: Syntax.AstExprGroup

		if storeCstData then
			node.cstNode = {
				kind = "CstExprGroup",
				closePosition = vector.create(closeLine, closeColumn),
			}
		end

		return node
	else
		return parseNameExprImpl("expression")
	end
end

local function parseIndexNameScalars(context: string?, prev: Syntax.Position): (string?, number, number, number, number)
	if token_type == 281 then
		return parseNameScalars(context)
	end

	reportNameError(context)

	if token_type >= 291 and token_type < 312 and token_start_line == prev.x then
		local name = token_string
		local startLine, startColumn = token_start_line, token_start_col
		local endLine, endColumn = token_end_line, token_end_col
		nextLexeme()
		return name, startLine, startColumn, endLine, endColumn
	end

	return "%error-id%", token_start_line, token_start_col, token_end_line, token_end_col
end

local function parseTypeParamsImpl(
	openingPosRef: { Syntax.Position }?,
	commaPosRef: { Syntax.Position }?,
	closingPosRef: { Syntax.Position }?
): { Syntax.AstTypeOrPack }
	local params = {} :: { Syntax.AstTypeOrPack }

	if token_type == 60 then
		local beginType = token_type
		local beginLine, beginColumn = token_start_line, token_start_col
		if openingPosRef then
			openingPosRef[1] = vector.create(beginLine, beginColumn)
		end

		nextLexeme()

		while true do
			if shouldParseTypePack() then
				local pack = parseTypePackImpl()
				table.insert(params, { typePack = pack, type = nil })
			elseif token_type == 40 then
				local beginParenLine, beginParenColumn = token_start_line, token_start_col
				local type_: Syntax.AstType? = nil
				local typePack: Syntax.AstTypePack? = nil
				local t = token_type

				if t ~= 124 and t ~= 38 then
					type_, typePack = ParserFunctions.parseSimpleType(true, false)
				end

				--/ Consider the following type:

				--  X<(T)>

				-- Is this a type pack or a parenthesized type? The
				-- assumption will be a type pack, as that's what allows one
				-- to express either a singular type pack or a potential
				-- complex type.

				if typePack then
					if
						typePack.kind == "TypePackExplicit"
						and #typePack.types == 1
						and not typePack.tailType
						and (token_type == 124 or token_type == 63 or token_type == 38)
					then
						-- If we parsed an explicit type pack with a single
						-- type in it (something of the form `(T)`), and
						-- the next lexeme is one that follows a type
						-- (&, |, ?), then assume that this was actually a
						-- parenthesized type.

						local parenTy = typePack.types[1]

						local node = {
							kind = "TypeGroup",
							location = parenTy.location,
							type = parenTy,
						} :: Syntax.AstTypeGroup

						if storeCstData then
							local closePosition = parenTy.location.end_
							if typePack.cstNode and typePack.cstNode.closeParenthesesPosition then
								closePosition = typePack.cstNode.closeParenthesesPosition
							end

							node.cstNode = {
								kind = "CstTypeGroup",
								closePosition = closePosition,
							}
						end

						table.insert(
							params,
							{ type = parseTypeSuffixImpl(node, beginParenLine, beginParenColumn), typePack = nil }
						)
					else
						-- Otherwise, it's a type pack.
						table.insert(params, { type = nil, typePack = typePack })
					end
				else
					table.insert(
						params,
						{ type = parseTypeSuffixImpl(type_, beginParenLine, beginParenColumn), typePack = nil }
					)
				end
			elseif token_type == 62 and #params == 0 then
				break
			else
				table.insert(params, { type = parseTypeImpl(false), typePack = nil })
			end

			if token_type == 44 then
				if commaPosRef then
					table.insert(commaPosRef, vector.create(token_start_line, token_start_col))
				end
				nextLexeme()
			else
				break
			end
		end

		if expectMatchAndConsume(62, beginType, beginLine, beginColumn, false) and closingPosRef then
			closingPosRef[1] = vector.create(prev_start_line, prev_start_col)
		end
	end
	return params
end

-- // Explicit Type Instantiation

local function parseTypeInstantiationExpr(): ({ Syntax.AstTypeOrPack }, Syntax.CstTypeInstantiation?, Syntax.Position)
	local begin_type, begin_line, begin_col = token_type, token_start_line, token_start_col
	local leftArrow1 = if storeCstData then vector.create(token_start_line, token_start_col) else nil
	nextLexeme()

	local leftArrow2Ref: { Syntax.Position }? = if storeCstData then {} else nil
	local commaPositions: { Syntax.Position }? = if storeCstData then {} else nil
	local rightArrow1Ref: { Syntax.Position }? = if storeCstData then {} else nil

	local typesOrPacks = parseTypeParamsImpl(leftArrow2Ref, commaPositions, rightArrow1Ref)

	local endStartLine, endStartColumn = token_start_line, token_start_col
	local endPosition = vector.create(token_end_line, token_end_col)
	local rightArrow2 = if storeCstData
		then if token_type == 62 then vector.create(endStartLine, endStartColumn) else vector.create(0, 0)
		else nil
	expectMatchAndConsume(62, begin_type, begin_line, begin_col)

	local cstData: Syntax.CstTypeInstantiation? = nil
	if leftArrow1 and leftArrow2Ref and commaPositions and rightArrow1Ref and rightArrow2 then
		cstData = {
			kind = "CstTypeInstantiation",
			leftArrow1Position = leftArrow1,
			leftArrow2Position = leftArrow2Ref[1],
			commaPositions = commaPositions,
			rightArrow1Position = rightArrow1Ref[1],
			rightArrow2Position = rightArrow2,
		}
	end

	if cstData then
		return typesOrPacks, cstData :: Syntax.CstTypeInstantiation, endPosition
	end

	return typesOrPacks, nil, endPosition
end

local function reportAmbiguousCallError()
	report(
		snapshot(),
		"Ambiguous syntax: this looks like an argument list for a function call, but could also be a start of new statement; use ';' to separate statements"
	)
end

local function reportFunctionArgsErrorImpl(func: Syntax.AstExpr, selfCall: boolean): Syntax.AstExpr
	if selfCall and token_start_line ~= func.location.end_.x then
		return reportExprError(func.location :: Syntax.Location, { func }, "Expected function call arguments after '('")
	else
		return reportExprError(
			{
				begin = func.location.begin,
				end_ = vector.create(token_start_line, token_start_col),
			},
			{ func },
			"Expected '(', '{' or <string> when parsing function call, got %s",
			ToString(token_type, token_string, token_codepoint)
		)
	end
end

-- args ::=  `(' [explist] `)' | tableconstructor | String
local function parseFunctionArgsImpl(func: Syntax.AstExpr, selfCall: boolean): Syntax.AstExpr
	if token_type == 40 then
		local argStart = vector.create(token_end_line, token_end_col)
		if func.location.end_.x ~= token_start_line then
			reportAmbiguousCallError()
		end

		local paren_type, paren_line, paren_col = token_type, token_start_line, token_start_col
		nextLexeme()

		local args = EmptyArray :: { Syntax.AstExpr }
		local commaPositions: { Syntax.Position }? = if storeCstData then {} else nil
		if token_type ~= 41 then
			args = {}
			parseExprListImpl(args, commaPositions)
		end

		local endLine, endColumn = token_end_line, token_end_col
		local closeParen: Syntax.Position? = if storeCstData then vector.create(0, 0) else nil
		if expectMatchAndConsume(41, paren_type, paren_line, paren_col) then
			if closeParen then
				closeParen = vector.create(prev_start_line, prev_start_col)
			end
		end

		local endPosition = vector.create(endLine, endColumn)
		local result = {
			kind = "ExprCall",
			location = { begin = func.location.begin, end_ = endPosition },
			func = func,
			args = args,
			self = selfCall,
			typeArguments = EmptyArray :: { Syntax.AstTypeOrPack },
			argLocation = { begin = argStart, end_ = endPosition },
		} :: Syntax.AstExprCall

		if commaPositions and closeParen then
			result.cstNode = {
				kind = "CstExprCall",
				openParens = vector.create(paren_line, paren_col),
				closeParens = closeParen,
				commaPositions = commaPositions,
				explicitTypes = nil,
			}
		end

		return result
	elseif token_type == 123 then
		local argStart = vector.create(token_end_line, token_end_col)
		local expr = parseTableConstructorImpl()
		local argEnd = vector.create(prev_end_line, prev_end_col)

		local result = {
			kind = "ExprCall",
			location = {
				begin = func.location.begin,
				end_ = expr.location.end_,
			},
			func = func,
			args = { expr },
			self = selfCall,
			typeArguments = EmptyArray :: { Syntax.AstTypeOrPack },
			argLocation = {
				begin = argStart,
				end_ = argEnd,
			},
		} :: Syntax.AstExprCall

		if storeCstData then
			result.cstNode = {
				kind = "CstExprCall",
				commaPositions = {},
				explicitTypes = nil,
			}
		end

		return result
	elseif token_type == 278 or token_type == 279 then
		local argLocation = snapshot()
		local expr = parseStringImpl()

		local result = {
			kind = "ExprCall",
			location = {
				begin = func.location.begin,
				end_ = expr.location.end_,
			},
			func = func,
			args = { expr },
			self = selfCall,
			typeArguments = EmptyArray :: { Syntax.AstTypeOrPack },
			argLocation = argLocation,
		} :: Syntax.AstExprCall

		if storeCstData then
			result.cstNode = {
				kind = "CstExprCall",
				commaPositions = {},
				explicitTypes = nil,
			}
		end

		return result
	else
		return reportFunctionArgsErrorImpl(func, selfCall)
	end
end

local function parseExplicitTypeInstantiationExpr(
	start: Syntax.Position,
	basedOnExpr: Syntax.AstExpr
): Syntax.AstExprInstantiate
	local typesOrPacks, cstInstantiation, endPosition = parseTypeInstantiationExpr()

	local expr = {
		kind = "ExprInstantiate",
		location = { begin = start, end_ = endPosition },
		expr = basedOnExpr,
		typeArguments = typesOrPacks,
	} :: Syntax.AstExprInstantiate

	if cstInstantiation then
		expr.cstNode = {
			kind = "CstExprExplicitTypeInstantiation",
			instantiation = cstInstantiation,
		}
	end

	return expr
end

-- primaryexp -> prefixexp { `.' NAME | `[' exp `]' | `:' NAME funcargs | funcargs }
local function parsePrimaryExprImpl(asStatement: boolean): Syntax.AstExpr
	local expr: Syntax.AstExpr = parsePrefixExprImpl()

	local oldRecursion = recursionCounter

	while true do
		if token_type == 46 then
			local opPosition = vector.create(token_start_line, token_start_col)
			nextLexeme()

			local index, indexStartLine, indexStartColumn, indexEndLine, indexEndColumn =
				parseIndexNameScalars(nil, opPosition)
			local indexLocation = {
				begin = vector.create(indexStartLine, indexStartColumn),
				end_ = vector.create(indexEndLine, indexEndColumn),
			}

			expr = {
				kind = "ExprIndexName",
				location = { begin = expr.location.begin, end_ = indexLocation.end_ },
				expr = expr,
				index = index,
				indexLocation = indexLocation,
				opPosition = opPosition,
				op = 46,
			} :: Syntax.AstExprIndexName
		elseif token_type == 91 then
			local bracket_type, bracket_line, bracket_col = token_type, token_start_line, token_start_col
			nextLexeme()

			local index = ParserFunctions.parseExpr()
			local end_ = vector.create(token_end_line, token_end_col)
			local closeBracketLine, closeBracketColumn = 0, 0

			if expectMatchAndConsume(93, bracket_type, bracket_line, bracket_col) then
				closeBracketLine, closeBracketColumn = prev_start_line, prev_start_col
			end

			expr = {
				kind = "ExprIndexExpr",
				location = { begin = expr.location.begin, end_ = end_ },
				expr = expr,
				index = index,
			} :: Syntax.AstExprIndexExpr

			if storeCstData then
				expr.cstNode = {
					kind = "CstExprIndexExpr",
					openBracketPosition = vector.create(bracket_line, bracket_col),
					closeBracketPosition = vector.create(closeBracketLine, closeBracketColumn),
				}
			end
		elseif token_type == 58 then
			local opPosition = vector.create(token_start_line, token_start_col)
			nextLexeme()

			local index, indexStartLine, indexStartColumn, indexEndLine, indexEndColumn =
				parseIndexNameScalars("method name", opPosition)
			local indexLocation = {
				begin = vector.create(indexStartLine, indexStartColumn),
				end_ = vector.create(indexEndLine, indexEndColumn),
			}

			local func = {
				kind = "ExprIndexName",
				location = { begin = expr.location.begin, end_ = indexLocation.end_ },
				expr = expr,
				index = index,
				indexLocation = indexLocation,
				opPosition = opPosition,
				op = 58,
			} :: Syntax.AstExprIndexName

			local typeArgs: { Syntax.AstTypeOrPack } = {}
			local cstInstantiation: Syntax.CstTypeInstantiation? = nil

			if token_type == 60 and next_type == 60 then
				typeArgs, cstInstantiation = parseTypeInstantiationExpr()
			end

			local callExpr = parseFunctionArgsImpl(func, true)
			expr = callExpr

			if #typeArgs > 0 and callExpr.kind == "ExprCall" then
				callExpr.typeArguments = typeArgs
			end

			if storeCstData and cstInstantiation and (callExpr :: Syntax.AstExprCall).cstNode then
				(callExpr.cstNode :: Syntax.CstExprCall).explicitTypes = cstInstantiation
			end
		elseif token_type == 40 then
			-- This error is handled inside 'parseFunctionArgs' as well, but for better error recovery we need to break out the current loop here
			if not asStatement and expr.location.end_.x ~= token_start_line then
				reportAmbiguousCallError()
				break
			end
			expr = parseFunctionArgsImpl(expr, false)
		elseif token_type == 123 or token_type == 278 or token_type == 279 then
			expr = parseFunctionArgsImpl(expr, false)
		elseif token_type == 60 and next_type == 60 then
			expr = parseExplicitTypeInstantiationExpr(expr.location.begin, expr)
		else
			break
		end

		-- note: while the parser isn't recursive here, we're generating recursive structures of unbounded depth
		incrementRecursionCounter("expression")
	end

	recursionCounter = oldRecursion
	return expr
end

local function emptyReturnTypePack(location: Syntax.Location): Syntax.AstTypePackExplicit
	return {
		kind = "TypePackExplicit",
		location = location,
		types = EmptyArray :: { Syntax.AstType },
		tailType = nil,
	} :: Syntax.AstTypePackExplicit
end

local function parseDeclaredExternTypeMethodImpl(attributes: Syntax.Attrs): Syntax.AstDeclaredExternTypeProperty
	local startLine, startColumn = token_start_line, token_start_col
	local startEndLine, startEndColumn = token_end_line, token_end_col
	nextLexeme()

	local fnName, nameStartLine, nameStartColumn, nameEndLine, nameEndColumn = parseNameScalars("function name")
	fnName = fnName or "%error-id%"
	local fnNameLocation = {
		begin = vector.create(nameStartLine, nameStartColumn),
		end_ = vector.create(nameEndLine, nameEndColumn),
	}

	local matchParenType = token_type
	local matchParenLine, matchParenColumn = token_start_line, token_start_col
	expectAndConsume(40, "function parameter list start")

	local args = {} :: { Syntax.Binding }
	local vararg = false
	local varargAnnotation = nil :: Syntax.AstTypePack?

	if token_type ~= 41 then
		vararg, _, varargAnnotation = parseBindingList(args, true)
	end

	expectMatchAndConsume(41, matchParenType, matchParenLine, matchParenColumn)

	local retTypes = parseOptionalReturnTypeImpl(nil)
	if not retTypes then
		retTypes = emptyReturnTypePack(snapshot())
	end

	local methodLocation = {
		begin = vector.create(startLine, startColumn),
		end_ = vector.create(prev_end_line, prev_end_col),
	}

	if #args == 0 or args[1].name.value ~= "self" or args[1].annotation ~= nil then
		return {
			kind = "DeclaredExternTypeProperty",
			name = { value = fnName },
			nameLocation = fnNameLocation,
			type = reportTypeError(methodLocation, {}, "'self' must be present as the unannotated first parameter"),
			isMethod = true,
			location = methodLocation,
			access = "ReadWrite",
		} :: Syntax.AstDeclaredExternTypeProperty
	end

	local params = {} :: { Syntax.AstType }
	local paramNames = {} :: { Syntax.AstArgumentName | boolean }

	for i = 2, #args do
		local arg = args[i]
		table.insert(paramNames, { name = arg.name.value, location = arg.location })

		if arg.annotation then
			table.insert(params, arg.annotation)
		else
			table.insert(
				params,
				reportTypeError(methodLocation, {}, "All declaration parameters aside from 'self' must be annotated")
			)
		end
	end

	if vararg and not varargAnnotation then
		report({
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(startEndLine, startEndColumn),
		}, "All declaration parameters aside from 'self' must be annotated")
	end

	local fnType = {
		kind = "TypeFunction",
		location = methodLocation,
		attributes = attributes,
		generics = EmptyArray :: { Syntax.AstGenericType },
		genericPacks = EmptyArray :: { Syntax.AstGenericTypePack },
		argTypes = {
			types = params,
			tailType = varargAnnotation,
		},
		argNames = paramNames,
		returnTypes = retTypes,
	} :: Syntax.AstTypeFunction

	return {
		kind = "DeclaredExternTypeProperty",
		name = { value = fnName },
		nameLocation = fnNameLocation,
		type = fnType,
		isMethod = true,
		location = methodLocation,
		access = "ReadWrite",
	} :: Syntax.AstDeclaredExternTypeProperty
end

-- TableIndexer ::= `[' Type `]' `:' Type
local function parseTableIndexerImpl(
	access: Syntax.AstTableAccess,
	accessLoc: Syntax.Location?,
	beginType: number,
	beginLine: number,
	beginColumn: number
): (Syntax.AstTableIndexer, number, number, number, number)
	local index = parseTypeImpl(false)

	local indexerCloseLine, indexerCloseColumn = 0, 0
	if expectMatchAndConsume(93, beginType, beginLine, beginColumn) then
		indexerCloseLine, indexerCloseColumn = prev_start_line, prev_start_col
	end

	local colonLine, colonColumn = 0, 0
	if expectAndConsume(58, "table field") then
		colonLine, colonColumn = prev_start_line, prev_start_col
	end

	local result = parseTypeImpl(false)
	local beginPosition = vector.create(beginLine, beginColumn)

	local node = {
		kind = "TableIndexer",
		location = {
			begin = beginPosition,
			end_ = result.location.end_,
		},
		indexType = index,
		resultType = result,
		access = access,
		accessLocation = accessLoc,
	} :: Syntax.AstTableIndexer

	return node, indexerCloseLine, indexerCloseColumn, colonLine, colonColumn
end

local function parseDeclarationImpl(start: Syntax.Location, attributes: Syntax.Attrs): Syntax.AstStat
	if #attributes ~= 0 and token_type ~= 299 then
		return reportStatError(
			snapshot(),
			{},
			{},
			"Expected a function type declaration after attribute, but got %s instead",
			ToString(token_type, token_string, token_codepoint)
		)
	end

	if token_type == 299 then
		nextLexeme()

		local globalName, nameStartLine, nameStartColumn, nameEndLine, nameEndColumn =
			parseNameScalars("global function name")
		globalName = globalName or "%error-id%"
		local globalNameLocation = {
			begin = vector.create(nameStartLine, nameStartColumn),
			end_ = vector.create(nameEndLine, nameEndColumn),
		}
		local generics, genericPacks = parseGenericTypeListImpl(false)

		local matchParenType = token_type
		local matchParenLine, matchParenColumn = token_start_line, token_start_col
		expectAndConsume(40, "global function declaration")

		local args = {} :: { Syntax.Binding }
		local vararg = false
		local varargLocation = nil :: Syntax.Location?
		local varargAnnotation = nil :: Syntax.AstTypePack?

		if token_type ~= 41 then
			vararg, varargLocation, varargAnnotation = parseBindingList(args, true)
		end

		expectMatchAndConsume(41, matchParenType, matchParenLine, matchParenColumn)

		local retTypes = parseOptionalReturnTypeImpl(nil)
		local endStartLine, endStartColumn = token_start_line, token_start_col
		local endLine, endColumn = token_end_line, token_end_col
		if not retTypes then
			retTypes = emptyReturnTypePack({
				begin = vector.create(endStartLine, endStartColumn),
				end_ = vector.create(endLine, endColumn),
			})
		end

		local params = {} :: { Syntax.AstType }
		local paramNames = {} :: { Syntax.AstArgumentName }
		local declLocation = {
			begin = start.begin,
			end_ = vector.create(endLine, endColumn),
		}

		for _, arg in ipairs(args) do
			if not arg.annotation then
				return reportStatError(declLocation, {}, {}, "All declaration parameters must be annotated")
			end

			table.insert(params, arg.annotation)
			table.insert(paramNames, { name = arg.name.value, location = arg.location })
		end

		if vararg and not varargAnnotation then
			return reportStatError(declLocation, {}, {}, "All declaration parameters must be annotated")
		end

		return {
			kind = "StatDeclareFunction",
			location = declLocation,
			attributes = attributes,
			name = globalName,
			nameLocation = globalNameLocation,
			generics = generics,
			genericPacks = genericPacks,
			params = {
				types = params,
				tailType = varargAnnotation,
			},
			paramNames = paramNames,
			vararg = vararg,
			varargLocation = varargLocation,
			retTypes = retTypes,
		} :: Syntax.AstStatDeclareFunction
	elseif
		token_type == 281
		and (
			if LuauDisallowExternClassInTypeDefinitions
				then token_string == "extern"
				else (
					token_string == "extern"
					or (
						token_string == "class"
						and (if LuauAllowGlobalDeclarationToBeCalledClass then next_type ~= 58 else true)
					)
				)
		)
	then
		local foundExtern = false

		if token_string == "extern" then
			if not LuauDisallowExternClassInTypeDefinitions then
				foundExtern = true
			end

			nextLexeme()

			if token_type ~= 281 or token_string ~= "type" then
				return reportStatError(
					snapshot(),
					{},
					{},
					"Expected `type` keyword after `extern`, but got %s instead",
					ToString(token_type, token_string, token_codepoint)
				)
			end
		end

		nextLexeme()

		local typeStartLine, typeStartColumn = token_start_line, token_start_col
		local typeName = parseNameScalars("type name")
		typeName = typeName or "%error-id%"
		local superName = nil :: string?

		if token_type == 281 and token_string == "extends" then
			nextLexeme()
			superName = parseNameScalars("supertype name")
			superName = superName or "%error-id%"
		end

		if LuauDisallowExternClassInTypeDefinitions or foundExtern then
			if token_type == 281 and token_string == "with" then
				nextLexeme()
			else
				report(
					snapshot(),
					"Expected `with` keyword before listing properties of the external type, but got %s instead",
					ToString(token_type, token_string, token_codepoint)
				)
			end
		end

		local props = {} :: { Syntax.AstDeclaredExternTypeProperty }
		local indexer = nil :: Syntax.AstTableIndexer?

		while token_type ~= 296 and token_type ~= 0 do
			local methodAttributes = {} :: Syntax.Attrs

			if token_type == 284 or token_type == 285 then
				methodAttributes = parseAttributes()

				if token_type ~= 299 then
					return reportStatError(
						snapshot(),
						{},
						{},
						"Expected a method type declaration after attribute, but got %s instead",
						ToString(token_type, token_string, token_codepoint)
					)
				end
			end

			if token_type == 299 then
				table.insert(props, parseDeclaredExternTypeMethodImpl(methodAttributes))
			elseif token_type == 91 then
				local beginType = token_type
				local beginLine, beginColumn = token_start_line, token_start_col
				local beginEndLine, beginEndColumn = token_end_line, token_end_col
				nextLexeme()

				if (token_type == 278 or token_type == 279) and next_type == 93 then
					local beginLocation = {
						begin = vector.create(beginLine, beginColumn),
						end_ = vector.create(beginEndLine, beginEndColumn),
					}
					local nameLocation = snapshot()
					local chars = parseCharArrayImpl()
					local nameEnd = getprev()

					expectMatchAndConsume(93, beginType, beginLine, beginColumn)
					expectAndConsume(58, "property type annotation")
					local propType = parseTypeImpl(true)

					if chars and string.find(chars, "\0", 1, true) == nil then
						table.insert(
							props,
							{
								kind = "DeclaredExternTypeProperty",
								name = { value = chars },
								nameLocation = { begin = nameLocation.begin, end_ = nameEnd.end_ },
								type = propType,
								isMethod = false,
								location = { begin = beginLocation.begin, end_ = propType.location.end_ },
								access = "ReadWrite",
							} :: Syntax.AstDeclaredExternTypeProperty
						)
					else
						report(beginLocation, "String literal contains malformed escape sequence or \\0")
					end
				elseif indexer then
					local badIndexer = parseTableIndexerImpl("ReadWrite", nil, beginType, beginLine, beginColumn)
					report(badIndexer.location, "Cannot have more than one indexer on an extern type")
				else
					indexer = parseTableIndexerImpl("ReadWrite", nil, beginType, beginLine, beginColumn)
				end
			else
				local access: Syntax.AstTableAccess = "ReadWrite"
				local accessLocation = nil :: Syntax.Location?

				if token_type == 281 and next_type ~= 58 then
					if token_string == "read" then
						access = "Read"
						accessLocation = snapshot()
						nextLexeme()
					elseif token_string == "write" then
						access = "Write"
						accessLocation = snapshot()
						nextLexeme()
					else
						report(
							snapshot(),
							"Expected blank or 'read' or 'write' attribute, got '%s'",
							token_string or ""
						)
						nextLexeme()
					end
				end

				local propStart = snapshot()
				local propName = parseNameOptImpl("property name")
				if not propName then
					break
				end

				expectAndConsume(58, "property type annotation")
				local propType = parseTypeImpl(true)

				table.insert(
					props,
					{
						kind = "DeclaredExternTypeProperty",
						name = propName.name,
						nameLocation = propName.location,
						type = propType,
						isMethod = false,
						location = { begin = propStart.begin, end_ = propType.location.end_ },
						access = access,
					} :: Syntax.AstDeclaredExternTypeProperty
				)

				if accessLocation then
					props[#props].location.begin = accessLocation.begin
				end
			end

			if token_type == 44 or token_type == 59 then
				nextLexeme()
			end
		end

		local typeEndLine, typeEndColumn = token_end_line, token_end_col
		expectAndConsume(296, "extern type")

		return {
			kind = "StatDeclareExternType",
			location = {
				begin = vector.create(typeStartLine, typeStartColumn),
				end_ = vector.create(typeEndLine, typeEndColumn),
			},
			name = typeName,
			superName = superName,
			props = props,
			indexer = indexer,
		} :: Syntax.AstStatDeclareExternType
	end

	local globalName = parseNameOptImpl("global variable name")
	if globalName then
		expectAndConsume(58, "global variable declaration")
		local type_ = parseTypeImpl(true)

		return {
			kind = "StatDeclareGlobal",
			location = { begin = start.begin, end_ = type_.location.end_ },
			name = globalName.name.value,
			nameLocation = globalName.location,
			type = type_,
		} :: Syntax.AstStatDeclareGlobal
	end

	return reportStatError(start, {}, {}, "declare must be followed by an identifier, 'function', or 'extern type'")
end

-- attributes local function Name funcbody
-- attributes function funcname funcbody
-- attributes `declare function' Name`(' [parlist] `)' [`:` Type]
-- declare Name '{' Name ':' attributes `(' [parlist] `)' [`:` Type] '}'
local function parseAttributeStatImpl(): Syntax.AstStat
	local attributes, attributeStartLocation, cstAttrLists = parseAttributes()
	local type_ = token_type

	if type_ == 299 then
		return parseFunctionStatImpl(attributes, attributeStartLocation, cstAttrLists)
	elseif type_ == 302 then
		local keywordLocation = snapshot()
		return parseLocalImpl(
			attributeStartLocation or keywordLocation,
			keywordLocation.begin,
			attributes,
			cstAttrLists,
			false
		)
	elseif type_ == 281 and token_string == "const" then
		local keywordLocation = snapshot()
		nextLexeme()
		return parseLocalImpl(
			attributeStartLocation or keywordLocation,
			keywordLocation.begin,
			attributes,
			cstAttrLists,
			true
		)
	elseif LuauExportValueSyntax and type_ == 281 and token_string == "export" then
		local keywordLocation = snapshot()
		nextLexeme()
		return parseExportValueImpl(
			attributeStartLocation or keywordLocation,
			keywordLocation.begin,
			attributes,
			cstAttrLists
		)
	elseif options.allowDeclarationSyntax and type_ == 281 and token_string == "declare" then
		local expr = parsePrimaryExprImpl(true)
		return parseDeclarationImpl(expr.location, attributes)
	end

	return reportStatError(
		snapshot(),
		{},
		{},
		"Expected 'function', 'local function', 'local function', 'declare function' or a function type declaration after attribute, but got %s instead",
		ToString(token_type, token_string, token_codepoint)
	)
end

-- return [explist]
local function parseReturnImpl(): Syntax.AstStatReturn
	local startLine, startColumn = token_start_line, token_start_col
	local startEndLine, startEndColumn = token_end_line, token_end_col
	nextLexeme()

	if LuauExportValueSyntax and #functionStack == 1 then
		for _, exportLocation in pairs(declaredExportBindings) do
			report(exportLocation, "Exporting values is not compatible with top-level return (export/return conflict)")
			break
		end

		hasModuleReturn = true
	end

	local list: { Syntax.AstExpr } = {}
	local commaPositions: { Syntax.Position }? = if storeCstData then {} else nil

	if not BlockFollow[token_type] and token_type ~= 59 then
		parseExprListImpl(list, commaPositions)
	end

	local end_: Syntax.Position = vector.create(startEndLine, startEndColumn)
	if #list > 0 then
		end_ = list[#list].location.end_
	end

	local node = {
		kind = "StatReturn",
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = end_,
		},
		list = list,
	} :: Syntax.AstStatReturn

	if commaPositions then
		node.cstNode = {
			kind = "CstStatReturn",
			commaPositions = commaPositions,
		}
	end

	return node
end

-- type function Name `(' arglist `)' `=' funcbody `end'
local function parseTypeFunctionImpl(
	start: Syntax.Location,
	exported: boolean,
	typeKeywordLine: number,
	typeKeywordColumn: number
): Syntax.AstStatTypeFunction
	local matchFunctionType = token_type
	local matchFunctionLine, matchFunctionColumn = token_start_line, token_start_col
	local matchFunctionEndLine, matchFunctionEndColumn = token_end_line, token_end_col
	nextLexeme()

	local errorsAtStart = #parseErrors

	-- parse the name of the type function
	local fnNameOpt = parseNameOptImpl("type function name")
	local fnName = fnNameOpt :: Syntax.Binding

	if fnName == nil then
		fnName = {
			name = { value = "%error-id%" },
			location = snapshot(),
		} :: Syntax.Binding
	end

	matchRecovery[296] += 1

	local oldTypeFunctionDepth = typeFunctionDepth
	typeFunctionDepth = #functionStack

	local body = parseFunctionBodyImpl(
		false,
		matchFunctionType,
		matchFunctionLine,
		matchFunctionColumn,
		matchFunctionEndLine,
		matchFunctionEndColumn,
		fnName.name.value,
		nil,
		nil,
		{},
		nil,
		false
	)

	typeFunctionDepth = oldTypeFunctionDepth
	matchRecovery[296] -= 1

	local hasErrors = #parseErrors > errorsAtStart

	local node = {
		kind = "StatTypeFunction",
		location = {
			begin = start.begin,
			end_ = body.location.end_,
		},
		name = fnName.name.value,
		nameLocation = fnName.location,
		body = body,
		exported = exported,
		hasErrors = hasErrors,
	} :: Syntax.AstStatTypeFunction

	if storeCstData then
		node.cstNode = {
			kind = "CstStatTypeFunction",
			typeKeywordPosition = vector.create(typeKeywordLine, typeKeywordColumn),
			functionKeywordPosition = vector.create(matchFunctionLine, matchFunctionColumn),
		}
	end

	return node
end

-- type Name [`<' varlist `>'] `=' Type
local function parseTypeAliasImpl(
	start: Syntax.Location,
	exported: boolean,
	typeKeywordLine: number,
	typeKeywordColumn: number
): Syntax.AstStatTypeAlias | Syntax.AstStatTypeFunction
	-- parsing a type function
	if token_type == 299 then
		return parseTypeFunctionImpl(start, exported, typeKeywordLine, typeKeywordColumn)
	end

	-- parsing a type alias

	-- note: `type` token is already parsed for us, so we just need to parse the rest

	local nameOpt = parseNameOptImpl("type name")
	local name = nameOpt :: Syntax.Binding

	-- Use error name if the name is missing
	if not name then
		name = {
			name = { value = "%error-id%" },
			location = snapshot(),
		} :: Syntax.Binding
	end

	local genericsCommaPos: { Syntax.Position }? = if storeCstData then {} else nil
	local genericsClosePos: { Syntax.Position }? = if storeCstData then { vector.create(0, 0) } else nil
	local genericsOpenPos: { Syntax.Position }? = if storeCstData then { vector.create(0, 0) } else nil

	local generics, genericPacks = parseGenericTypeListImpl(true, genericsOpenPos, genericsCommaPos, genericsClosePos)

	local equalsPosition: Syntax.Position? = if storeCstData then vector.create(0, 0) else nil
	if expectAndConsume(61, "type alias") then
		if equalsPosition then
			equalsPosition = vector.create(prev_start_line, prev_start_col)
		end
	end

	local type_ = parseTypeImpl()

	local node = {
		kind = "StatTypeAlias",
		location = { begin = start.begin, end_ = type_.location.end_ },
		name = name.name.value,
		nameLocation = name.location,
		generics = generics,
		genericPacks = genericPacks,
		type = type_,
		exported = exported,
	} :: Syntax.AstStatTypeAlias

	if genericsOpenPos and genericsCommaPos and genericsClosePos and equalsPosition then
		node.cstNode = {
			kind = "CstStatTypeAlias",
			typeKeywordPosition = vector.create(typeKeywordLine, typeKeywordColumn),
			genericsOpenPosition = genericsOpenPos[1],
			genericsCommaPositions = genericsCommaPos,
			genericsClosePosition = genericsClosePos[1],
			equalsPosition = equalsPosition,
		}
	end

	return node
end

-- varlist `=' explist
local function parseAssignmentImpl(initial: Syntax.AstExpr): Syntax.AstStatAssign
	if not isExprLValue(initial) then
		initial = if LuauExportValueSyntax
			then reportLValueError(initial)
			else reportExprError(
				initial.location,
				{ initial },
				"Assigned expression must be a variable or a field"
			)
	end

	local vars: { Syntax.AstExpr } = { initial }
	local varsCommaPositions: { Syntax.Position }? = if storeCstData then {} else nil

	while token_type == 44 do
		if varsCommaPositions then
			table.insert(varsCommaPositions, vector.create(token_start_line, token_start_col))
		end
		nextLexeme()

		local expr = parsePrimaryExprImpl(true)
		if not isExprLValue(expr) then
			expr = if LuauExportValueSyntax
				then reportLValueError(expr)
				else reportExprError(expr.location, { expr }, "Assigned expression must be a variable or a field")
		end
		table.insert(vars, expr)
	end

	local equalsLine, equalsColumn = 0, 0
	if expectAndConsume(61, "assignment") then
		equalsLine, equalsColumn = prev_start_line, prev_start_col
	end

	local values: { Syntax.AstExpr } = {}
	local valuesCommaPositions: { Syntax.Position }? = if storeCstData then {} else nil
	parseExprListImpl(values, valuesCommaPositions)

	local end_ = values[#values].location

	local node = {
		kind = "StatAssign",
		location = { begin = initial.location.begin, end_ = end_.end_ },
		vars = vars,
		values = values,
	} :: Syntax.AstStatAssign

	if varsCommaPositions and valuesCommaPositions then
		node.cstNode = {
			kind = "CstStatAssign",
			varsCommaPositions = varsCommaPositions,
			equalsPosition = vector.create(equalsLine, equalsColumn),
			valuesCommaPositions = valuesCommaPositions,
		}
	end

	return node
end

-- var [`+=' | `-=' | `*=' | `/=' | `%=' | `^=' | `..='] exp
local function parseCompoundAssignmentImpl(initial: Syntax.AstExpr, op: number): Syntax.AstStatCompoundAssign
	if not isExprLValue(initial) then
		initial = if LuauExportValueSyntax
			then reportLValueError(initial)
			else reportExprError(
				initial.location,
				{ initial },
				"Assigned expression must be a variable or a field"
			)
	end

	local opLine, opColumn = token_start_line, token_start_col
	nextLexeme()

	local value = ParserFunctions.parseExpr()

	local node = {
		kind = "StatCompoundAssign",
		location = { begin = initial.location.begin, end_ = value.location.end_ },
		op = op,
		var = initial,
		value = value,
	} :: Syntax.AstStatCompoundAssign

	if storeCstData then
		node.cstNode = {
			kind = "CstStatCompoundAssign",
			opPosition = vector.create(opLine, opColumn),
		}
	end

	return node
end

-- TypeList ::= Type [`,' TypeList] | ...Type
local function parseTypeListImpl(
	result: { Syntax.AstType },
	resultNames: { Syntax.AstArgumentName | boolean },
	commaPositions: { Syntax.Position }?,
	nameColonPositions: { Syntax.Position | boolean }?
): Syntax.AstTypePack?
	while true do
		if shouldParseTypePack() then
			return parseTypePackImpl()
		end

		if token_type == 281 and next_type == 58 then
			-- Fill in previous argument names with empty slots
			while #resultNames < #result do
				table.insert(resultNames, false)
				if nameColonPositions then
					table.insert(nameColonPositions, false)
				end
			end

			local name = {
				name = token_string :: string,
				location = snapshot(),
			}

			table.insert(resultNames, name)
			nextLexeme()

			if nameColonPositions then
				table.insert(nameColonPositions, vector.create(token_start_line, token_start_col))
			end

			expectAndConsume(58)
		elseif #resultNames > 0 then
			-- If we have a type with named arguments, provide elements for all types
			table.insert(resultNames, false)
			if nameColonPositions then
				table.insert(nameColonPositions, false)
			end
		end

		table.insert(result, parseTypeImpl(false))

		if token_type ~= 44 then
			break
		end

		if commaPositions then
			table.insert(commaPositions, vector.create(token_start_line, token_start_col))
		end
		nextLexeme()

		if token_type == 41 then
			report(snapshot(), "Expected type after ',' but got ')' instead")

			break
		end
	end
	return nil
end

-- TableProp ::= Name `:' Type
-- TablePropOrIndexer ::= TableProp | TableIndexer
-- PropList ::= TablePropOrIndexer {fieldsep TablePropOrIndexer} [fieldsep]
-- TableType ::= `{' PropList `}'
local function parseTableTypeImpl(inDeclarationContext: boolean): Syntax.AstTypeTable
	incrementRecursionCounter("type annotation")

	local props: { Syntax.AstTableProp } = {}
	local cstItems: { Syntax.CstTypeTableItem }? = if storeCstData then {} else nil
	local indexer: Syntax.AstTableIndexer? = nil

	local startLine, startColumn = token_start_line, token_start_col
	local matchBraceType = token_type
	local matchBraceLine, matchBraceColumn = token_start_line, token_start_col
	expectAndConsume(123, "table type")

	local isArray = false

	while token_type ~= 125 do
		local access: Syntax.AstTableAccess = "ReadWrite"
		local accessLoc: Syntax.Location? = nil

		if token_type == 281 and next_type ~= 58 then
			if token_string == "read" then
				accessLoc = snapshot()
				access = "Read"
				nextLexeme()
			elseif token_string == "write" then
				accessLoc = snapshot()
				access = "Write"
				nextLexeme()
			end
		end

		if token_type == 91 then
			local beginType = token_type
			local beginLine, beginColumn = token_start_line, token_start_col
			local beginEndLine, beginEndColumn = token_end_line, token_end_col
			nextLexeme()

			if (token_type == 278 or token_type == 279) and next_type == 93 then
				local beginLocation = {
					begin = vector.create(beginLine, beginColumn),
					end_ = vector.create(beginEndLine, beginEndColumn),
				}
				local style = 0
				local depth = 0
				if storeCstData then
					style, depth = extractStringDetails()
				end

				local stringLine, stringColumn = token_start_line, token_start_col
				local sourceString: string? = nil
				if storeCstData then
					sourceString = token_string
				end

				local chars = parseCharArrayImpl()

				local indexerCloseLine, indexerCloseColumn = 0, 0
				if expectMatchAndConsume(93, beginType, beginLine, beginColumn) then
					indexerCloseLine, indexerCloseColumn = prev_start_line, prev_start_col
				end

				local colonLine, colonColumn = 0, 0
				if expectAndConsume(58, "table field") then
					colonLine, colonColumn = prev_start_line, prev_start_col
				end

				local type_ = parseTypeImpl()

				if chars and string.find(chars, "\0", 1, true) == nil then
					table.insert(
						props,
						{
							kind = "TableProp",
							name = { value = chars },
							location = beginLocation,
							type = type_,
							access = access,
							accessLocation = accessLoc,
						} :: Syntax.AstTableProp
					)

					if cstItems then
						local separator = tableSeparator()
						local cstString = {
							kind = "CstExprConstantString",
							sourceString = sourceString,
							quoteStyle = style,
							blockDepth = depth,
						}

						table.insert(
							cstItems,
							{
								kind = "StringProperty",
								indexerOpenPosition = beginLocation.begin,
								indexerClosePosition = vector.create(indexerCloseLine, indexerCloseColumn),
								colonPosition = vector.create(colonLine, colonColumn),
								separator = separator,
								separatorPosition = cstSeparatorPosition(separator),
								stringInfo = cstString,
								stringPosition = vector.create(stringLine, stringColumn),
							} :: Syntax.CstTypeTableItem
						)
					end
				else
					report(beginLocation, "String literal contains malformed escape sequence or \\0")
				end
			else
				if indexer then
					local badIndexerRes = parseTableIndexerImpl(access, accessLoc, beginType, beginLine, beginColumn)
					report(badIndexerRes.location, "Cannot have more than one table indexer")
				else
					local idxNode, indexerCloseLine, indexerCloseColumn, colonLine, colonColumn =
						parseTableIndexerImpl(access, accessLoc, beginType, beginLine, beginColumn)
					indexer = idxNode

					if cstItems then
						local separator = tableSeparator()
						table.insert(
							cstItems,
							{
								kind = "Indexer",

								indexerOpenPosition = vector.create(beginLine, beginColumn),
								indexerClosePosition = vector.create(indexerCloseLine, indexerCloseColumn),
								colonPosition = vector.create(colonLine, colonColumn),
								separator = separator,
								separatorPosition = cstSeparatorPosition(separator),
							} :: Syntax.CstTypeTableItem
						)
					end
				end
			end
		elseif #props == 0 and not indexer and not (token_type == 281 and next_type == 58) then
			local type_ = parseTypeImpl()
			isArray = true

			-- array-like table type: {T} desugars into {[number]: T}
			local index = {
				kind = "TypeReference",
				location = type_.location,
				name = "number",
				nameLocation = type_.location,
				hasParameterList = false,
				parameters = EmptyArray :: { Syntax.AstTypeOrPack },
			} :: Syntax.AstTypeReference

			indexer = {
				kind = "TableIndexer",
				location = type_.location,
				indexType = index,
				resultType = type_,
				access = access,
				accessLocation = accessLoc,
			} :: Syntax.AstTableIndexer
			break
		else
			local nameOpt = parseNameOptImpl("table field")
			if not nameOpt then
				break
			end

			local colonLine, colonColumn = 0, 0
			if expectAndConsume(58, "table field") then
				colonLine, colonColumn = prev_start_line, prev_start_col
			end

			local type_ = parseTypeImpl(inDeclarationContext)

			table.insert(
				props,
				{
					kind = "TableProp",
					name = nameOpt.name,
					location = nameOpt.location,
					type = type_,
					access = access,
					accessLocation = accessLoc,
				} :: Syntax.AstTableProp
			)

			if cstItems then
				local separator = tableSeparator()
				table.insert(
					cstItems,
					{
						kind = "Property",
						colonPosition = vector.create(colonLine, colonColumn),
						separator = separator,
						separatorPosition = cstSeparatorPosition(separator),
					} :: Syntax.CstTypeTableItem
				)
			end
		end

		if token_type == 44 or token_type == 59 then
			nextLexeme()
		elseif token_type ~= 125 then
			break
		end
	end

	local endLine, endColumn = token_end_line, token_end_col
	if not expectMatchAndConsume(125, matchBraceType, matchBraceLine, matchBraceColumn, true) then
		endLine, endColumn = prev_end_line, prev_end_col
	end

	local node = {
		kind = "TypeTable",
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		},
		props = props,
		indexer = indexer,
	} :: Syntax.AstTypeTable

	if cstItems then
		node.cstNode = {
			kind = "CstTypeTable",
			items = cstItems,
			isArray = isArray,
		}
	end

	return node
end

local function parseFunctionTypeTailImpl(
	beginType: number,
	beginLocation: Syntax.Location,
	attributes: Syntax.Attrs,
	generics: { Syntax.AstGenericType },
	genericPacks: { Syntax.AstGenericTypePack },
	params: { Syntax.AstType },
	paramNames: { Syntax.AstArgumentName | boolean },
	varargAnnotation: Syntax.AstTypePack?
): Syntax.AstType
	incrementRecursionCounter("type annotation")

	if token_type == 58 then
		report(snapshot(), "Return types in function type annotations are written after '->' instead of ':'")

		nextLexeme()

		-- Users occasionally write '()' as the 'unit' type when they actually want to use 'nil', here we'll try to give a more specific error
	elseif token_type ~= 263 and #generics == 0 and #genericPacks == 0 and #params == 0 then
		report({
			begin = beginLocation.begin,
			end_ = vector.create(prev_end_line, prev_end_col),
		}, "Expected '->' after '()' when parsing function type; did you mean 'nil'?")

		return {
			kind = "TypeReference",
			location = beginLocation,
			name = "nil",
			nameLocation = beginLocation,
			hasParameterList = false,
			parameters = EmptyArray :: { Syntax.AstTypeOrPack },
		} :: Syntax.AstTypeReference
	else
		expectAndConsume(263, "function type")
	end

	local returnType = ParserFunctions.parseReturnType()

	return {
		kind = "TypeFunction",
		location = {
			begin = beginLocation.begin,
			end_ = returnType.location.end_,
		},
		attributes = attributes,
		generics = generics,
		genericPacks = genericPacks,
		argTypes = {
			types = params,
			tailType = varargAnnotation,
		},
		argNames = paramNames,
		returnTypes = returnType,
	}
end

-- ReturnType ::= Type | `(' TypeList `)'
-- FunctionType ::= [`<' varlist `>'] `(' [TypeList] `)' `->` ReturnType
local function parseFunctionTypeImpl(
	allowPack: boolean,
	attributes: Syntax.Attrs
): (Syntax.AstType?, Syntax.AstTypePack?)
	incrementRecursionCounter("type annotation")

	local forceFunctionType = (token_type == 60)
	local beginType = token_type
	local beginLocation = {
		begin = vector.create(token_start_line, token_start_col),
		end_ = vector.create(token_end_line, token_end_col),
	}

	local openGenPos: { Syntax.Position }? = if storeCstData then { vector.create(0, 0) } else nil
	local genCommaPos: { Syntax.Position }? = if storeCstData then {} else nil
	local closeGenPos: { Syntax.Position }? = if storeCstData then { vector.create(0, 0) } else nil

	local generics, genericPacks = parseGenericTypeListImpl(false, openGenPos, genCommaPos, closeGenPos)

	local paramStartType = token_type
	local paramStartLine, paramStartColumn = token_start_line, token_start_col
	local openArgsFound = expectAndConsume(40, "function parameters")
	local openArgsPosition = if storeCstData
		then if openArgsFound then vector.create(paramStartLine, paramStartColumn) else vector.create(0, 0)
		else nil

	matchRecovery[263] += 1

	local params = EmptyArray :: { Syntax.AstType }
	local names = EmptyArray :: { Syntax.AstArgumentName | boolean }
	local argCommaPos: { Syntax.Position }? = if storeCstData then {} else nil
	local nameColonPos: { Syntax.Position | boolean }? = if storeCstData then {} else nil

	local varargAnnotation: Syntax.AstTypePack? = nil

	if token_type ~= 41 then
		params = {}
		names = {}
		varargAnnotation = parseTypeListImpl(params, names, argCommaPos, nameColonPos)
	end

	local closeArgsStartLine, closeArgsStartColumn = token_start_line, token_start_col
	local closeArgsEndLine, closeArgsEndColumn = token_end_line, token_end_col
	local closeArgsPosition: Syntax.Position? = if storeCstData then vector.create(0, 0) else nil
	if expectMatchAndConsume(41, paramStartType, paramStartLine, paramStartColumn, true) then
		if closeArgsPosition then
			closeArgsPosition = vector.create(closeArgsStartLine, closeArgsStartColumn)
		end
	end

	matchRecovery[263] -= 1

	local paramTypes = params
	if #names > 0 then
		forceFunctionType = true
	end

	local returnTypeIntroducer = (token_type == 263 or token_type == 58)

	-- ot a function at all. Just a parenthesized type. Or maybe a type pack with a single element
	if #params == 1 and not varargAnnotation and not forceFunctionType and not returnTypeIntroducer then
		if allowPack then
			local node = {
				kind = "TypePackExplicit",
				location = beginLocation,
				types = paramTypes,
			} :: Syntax.AstTypePackExplicit

			if argCommaPos and openArgsPosition and closeArgsPosition then
				node.cstNode = {
					kind = "CstTypePackExplicit",
					openParenthesesPosition = openArgsPosition,
					closeParenthesesPosition = closeArgsPosition,
					commaPositions = argCommaPos,
				}
			end

			return nil, node
		else
			local node = {
				kind = "TypeGroup",
				location = {
					begin = vector.create(paramStartLine, paramStartColumn),
					end_ = vector.create(closeArgsEndLine, closeArgsEndColumn),
				},
				type = params[1],
			} :: Syntax.AstTypeGroup

			if closeArgsPosition then
				node.cstNode = {
					kind = "CstTypeGroup",
					closePosition = closeArgsPosition,
				}
			end

			return node, nil
		end
	end

	if not forceFunctionType and not returnTypeIntroducer and allowPack then
		local node = {
			kind = "TypePackExplicit",
			location = beginLocation,
			types = paramTypes,
			tailType = varargAnnotation,
		} :: Syntax.AstTypePackExplicit

		if argCommaPos and openArgsPosition and closeArgsPosition then
			node.cstNode = {
				kind = "CstTypePackExplicit",
				openParenthesesPosition = openArgsPosition,
				closeParenthesesPosition = closeArgsPosition,
				commaPositions = argCommaPos,
			}
		end

		return nil, node
	end

	local returnArrowPosition = if storeCstData then vector.create(token_start_line, token_start_col) else nil
	local node = parseFunctionTypeTailImpl(
		beginType,
		beginLocation,
		attributes,
		generics,
		genericPacks,
		paramTypes,
		names,
		varargAnnotation
	)

	if
		openGenPos
		and genCommaPos
		and closeGenPos
		and nameColonPos
		and argCommaPos
		and openArgsPosition
		and closeArgsPosition
		and returnArrowPosition
		and node.kind == "TypeFunction"
	then
		node.cstNode = {
			kind = "CstTypeFunction",
			openGenericsPosition = openGenPos[1],
			genericsCommaPositions = genCommaPos,
			closeGenericsPosition = closeGenPos[1],
			openArgsPosition = openArgsPosition,
			argumentNameColonPositions = nameColonPos,
			argumentsCommaPositions = argCommaPos,
			closeArgsPosition = closeArgsPosition,
			returnArrowPosition = returnArrowPosition,
		}
	end

	return node, nil
end

local function checkUnaryConfusables(): number?
	-- early-out: need to check if this is a possible confusable quickly
	if token_type ~= 33 then
		return nil
	end

	report(snapshot(), "Unexpected '!'; did you mean 'not'?")

	return 0 -- UnaryOp.Not
end

local function checkBinaryConfusables(limit: number): number?
	local currentType = token_type

	-- arly-out: need to check if this is a possible confusable quickly
	if currentType ~= 38 and currentType ~= 124 and currentType ~= 33 then
		return nil
	end

	-- slow path: possible confusable
	local startLine, startColumn = token_start_line, token_start_col
	local endLine, endColumn = token_end_line, token_end_col

	if
		currentType == 38
		and next_type == 38
		and endLine == next_start_line
		and endColumn == next_start_col
		and BinaryPriority[BinaryOp.And][1] > limit
	then
		nextLexeme()

		report({
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(token_end_line, token_end_col),
		}, "Unexpected '&&'; did you mean 'and'?")

		return BinaryOp.And
	elseif
		currentType == 124
		and next_type == 124
		and endLine == next_start_line
		and endColumn == next_start_col
		and BinaryPriority[BinaryOp.Or][1] > limit
	then
		nextLexeme()

		report({
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(token_end_line, token_end_col),
		}, "Unexpected '||'; did you mean 'or'?")

		return BinaryOp.Or
	elseif
		currentType == 33
		and next_type == 61
		and endLine == next_start_line
		and endColumn == next_start_col
		and BinaryPriority[BinaryOp.CompareNe][1] > limit
	then
		nextLexeme()

		report({
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(token_end_line, token_end_col),
		}, "Unexpected '!='; did you mean '~='?")

		return BinaryOp.CompareNe
	end

	return nil
end

local function lookupBinaryOperator(): number?
	local t = token_type
	if not bitwise and (t == 38 or t == 124 or t == 126 or t == 290 or t == 312) then
		return nil
	end
	return BinaryOpLookup[t]
end

local function digitValue(ch: number): number?
	if ch >= 48 and ch <= 57 then
		return ch - 48
	elseif ch >= 65 and ch <= 70 then
		return ch - 55
	elseif ch >= 97 and ch <= 102 then
		return ch - 87
	end

	return nil
end

type NumberParseResult = "Ok" | "Imprecise" | "HexOverflow" | "BinOverflow" | "IntOverflow" | "Malformed"

local ParseResultOk: NumberParseResult = "Ok"
local ParseResultImprecise: NumberParseResult = "Imprecise"
local ParseResultHexOverflow: NumberParseResult = "HexOverflow"
local ParseResultBinOverflow: NumberParseResult = "BinOverflow"
local ParseResultIntOverflow: NumberParseResult = "IntOverflow"
local ParseResultMalformed: NumberParseResult = "Malformed"

local function parseInteger64Words(
	data: string,
	base: number,
	allowFullUint64: boolean
): (number, number, NumberParseResult)
	local low = 0
	local high = 0

	if #data == 0 then
		return 0, 0, ParseResultMalformed
	end

	for i = 1, #data do
		local ch = string.byte(data, i)
		local digit = digitValue(ch)
		if digit == nil or digit >= base then
			return 0, 0, ParseResultMalformed
		end

		if base == 2 then
			local lowCarry = bit32.rshift(low, 31)
			low = bit32.band(low * 2 + digit, 0xFFFFFFFF)

			if bit32.rshift(high, 31) ~= 0 then
				return 0, 0, ParseResultBinOverflow
			end

			high = bit32.band(high * 2 + lowCarry, 0xFFFFFFFF)
		else
			local lowCarry = bit32.rshift(low, 28)
			low = bit32.band(low * 16 + digit, 0xFFFFFFFF)

			if bit32.rshift(high, 28) ~= 0 then
				return 0, 0, ParseResultHexOverflow
			end

			high = bit32.band(high * 16 + lowCarry, 0xFFFFFFFF)
		end
	end

	if not allowFullUint64 and (high > 2147483647 or (high == 2147483647 and low > 4294967295)) then
		return 0, 0, ParseResultIntOverflow
	end

	return low, high, ParseResultOk
end

local function makeNumberNode(
	location: Syntax.Location,
	value: number,
	parseResult: NumberParseResult,
	sourceData: string?
): Syntax.AstExprConstantNumber
	local node: Syntax.AstExprConstantNumber = {
		kind = "ExprConstantNumber",
		location = location,
		value = value,
		parseResult = parseResult,
	}

	if storeCstData then
		node.cstNode = { kind = "CstExprConstantNumber", value = sourceData }
	end

	return node
end

local function parseNumberImpl(): Syntax.AstExprConstantNumber | Syntax.AstExprConstantInteger | Syntax.AstExprError
	local start = snapshot()
	local data = token_string or ""

	local sourceData: string? = nil
	if storeCstData then
		sourceData = data
	end

	-- Remove internal '_'
	local cleanData = if string.find(data, "_", 1, true) then string.gsub(data, "_", "") else data
	local pb1, pb2 = string.byte(cleanData, 1, 2)
	local zeroPrefix = pb1 == 48 and pb2 ~= nil

	if LuauIntegerType2 and string.sub(cleanData, -1) == "i" then
		local integerData = string.sub(cleanData, 1, -2)
		local low = 0
		local high = 0
		local parseResult: NumberParseResult = ParseResultOk

		if string.find(integerData, "^0[xX]") then
			low, high, parseResult = parseInteger64Words(string.sub(integerData, 3), 16, true)
		elseif string.find(integerData, "^0[bB]") then
			low, high, parseResult = parseInteger64Words(string.sub(integerData, 3), 2, true)
		else
			low, high, parseResult = parseInteger64Words(integerData, 10, false)
		end

		nextLexeme()

		if parseResult == ParseResultMalformed then
			return reportExprError(start, {}, "Malformed integer")
		end

		if parseResult ~= ParseResultOk then
			return reportExprError(start, {}, "Integer overflow")
		end

		local node = {
			kind = "ExprConstantInteger",
			location = start,
			low = low,
			high = high,
			parseResult = parseResult,
		} :: Syntax.AstExprConstantInteger

		if storeCstData then
			node.cstNode = { kind = "CstExprConstantInteger", value = sourceData }
		end

		return node
	end

	local value = 0
	local parseResult: NumberParseResult = ParseResultOk

	-- Hexadecimal check (0x...)
	if zeroPrefix and (pb2 == 120 or pb2 == 88) then
		local content = string.sub(cleanData, 3)
		local significant = string.match(content, "^0*(.+)") or "0"

		-- 16 Hex digits * 4 bits = 64 bits. Anything more is overflow for uint64.
		if #significant > 16 then
			parseResult = ParseResultHexOverflow
			value = 0
		else
			local v = tonumber(cleanData)
			if v then
				value = v
				if significant ~= "0" then
					local firstNibble = HexVal[string.byte(significant, 1)]
					if firstNibble then
						local headBits = if firstNibble >= 8
							then 4
							elseif firstNibble >= 4 then 3
							elseif firstNibble >= 2 then 2
							else 1
						local bitLength = (#significant - 1) * 4 + headBits

						if bitLength > 53 then
							local requiredTrailingZeros = bitLength - 53
							local trailingZeros = 0

							for i = #significant, 1, -1 do
								local nibble = HexVal[string.byte(significant, i)]
								if nibble == nil then
									trailingZeros = -1
									break
								end

								if nibble == 0 then
									trailingZeros += 4
								else
									trailingZeros += nibble == 0 and 32 or 31 - bit32.countlz(
										bit32.band(nibble, -nibble)
									)
									break
								end
							end

							if trailingZeros < requiredTrailingZeros then
								parseResult = ParseResultImprecise
							end
						end
					else
						parseResult = ParseResultImprecise
					end
				end
			else
				parseResult = ParseResultMalformed
				value = 0
			end
		end
	elseif zeroPrefix and (pb2 == 98 or pb2 == 66) and string.find(cleanData, "^0[bB][01]+") then
		local content = string.sub(cleanData, 3)
		local significant = string.match(content, "^0*(.+)") or "0"

		-- 64 bits max for uint64
		if #significant > 64 then
			parseResult = ParseResultBinOverflow
			value = 0
		else
			local v = tonumber(content, 2)
			if v then
				value = v
				local bitLength = #significant

				if bitLength > 53 then
					local requiredTrailingZeros = bitLength - 53
					local precise = true

					for i = bitLength, bitLength - requiredTrailingZeros + 1, -1 do
						if string.byte(significant, i) ~= 48 then -- '0'
							precise = false
							break
						end
					end

					if not precise then
						parseResult = ParseResultImprecise
					end
				end
			else
				parseResult = ParseResultMalformed
				value = 0
			end
		end
	else
		local v = tonumber(cleanData)
		value = v or 0

		if v then
			if value >= 9007199254740992 and string.find(cleanData, "^%d+$") then
				local repr = string.format("%.0f", value)
				if repr ~= cleanData then
					parseResult = ParseResultImprecise
				end
			end
		else
			parseResult = ParseResultMalformed
			value = 0
		end
	end

	nextLexeme()

	if parseResult == ParseResultMalformed then
		return reportExprError(start, {}, "Malformed number")
	end

	return makeNumberNode(start, value, parseResult, sourceData)
end

local function parseInterpStringImpl(): Syntax.AstExprInterpString | Syntax.AstExprError
	local strings: { string } = {}
	local sourceStrings: { string }? = if storeCstData then {} else nil
	local stringPositions: { Syntax.Position }? = if storeCstData then {} else nil
	local expressions: { Syntax.AstExpr } = {}

	local startLine, startColumn = token_start_line, token_start_col
	local endLine, endColumn = token_end_line, token_end_col

	while true do
		local currentType = token_type
		local currentStartLine, currentStartColumn = token_start_line, token_start_col
		endLine, endColumn = token_end_line, token_end_col

		local data = token_string or ""

		if sourceStrings and stringPositions then
			table.insert(sourceStrings, data)
			table.insert(stringPositions, vector.create(currentStartLine, currentStartColumn))
		end

		local ok, fixedData = fixupQuotedString(data)
		if not ok then
			nextLexeme()
			return reportExprError({
				begin = vector.create(startLine, startColumn),
				end_ = vector.create(endLine, endColumn),
			}, {}, "Interpolated string literal contains malformed escape sequence")
		end

		nextLexeme()
		table.insert(strings, fixedData :: string)

		if currentType == 268 or currentType == 269 then
			break
		end

		local errorWhileChecking = false
		local t = token_type

		if t == 267 or t == 268 then
			errorWhileChecking = true
			nextLexeme()
			table.insert(
				expressions,
				reportExprError({
					begin = vector.create(currentStartLine, currentStartColumn),
					end_ = vector.create(endLine, endColumn),
				}, {}, "Malformed interpolated string, expected expression inside '{}'")
			)
		elseif t == 286 then
			errorWhileChecking = true
			nextLexeme()
			table.insert(
				expressions,
				reportExprError({
					begin = vector.create(currentStartLine, currentStartColumn),
					end_ = vector.create(endLine, endColumn),
				}, {}, "Malformed interpolated string; did you forget to add a '`'?")
			)
		else
			table.insert(expressions, ParserFunctions.parseExpr())
		end

		if errorWhileChecking then
			break
		end

		t = token_type

		if t == 266 or t == 267 or t == 268 then
		elseif token_type == 289 then
			nextLexeme()
			return reportExprError({
				begin = vector.create(currentStartLine, currentStartColumn),
				end_ = vector.create(endLine, endColumn),
			}, {}, "Double braces are not permitted within interpolated strings; did you mean '\\{'?")
		elseif token_type == 286 or token_type == 0 then
			if token_type == 286 then
				nextLexeme()
			end

			local node = {
				kind = "ExprInterpString",
				location = {
					begin = vector.create(startLine, startColumn),
					end_ = vector.create(prev_end_line, prev_end_col),
				},
				strings = strings,
				expressions = expressions,
			} :: Syntax.AstExprInterpString

			if sourceStrings and stringPositions then
				node.cstNode =
					{ kind = "CstExprInterpString", sourceStrings = sourceStrings, stringPositions = stringPositions }
			end

			local top = if braceStackSize > 0 then braceStack[braceStackSize] else nil

			if top then
				if top == BraceType.InterpolatedString then
					report(getprev(), "Malformed interpolated string; did you forget to add a '}'?")
				end
			else
				report(getprev(), "Malformed interpolated string; did you forget to add a '`'?")
			end

			return node :: Syntax.AstExprInterpString
		else
			return reportExprError({
				begin = vector.create(currentStartLine, currentStartColumn),
				end_ = vector.create(endLine, endColumn),
			}, {}, "Malformed interpolated string, got %s", ToString(token_type, token_string, token_codepoint))
		end
	end

	local node = {
		kind = "ExprInterpString",
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(endLine, endColumn),
		},
		strings = strings,
		expressions = expressions,
	} :: Syntax.AstExprInterpString

	if sourceStrings and stringPositions then
		node.cstNode =
			{ kind = "CstExprInterpString", sourceStrings = sourceStrings, stringPositions = stringPositions }
	end

	return node :: Syntax.AstExprInterpString
end

local function parseIfElseExprImpl(): Syntax.AstExprIfElse
	local hasElse = false
	local startLine, startColumn = token_start_line, token_start_col

	nextLexeme() -- skip if / elseif

	local condition = ParserFunctions.parseExpr()

	local thenLine, thenColumn = 0, 0
	local hasThen = expectAndConsume(308, "if then else expression")
	if hasThen then
		thenLine, thenColumn = prev_start_line, prev_start_col
	end

	local trueExpr = ParserFunctions.parseExpr()
	local falseExpr: Syntax.AstExpr? = nil

	local elseLine, elseColumn = token_start_line, token_start_col
	local isElseIf = false

	if token_type == 295 then
		local oldRecursion = recursionCounter
		incrementRecursionCounter("expression")
		hasElse = true
		falseExpr = parseIfElseExprImpl()
		recursionCounter = oldRecursion
		isElseIf = true
	else
		hasElse = expectAndConsume(294, "if then else expression")
		falseExpr = ParserFunctions.parseExpr()
	end

	local resolvedFalseExpr = falseExpr :: Syntax.AstExpr

	local node = {
		kind = "ExprIfElse",
		location = {
			begin = vector.create(startLine, startColumn),
			end_ = resolvedFalseExpr.location.end_,
		},
		condition = condition,
		hasThen = hasThen,
		trueExpr = trueExpr,
		hasElse = hasElse,
		falseExpr = resolvedFalseExpr,
	} :: Syntax.AstExprIfElse

	if storeCstData then
		node.cstNode = {
			kind = "CstExprIfElse",
			thenPosition = vector.create(thenLine, thenColumn),
			elsePosition = vector.create(elseLine, elseColumn),
			isElseIf = isElseIf,
		}
	end

	return node
end

-- simpleexp -> NUMBER | STRING | NIL | true | boolean | ... | constructor | [attributes] FUNCTION body | primaryexp
local function parseSimpleExprImpl(): Syntax.AstExpr
	local attributes: Syntax.Attrs? = nil
	local attributeStartLocation: Syntax.Location? = nil
	local cstAttrLists: { Syntax.CstAttrList }? = nil

	if token_type == 284 or token_type == 285 then
		attributes, attributeStartLocation, cstAttrLists = parseAttributes()

		if token_type ~= 299 then
			return reportExprError(
				attributeStartLocation :: Syntax.Location,
				{},
				"Expected 'function' declaration after attribute, but got %s instead",
				ToString(token_type, token_string, token_codepoint)
			)
		end
	end

	if token_type == 303 then
		local location = snapshot()
		nextLexeme()
		return {
			kind = "ExprConstantNil",
			location = location,
		}
	elseif token_type == 309 then
		local location = snapshot()
		nextLexeme()
		return {
			kind = "ExprConstantBool",
			location = location,
			value = true,
		}
	elseif token_type == 297 then
		local location = snapshot()
		nextLexeme()
		return {
			kind = "ExprConstantBool",
			location = location,
			value = false,
		}
	elseif token_type == 299 then
		local matchFunctionType = token_type
		local matchFunctionLine, matchFunctionColumn = token_start_line, token_start_col
		local matchFunctionEndLine, matchFunctionEndColumn = token_end_line, token_end_col
		nextLexeme()
		local node = parseFunctionBodyImpl(
			false,
			matchFunctionType,
			matchFunctionLine,
			matchFunctionColumn,
			matchFunctionEndLine,
			matchFunctionEndColumn,
			nil,
			nil,
			nil,
			attributes or (EmptyArray :: Syntax.Attrs),
			cstAttrLists,
			false
		)
		return node
	elseif token_type == 280 then
		return parseNumberImpl()
	elseif token_type == 278 or token_type == 279 or token_type == 269 then
		return parseStringImpl()
	elseif token_type == 266 then
		return parseInterpStringImpl()
	elseif token_type == 286 then
		local location = snapshot()
		nextLexeme()
		return reportExprError(location, {}, "Malformed string; did you forget to finish it?")
	elseif token_type == 289 then
		local location = snapshot()
		nextLexeme()
		return reportExprError(
			location,
			{},
			"Double braces are not permitted within interpolated strings; did you mean '\\{'?"
		)
	elseif token_type == 262 then
		local location = snapshot()
		if functionStack[#functionStack].vararg then
			nextLexeme()
			return {
				kind = "ExprVarargs",
				location = location,
			}
		else
			nextLexeme()
			return reportExprError(location, {}, "Cannot use '...' outside of a vararg function")
		end
	elseif token_type == 123 then
		return parseTableConstructorImpl()
	elseif token_type == 300 then
		return parseIfElseExprImpl()
	else
		return parsePrimaryExprImpl(false)
	end
end

-- asexp -> simpleexp [`::' Type]
local function parseAssertionExprImpl(): Syntax.AstExpr
	local startLine, startColumn = token_start_line, token_start_col
	local expr = parseSimpleExprImpl()

	if token_type == 264 then
		local opLine, opColumn = token_start_line, token_start_col
		nextLexeme()
		local annotation = parseTypeImpl()
		local node = {
			kind = "ExprTypeAssertion",
			location = {
				begin = vector.create(startLine, startColumn),
				end_ = annotation.location.end_,
			},
			expr = expr,
			annotation = annotation,
		} :: Syntax.AstExprTypeAssertion

		if storeCstData then
			node.cstNode = {
				kind = "CstExprTypeAssertion",
				opPosition = vector.create(opLine, opColumn),
			}
		end

		return node
	else
		return expr
	end
end

-- stat ::=
-- varlist `=' explist |
-- functioncall |
-- do block end |
-- while exp do block end |
-- repeat block until exp |
-- if exp then block {elseif exp then block} [else block] end |
-- for binding `=' exp `,' exp [`,' exp] do block end |
-- for namelist in explist do block end |
-- function funcname funcbody |
-- attributes function funcname funcbody |
-- local function Name funcbody |
-- local attributes function Name funcbody |
-- local namelist [`=' explist]
-- laststat ::= return [explist] | break
local function parseStat(): Syntax.AstStat
	local type_ = token_type

	if type_ == 300 then
		return parseIfImpl()
	elseif type_ == 311 then
		return parseWhileImpl()
	elseif type_ == 293 then
		return parseDoImpl()
	elseif type_ == 298 then
		return parseForImpl()
	elseif type_ == 306 then
		return parseRepeatImpl()
	elseif type_ == 299 then
		return parseFunctionStatImpl(EmptyArray :: Syntax.Attrs, nil, nil)
	elseif type_ == 302 then
		local start = snapshot()
		return parseLocalImpl(start, start.begin, nil, nil, false)
	elseif type_ == 307 then
		return parseReturnImpl()
	elseif type_ == 292 then
		return parseBreakImpl()
	elseif type_ == 284 or type_ == 285 then
		return parseAttributeStatImpl()
	end

	local start_line, start_column = token_start_line, token_start_col
	local start_end_line, start_end_column = token_end_line, token_end_col
	local expr = parsePrimaryExprImpl(true)

	if expr.kind == "ExprCall" then
		return {
			kind = "StatExpr",
			location = expr.location,
			expr = expr,
		}
	end

	if token_type == 44 or token_type == 61 then
		return parseAssignmentImpl(expr)
	end

	local operator = CompoundLookup[token_type]
	if operator then
		return parseCompoundAssignmentImpl(expr, operator)
	end

	local ident = nil :: string?
	if expr.kind == "ExprGlobal" then
		ident = expr.name
	elseif expr.kind == "ExprLocal" then
		ident = expr["local"] and expr["local"].name
	end

	if ident == "type" then
		return parseTypeAliasImpl(expr.location, false, expr.location.begin.x, expr.location.begin.y)
	end

	if DebugLuauUserDefinedClasses and ident == "class" then
		return parseClassStatImpl(expr.location, false)
	end

	if ident == "export" then
		if
			LuauExportValueSyntax
			and (
				token_type == 302
				or token_type == 299
				or (
					token_type == 281
					and (token_string == "const" or (DebugLuauUserDefinedClasses and token_string == "class"))
				)
			)
		then
			return parseExportValueImpl(expr.location, expr.location.begin, EmptyArray :: Syntax.Attrs, nil)
		elseif token_type == 281 and token_string == "type" then
			local typeKeywordLine, typeKeywordColumn = token_start_line, token_start_col
			nextLexeme()
			return parseTypeAliasImpl(expr.location, true, typeKeywordLine, typeKeywordColumn)
		elseif
			not LuauExportValueSyntax
			and DebugLuauUserDefinedClasses
			and token_type == 281
			and token_string == "class"
		then
			nextLexeme()
			return parseClassStatImpl(expr.location, true)
		end
	end

	if ident == "continue" then
		return parseContinueImpl(expr.location)
	end

	if ident == "const" then
		return parseLocalImpl(expr.location, expr.location.begin, nil, nil, true)
	end

	if options.allowDeclarationSyntax and ident == "declare" then
		return parseDeclarationImpl(expr.location, EmptyArray :: Syntax.Attrs)
	end

	if
		start_line == token_start_line
		and start_column == token_start_col
		and start_end_line == token_end_line
		and start_end_column == token_end_col
	then
		nextLexeme()
	end

	return reportStatError(expr.location, { expr }, {}, "Incomplete statement: expected assignment or a function call")
end

-- ReturnType ::= Type | `(' TypeList `)'
local function parseReturnTypeImpl(): Syntax.AstTypePack
	incrementRecursionCounter("type annotation")

	local begin_type, begin_line, begin_col = token_type, token_start_line, token_start_col
	local beginLocation = {
		begin = vector.create(begin_line, begin_col),
		end_ = vector.create(token_end_line, token_end_col),
	}

	if token_type ~= 40 then
		if shouldParseTypePack() then
			return parseTypePackImpl()
		else
			local type_ = parseTypeImpl(false)

			local node = {
				kind = "TypePackExplicit",
				location = type_.location,
				types = { type_ },
			} :: Syntax.AstTypePackExplicit

			if storeCstData then
				node.cstNode = {
					kind = "CstTypePackExplicit",
				}
			end
			return node
		end
	end

	nextLexeme()

	matchRecovery[263] += 1

	local result: { Syntax.AstType } = {}
	local resultNames: { Syntax.AstArgumentName | boolean } = {}
	local commaPositions: { Syntax.Position }? = if storeCstData then {} else nil
	local nameColonPositions: { Syntax.Position | boolean }? = if storeCstData then {} else nil

	local varargAnnotation: Syntax.AstTypePack? = nil

	-- possibly () -> ReturnType
	if token_type ~= 41 then
		varargAnnotation = parseTypeListImpl(result, resultNames, commaPositions, nameColonPositions)
	end

	local endStartLine, endStartColumn = token_start_line, token_start_col
	local endLine, endColumn = token_end_line, token_end_col
	local closeParenPos: Syntax.Position? = if storeCstData then vector.create(0, 0) else nil

	if expectMatchAndConsume(41, begin_type, begin_line, begin_col, true) then
		if closeParenPos then
			closeParenPos = vector.create(endStartLine, endStartColumn)
		end
	end

	matchRecovery[263] -= 1

	if token_type ~= 263 and #resultNames == 0 then
		-- If it turns out that it's just '(A)', it's possible that there are unions/intersections to follow, so fold over it.
		if #result == 1 then
			-- TODO(CLI-140667): stop parsing type suffix when varargAnnotation != nullptr - this should be a parse error
			local inner: Syntax.AstType
			if varargAnnotation == nil then
				local typeGroup = {
					kind = "TypeGroup",
					location = {
						begin = beginLocation.begin,
						end_ = vector.create(endLine, endColumn),
					},
					type = result[1],
				} :: Syntax.AstTypeGroup

				if storeCstData then
					typeGroup.cstNode = {
						kind = "CstTypeGroup",
						closePosition = closeParenPos :: Syntax.Position,
					}
				end

				inner = typeGroup
			else
				inner = result[1]
			end

			local returnType = parseTypeSuffixImpl(inner, begin_line, begin_col)

			-- If parseType parses nothing, then returnType->location.end only points at the last non-type-pack
			-- type to successfully parse.  We need the span of the whole annotation.
			local endPos = if #result == 1 then vector.create(endLine, endColumn) else returnType.location.end_

			local node = {
				kind = "TypePackExplicit",
				location = {
					begin = beginLocation.begin,
					end_ = endPos,
				},
				types = { returnType },
				tailType = varargAnnotation,
			} :: Syntax.AstTypePackExplicit

			if storeCstData then
				node.cstNode = {
					kind = "CstTypePackExplicit",
				}
			end
			return node
		end

		local node = {
			kind = "TypePackExplicit",
			location = {
				begin = beginLocation.begin,
				end_ = vector.create(endLine, endColumn),
			},
			types = result,
			tailType = varargAnnotation,
		} :: Syntax.AstTypePackExplicit

		if commaPositions then
			node.cstNode = {
				kind = "CstTypePackExplicit",
				openParenthesesPosition = beginLocation.begin,
				closeParenthesesPosition = closeParenPos :: Syntax.Position,
				commaPositions = commaPositions,
			}
		end
		return node
	end

	local returnArrowLine, returnArrowColumn = token_start_line, token_start_col
	local tail = parseFunctionTypeTailImpl(
		begin_type,
		beginLocation,
		EmptyArray :: Syntax.Attrs,
		EmptyArray :: { Syntax.AstGenericType },
		EmptyArray :: { Syntax.AstGenericTypePack },
		result,
		resultNames,
		varargAnnotation
	)

	if commaPositions and nameColonPositions and tail.kind == "TypeFunction" then
		tail.cstNode = {
			kind = "CstTypeFunction",
			openGenericsPosition = vector.create(0, 0),
			genericsCommaPositions = {},
			closeGenericsPosition = vector.create(0, 0),
			openArgsPosition = beginLocation.begin,
			argumentNameColonPositions = nameColonPositions,
			argumentsCommaPositions = commaPositions,
			closeArgsPosition = closeParenPos :: Syntax.Position,
			returnArrowPosition = vector.create(returnArrowLine, returnArrowColumn),
		}
	end

	local node = {
		kind = "TypePackExplicit",
		location = {
			begin = beginLocation.begin,
			end_ = tail.location.end_,
		},
		types = { tail },
	} :: Syntax.AstTypePackExplicit

	if storeCstData then
		node.cstNode = {
			kind = "CstTypePackExplicit",
		}
	end

	return node
end

-- Type ::= nil | Name[`.' Name] [ `<' Type [`,' ...] `>' ] | `typeof' `(' expr `)' | `{' [PropList] `}'
--   | [`<' varlist `>'] `(' [TypeList] `)' `->` ReturnType
local function parseSimpleTypeImpl(
	allowPack: boolean,
	inDeclarationContext: boolean
): (Syntax.AstType?, Syntax.AstTypePack?)
	incrementRecursionCounter("type annotation")

	local startLine, startColumn = token_start_line, token_start_col
	local startEndLine, startEndColumn = token_end_line, token_end_col

	if token_type == 284 or token_type == 285 then
		if not inDeclarationContext then
			return reportTypeError({
				begin = vector.create(startLine, startColumn),
				end_ = vector.create(startEndLine, startEndColumn),
			}, {}, "attributes are not allowed in declaration context"),
				nil
		else
			local attributes = parseAttributes()

			return parseFunctionTypeImpl(allowPack, attributes), nil
		end
	elseif token_type == 303 then
		local location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(startEndLine, startEndColumn),
		}
		nextLexeme()

		return {
			kind = "TypeReference",
			location = location,
			name = "nil",
			nameLocation = location,
			hasParameterList = false,
			parameters = EmptyArray :: { Syntax.AstTypeOrPack },
		} :: Syntax.AstTypeReference,
			nil
	elseif token_type == 309 then
		local location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(startEndLine, startEndColumn),
		}
		nextLexeme()

		return {
			kind = "TypeSingletonBool",
			location = location,
			value = true,
		} :: Syntax.AstTypeSingletonBool,
			nil
	elseif token_type == 297 then
		local location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(startEndLine, startEndColumn),
		}
		nextLexeme()

		return {
			kind = "TypeSingletonBool",
			location = location,
			value = false,
		} :: Syntax.AstTypeSingletonBool,
			nil
	elseif token_type == 278 or token_type == 279 then
		local style = 0
		local depth = 0
		local sourceString = nil :: string?
		if storeCstData then
			style, depth = extractStringDetails()
			sourceString = token_string
		end

		local location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(startEndLine, startEndColumn),
		}
		local chars = parseCharArrayImpl()
		if chars then
			local node = {
				kind = "TypeSingletonString",
				location = location,
				value = chars,
			} :: Syntax.AstTypeSingletonString

			if storeCstData then
				node.cstNode = {
					kind = "CstTypeSingletonString",
					sourceString = sourceString,
					quoteStyle = style,
					blockDepth = depth,
				}
			end

			return node, nil
		else
			return reportTypeError(location, {}, "String literal contains malformed escape sequence"), nil
		end
	elseif token_type == 266 or token_type == 269 then
		local location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(startEndLine, startEndColumn),
		}
		parseInterpStringImpl()

		return reportTypeError(location, {}, "Interpolated string literals cannot be used as types"), nil
	elseif token_type == 286 then
		local location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(startEndLine, startEndColumn),
		}
		nextLexeme()
		return reportTypeError(location, {}, "Malformed string; did you forget to finish it?"), nil
	elseif token_type == 281 then
		local name, nameStartLine, nameStartColumn, nameEndLine, nameEndColumn = parseNameScalars("type name")
		name = name or "%error-id%"
		local nameLocation = {
			begin = vector.create(nameStartLine, nameStartColumn),
			end_ = vector.create(nameEndLine, nameEndColumn),
		}
		local prefix: string? = nil
		local prefixLoc: Syntax.Location? = nil
		local prefixPointPos: Syntax.Position? = nil

		if token_type == 46 then
			if storeCstData then
				prefixPointPos = vector.create(token_start_line, token_start_col)
			end
			nextLexeme()
			prefix = name
			prefixLoc = nameLocation
			name, nameStartLine, nameStartColumn, nameEndLine, nameEndColumn =
				parseIndexNameScalars("field name", nameLocation.end_)
			name = name or "%error-id%"
			nameLocation = {
				begin = vector.create(nameStartLine, nameStartColumn),
				end_ = vector.create(nameEndLine, nameEndColumn),
			}
		elseif token_type == 262 then
			report(snapshot(), "Unexpected '...' after type name; type pack is not allowed in this context")

			nextLexeme()
		elseif name == "typeof" then
			local typeofBeginType = token_type
			local typeofBeginLine, typeofBeginColumn = token_start_line, token_start_col
			local openParenFound = expectAndConsume(40, "typeof type")
			local expr = ParserFunctions.parseExpr()
			local endStartLine, endStartColumn = token_start_line, token_start_col
			local endLine, endColumn = token_end_line, token_end_col
			local closeLine, closeColumn = 0, 0
			if expectMatchAndConsume(41, typeofBeginType, typeofBeginLine, typeofBeginColumn, false) then
				closeLine, closeColumn = endStartLine, endStartColumn
			end

			local node = {
				kind = "TypeTypeof",
				location = {
					begin = vector.create(startLine, startColumn),
					end_ = vector.create(endLine, endColumn),
				},
				expr = expr,
			} :: Syntax.AstTypeTypeof

			if storeCstData then
				node.cstNode = {
					kind = "CstTypeTypeof",
					openPosition = if openParenFound
						then vector.create(typeofBeginLine, typeofBeginColumn)
						else vector.create(0, 0),
					closePosition = vector.create(closeLine, closeColumn),
				}
			end
			return node, nil
		end

		local hasParams = false
		local params = EmptyArray :: { Syntax.AstTypeOrPack }

		local openPosRef = if storeCstData then { vector.create(0, 0) } else nil
		local commaPosRef = if storeCstData then {} else nil
		local closePosRef = if storeCstData then { vector.create(0, 0) } else nil

		if token_type == 60 then
			hasParams = true
			params = parseTypeParamsImpl(openPosRef, commaPosRef, closePosRef)
		end

		local node = {
			kind = "TypeReference",
			location = {
				begin = vector.create(startLine, startColumn),
				end_ = vector.create(prev_end_line, prev_end_col),
			},
			prefix = prefix,
			name = name,
			prefixLocation = prefixLoc,
			nameLocation = nameLocation,
			hasParameterList = hasParams,
			parameters = params,
		} :: Syntax.AstTypeReference

		if storeCstData then
			node.cstNode = {
				kind = "CstTypeReference",
				prefixPointPosition = prefixPointPos,
				openParametersPosition = openPosRef and openPosRef[1] or nil,
				parametersCommaPositions = commaPosRef or {},
				closeParametersPosition = closePosRef and closePosRef[1] or nil,
			}
		end

		return node, nil
	elseif token_type == 123 then
		return parseTableTypeImpl(inDeclarationContext), nil
	elseif token_type == 40 or token_type == 60 then
		return parseFunctionTypeImpl(allowPack, EmptyArray :: Syntax.Attrs)
	elseif token_type == 299 then
		local location = {
			begin = vector.create(startLine, startColumn),
			end_ = vector.create(startEndLine, startEndColumn),
		}
		nextLexeme()

		return reportTypeError(location, {}, "Using 'function' as a type annotation is not supported..."), nil
	else
		local astErrorLocation = {
			begin = vector.create(prev_end_line, prev_end_col),
			end_ = vector.create(startLine, startColumn),
		}
		local parseErrorLocation = {
			begin = vector.create(prev_end_line, prev_end_col),
			end_ = vector.create(startEndLine, startEndColumn),
		}

		return reportMissingTypeError(
			parseErrorLocation,
			astErrorLocation,
			"Expected type, got %s",
			ToString(token_type, token_string, token_codepoint)
		),
			nil
	end
end

-- subexpr -> (asexp | unop subexpr) { binop subexpr }
-- where `binop' is any binary operator with a priority higher than `limit'
local function parseExprImpl(limit_val: number?): Syntax.AstExpr
	local limit: number = limit_val or 0
	local oldRecursion = recursionCounter

	-- this handles recursive calls to parseSubExpr/parseExpr
	incrementRecursionCounter("expression")

	local startLine, startColumn = token_start_line, token_start_col
	local startPosition: Syntax.Position? = nil
	local expr: Syntax.AstExpr? = nil

	local uop: number? = UnaryOpLookup[token_type] -- Fix: Lookup based on token type
	if not uop then
		if bitwise and token_type == 126 then
			uop = 3
		else
			uop = checkUnaryConfusables()
		end
	end

	if uop then
		local opLine, opColumn = token_start_line, token_start_col
		startPosition = vector.create(startLine, startColumn)
		nextLexeme()

		local subexpr = ParserFunctions.parseExpr(8)

		expr = {
			kind = "ExprUnary",
			location = {
				begin = startPosition,
				end_ = subexpr.location.end_,
			},
			op = uop :: number,
			expr = subexpr,
		} :: Syntax.AstExprUnary

		if storeCstData then
			expr.cstNode = {
				kind = "CstExprOp",
				opPosition = vector.create(opLine, opColumn),
			}
		end
	else
		expr = parseAssertionExprImpl()
	end

	-- expand while operators have priorities higher than `limit'
	local op: number? = lookupBinaryOperator() or checkBinaryConfusables(limit)

	-- expand while operators have priorities higher than `limit'
	while op and BinaryPriority[op][1] > limit do
		local opLine, opColumn = token_start_line, token_start_col
		if not startPosition then
			startPosition = vector.create(startLine, startColumn)
		end
		nextLexeme()

		-- read sub-expression with higher priority
		local nextExpr = ParserFunctions.parseExpr(BinaryPriority[op][2])

		expr = {
			kind = "ExprBinary",
			location = {
				begin = startPosition,
				end_ = nextExpr.location.end_,
			},
			op = op :: number,
			left = expr :: Syntax.AstExpr,
			right = nextExpr,
		} :: Syntax.AstExprBinary

		if storeCstData then
			expr.cstNode = {
				kind = "CstExprOp",
				opPosition = vector.create(opLine, opColumn),
			}
		end

		op = lookupBinaryOperator() or checkBinaryConfusables(limit)

		-- note: while the parser isn't recursive here, we're generating recursive structures of unbounded depth
		incrementRecursionCounter("expression")
	end

	recursionCounter = oldRecursion
	return expr
end

ParserFunctions.parseStat = parseStat
ParserFunctions.parseReturnType = parseReturnTypeImpl
ParserFunctions.parseSimpleType = parseSimpleTypeImpl
ParserFunctions.parseExpr = parseExprImpl

local function parseChunk(sourceText: string, parseOptions: Syntax.Options): Syntax.AstStatBlock
	options = parseOptions
	captureComments = parseOptions.captureComments == true
	storeCstData = parseOptions.storeCstData == true
	bitwise = parseOptions.bitwiseOperators == true

	buff_data = buffer.fromstring(sourceText)
	size = #sourceText

	offset = 0

	if parseOptions.parseFragment and parseOptions.parseFragment.resumePosition then
		line = parseOptions.parseFragment.resumePosition.x
		lineOffset = 0 - parseOptions.parseFragment.resumePosition.y
	else
		line = 0
		lineOffset = 0
	end

	local startColumn = 0 - lineOffset

	braceStack = {}
	braceStackSize = 0

	token_type = 0

	token_start_line = line
	token_start_col = startColumn
	token_end_line = line
	token_end_col = startColumn

	prev_start_line = line
	prev_start_col = startColumn
	prev_end_line = line
	prev_end_col = startColumn

	token_string = nil
	token_aux = nil
	token_codepoint = nil

	recursionCounter = 0

	commentLocations = EmptyArray :: { Syntax.Comment }
	hotcomments = EmptyArray :: { Syntax.HotComment }
	parseErrors = EmptyArray :: { Syntax.ParseError }
	declaredExportBindings = EmptyArray :: { [string]: Syntax.Location }
	hasModuleReturn = false
	classesWithinModule = EmptyArray :: { [string]: boolean }

	hotcommentHeader = true

	suspect_type = 0
	suspect_line = 0

	matchRecovery = table.create(320, 0)
	matchRecovery[0] = 1

	functionStack = {
		{ vararg = true, loopDepth = 0 },
	}

	if parseOptions.parseFragment then
		localStack = table.clone(parseOptions.parseFragment.localStack)
		localMap = table.clone(parseOptions.parseFragment.localMap)
	else
		localStack = {}
		localMap = {}
	end

	fillNext()
	nextLexeme()
	hotcommentHeader = false

	local localsBegin = #localStack
	local result = parseBlockNoScope()
	restoreLocals(localsBegin)

	if token_type ~= 0 then
		expectAndConsumeFail(0)
	end

	return result
end

local function tokenize(sourceText: string): { any }
	local tokens = {}
	buff_data = buffer.fromstring(sourceText)
	size = #sourceText
	offset = 0
	line = 0
	lineOffset = 0
	while true do
		lex(false)
		if next_type == 0 then
			break
		end
		local name = if next_type < 256 then string.char(next_type)
			elseif ReversedKeywords[next_type] then ReversedKeywords[next_type]
			else ToString(next_type, next_string)
		if name:sub(1, 1) == "'" then
			name = name:match("^'(.*)'$") or name
		end
		table.insert(tokens, {
			type = next_type,
			name = name,
			value = next_string,
			codepoint = next_codepoint,
			begin = vector.create(next_start_line, next_start_col),
			end_ = vector.create(next_end_line, next_end_col),
		})
	end
	return tokens
end

return {
	parse = function(source: string, options: Syntax.Options?): (boolean, Syntax.Result)
		local parseOptions = options or {} :: Syntax.Options
		local success, result = pcall(parseChunk, source, parseOptions)
		if not success and #parseErrors == 0 then
			parseErrors = { { message = tostring(result) } }
		end
		local root = if success then result else nil
		local lines = if success
			then token_end_line + if size > 0 and buffer.readu8(buff_data, size - 1) ~= 10 then 1 else 0
			else 0

		return success and #parseErrors == 0,
			{
				root = if success then root else nil,
				lines = lines,
				commentLocations = commentLocations,
				hotcomments = hotcomments,
				errors = parseErrors,
			}
	end,

	BraceType = BraceType,
	QuoteStyle = QuoteStyle,

	UnaryOp = {
		Not = 0,
		Minus = 1,
		Len = 2,
		BitNot = 3,
	},

	BinaryOp = BinaryOp,
	CstQuotes = CstQuotes,
	tokenize = tokenize,
}
