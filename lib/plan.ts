import raw from "../shared/plan.json";

export type Block = { start: string; end: string; cat: string; title: string; note: string };
export type Day = {
  date: string; weekday: string; label: string; week: string; light: boolean;
  blocks: Block[]; alt: { label: string; blocks: Block[] } | null;
};
export type Plan = { categories: Record<string, { name: string; color: string }>; days: Day[] };

export const plan = raw as Plan;
export const ALT_KEY = -1; // a tick row with start = -1 means "use the alternative plan" for that date

export const toMin = (t: string) => { const [h, m] = t.split(":").map(Number); return h * 60 + m; };
export const toHHMM = (n: number) => `${String(Math.floor(n / 60) % 24).padStart(2, "0")}:${String(n % 60).padStart(2, "0")}`;
export const pretty = (t: string) => {
  const n = toMin(t), h = Math.floor(n / 60) % 24, m = n % 60;
  return `${h % 12 || 12}:${String(m).padStart(2, "0")} ${h < 12 ? "AM" : "PM"}`;
};

export const dayFor = (date: string) => plan.days.find((d) => d.date === date) ?? null;

/** Blocks that count as tasks: everything except the overnight sleep block that starts at midnight. */
export const tasksFor = (day: Day, useAlt: boolean) =>
  ((useAlt && day.alt) ? day.alt.blocks : day.blocks).filter((b) => b.start !== "00:00");

const TZ = "America/Toronto";
export function torontoNow() {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat("en-CA", { timeZone: TZ, year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", hourCycle: "h23" })
      .formatToParts(new Date()).map((p) => [p.type, p.value])
  );
  return { date: `${parts.year}-${parts.month}-${parts.day}`, minutes: Number(parts.hour) * 60 + Number(parts.minute) };
}

export const isDate = (s: unknown): s is string => typeof s === "string" && /^\d{4}-\d{2}-\d{2}$/.test(s);
