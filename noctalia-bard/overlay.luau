--!nonstrict
-- 歌词浮层（[[panel]]）：默认屏幕顶部居中，位于 layer-shell 的 Top 层（在普通窗口之上）。
--
-- 与桌面部件共用 lib/render.luau 和同一份 noctalia.state("status") 数据，区别只在放置方式：
-- 面板尺寸由清单写死（宿主拥有，运行期不能改），位置/层/是否贴边由宿主注入的设置控制，
-- 用户在 设置 → 插件 里就能改（position / layer / open_near_click）。
--
-- 开关方式：
--   * 播放开始时由 stream 服务自动打开（设置 overlay_auto_show 可关）
--   * noctalia msg panel-toggle wind_mask/bard:overlay
--   * 播放结束后本脚本自己 panel.close()，不留空气浮层

local view = require("./lib/render.luau")

-- 必须与 plugin.toml 中 [[panel]] 的 width 保持一致（面板尺寸不可运行时修改）。
local PANEL_WIDTH = 720
local PADDING = 16
local GAP = 6
local RADIUS = 14

-- 本面板的设置（plugin.toml 的 [[panel.setting]]）。
local fontSize = math.floor(tonumber(noctalia.getConfig("font_size")) or 28)
local altFontSize = math.floor(tonumber(noctalia.getConfig("alt_font_size")) or 18)
local maxLines = math.floor(tonumber(noctalia.getConfig("max_lines")) or 2)
local showAlt = noctalia.getConfig("show_alt") ~= false
local showBackground = noctalia.getConfig("show_background") ~= false
local fillOpacity = tonumber(noctalia.getConfig("fill_opacity")) or 30
local borderOpacity = tonumber(noctalia.getConfig("border_opacity")) or 20
local alignment = noctalia.getConfig("alignment") or "center"

local isOpen = false
local status = noctalia.state.get("status") or view.default_status

-- 面板只在"有内容"（正在播放，或数据流出错需要提示）时保留。
local function keepOpen(value)
  return view.playing(value) or (value.missing or "") ~= "" or (value.error or "") ~= ""
end

local function render()
  if not isOpen then
    return
  end

  panel.render(view.tree({
    status = status,
    textWidth = math.max(80, PANEL_WIDTH - PADDING * 2),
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
    -- 面板高度是固定的，内容纵向居中；空闲时给一行占位而不是空白。
    justify = "center",
    placeholder = noctalia.tr("ui.no_player"),
  }))
end

noctalia.state.watch("status", function(value)
  if type(value) ~= "table" then
    return
  end
  local wasKeeping = keepOpen(status)
  status = value
  -- 播放结束就自动收起；手动在空闲时打开的面板则保留（显示"未在播放"）。
  if wasKeeping and not keepOpen(status) then
    panel.close()
    return
  end
  render()
end)

function onOpen(_context)
  isOpen = true
  render()
end

function onClose()
  isOpen = false
end
