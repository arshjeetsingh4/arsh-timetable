import { neon } from "@neondatabase/serverless";

export type Tick = { date: string; start: number; done: boolean; updatedAt: string };

// Local testing only: MEMORY_DB=1 keeps ticks in memory when no database is connected.
const mem = new Map<string, Tick>();
const useMem = () => !process.env.DATABASE_URL && !process.env.POSTGRES_URL && process.env.MEMORY_DB === "1";

function client() {
  const url = process.env.DATABASE_URL || process.env.POSTGRES_URL;
  if (!url) throw new Error("No database is connected. Add Neon to this Vercel project.");
  return neon(url);
}

let ready: Promise<void> | null = null;
function ensureTable() {
  if (!ready) {
    const sql = client();
    ready = sql`CREATE TABLE IF NOT EXISTS ticks (
      date text NOT NULL,
      start integer NOT NULL,
      done boolean NOT NULL DEFAULT true,
      updated_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (date, start)
    )`.then(() => undefined);
    ready.catch(() => { ready = null; });
  }
  return ready;
}

const row = (r: Record<string, unknown>): Tick => ({
  date: String(r.date), start: Number(r.start), done: Boolean(r.done),
  updatedAt: new Date(r.updated_at as string).toISOString(),
});

export async function getTicks(from: string, to: string): Promise<Tick[]> {
  if (useMem()) return [...mem.values()].filter((t) => t.date >= from && t.date <= to);
  await ensureTable();
  const sql = client();
  const rows = await sql`SELECT date, start, done, updated_at FROM ticks WHERE date >= ${from} AND date <= ${to} ORDER BY date, start`;
  return (rows as Record<string, unknown>[]).map(row);
}

export async function setTick(date: string, start: number, done: boolean): Promise<Tick> {
  if (useMem()) { const t = { date, start, done, updatedAt: new Date().toISOString() }; mem.set(`${date}|${start}`, t); return t; }
  await ensureTable();
  const sql = client();
  const rows = await sql`INSERT INTO ticks (date, start, done, updated_at) VALUES (${date}, ${start}, ${done}, now())
    ON CONFLICT (date, start) DO UPDATE SET done = EXCLUDED.done, updated_at = now()
    RETURNING date, start, done, updated_at`;
  return row((rows as Record<string, unknown>[])[0]);
}
