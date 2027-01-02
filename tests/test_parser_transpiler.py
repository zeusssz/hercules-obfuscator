import os
import shutil
import subprocess
import unittest

from tools.luau_to_lua import namespace_locals, transpile


LUA = os.environ.get("LUA") or shutil.which("lua5.4") or shutil.which("lua") or shutil.which("luajit")


class ParserTranspilerTests(unittest.TestCase):
    def run_lua(self, source):
        if not LUA:
            self.skipTest("Lua is not installed")
        result = subprocess.run([LUA, "-"], input=transpile(source), text=True, capture_output=True, check=True)
        return result.stdout.strip()

    def test_strips_types_without_touching_fields_or_methods(self):
        source = '''
type Alias = "a" | "b"
type Record = { field: string }
local function value(input: string): (string, boolean)
    local field: string = input
    return field, true
end
local entry = { type = "a" }
local converted = value(entry.type) :: string
local anonymous = function(input: string): string return input end
print(converted, entry.type, ("abc"):sub(2), anonymous("ok"))
'''
        self.assertEqual(self.run_lua(source), "a\ta\tbc\tok")

    def test_nested_conditions_preserve_nil_and_false(self):
        source = '''
local calls = 0
local function side()
    calls += 1
    return 3
end
local value = if false then side()
    elseif true then if false then nil else false
    else side()
local total = 2 + if true then side() else 0
local absent = if true then nil else 1
print(value, total, calls, absent == nil)
'''
        self.assertEqual(self.run_lua(source), "false\t5\t1\ttrue")

    def test_interpolation_and_compound_assignments(self):
        source = r'''
local object = { values = { 1 } }
object.values[1] += 4
object.values[1] *= 2
local text = `value: {object.values[1]}; escaped: \` \{ \}`
print(text)
'''
        self.assertEqual(self.run_lua(source), "value: 10; escaped: ` { }")

    def test_continue_and_break_target_the_correct_loop(self):
        source = '''
local count = 0
for i = 1, 4 do
    if i == 2 then
        continue
    end
    for j = 1, 2 do
        if j == 1 then break end
    end
    if i == 4 then break end
    count += i
end
local i = 0
while i < 3 do
    i += 1
    do
        if i == 2 then continue end
    end
    count += 10
end
print(count, i)
'''
        self.assertEqual(self.run_lua(source), "24\t3")

    def test_namespace_preserves_shadowed_locals_and_fields(self):
        source = '''
local value = 1
local function read(value)
    local object = { value = value }
    return object.value
end
print(value, read(2))
'''
        if not LUA:
            self.skipTest("Lua is not installed")
        transformed = namespace_locals(source)
        self.assertEqual(namespace_locals(transformed), transformed)
        self.assertIn("H.value", transformed)
        self.assertIn("object.value", transformed)
        result = subprocess.run([LUA, "-"], input=transformed, text=True, capture_output=True, check=True)
        self.assertEqual(result.stdout.strip(), "1\t2")


if __name__ == "__main__":
    unittest.main()
