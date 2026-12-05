export const metadata = { title: "Arsh's Timetable" };
export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (<html lang="en"><body style={{ margin: 0, fontFamily: "system-ui, sans-serif", background: "#0f1115", color: "#eceef2" }}>{children}</body></html>);
}
