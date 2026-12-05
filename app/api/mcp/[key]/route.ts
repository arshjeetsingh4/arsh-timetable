// A small MCP server (Streamable HTTP, JSON responses) so Claude can read and update Arsh's ticks.
// Add it in Claude as a custom connector with the URL  https://<your-app>.vercel.app/api/mcp/<APP_TOKEN>
import { sameSecret } from "@/lib/auth";
import { getTicks, setTick, type Tick } from "@/lib/db";
import { plan, dayFor, tasksFor, toMin, pretty, torontoNow, isDate, ALT_KEY, type Day } from "@/lib/plan";

export const dynamic = "force-dynamic";

type Rpc = { jsonrpc: "2.0"; id?: string | number | null; method: string; params?: Record<string, unknown> };

const TOOLS = [
  {
    name: "get_day",
    title: "Get a day of the timetable",
    description:
      "Shows Arsh's timetable for one date (December 5 to 31, 2026; Dec 5–6 are the prep weekend, Day 1 is Dec 7) with each time block and whether he ticked it done. " +
      "Defaults to today in Toronto. For today it also marks the block happening right now.",
    inputSchema: { type: "object", properties: { date: { type: "string", description: "YYYY-MM-DD. Leave out for today." } } },
  },
  {
    name: "get_progress",
    title: "Get progress over a date range",
    description:
      "Summarises how much of the timetable Arsh completed between two dates: per day (done out of total) and per area " +
      "(Bible & prayer, CELPIP, gym, and so on) as hours done versus planned. Defaults to the start of the plan up to today.",
    inputSchema: {
      type: "object",
      properties: {
        from: { type: "string", description: "YYYY-MM-DD, default 2026-12-07" },
        to: { type: "string", description: "YYYY-MM-DD, default today" },
      },
    },
  },
  {
    name: "set_tick",
    title: "Tick or untick a block",
    description:
      "Marks one time block as done or not done, for example when Arsh says he finished the gym. " +
      "Identify the block by its date and start time (24-hour HH:MM, as shown by get_day). It syncs to his iPhone app and widgets.",
    inputSchema: {
      type: "object",
      properties: {
        date: { type: "string", description: "YYYY-MM-DD" },
        time: { type: "string", description: "Start time of the block, HH:MM 24-hour" },
        done: { type: "boolean", description: "true to tick, false to untick" },
      },
      required: ["date", "time", "done"],
    },
  },
];

const tickMap = (ticks: Tick[]) => {
  const m = new Map<string, boolean>();
  for (const t of ticks) m.set(`${t.date}|${t.start}`, t.done);
  return m;
};
const usesAlt = (m: Map<string, boolean>, d: Day) => !!d.alt && m.get(`${d.date}|${ALT_KEY}`) === true;

function dayText(d: Day, m: Map<string, boolean>, nowMin: number | null) {
  const alt = usesAlt(m, d);
  const tasks = tasksFor(d, alt);
  const done = tasks.filter((b) => m.get(`${d.date}|${toMin(b.start)}`)).length;
  const lines = [
    `${d.weekday}, ${d.date}${d.label ? ` (${d.label})` : ""}. ${d.week}.`,
    ...(d.alt ? [alt ? `Using the alternative plan: ${d.alt.label}.` : `Alternative plan available but not in use: ${d.alt.label}.`] : []),
    `${done} of ${tasks.length} blocks done.`,
    "",
    ...tasks.map((b) => {
      const s = toMin(b.start), e = toMin(b.end);
      const now = nowMin !== null && nowMin >= s && nowMin < e ? "  <- NOW" : "";
      const mark = m.get(`${d.date}|${s}`) ? "[x]" : "[ ]";
      return `${mark} ${b.start}-${b.end}  ${b.title} (${plan.categories[b.cat]?.name ?? b.cat})${b.note ? ` - ${b.note}` : ""}${now}`;
    }),
  ];
  return lines.join("\n");
}

