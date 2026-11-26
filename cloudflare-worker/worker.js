export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    // Tangani preflight CORS untuk request dari aplikasi mobile/web
    if (request.method === "OPTIONS") {
      return new Response(null, {
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
          "Access-Control-Allow-Headers": "Content-Type, Authorization",
        },
      });
    }

    const corsHeaders = {
      "Access-Control-Allow-Origin": "*",
      "Content-Type": "application/json",
    };

    // 1. Endpoint API: Dipanggil oleh aplikasi Debarcode untuk memendekkan tautan
    if (url.pathname === "/api/shorten" && request.method === "POST") {
      try {
        const body = await request.json();
        const targetUrl = (body.url || "").trim();
        let slug = (body.slug || "").trim().toLowerCase();

        if (!targetUrl || !targetUrl.startsWith("http")) {
          return new Response(
            JSON.stringify({
              success: false,
              message: "Tautan tidak valid. Harus diawali http:// atau https://",
            }),
            { status: 400, headers: corsHeaders }
          );
        }

        // Jika tidak mengisi alias kustom, buat 5 huruf acak otomatis
        if (!slug) {
          slug = Math.random().toString(36).substring(2, 7);
        } else {
          // Hanya izinkan huruf, angka, strip, dan garis bawah
          slug = slug.replace(/[^a-z0-9_-]/g, "");
          if (slug.length < 2) {
            return new Response(
              JSON.stringify({
                success: false,
                message: "Nama kustom minimal terdiri dari 2 karakter.",
              }),
              { status: 400, headers: corsHeaders }
            );
          }
        }

        // Simpan pasangan slug -> targetUrl ke Cloudflare KV
        await env.LINKS.put(slug, targetUrl);

        const shortUrl = `${url.origin}/${slug}`;
        return new Response(
          JSON.stringify({
            success: true,
            shortUrl: shortUrl,
            slug: slug,
            originalUrl: targetUrl,
          }),
          { status: 200, headers: corsHeaders }
        );
      } catch (err) {
        return new Response(
          JSON.stringify({ success: false, message: err.message }),
          { status: 500, headers: corsHeaders }
        );
      }
    }

    // 2. Redirect Handler: Saat orang membuka https://domain-kamu.workers.dev/nama-kustom
    const slug = url.pathname.slice(1);
    if (!slug) {
      return new Response(
        "Debarcode Link Engine aktif dan berjalan normal.",
        { headers: { "Content-Type": "text/plain; charset=utf-8" } }
      );
    }

    // Ambil tautan asli dari database Cloudflare KV
    const target = await env.LINKS.get(slug);
    if (target) {
      return Response.redirect(target, 302);
    }

    return new Response(
      "Tautan tidak ditemukan atau sudah tidak aktif.",
      { status: 404, headers: { "Content-Type": "text/plain; charset=utf-8" } }
    );
  },
};
