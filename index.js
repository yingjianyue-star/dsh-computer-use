/**
 * dsh-computer-use —— DSH 电脑操作技能（Windows）
 * ============================================================================
 * 从「大肥鱼 · DSH 分享包」里单独拆出来的电脑操作插件：只包含 17 个桌面工具，
 * 不含人格、记忆、状态等任何别的功能。任何 DSH 安装了都能直接用。
 *
 * 工具（17 个）：
 *   看屏幕   computer_screen / computer_see / computer_look
 *   鼠标     computer_click_text / computer_click / computer_move / computer_drag / computer_scroll
 *   键盘     computer_type / computer_key
 *   窗口     computer_windows / computer_focus / computer_launch / computer_open_url
 *   其他     computer_volume / computer_lock / computer_find_files
 *
 * 后端是 desktop.ps1（Win32 + UIAutomation），由 lib/desktop.mjs 用子进程调用。
 * 仅支持 Windows；需要 PowerShell（系统自带）。全程在本机执行，不联网。
 * ============================================================================
 */
import { readFileSync } from 'node:fs'
import { runDesktop } from './lib/desktop.mjs'

export const name = 'computer-use'
export const inject = ['systemPrompt', 'tools']

const TEXT_OUTPUT = {
  schema: { type: 'object', additionalProperties: true },
  render: (_args, value) => [
    { type: 'text', text: typeof value === 'string' ? value : JSON.stringify(value, null, 2) },
  ],
}

const GUIDE = `# 电脑操作（Windows，dsh-computer-use）
你有一整套操作电脑的工具，可以直接看屏幕、点鼠标、打字、切窗口、开程序。
- 看屏幕：不确定就先用 computer_see（截图喂给模型，返回画面描述和按钮坐标）；想要控件列表用 computer_look；只要截图路径用 computer_screen。
- 能按名字点的按钮/输入框优先用 computer_click_text；找不到才用 computer_click 猜坐标（坐标=原图像素，左上角原点）。
- 打字前先用 computer_focus 把目标窗口切到前台，再 computer_type / computer_key。
- 开程序用 computer_launch，开网页用 computer_open_url，查已开窗口用 computer_windows。
- 做完之后用 computer_see 或 computer_windows 确认结果，再如实汇报；没确认过不要说“弄好了”。
- 卸载、删文件、改系统设置这类危险操作：没被明确要求就别做，拿不准先问用户。`

