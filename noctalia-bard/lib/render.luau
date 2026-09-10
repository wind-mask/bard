--!nonstrict
-- 共享渲染模块：把一帧 waybar-bard 状态 + 一组样式参数变成 ui.* 树。
--
-- 桌面部件（lyrics.luau）与面板（overlay.luau）都只是这个模块的不同"外壳"：
-- 一个自己声明宽度、常驻桌面；一个由宿主定尺寸、放在 layer-shell 顶层按需开关。
-- 模块内不读任何设置，参数由调用方（entry）解析后传入。
--
--   local view = require("./lib/render.luau")
--   panel.render(view.tree({ status = status, fontSize = 24, ... }))

local M = {}

local ALT_COLOR = "on_surface/0.70"

M.default_status = {
  text = "",
  alt = "",
  class = "no-player",
  error = "",
  missing = "",
}

-- 调色板角色 + 透明度后缀，宿主会按当前主题实时解析（例如 "surface_variant/0.30"）。
local function roleAlpha(role, percent)
  local value = tonumber(percent) or 0
  if value <= 0 then
    return nil
  end
  return string.format("%s/%.2f", role, math.min(100, value) / 100)
end

-- 是否有"正在播放"的内容（有同步歌词，或至少能显示 Artist - Title）。
function M.playing(status)
  if type(status) ~= "table" then
    return false
  end
  if status.class == "has-lyrics" then
    return true
  end
  return status.class == "no-lyrics" and status.text ~= ""
end

local function textRow(opts, key, text, size, weight, color, lines)
  return ui.label({
    key = key,
    text = text,
    fontSize = size,
    fontWeight = weight,
    color = color,
    textAlign = opts.alignment,
    maxWidth = opts.textWidth,
    maxLines = lines,
  })
end

local function errorRow(opts, text)
  return textRow(opts, "error", text, opts.altFontSize, "normal", "error", 2)
end

-- 生成根节点。opts 必填：status / textWidth / fontSize / altFontSize / maxLines /
-- showAlt / showBackground / backgroundOpacity / borderOpacity / alignment。
-- 可选：width（桌面部件显式宽度）、justify（面板竖排居中）、placeholder（空闲占位文案）、
-- visible（默认 true）。
function M.tree(opts)
  local status = type(opts.status) == "table" and opts.status or M.default_status
  local rows = {}

  local missing = status.missing or ""
  local error = status.error or ""

  if missing ~= "" then
    -- waybar-bard 不可用：无论播放器状态如何都要把问题显示出来。
    rows[#rows + 1] = errorRow(opts, missing)
  else
    if status.class == "no-lyrics" and (status.text or "") ~= "" then
      -- 正在播放但本地标签没有同步歌词：显示 "Artist - Title"。
      rows[#rows + 1] = textRow(opts, "main", status.text, opts.fontSize, "semibold", "on_surface_variant", opts.maxLines)
    elseif status.class == "has-lyrics" then
      -- 当前行时间戳还没到时 waybar-bard 会给出 "..."，保持占位以免部件忽隐忽现。
      local main = status.text ~= "" and status.text or "..."
      rows[#rows + 1] = textRow(opts, "main", main, opts.fontSize, "semibold", "on_surface", opts.maxLines)
      if opts.showAlt and (status.alt or "") ~= "" then
        rows[#rows + 1] = textRow(opts, "alt", status.alt, opts.altFontSize, "normal", ALT_COLOR, 1)
      end
    end

    if error ~= "" then
      rows[#rows + 1] = errorRow(opts, error)
    end
  end

  if #rows == 0 and opts.placeholder ~= nil then
    rows[#rows + 1] = textRow(opts, "placeholder", opts.placeholder, opts.altFontSize, "normal", "on_surface_variant", 1)
  end

  local border = roleAlpha("outline", opts.borderOpacity)
  local fill = opts.showBackground and roleAlpha("surface_variant", opts.backgroundOpacity) or nil

  local props = {
    key = "root",
    gap = opts.gap,
    padding = opts.padding,
    radius = opts.radius,
    fill = fill,
    border = border,
    borderWidth = border ~= nil and 1 or 0,
    justify = opts.justify,
    visible = opts.visible ~= false and #rows > 0,
  }
  if opts.width ~= nil then
    props.width = opts.width
  end

  return ui.column(props, rows)
end

return M
