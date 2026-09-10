# Bard（Noctalia 插件）

`wind_mask/bard` —— Noctalia 歌词插件，含两个可独立使用的渲染端：

| entry | 类型 | 位置 | 说明 |
| --- | --- | --- | --- |
| `stream` | `[[service]]` | 后台 | 唯一的 `waybar-bard` 客户端，把每一帧发布到 `noctalia.state` |
| `lyrics` | `[[desktop_widget]]` | 桌面（Bottom 层，窗口之下） | 桌面歌词部件，内容自适应尺寸 |
| `overlay` | `[[panel]]` | 屏幕顶部居中（Top 层，普通窗口之上） | 播放时自动出现、停止后自动收起的歌词浮层 |

数据来源与 [dms-bard](../dms-bard) 相同：`waybar-bard` 通过 MPRIS 跟踪播放器、读取本地音频标签
里的同步 LRC，并按行输出 Waybar JSON-lines；插件不做任何在线歌词请求。两个渲染端共用
`lib/render.luau`，只是"外壳"不同（一个自己声明宽度常驻桌面，一个由宿主定尺寸按需开关）。

## 安装（本地开发）

```bash
ln -sfn "$PWD/noctalia-bard" ~/.local/share/noctalia/plugins/bard
noctalia msg plugins enable wind_mask/bard
```

* 桌面部件：`noctalia msg desktop-widgets-edit` → 添加 **Bard**。
* 歌词浮层：播放音乐即自动出现（可在 设置 → 插件 里关掉「播放时自动显示浮层」），
  也可手动 `noctalia msg panel-toggle wind_mask/bard:overlay`。
* `waybar-bard` 不在 PATH 时，把插件设置里的「可执行文件」指向二进制路径
  （例如 `<repo>/bin/waybar-bard` 或 `target/release/waybar-bard`）。

开发时编辑 `.luau` 会自动热重载；改 `plugin.toml`（如新增 entry、改面板默认位置）需要
`noctalia msg plugins disable/enable wind_mask/bard` 才会生效。

## 设置

### 插件级（设置 → 插件 → Bard 齿轮，`stream` 服务使用）

| 键 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `command` | file | `waybar-bard` | PATH 中的名字，或绝对路径 / `~` 路径 |
| `offset_ms` | int | `100` | 叠加在 LRC `[offset:]` 之上的全局校准值，负数为提前显示 |
| `overlay_auto_show` | bool | `true` | 播放开始时自动打开浮层，播放结束后自动收起 |

### 桌面部件（`wind_mask/bard:lyrics`，部件设置面板里改）

| 键 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `width` | int | `480` | 歌词区域宽度（px），过长的一行在此宽度内换行 |
| `font_size` | int | `24` | 当前歌词行字号 |
| `alt_font_size` | int | `16` | 副行与状态提示字号 |
| `max_lines` | int | `2` | 当前歌词最多换行行数 |
| `show_alt` | bool | `true` | 显示翻译；没有翻译时显示下一句 |
| `show_background` | bool | `true` | 半透明背景 |
| `fill_opacity` | int | `30` | 插件自己背景卡的不透明度（%） |
| `border_opacity` | int | `20` | 边框不透明度（%），`0` 不画边框 |
| `alignment` | select | `center` | 文字对齐：居中 / 左 / 右 |

> **注意：要关掉 Noctalia 自己的桌面部件背景卡**
>
> 宿主会给每个桌面部件实例注入一张自己的圆角背景（`settings.background`，默认 `true`，颜色 `surface`、
> 不透明度 0.8、radius 12、padding 10），它**独立于插件的树**：歌词隐藏时这张卡会留在桌面上，看起来就像
> “部件没隐藏”。建议用插件自己的背景并关掉宿主卡（桌面部件编辑器的设置检查器，或直接写）：
>
> ```toml
> [desktop_widgets.widget.<id>.settings]
> background = false
> ```
>
> 关掉后隐藏歌词 = 整块区域彻底消失（实测：隐藏态下移动部件整屏差异 1461 px ≈ 0；开着时是 60644 px）。
>
> 两套“背景”不要搞混：
> * **插件卡**（本插件自己画的，跟随歌词一起显示/隐藏）：`show_background` 开关 + `fill_opacity`（0-100%，
>   改这里就是这个问题的答案）+ `border_opacity`；颜色固定用主题角色 `surface_variant`，圆角 12px、内边距 12px。
> * **宿主卡**（Noctalia 给每个桌面部件注入的）：`background` / `background_color` / `background_opacity`(0.0-1.0 float)
>   / `background_radius` / `background_padding`，都在同一个 `[desktop_widgets.widget.<id>.settings]` 里。
>   因为键名会和插件的 `background_opacity` 撞车，插件侧已经改名为 `fill_opacity`。
>
> 设置入口：桌面部件编辑器（`noctalia msg desktop-widgets-edit`）里选中部件 → 工具栏的齿轮/设置 → 设置检查器；
> 或直接写 `[desktop_widgets.widget.<id>.settings]`（写文件后别立即 config-reload，宿主会把内存里的值写回去）。

