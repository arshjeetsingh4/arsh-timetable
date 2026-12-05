import { plan } from "@/lib/plan";
import { requireKey } from "@/lib/auth";

export const dynamic = "force-dynamic";

export async function GET(req: Request) {
  const denied = requireKey(req);
  if (denied) return denied;
  return Response.json(plan);
}