async function callTool(name: string, args: Record<string, unknown>): Promise<{ text: string; isError?: boolean }> {
  const now = torontoNow();
  if (name === "get_day") {
    const date = isDate(args.date) ? args.date : now.date;
    const d = dayFor(date);
    if (!d) return { text: `No plan for ${date}. The plan covers ${plan.days[0].date} to ${plan.days.at(-1)!.date}.`, isError: true };
    const m = tickMap(await getTicks(date, date));
    return { text: dayText(d, m, date === now.date ? now.minutes : null) };
  }
  if (name === "get_progress") {
    const from = isDate(args.from) ? args.from : plan.days[0].date;
    const to = isDate(args.to) ? args.to : (now.date < plan.days[0].date ? plan.days[0].date : now.date);
    const days = plan.days.filter((d) => d.date >= from && d.date <= to);
    if (!days.length) return { text: `No plan days between ${from} and ${to}.`, isError: true };
    const m = tickMap(await getTicks(from, to));
    const area: Record<string, { plan: number; done: number }> = {};
    let allDone = 0, allTotal = 0;
    const perDay = days.map((d) => {
      const tasks = tasksFor(d, usesAlt(m, d));
      let n = 0;
      for (const b of tasks) {
        const mins = toMin(b.end) - toMin(b.start);
        const a = (area[b.cat] ??= { plan: 0, done: 0 });
        a.plan += mins;
        if (m.get(`${d.date}|${toMin(b.start)}`)) { a.done += mins; n++; }
      }
      allDone += n; allTotal += tasks.length;
      return `${d.date} ${d.weekday.slice(0, 3)}: ${n}/${tasks.length}${d.label ? ` (${d.label})` : ""}`;
    });
    const areas = Object.entries(area)
      .filter(([k]) => k !== "sleep" && k !== "work")
      .map(([k, v]) => `${plan.categories[k]?.name ?? k}: ${(v.done / 60).toFixed(1)} h done of ${(v.plan / 60).toFixed(1)} h planned`);
    return {
      text: [`Progress ${from} to ${to}: ${allDone} of ${allTotal} blocks done (${allTotal ? Math.round((allDone / allTotal) * 100) : 0}%).`, "", "By day:", ...perDay, "", "By area:", ...areas].join("\n"),
    };
  }
  if (name === "set_tick") {
    const { date, time, done } = args;
    if (!isDate(date) || typeof time !== "string" || !/^\d{2}:\d{2}$/.test(time) || typeof done !== "boolean")
      return { text: "Need date (YYYY-MM-DD), time (HH:MM) and done (true/false).", isError: true };
    const d = dayFor(date);
    if (!d) return { text: `No plan for ${date}.`, isError: true };
    const m = tickMap(await getTicks(date, date));
    const block = tasksFor(d, usesAlt(m, d)).find((b) => b.start === time);
    if (!block) return { text: `No block starts at ${time} on ${date}. Use get_day to see the start times.`, isError: true };
    await setTick(date, toMin(time), done);
    return { text: `${done ? "Ticked" : "Unticked"} "${block.title}" (${pretty(block.start)}) on ${d.weekday}, ${date}.` };
  }
  return { text: `Unknown tool ${name}`, isError: true };
}

async function handle(msg: Rpc): Promise<object | null> {
  const isNote = msg.id === undefined || msg.id === null;
  const ok = (result: unknown) => ({ jsonrpc: "2.0", id: msg.id, result });
  const err = (code: number, message: string) => ({ jsonrpc: "2.0", id: msg.id ?? null, error: { code, message } });
  if (isNote) return null;
  switch (msg.method) {
    case "initialize": {
      const asked = msg.params?.protocolVersion;
      return ok({
        protocolVersion: typeof asked === "string" && /^\d{4}-\d{2}-\d{2}$/.test(asked) ? asked : "2025-06-18",
        capabilities: { tools: { listChanged: false } },
        serverInfo: { name: "arsh-timetable", title: "Arsh's Timetable", version: "1.0.0" },
        instructions: "Arsh's December 2026 timetable and his ticks. Times are Toronto time. Use get_day for one date, get_progress for how he is doing, set_tick when he says he finished something.",
      });
    }
    case "ping":
      return ok({});
    case "tools/list":
      return ok({ tools: TOOLS });
    case "tools/call": {
      const name = String(msg.params?.name ?? "");
      const args = (msg.params?.arguments ?? {}) as Record<string, unknown>;
      try {
        const r = await callTool(name, args);
        return ok({ content: [{ type: "text", text: r.text }], isError: !!r.isError });
      } catch (e) {
        return ok({ content: [{ type: "text", text: `Server error: ${(e as Error).message}` }], isError: true });
      }
    }
    default:
      return err(-32601, `Method not found: ${msg.method}`);
  }
}

type Ctx = { params: Promise<{ key: string }> };

export async function POST(req: Request, ctx: Ctx) {
  const { key } = await ctx.params;
  if (!sameSecret(key)) return new Response("Not found", { status: 404 });
  let body: unknown;
  try { body = await req.json(); } catch {
    return Response.json({ jsonrpc: "2.0", id: null, error: { code: -32700, message: "Parse error" } }, { status: 400 });
  }
  const batch = Array.isArray(body);
  const msgs = (batch ? body : [body]) as Rpc[];
  const out = (await Promise.all(msgs.map(handle))).filter((x): x is object => x !== null);
  if (!out.length) return new Response(null, { status: 202 });
  return Response.json(batch ? out : out[0]);
}

export async function GET(_req: Request, ctx: Ctx) {
  const { key } = await ctx.params;
  if (!sameSecret(key)) return new Response("Not found", { status: 404 });
  return new Response("This MCP server does not open a stream. Send JSON-RPC with POST.", { status: 405, headers: { Allow: "POST" } });
}

export async function DELETE(_req: Request, ctx: Ctx) {
  return GET(_req, ctx);
}

