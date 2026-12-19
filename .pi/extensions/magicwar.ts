// Project-local, request-only projection. Never modify stored messages, tool execution or model settings.
import type { ExtensionAPI } from '@earendil-works/pi-coding-agent';
import type { AgentMessage } from '@earendil-works/pi-agent-core';
import { relative, resolve, isAbsolute } from 'node:path';

const tag = 'magicwar.usage.v1';
const diagnostic = /error|fail|fatal|exception|traceback|warn|panic|assert|truncat|오류|실패|경고|잘림/i;

// Only consecutive identical rows. No arbitrary head/tail cuts, even on very large outputs.
function runs(text: string) {
  const lines = text.split('\n');
  const result: string[] = [];
  for (let i = 0, j: number; i < lines.length; i = j) {
    j = i + 1;
    while (j < lines.length && lines[j] === lines[i]) j++;
    if (j - i >= 5 && (j - i - 1) * lines[i].length > 100) {
      result.push(lines[i], `[MW: 직전 행 총 ${j - i}회 연속]`);
    } else result.push(...lines.slice(i, j));
  }
  return result.join('\n');
}

// Huge minified matches (e.g. map JSON) are navigation, not source reads.
// Keep every filename:line, never process compound commands, raw reads or failures.
function searchPreview(text: string, command: unknown) {
  if (typeof command !== 'string' || !/^rg\s+(?:-n|--line-number)\s/.test(command) || /[;&|<>`$#\r\n]/.test(command)) return text;
  const lines = text.split('\n');
  if (!lines.every(line => !line || /^[\w./\\-]+\.(?:json|gd|py|cpp|hpp|h|ts):\d+:/.test(line))) return text;
  let shortened = 0;
  const preview = lines.map(line => {
    if (line.length < 1200 || line.indexOf(':') > 160) return line;
    shortened++;
    return line.slice(0,280) + ' … ' + line.slice(-80);
  });
  return shortened ? preview.join('\n') + `\n[MW: 긴 검색 행 ${shortened}개 가운데만 생략. 원문은 해당 파일:행 read 또는 명령 끝 # mw-full]` : text;
}

export function project(messages: AgentMessage[]) {
  const calls = new Map<string, {key: string, command?: string}>();
  const seen = new Map<string, string>();
  let removed = 0, folded = 0;
  const output = messages.map(m => {
    if (m.role === 'assistant') {
      for (const b of m.content) {
        if (b.type === 'toolCall' && (!b.namespace || b.namespace === 'functions') && (b.name === 'read' || b.name === 'bash')) {
          calls.set(b.id, {key: JSON.stringify([b.namespace, b.name, b.arguments]), command: b.arguments?.command});
        }
      }
      return m;
    }
    if (m.role !== 'toolResult') {
      // Never refer across user prompts, system patches, summaries or unknown messages.
      calls.clear(); seen.clear(); return m;
    }
    const call = calls.get(m.toolCallId);
    if (!call || (typeof call.command === 'string' && call.command.includes('# mw-full'))) return m;
    const {key} = call;
    const previous = seen.get(key);
    seen.delete(key);
    if (m.isError || m.content.length !== 1 || m.usage || m.nestedCalls) return m;
    const block = m.content[0];
    if (block.type !== 'text' || block.textSignature || block.text.length < 1200) return m;
    const raw = block.text;
    if (m.toolName === 'bash' && diagnostic.test(raw)) return m;
    if (m.toolName !== 'read' && m.toolName !== 'bash') return m;
    let text = raw;
    seen.set(key, raw);
    if (previous === raw) {
      text = `[MW: 동일 요청의 앞선 같은 ${m.toolName} 호출 결과와 전부 일치 (${raw.length}자). 원본은 세션에 보존.]`;
    } else if (m.toolName === 'bash') text = searchPreview(runs(raw),call.command);
    if (text.length >= raw.length) return m;
    removed += raw.length - text.length; folded++;
    return { ...m, content: [{ ...block, text }] };
  });
  return { messages: output, removed, folded };
}

function empty() {
  return { requests: 0, input: 0, output: 0, cacheRead: 0, cacheWrite: 0,
    tools: 0, errors: 0, images: 0, textChars: 0, compactions: 0 };
}

export default function magicwar(pi: ExtensionAPI) {
  let enabled = true, stats = empty(), last = empty(), chars = 0, count = 0;
  const edits = new Set<string>();
  let recent: string[] = [];
  pi.on('before_agent_start', ({ systemPromptOptions: options }) => {
    if (!enabled || !options.selectedTools?.includes('bash')) return;
    options.sections ??= {};
    options.sections.magicwar = 'MagicWar 루트에서 복잡한 탐색은 python -B tools/mw.py find <심볼·맵키> [범위], 긴 로그는 log <파일>, 검사 선정·구문은 check <관련 파일들> 우선. 단순 검색은 rg -n -M 180. 후보·캐시는 원본 및 필수 검사를 대체하지 않는다.';
  });
  pi.on('tool_result', (e, ctx) => {
    if (!enabled || e.isError || (e.toolName !== 'edit' && e.toolName !== 'write')) return;
    if (typeof e.input.path !== 'string' || edits.size >= 12) return;
    const path = relative(ctx.cwd, resolve(ctx.cwd, e.input.path)).replaceAll('\\', '/');
    if (!isAbsolute(path) && /^[\w-][\w./-]{0,159}\.(gd|py|json|cpp|h|hpp|ts|md|tscn)$/.test(path)) edits.add(path);
  });
  function restore(_e: unknown, ctx: import('@earendil-works/pi-coding-agent').ExtensionContext) {
    const previous = ctx.sessionManager.getBranch().slice().reverse().find(e => e.type === 'custom' && e.customType === tag);
    const data = previous?.type === 'custom' ? previous.data as Partial<typeof last> & {projectionChars?: number, folded?: number, edits?: string[]} : undefined;
    last = { ...empty(), ...data }; stats = empty(); edits.clear(); recent = data?.edits ?? [];
    chars = data?.projectionChars ?? 0; count = data?.folded ?? 0;
    if (ctx.hasUI) ctx.ui.setStatus('mw', enabled ? 'MW 절약' : 'MW 원본');
  }
  pi.on('session_start', restore);
  pi.on('session_tree', restore);
  pi.on('context_with_system', e => {
    if (!enabled) return;
    const projection = project(e.messages);
    chars = projection.removed; count = projection.folded;
    if (count) return { messages: projection.messages };
  });
  pi.on('message_end', ({ message: m }) => {
    if (!enabled) return;
    if (m.role === 'assistant') {
      stats.requests++;
      for (const key of ['input','output','cacheRead','cacheWrite'] as const) stats[key] += m.usage?.[key] ?? 0;
    } else if (m.role === 'toolResult') {
      stats.tools++; if (m.isError) stats.errors++;
      for (const b of m.content) {
        if (b.type === 'image') stats.images++;
        else if (b.type === 'text') stats.textChars += b.text.length;
      }
    }
  });
  pi.on('session_compact', () => { if (enabled) stats.compactions++; });
  pi.on('agent_settled', (event, ctx) => {
    if (!enabled || !stats.requests) return;
    last = stats; stats = empty();
    // Session-local counters and relative edit paths, never source, commands or prompts.
    recent = [...edits]; edits.clear();
    pi.appendEntry(tag, { ...last, edits: recent, aborted: event.aborted, projectionChars: chars, folded: count });
    if (ctx.hasUI) {
      const percent = ctx.getContextUsage()?.percent;
      ctx.ui.setStatus('mw', `MW ${count ? `축약 −${chars}자` : '절약'}${percent != null && percent >= 80 ? ' · 독립 작업은 /new 권장' : ''}`);
    }
  });
  pi.registerCommand('mw', {
    description: 'MagicWar 직전 작업 사용량·최근 요청 축약량 (/mw off 또는 on)',
    handler: async (args, ctx) => {
      if (args.trim() === 'off' || args.trim() === 'on') {
        enabled = args.trim() === 'on'; chars = count = 0; stats = empty(); edits.clear();
        ctx.ui.setStatus('mw', enabled ? 'MW 절약' : 'MW 원본');
      }
      ctx.ui.notify(`MW ${enabled ? 'ON' : 'OFF'} · 직전 작업: 모델 ${last.requests}회, 입력 ${last.input}, 출력 ${last.output}, 캐시 읽기/쓰기 ${last.cacheRead}/${last.cacheWrite}, 도구 ${last.tools}회(오류 ${last.errors}), 텍스트 ${last.textChars}자, 이미지 ${last.images}, 압축 ${last.compactions}회. 최근 요청 문맥 ${count}건 ${chars}자 축소(구독 절감량 아님).${recent.length ? '\n직전 edit/write 경로(최대 12): '+recent.join(', ') : ''}`, 'info');
    },
  });
}
