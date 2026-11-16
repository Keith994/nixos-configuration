/**
 * 人民币费用（footer 多挂一段 ¥）
 *
 * pi 的模型价目表（schemas/models.schema.json）和内置 footer 都是美元，没有货币设置项，
 * 所以这里只做「换算后额外显示一段」，不动内置的 $ 行 —— 用 setFooter 整体替换要自己
 * 重画对齐、宽度截断和主题色，代价太大而收益只是少一段文字。
 *
 * 汇率来自 ~/.local/bin/cny-rate（DeepSeek 双币价目表隐含的 USD→CNY，每天 09:00 后
 * 刷新一次），和 claude 状态栏共用同一份缓存，两边口径一致。
 */
import type { AssistantMessage } from "@earendil-works/pi-ai";
import type { ExtensionAPI, ExtensionContext } from "@earendil-works/pi-coding-agent";
import { execFileSync } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";

const FALLBACK_RATE = 6.75;

function loadRate(): number {
  try {
    const out = execFileSync(join(homedir(), ".local/bin/cny-rate"), {
      encoding: "utf8",
      timeout: 3000,
    }).trim();
    const rate = Number.parseFloat(out);
    return Number.isFinite(rate) && rate > 1 && rate < 20 ? rate : FALLBACK_RATE;
  } catch {
    return FALLBACK_RATE;
  }
}

function totalCostUsd(ctx: ExtensionContext): number {
  let cost = 0;
  for (const entry of ctx.sessionManager.getBranch()) {
    if (entry.type !== "message" || entry.message.role !== "assistant") continue;
    cost += (entry.message as AssistantMessage).usage?.cost?.total ?? 0;
  }
  return cost;
}

function formatCny(costUsd: number, rate: number): string | undefined {
  const cny = costUsd * rate;
  if (!(cny > 0)) return undefined;
  return cny >= 0.01 ? `¥${cny.toFixed(2)}` : `¥${cny.toFixed(3)}`;
}

export default function (pi: ExtensionAPI) {
  // 汇率一天只变一次，会话里缓存住即可；/reload 会重建扩展，自然重新读
  let rate: number | undefined;

  const update = (ctx: ExtensionContext) => {
    rate ??= loadRate();
    ctx.ui.setStatus("cny", formatCny(totalCostUsd(ctx), rate));
  };

  pi.on("session_start", (_event, ctx) => update(ctx));
  // turn_end 在助手消息落盘之后、重试/压缩之前触发，费用变化都发生在这里
  pi.on("turn_end", (_event, ctx) => update(ctx));
  pi.on("agent_settled", (_event, ctx) => update(ctx));
}
