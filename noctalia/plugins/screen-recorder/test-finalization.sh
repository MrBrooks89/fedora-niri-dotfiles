#!/usr/bin/env bash
set -euo pipefail

plugin_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
program="$(mktemp --suffix=.luau)"
trap 'rm -f -- "$program"' EXIT

cat >"$program" <<'LUAU'
local fixture = {
    activePath = nil,
    loadedPath = nil,
    ready = false,
    states = {},
    notifications = {},
    errors = {},
    starts = 0,
    stops = 0,
    fileChecks = 0,
    probeAvailable = true,
    launchAvailable = true,
    signalMatches = true,
    completed = false,
    existingPath = nil,
    markerWritable = true,
}
local config = {
    directory = "/recordings",
    video_source = "focused",
    filename_pattern = "fixture",
    video_codec = "h264",
    video_bitrate_mode = "vbr",
    video_quality = "high",
    frame_rate = 60,
    frame_rate_mode = "cfr",
    color_range = "limited",
    audio_source = "none",
    resolution = "original",
    post_save_script = "",
}
local noctalia = {
    setUpdateInterval = function() end,
    getenv = function() return nil end,
    expandPath = function(path) return path end,
    mkdirAll = function() return true end,
    getConfig = function(key) return config[key] end,
    focusedOutputName = function() return "test-output" end,
    tr = function(key) return key end,
    log = function() end,
    readFile = function(path)
        if path == fixture.marker then return if fixture.completed then "done" else "pending" end
        return nil
    end,
    writeFile = function(path, content)
        assert(content == "pending", "invalid completion marker initialization")
        fixture.marker = path
        return fixture.markerWritable
    end,
    commandExists = function(name) return name == "gpu-screen-recorder" end,
    formatTime = function() return tostring(fixture.starts + 1) end,
    nowMs = function() return 42 end,
    fileExists = function(path)
        return path == fixture.existingPath
    end,
    removeFile = function(path)
        assert(path == fixture.marker, "removed an unexpected file")
        fixture.completed = false
    end,
    state = {
        watch = function() end,
        set = function(key, value)
            if key == "status" then table.insert(fixture.states, value.state) end
        end,
    },
    processMatches = function(callback, executable, token)
        if not fixture.probeAvailable then return false end
        callback(executable == "gpu-screen-recorder" and fixture.activePath ~= nil
            and (token == " -w " or token == " -o " or token == fixture.activePath))
        return true
    end,
    runAsync = function(command, callback)
        if command:find("kill -s INT", 1, true) then
            if not fixture.launchAvailable then return false end
            assert(not command:find("kill -s KILL", 1, true), "explicit stop killed the encoder")
            assert(command:find(fixture.loadedPath, 1, true), "stop did not target the active recording")
            if fixture.signalMatches then fixture.stops += 1 end
            if callback then callback({ exitCode = if fixture.signalMatches then 0 else 1 }) end
        elseif command:find("-o", 1, true) then
            fixture.starts += 1
            fixture.loadedPath = command:match("-o '([^']+)'")
            local marker = command:match("printf done > '([^']+)'$")
            assert(fixture.loadedPath and marker == fixture.marker, "launch did not bind the output and completion marker")
        elseif callback then
            callback({ exitCode = if fixture.ready then 0 else 1 })
        end
        return true
    end,
    fileInfo = function(path)
        assert(path == fixture.loadedPath, "verified the wrong capture")
        fixture.fileChecks += 1
        return if fixture.ready then { size = 100, isDir = false } else nil
    end,
    notify = function(title, path)
        if title == "notify.recording-saved" then table.insert(fixture.notifications, path) end
    end,
    notifyError = function(title) table.insert(fixture.errors, title) end,
}
LUAU

cat "$plugin_dir/recorder_service.luau" >>"$program"

cat >>"$program" <<'LUAU'
local function ticks(count)
    for _ = 1, count do update() end
end

local function status()
    return fixture.states[#fixture.states]
end

ticks(1)
onIpc("start")
fixture.activePath = fixture.loadedPath
ticks(16)
assert(status() == "recording", "fixture never started a recording")
fixture.ready = true
onIpc("stop")
assert(status() == "stopping", "stop did not publish stopping")
onIpc("start")
onIpc("toggle")
onIpc("pause-toggle")
onIpc("stop")
ticks(32)
assert(status() == "stopping" and fixture.starts == 1 and fixture.stops == 1)
assert(#fixture.notifications == 0 and fixture.fileChecks == 0, "reported a save before the encoder exited")
onExit()
assert(fixture.stops == 1, "plugin teardown interrupted a recording that was already stopping")

fixture.activePath = nil
fixture.probeAvailable = false
ticks(8)
assert(status() == "stopping", "a failed process probe was treated as process exit")
fixture.completed = true
fixture.probeAvailable = true
ticks(24)
assert(status() == "idle", "finished capture did not release the controls")
assert(#fixture.notifications == 1 and fixture.notifications[1] == "/recordings/1.mp4")

fixture.ready = false
fixture.existingPath = "/recordings/2.mp4"
onIpc("start")
assert(fixture.starts == 2 and status() == "pending", "could not start after completion")
assert(fixture.loadedPath ~= fixture.existingPath, "launch reused an existing recording path")
onIpc("stop")
assert(status() == "stopping" and fixture.stops == 1, "signaled a process before it existed")
ticks(16)
assert(status() == "stopping", "released controls before the delayed launcher produced its child")
fixture.activePath = fixture.loadedPath
fixture.launchAvailable = false
ticks(8)
assert(fixture.stops == 1 and status() == "stopping", "failed signal queue changed recording state")
fixture.launchAvailable = true
fixture.signalMatches = false
ticks(8)
assert(fixture.stops == 1 and status() == "stopping", "a signal with no target released the controls")
fixture.signalMatches = true
ticks(8)
assert(fixture.stops == 2 and status() == "stopping", "did not stop a recording that launched late")
fixture.activePath = nil
fixture.completed = true
ticks(16)
assert(status() == "idle" and #fixture.notifications == 1, "cancelled capture was reported saved")
fixture.markerWritable = false
onIpc("start")
assert(fixture.starts == 2 and status() == "idle", "unwritable marker stranded recording startup")
assert(#fixture.errors == 1, "unwritable marker did not report launch failure")
print("Recorder finalization tests passed")
LUAU

"${LUAU_BIN:-luau}" "$program"
