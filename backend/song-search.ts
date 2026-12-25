// Song search for Song swap. Only looks up public song names and preview clips.
const H = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "apikey, authorization, content-type", "Content-Type": "application/json", "Cache-Control": "public, max-age=3600" };
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: H });
  const q = (new URL(req.url).searchParams.get("q") || "").trim().slice(0, 200);
  if (!q) return new Response('{"results":[]}', { headers: H });
  try {
    const r = await fetch(`https://itunes.apple.com/search?media=music&entity=song&limit=8&term=${encodeURIComponent(q)}`, { signal: AbortSignal.timeout(6000) });
    if (!r.ok) throw new Error(String(r.status));
    const d = await r.json();
    const results = (d.results || []).map((x: Record<string, unknown>) => ({ trackId: x.trackId, trackName: x.trackName, artistName: x.artistName, previewUrl: x.previewUrl, trackViewUrl: x.trackViewUrl, artworkUrl100: x.artworkUrl100 }));
    return new Response(JSON.stringify({ results }), { headers: H });
  } catch {
    return new Response('{"error":"unavailable"}', { status: 502, headers: { ...H, "Cache-Control": "no-store" } });
  }
});
