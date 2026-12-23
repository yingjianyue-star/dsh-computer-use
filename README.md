# dsh-computer-use · DSH 电脑操作技能（Windows）

把「大肥鱼 · DSH 分享包」里的**电脑操作**单独拆出来的 DSH 插件：**只含 17 个桌面工具**，
不带人格、记忆、状态那些东西。装着就能让 DSH 里的模型看屏幕、点鼠标、打字、开程序。

> ⚠️ 装了这个插件，模型就能操作你的鼠标键盘和屏幕。请只在你自己信任的环境里用，
> 不要在挂着重要账号/文件的桌面上让它乱点；危险操作（删除、卸载、改系统设置）先确认。

## 权限边界（重要）

- **默认不带管理员权限**：本插件只调用普通权限的桌面 API（鼠标、键盘、截图、普通启动程序），**不会请求 UAC、不会提权、没有管理员工具**（没有管理员启动程序、启停虚拟网卡这一类）。
- 如果某个软件要求管理员权限，本插件**弄不了**——这是有意的。不要为了它把 DSH 整个用管理员身份运行，除非你自己明确愿意（那样插件会继承 DSH 的权限）。
- 以普通用户身份运行 DSH 时，插件权限 = 当前用户权限：只能动这个用户能动的窗口和程序。
- 全程本机执行，**不联网、不上传任何数据**；截图存在 `%TEMP%\computer-use-shots\`（可自行清理）。
- 建议只在你自己信任的环境里用；涉及删除、卸载、改系统设置的操作，先确认再让它做。

## 它有什么

| 类别 | 工具 |
|---|---|
| 看屏幕 | `dafeiyu_screen`（截图）、`dafeiyu_see`（截图喂给模型→画面+坐标）、`dafeiyu_look`（前台窗口控件树） |
| 鼠标 | `dafeiyu_click_text`（按名字点）、`dafeiyu_click`、`dafeiyu_move`、`dafeiyu_drag`、`dafeiyu_scroll` |
| 键盘 | `dafeiyu_type`（剪贴板粘贴，支持中文）、`dafeiyu_key`（白名单组合键） |
| 窗口 | `dafeiyu_windows`、`dafeiyu_focus`、`dafeiyu_launch`、`dafeiyu_open_url` |
| 其他 | `dafeiyu_volume`、`dafeiyu_lock`、`dafeiyu_find_files` |

**仅支持 Windows**（Win32 API + UIAutomation + PowerShell，系统自带，无需装别的东西；`dafeiyu_look` 需要 `uiautomation` 的 Python 侧支持由 `desktop.ps1` 内的 C# 完成，无额外依赖）。

> 注：`dafeiyu_see` 需要 DSH 的模型支持图片输入（DeepSeek 支持）；如果拿不到视觉服务，它会退回返回
> 截图路径，让模型用 `read_image` 自己看。

## 安装

要求：DeepSeek Harness（DSH）桌面端、Node >= 20、Windows 10/11。

**方式一：用 dsh 命令（推荐）**

```sh
dsh plugin --profile desktop add "C:\path\to\dsh-computer-use-1.0.0.tgz"
```

（profile 用你平时聊天的那个，常见是 `desktop` / `web`。）然后重启 DSH。

**方式二：解压文件夹手动放**

1. 把 `dsh-computer-use/` 目录放进 `%USERPROFILE%\.dsh\plugins\dsh-computer-use\`
2. 在 profile 的 `package.json`（`%USERPROFILE%\.dsh\profiles\desktop\package.json`）里：
   - `dependencies` 加 `"dsh-computer-use": "link:C:/Users/你的用户名/.dsh/plugins/dsh-computer-use"`
   - `dsh.profile.bundles` 里加 `"dsh-computer-use"`
3. 指向 profile 的 `node_modules` 建个 junction 或跑一次 pnpm install
4. 重启 DSH

装好之后，系统提示词里会出现一段「电脑操作（Windows，dsh-computer-use）」，模型就能调用这 17 个工具。
可以用 `dsh web --dump-config` / 插件列表确认出现 `computer-use`。

## 实现

```
dsh-computer-use/
├─ index.js          插件入口：注册 17 个工具 + 使用说明注入
├─ desktop.ps1       PowerShell 后端（Win32 + UI Automation；截图/鼠标/键盘/窗口…）
├─ lib/desktop.mjs   用子进程调用 desktop.ps1，解析 JSON 返回
├─ cordis.patch.yml  DSH bundle 挂载声明（id: computer-use）
└─ package.json
```

- 所有动作都在本机执行，**不联网、不上传任何数据**。
- 截图存在 `%TEMP%\dafeiyu-shots\`（可自行清理）。
- 工具返回 JSON：`{ok: true, ...}` 或 `{ok: false, error: "..."}`。

## 从哪来的 / 许可

从 `大肥鱼 · DSH 分享包` 中 `dsh-dafeiyu` 的 desktop 部分拆出，独立成插件；
MIT License。
