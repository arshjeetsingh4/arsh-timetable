import { timingSafeEqual } from "crypto";

export function sameSecret(given: string | null | undefined): boolean {
  const real = process.env.APP_TOKEN;
  if (!real || !given) return false;
  const a = Buffer.from(given), b = Buffer.from(real);
  return a.length === b.length && timingSafeEqual(a, b);
}

/** Returns an error response when the request does not carry the app key, otherwise null. */
export function requireKey(req: Request): Response | null {
  if (!process.env.APP_TOKEN) return Response.json({ error: "APP_TOKEN is not set on the server." }, { status: 500 });
  const h = req.headers.get("authorization") || "";
  const given = h.startsWith("Bearer ") ? h.slice(7) : null;
  return sameSecret(given) ? null : Response.json({ error: "Wrong or missing app key." }, { status: 401 });
}