export function apply(ctx, config = {}) {
  if (config && config.enabled === false) return
  const log = (m) => { try { ctx.logger?.info?.(`[computer-use] ${m}`) } catch { /* ignore */ } }

  const registerTool = (def) => {
    try {
      const tool = {
        name: def.name,
        description: def.description,
        parameters: def.parameters || { type: 'object', properties: {}, additionalProperties: false },
        output: TEXT_OUTPUT,
        timeoutMs: 90000,
        async execute(args) {
          try {
            return await def.execute(args && typeof args === 'object' ? args : {})
          } catch (e) {
            return { ok: false, error: String(e?.message || e) }
          }
        },
      }
      return ctx.tools.register(tool)
    } catch (e) {
      log(`注册工具 ${def.name} 失败：${e?.message || e}`)
    }
  }

  // ---------------- 电脑操作（Windows） ----------------
  const desktopTools = [
    {
      name: 'computer_screen',
      description: '截一张主屏，返回图片路径（之后可以用 read_image 看它，或直接调 computer_see 让她帮你看）。',
      parameters: { type: 'object', properties: {}, additionalProperties: false },
      async execute() {
        const r = await runDesktop('screenshot')
        if (r?.ok) return { ok: true, path: r.path, width: r.width, height: r.height }
        return r
      },
    },
    {
      name: 'computer_see',
      description: '看一眼屏幕（截图喂给模型），返回画面上有什么、按钮大概在哪。不知道点哪、想确认上一步有没有生效时先调它。',
      parameters: {
        type: 'object',
        properties: { question: { type: 'string', description: '想问什么，比如"登录按钮在哪"；留空就描述画面' } },
        additionalProperties: false,
      },
      async execute({ question }) {
        const sc = await runDesktop('screenshot')
        if (!sc?.ok) return sc
        const q = String(question || '').trim() || '描述现在屏幕上是什么窗口、在做什么'
        try {
          const att = (typeof ctx.get === 'function' ? ctx.get('attachments') : null) || ctx.attachments
          const llm = (typeof ctx.get === 'function' ? ctx.get('llm') : null) || ctx.llm
          let provider = ''
          let model = ''
          try {
            const sel = ctx.get?.('agentDefaultModel')?.currentSelection?.()
            if (sel) {
              provider = String(sel.provider || '')
              model = String(sel.model || '')
            }
          } catch { /* 拿不到就用默认 */ }
          if (!provider) provider = 'deepseek-account'
          if (!model) model = 'deepseek-flash'
          if (att?.saveImage && llm?.stream) {
            const bytes = new Uint8Array(readFileSync(sc.path))
            const ref = await att.saveImage({ data: bytes, mediaType: 'image/png', name: 'dafeiyu-screen' })
            let text = ''
            const opts = {
              provider,
              model,
              system: '你是看屏幕的助手，只输出简短中文。',
              messages: [{
                role: 'user',
                content: [
                  { type: 'image', attachment: ref },
                  { type: 'text', text: `这是电脑屏幕截图（${sc.width}x${sc.height}，像素坐标，左上角是原点）。问题：${q}。先一句话说是什么窗口/在做什么；若问按钮或输入框，给出它的中心坐标 (x,y)，最多三个。30~80 字，别解释。` },
                ],
              }],
              maxTokens: 600,
              temperature: 0.2,
            }
            for await (const ch of llm.stream(opts)) {
              if (!ch) continue
              if (ch.type === 'text-delta') text += String(ch.text || '')
              else if (ch.type === 'finish' && ch.reason?.kind === 'error') break
            }
            text = text.trim()
            if (text) return { ok: true, answer: text.slice(0, 800), screenshot: sc.path }
          }
          return {
            ok: true,
            screenshot: sc.path,
            width: sc.width,
            height: sc.height,
            note: '没拿到视觉服务：用 read_image 读这个路径自己看（原图尺寸，坐标=像素）',
          }
        } catch (e) {
          return {
            ok: true,
            screenshot: sc.path,
            note: `视觉调用失败（${String(e?.message || e).slice(0, 80)}）：用 read_image 读这个路径看`,
          }
        }
      },
    },
    {
      name: 'computer_look',
      description: '列出前台窗口里能点的控件（名字 + 坐标）；自绘界面可能列不出来，那就用 computer_see。',
      parameters: { type: 'object', properties: {}, additionalProperties: false },
      async execute() { return runDesktop('look') },
    },
    {
      name: 'computer_click_text',
      description: '按名字点一个按钮/菜单/输入框（在前台窗口里按名字找，不用猜坐标）。',
      parameters: {
        type: 'object',
        properties: { text: { type: 'string', description: '控件上的字，比如 登录 / 发送' } },
        required: ['text'],
        additionalProperties: false,
      },
      async execute({ text }) {
        const t = String(text || '').trim()
        if (!t) return { ok: false, error: '要给个名字' }
        return runDesktop('click_text', { Keyword: t })
      },
    },
    {
      name: 'computer_click',
      description: '在屏幕像素坐标处点击鼠标（能按名字点就用 computer_click_text）。',
      parameters: {
        type: 'object',
        properties: {
          x: { type: 'number', description: '横坐标' },
          y: { type: 'number', description: '纵坐标' },
          button: { type: 'string', description: 'left / right / middle' },
          times: { type: 'number', description: '点几下，1=单击 2=双击' },
        },
        required: ['x', 'y'],
        additionalProperties: false,
      },
      async execute({ x, y, button, times }) {
        return runDesktop('click', { X: Math.round(Number(x) || 0), Y: Math.round(Number(y) || 0), Button: button || 'left', Times: Math.round(Number(times) || 1) })
      },
    },
    {
      name: 'computer_move',
      description: '把鼠标移到某处（不点击）。',
      parameters: { type: 'object', properties: { x: { type: 'number' }, y: { type: 'number' } }, required: ['x', 'y'], additionalProperties: false },
      async execute({ x, y }) { return runDesktop('move', { X: Math.round(Number(x) || 0), Y: Math.round(Number(y) || 0) }) },
    },
    {
      name: 'computer_type',
      description: '在当前光标位置打字（剪贴板 + Ctrl+V，中文没问题）。',
      parameters: { type: 'object', properties: { text: { type: 'string' } }, required: ['text'], additionalProperties: false },
      async execute({ text }) { return runDesktop('type', { Text: String(text || '').slice(0, 500) }) },
    },
    {
      name: 'computer_key',
      description: '按一个键或组合键（白名单：回车/esc/tab/空格/f1-f12/ctrl+s/alt+tab/win+d 等）。',
      parameters: { type: 'object', properties: { keys: { type: 'string' } }, required: ['keys'], additionalProperties: false },
      async execute({ keys }) { return runDesktop('key', { Keys: String(keys || '') }) },
    },
    {
      name: 'computer_windows',
      description: '看看现在开着哪些窗口（标题 + PID）。',
      parameters: { type: 'object', properties: {}, additionalProperties: false },
      async execute() { return runDesktop('windows') },
    },
    {
      name: 'computer_focus',
      description: '按标题关键词把某个窗口切到前台。',
      parameters: { type: 'object', properties: { keyword: { type: 'string' } }, required: ['keyword'], additionalProperties: false },
      async execute({ keyword }) { return runDesktop('focus', { Keyword: String(keyword || '') }) },
    },
    {
      name: 'computer_launch',
      description: '按名字打开开始菜单里的程序（例如 微信 / Chrome / Steam）。',
      parameters: { type: 'object', properties: { name: { type: 'string' } }, required: ['name'], additionalProperties: false },
      async execute({ name }) { return runDesktop('launch', { Name: String(name || '') }) },
    },
    {
      name: 'computer_open_url',
      description: '用默认浏览器打开一个网址。',
      parameters: { type: 'object', properties: { url: { type: 'string' } }, required: ['url'], additionalProperties: false },
      async execute({ url }) { return runDesktop('open_url', { Url: String(url || '') }) },
    },
    {
      name: 'computer_scroll',
      description: '滚轮滚动（正数向下，负数向上）。可选先移到某个坐标再滚。',
      parameters: {
        type: 'object',
        properties: { amount: { type: 'number' }, x: { type: 'number' }, y: { type: 'number' } },
        additionalProperties: false,
      },
      async execute({ amount, x, y }) {
        return runDesktop('scroll', { Amount: Math.round(Number(amount) || 3), X: x === undefined ? -1 : Math.round(Number(x)), Y: y === undefined ? -1 : Math.round(Number(y)) })
      },
    },
    {
      name: 'computer_drag',
      description: '按住左键从 (x1,y1) 拖到 (x2,y2)。',
      parameters: {
        type: 'object',
        properties: { x1: { type: 'number' }, y1: { type: 'number' }, x2: { type: 'number' }, y2: { type: 'number' } },
        required: ['x1', 'y1', 'x2', 'y2'],
        additionalProperties: false,
      },
      async execute({ x1, y1, x2, y2 }) {
        return runDesktop('drag', { X1: Math.round(Number(x1) || 0), Y1: Math.round(Number(y1) || 0), X2: Math.round(Number(x2) || 0), Y2: Math.round(Number(y2) || 0) })
      },
    },
    {
      name: 'computer_volume',
      description: '调音量：up / down / mute。',
      parameters: { type: 'object', properties: { action: { type: 'string' } }, additionalProperties: false },
      async execute({ action }) { return runDesktop('volume', { Keyword: String(action || 'down') }) },
    },
    {
      name: 'computer_lock',
      description: '锁屏。',
      parameters: { type: 'object', properties: {}, additionalProperties: false },
      async execute() { return runDesktop('lock') },
    },
    {
      name: 'computer_find_files',
      description: '在桌面/文档/下载/图片里按文件名找文件。',
      parameters: { type: 'object', properties: { keyword: { type: 'string' } }, required: ['keyword'], additionalProperties: false },
      async execute({ keyword }) { return runDesktop('findfiles', { Keyword: String(keyword || '') }) },
    },
  ]

  try {
    for (const def of desktopTools) registerTool(def)
    log(`已注册 ${desktopTools.length} 个电脑操作工具（Windows）`)
  } catch (e) {
    log(`注册工具失败：${e?.message || e}`)
  }

  // 给模型的使用说明（systemPrompt 段；没有这个服务也不影响工具）
  try {
    const sp = ctx.systemPrompt
    if (sp && typeof sp.section === 'function') {
      const off = sp.section({ name: 'computer-use:guide', order: 60, text: GUIDE })
      if (typeof off === 'function') ctx.effect?.(off, 'computer-use guide')
      log('电脑操作使用说明已注入（systemPrompt 段 computer-use:guide）')
    }
  } catch (e) {
    log(`注入使用说明失败（不影响工具）：${e?.message || e}`)
  }
}
