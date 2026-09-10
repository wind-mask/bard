--!nonstrict
-- 数据流服务（[[service]]）：本插件唯一的 waybar-bard 客户端。
--
-- 桌面部件与面板都是"哑"渲染端：它们从 noctalia.state 读 "status"，不再各自拉起进程。
-- 服务负责：
--   * 用 shell 循环跑 waybar-bard（崩溃 1 秒后重启，退出码回传成一行 JSON 供提示）
--   * 把每一帧 { text, alt, class } 以及错误/缺失状态发布到 noctalia.state
--   * 播放状态从"无"切到"有内容"时，打开 overlay 面板（可在设置里关掉）
--   * 宿主销毁数据流（热重载、插件停用）时由 shell 的 trap 结束子进程
--
-- IPC：noctalia msg plugin wind_mask/bard:stream all retry

local view = require("./lib/render.luau")

local RESTART_CLASS = "__restart__"
local RETRY_DELAY_SECONDS = 1
-- panel-open 是幂等的（已打开时再调用无副作用），而 togglePanel 会在插件重载后
-- 因为拿不到 onClose 而把状态弄反，所以这里用 IPC 打开。
local OVERLAY_OPEN_CMD = "noctalia msg panel-open wind_mask/bard:overlay"

local command = noctalia.getConfig("command") or "waybar-bard"
local offsetMs = math.floor(tonumber(noctalia.getConfig("offset_ms")) or 100)
local autoShowOverlay = noctalia.getConfig("overlay_auto_show") ~= false

local streamRunning = false
local status = {
  text = "",
  alt = "",
  class = "no-player",
  error = "",
  missing = "",
}
-- 上一次"是否有正在播放的内容"，只在切换时开关面板（不跟用户的手动开关打架）。
local lastPlaying = view.playing(status)

local function publish()
  noctalia.state.set("status", status)
end

local function syncOverlay()
  if not autoShowOverlay then
    return
  end
  local playing = view.playing(status)
  if playing == lastPlaying then
    return
  end
  lastPlaying = playing
  -- 只在"不可显示 → 可显示"的切换时打开；关闭由面板自己在状态变为不可显示时
  -- 调用 panel.close()，两边都只在切换时动作，不会跟用户的手动开关打架。
  if playing then
    noctalia.runAsync(OVERLAY_OPEN_CMD)
  end
end

-- ---------------------------------------------------------------------------
-- waybar-bard 数据流
-- ---------------------------------------------------------------------------

local function shellQuote(value)
  return "'" .. (string.gsub(tostring(value), "'", "'\\''")) .. "'"
end

-- 后台运行 + wait 才能拿到退出码；trap 保证数据流被销毁时子进程一起退出。
local function buildCommand(executable)
  return table.concat({
    "child=''; trap 'if [ -n \"$child\" ]; then kill \"$child\" 2>/dev/null; fi; exit 0' TERM INT HUP; ",
    "while :; do ",
    shellQuote(executable), " --offset-ms ", tostring(offsetMs), " & child=$!; ",
    "wait \"$child\"; status=$?; child=''; ",
    "printf '{\"class\":\"", RESTART_CLASS, "\",\"code\":%s}\\n' \"$status\"; ",
    "sleep ", tostring(RETRY_DELAY_SECONDS), "; ",
    "done",
  })
end

local KNOWN_CLASSES = {
  ["hidden"] = true,
  ["no-player"] = true,
  ["paused"] = true,
  ["no-lyrics"] = true,
  ["has-lyrics"] = true,
}

local function applyFrame(decoded)
  local class = decoded.class
  if type(class) ~= "string" or not KNOWN_CLASSES[class] then
    noctalia.log("bard: 未知的输出 class: " .. tostring(class))
    class = "no-player"
  end

  status.text = type(decoded.text) == "string" and decoded.text or ""
  status.alt = type(decoded.alt) == "string" and decoded.alt or ""
  status.class = class
  status.error = ""
end

local function onLine(line)
  local trimmed = noctalia.string.trim(line)
  if trimmed == "" then
    return
  end

  local decoded = noctalia.json.decode(trimmed)
  if type(decoded) ~= "table" then
    noctalia.log("bard: 忽略无法解析的输出行: " .. trimmed)
    return
  end

  if decoded.class == RESTART_CLASS then
    -- 来自 shell 循环的自定义行：waybar-bard 进程结束了一次。
    local code = math.floor(tonumber(decoded.code) or 0)
    if code == 0 then
      noctalia.log("bard: waybar-bard 正常退出，已重启数据流")
      status.error = ""
    else
      noctalia.log("bard: waybar-bard 异常退出，退出码 " .. tostring(code))
      status.error = noctalia.tr("error.exited", { code = tostring(code) })
    end
    publish()
    return
  end

  -- 收到任何一帧正常输出都说明数据流恢复了，清掉上一次的退出提示。
  applyFrame(decoded)
  publish()
  syncOverlay()
end

local function resolveExecutable()
  local name = command
  if name:find("/") ~= nil then
    local path = noctalia.expandPath(name)
    return noctalia.fileExists(path) and path or nil
  end
  return noctalia.commandExists(name) and name or nil
end

local function start()
  if streamRunning then
    return
  end

  local executable = resolveExecutable()
  if executable == nil then
    status.missing = noctalia.tr("error.missing", { command = command })
    publish()
    return
  end

  status.missing = ""
  streamRunning = noctalia.runStream(buildCommand(executable), onLine)
  if not streamRunning then
    status.missing = noctalia.tr("error.stream_failed")
    noctalia.log("bard: runStream 启动失败: " .. tostring(executable))
  end
  publish()
end

-- `noctalia msg plugin wind_mask/bard:stream all retry`
-- 补装 waybar-bard、或数据流意外消失之后重新拉起。
function onIpc(event, _payload)
  if event == "retry" then
    status.error = ""
    if streamRunning then
      publish()
    else
      start()
    end
    return
  end
  noctalia.log("bard: 未知 IPC 事件: " .. tostring(event))
end

start()
