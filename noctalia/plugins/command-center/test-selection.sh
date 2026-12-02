#!/usr/bin/env bash
set -euo pipefail

plugin_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
test_file="$(mktemp --suffix=.luau)"
trap 'rm -f -- "$test_file"' EXIT

{
    cat <<'LUAU'
-- Stub the Noctalia host while executing the shipped panel unchanged.
local rendered, indexCallback, launched
local closes = 0
local ui = setmetatable({}, {
    __index = function(_, kind)
        return function(props, children)
            return { kind = kind, props = props, children = children or {} }
        end
    end,
})
local panel = {
    render = function(tree) rendered = tree end,
    close = function() closes += 1 end,
}
local noctalia = {
    string = { trim = function(value) return string.match(value, "^%s*(.-)%s*$") end },
    fuzzyScore = function(pattern, text)
        return string.find(text, pattern, 1, true) and 1 or nil
    end,
    pluginDir = function() return "/test-plugin" end,
    runAsync = function(argv, callback)
        if callback then
            assert(argv[1] == "/test-plugin/list-applications.sh")
            assert(indexCallback == nil, "overlapping index requests")
            indexCallback = callback
        else
            assert(launched == nil, "unexpected duplicate activation")
            launched = argv
        end
    end,
}
do
LUAU
    cat "$plugin_dir/panel.luau"
    cat <<'LUAU'
end

local function find(node, predicate)
    if predicate(node) then return node end
    for _, child in ipairs(node.children) do
        local match = find(child, predicate)
        if match then return match end
    end
end

local function input()
    return assert(find(rendered, function(node) return node.kind == "input" end)).props
end

local function selectedKey()
    local row = find(rendered, function(node)
        return node.kind == "row" and node.props.borderWidth == 1
    end)
    return row and row.props.key
end

local function app(id, title, directory)
    return table.concat({ id, title, "", "", directory .. "/" .. id }, "\t")
end

local function completeIndex(...)
    local callback = assert(indexCallback)
    indexCallback = nil
    callback({ exitCode = 0, stdout = table.concat({ ... }, "\n") })
end

local function reopen()
    onClose()
    onOpen()
end

local function expectLaunch(program, argument)
    assert(launched and launched[1] == program and launched[#launched] == argument,
        "activation must use the highlighted item")
    launched = nil
end

local alpha = app("alpha.desktop", "Portal Alpha", "/system")
local middle = app("middle.desktop", "Portal Middle", "/user")
local updatedMiddle = app("middle.desktop", "Portal Middle", "/system")
local beta = app("beta.desktop", "Portal Beta", "/system")
onOpen()
completeIndex(alpha, middle)

-- The new index inserts a preceding match and replaces a user desktop
-- override with the system entry for the same application.
reopen()
input().onChange("portal")
assert(selectedKey() == "app-alpha.desktop", "search must highlight its first match")
onKey("down", true)
assert(selectedKey() == "app-middle.desktop", "Down must move the highlight")
input().onChange("portal")
assert(selectedKey() == "app-middle.desktop", "repeated input must preserve the highlight")
completeIndex(beta, updatedMiddle, alpha)
assert(selectedKey() == "app-middle.desktop", "refresh must preserve the highlighted desktop ID")
onKey("right", true)
expectLaunch("gio", "/system/middle.desktop")

-- Dropping the highlighted result must leave a valid fallback.
reopen()
input().onChange("portal")
onKey("up", true)
assert(selectedKey() == "app-middle.desktop", "Up must wrap to the last match")
completeIndex(beta, alpha)
assert(selectedKey() == "app-alpha.desktop", "refresh must highlight a surviving result")
input().onSubmit("unmatched stale input")
expectLaunch("gio", "/system/alpha.desktop")

-- An empty refresh clears selection. Neither keyboard activation path runs
-- anything, even when the submitted input carries an older query.
reopen()
input().onChange("portal")
completeIndex()
assert(selectedKey() == nil, "empty results must clear the highlight")
local closesBefore = closes
onKey("down", true)
onKey("return", true)
input().onSubmit("screenshot")
assert(launched == nil and closes == closesBefore, "empty results must not activate or close")

input().onChange("screenshot")
assert(selectedKey() and string.find(selectedKey(), "^action%-"), "search must still find desktop actions")
onKey("return", true)
assert(launched and launched[1] == "/test-plugin/dispatch-action.sh", "highlighted action must dispatch")
print("command-center selection tests passed")
LUAU
} > "$test_file"

"${LUAU_BIN:-luau}" "$test_file"