### 歌词浮层（`wind_mask/bard:overlay`，设置 → 插件 齿轮里改）

字号默认更大（`font_size` 28、`alt_font_size` 18），其余键与部件相同（没有 `width`）。

面板**尺寸由清单写死**（`plugin.toml` 里 `width = 720, height = 160`，运行期不能改、用户也改不了），
但**位置/层/是否贴边是宿主注入的设置**，可以直接改：

| 设置键 | 取值 | 说明 |
| --- | --- | --- |
| `overlay_position` | `auto` / `center` / `top_left` / `top_center` / `top_right` / `center_left` / `center_right` / `bottom_left` / `bottom_center` / `bottom_right` | 默认 `top_center`；锚点吸附的是扣掉 bar/dock 之后可用区域的边角 |
| `overlay_layer` | `top` / `overlay` | 默认 `top`（普通窗口之上、全屏之下）；`overlay` 连全屏窗口也盖住 |
| `overlay_open_near_click` | bool | 跟随触发它的 bar 部件打开（固定了 position 时无效） |

也可以在 `~/.local/state/noctalia/settings.toml` 里直接写：

```toml
[plugin_settings."wind_mask/bard"]
overlay_position = "bottom_center"
overlay_layer = "overlay"
```

面板是**单实例**（没有 output 设置，不能每屏一个），声明了 `persistent = true`：其它面板
（控制中心、启动器）打开时不会把它顶掉，且点击别处 / Esc 都不会误关（`keyboard_focus = "none"`
表示它永远不抢键盘焦点）。

## IPC

```bash
# 桌面部件显隐（每个部件实例独立；对应 DMS 版的 SIGUSR1 切换）
noctalia msg plugin wind_mask/bard:lyrics all toggle    # 或 show / hide

# 重新拉起数据流（补装 waybar-bard、或数据流意外消失后）
noctalia msg plugin wind_mask/bard:stream all retry

# 浮层开关
noctalia msg panel-toggle wind_mask/bard:overlay
noctalia msg panel-close wind_mask/bard:overlay

# 一键隐藏/恢复所有桌面部件（Noctalia 内置）
noctalia msg desktop-widgets-toggle
```

## 行为说明

- **状态映射**：`hidden` / `no-player` / `paused` 时不显示内容（部件整棵树不可见，浮层自动收起）；
  `no-lyrics` 显示 `Artist - Title`（弱化配色）；`has-lyrics` 显示当前行，副行显示翻译/罗马音，
  没有附加文本时显示下一句（与 `waybar-bard` 的 `alt` 语义一致）。
- **自动开关浮层**：只在状态"从不可显示变为可显示"时由 `stream` 服务用 `panel-open`（幂等）打开，
  只在"从可显示变为不可显示"时由浮层自己 `panel.close()` 收起。手动关掉后不会再被同一次连续播放
  重新打开；下次开始/恢复播放或换歌时会再次出现。改面板设置、重载插件也会让浮层先消失，同样要等
  下一次切换才回来（或手动 `noctalia msg panel-toggle wind_mask/bard:overlay`）——这是为了不覆盖你手动关掉的选择。
- **重启策略**：`noctalia.runStream` 只有启动结果、没有退出通知，所以命令行本身是一个 shell 循环：
  `waybar-bard` 异常退出 1 秒后自动重启，并把退出码作为一行 `{"class":"__restart__","code":N}`
  回传，两个渲染端都会在歌词下方用红色小字提示一次（收到下一帧正常输出即清除）。宿主销毁数据流
  （热重载、插件停用）时 shell 的 `trap` 会结束子进程，不会留下孤儿 `waybar-bard`。
- **所在层**：桌面部件在 Bottom 层（窗口之下，最大化的窗口会盖住它）；浮层默认在 Top 层
  （普通窗口之上），需要盖住全屏时可把 `overlay_layer` 设为 `overlay`。
- **手动隐藏**：两种方式都能用。① `killall -SIGUSR1 waybar-bard` / `pkill -USR1 -x waybar-bard`：
  `SIGUSR1` 是 *toggle*，改的是 `waybar-bard` 进程自己的输出（`hidden` 帧），Waybar 模块与 Noctalia 两个渲染端
  会一起隐藏——注意它是开关，连发两次会又显示回来；② `noctalia msg plugin wind_mask/bard:lyrics all toggle`：
  只影响桌面部件实例（对应 DMS 版的 SIGUSR1 语义，但不会连带打到 `waybar-bard` 进程）。
- **无淡入淡出**：声明式树按帧差分更新，文本直接切换；需要动画得用 `onFrameTick`，这里没做。

## 发布

提交到插件商店还需要一张 `thumbnail.webp`（16:9 预览图），本目录暂未附带。
