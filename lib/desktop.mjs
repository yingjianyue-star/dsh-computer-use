import { spawn } from 'node:child_process'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const PS1 = join(dirname(fileURLToPath(import.meta.url)), '..', 'desktop.ps1')

/** 调 desktop.ps1 的一个动作，返回 {ok,...}。Windows 以外直接返回错误。 */
export function runDesktop(action, params = {}) {
  if (process.platform !== 'win32') {
    return Promise.resolve({ ok: false, error: '电脑操作只在 Windows 上能用' })
  }
  return new Promise((resolve) => {
    const args = ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', PS1, '-Action', action]
    for (const [k, v] of Object.entries(params)) {
      if (v === undefined || v === null) continue
      args.push(`-${k}`, String(v))
    }
    let out = ''
    let err = ''
    let child
    try {
      child = spawn('powershell.exe', args, { windowsHide: true })
    } catch (e) {
      resolve({ ok: false, error: String(e?.message || e) })
      return
    }
    const timer = setTimeout(() => {
      try { child.kill() } catch { /* ignore */ }
      resolve({ ok: false, error: 'desktop.ps1 超时（25 秒）' })
    }, 25000)
    child.stdout.on('data', (d) => { out += d.toString('utf8') })
    child.stderr.on('data', (d) => { err += d.toString('utf8') })
    child.on('close', () => {
      clearTimeout(timer)
      const lines = out.split(/\r?\n/).map((x) => x.trim()).filter(Boolean)
      const last = lines[lines.length - 1] || ''
      try {
        resolve(JSON.parse(last))
      } catch {
        resolve({ ok: false, error: (err || out || '没有输出').slice(0, 400) })
      }
    })
    child.on('error', (e) => {
      clearTimeout(timer)
      resolve({ ok: false, error: String(e?.message || e) })
    })
  })
}
