--!nonstrict
-- 桌面歌词部件（[[desktop_widget]]，迁移自 dms-bard）。
--
-- 只负责渲染：歌词数据由同插件的 stream 服务通过 noctalia.state("status") 广播，
-- 本文件不拉起任何子进程。真正画树的是 lib/render.luau（与面板共用）。
--
--   noctalia.state.watch("status", fn)  跟随数据流刷新
--   desktopWidget.render(tree)          提交界面树（放置、尺寸、缩放由宿主负责）
--   onIpc(event, payload)               noctalia msg plugin wind_mask/bard:lyrics all toggle
--
-- 部件本身位于 layer-shell 的 Bottom 层（窗口之下），需要盖在窗口之上时用面板：
--   noctalia msg panel-toggle wind_mask/bard:overlay

local view = require("./lib/render.luau")

local PADDING = 12
local GAP = 6
local RADIUS = 12

-- 本部件的设置（plugin.toml 的 [[desktop_widget.setting]]）。
local width = math.floor(tonumber(noctalia.getConfig("width")) or 480)
local fontSize = math.floor(tonumber(noctalia.getConfig("font_size")) or 24)
local altFontSize = math.floor(tonumber(noctalia.getConfig("alt_font_size")) or 16)
local maxLines = math.floor(tonumber(noctalia.getConfig("max_lines")) or 2)
local showAlt = noctalia.getConfig("show_alt") ~= false
local showBackground = noctalia.getConfig("show_background") ~= false
local fillOpacity = tonumber(noctalia.getConfig("fill_opacity")) or 30
local borderOpacity = tonumber(noctalia.getConfig("border_opacity")) or 20
local alignment = noctalia.getConfig("alignment") or "center"

local hidden = false -- IPC 手动隐藏（对应 DMS 版的 SIGUSR1 切换）
local status = noctalia.state.get("status") or view.default_status

local function render()
  desktopWidget.render(view.tree({
    status = status,
    width = width,
    -- 显式给出换行宽度：根节点已限制宽度，宿主才会按行宽换行/省略。
    textWidth = math.max(80, width - PADDING * 2),
    fontSize = fontSize,
    altFontSize = altFontSize,
    maxLines = maxLines,
    showAlt = showAlt,
    showBackground = showBackground,
    backgroundOpacity = fillOpacity,
    borderOpacity = borderOpacity,
    alignment = alignment,
    gap = GAP,
    padding = PADDING,
    radius = RADIUS,
    -- 没有播放器 / 暂停 / 手动隐藏时整棵树不可见，桌面只留下部件占位。
    visible = not hidden,
  }))
end

noctalia.state.watch("status", function(value)
  if type(value) == "table" then
    status = value
  end
  render()
end)

-- `noctalia msg plugin wind_mask/bard:lyrics all <event>`
--   toggle / show / hide  切换本部件的显隐（各部件实例独立）
function onIpc(event, _payload)
  if event == "toggle" then
    hidden = not hidden
  elseif event == "show" then
    hidden = false
  elseif event == "hide" then
    hidden = true
  else
    noctalia.log("bard: 未知 IPC 事件: " .. tostring(event))
    return
  end

  render()
end

render()
