import { getTicks, setTick } from "@/lib/db";
import { plan, isDate } from "@/lib/plan";
import { requireKey } from "@/lib/auth";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  const denied = requireKey(req);
  if (denied) return denied;
  const u = new URL(req.url);
  const from = u.searchParams.get("from") || plan.days[0].date;
  const to = u.searchParams.get("to") || plan.days[plan.days.length - 1].date;
  if (!isDate(from) || !isDate(to)) return Response.json({ error: "from and to must be YYYY-MM-DD" }, { status: 400 });
  try {
    return Response.json({ ticks: await getTicks(from, to) });
  } catch (e) {
    return Response.json({ error: (e as Error).message }, { status: 500 });
  }
}

export async function POST(req: Request) {
  const denied = requireKey(req);
  if (denied) return denied;
  let body: { date?: unknown; start?: unknown; done?: unknown };
  try { body = await req.json(); } catch { return Response.json({ error: "Body must be JSON" }, { status: 400 }); }
  const { date, start, done } = body;
  if (!isDate(date) || !Number.isInteger(start) || (start as number) < -1 || (start as number) >= 1440 || typeof done !== "boolean")
    return Response.json({ error: "Send { date: 'YYYY-MM-DD', start: minutes since midnight (or -1 for the alternative plan), done: true|false }" }, { status: 400 });
  try {
    return Response.json({ tick: await setTick(date, start as number, done) });
  } catch (e) {
    return Response.json({ error: (e as Error).message }, { status: 500 });
  }
}
