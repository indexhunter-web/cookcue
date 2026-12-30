import crypto from 'node:crypto';
import dns from 'node:dns';
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

dns.setDefaultResultOrder('ipv4first');

const __dirname = path.dirname(fileURLToPath(import.meta.url));

function loadDotEnv(filePath) {
  if (!fs.existsSync(filePath)) return;
  const lines = fs.readFileSync(filePath, 'utf8').split(/\r?\n/);
  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line || line.startsWith('#')) continue;
    const eqIdx = line.indexOf('=');
    if (eqIdx <= 0) continue;
    const key = line.slice(0, eqIdx).trim();
    let value = line.slice(eqIdx + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    if (!(key in process.env)) {
      process.env[key] = value;
    }
  }
}

loadDotEnv(path.join(__dirname, '.env'));

const PORT = Number(process.env.PORT || 8787);
const NVIDIA_API_KEY = (process.env.NVIDIA_API_KEY || '').trim();
const FIREBASE_PROJECT_ID = (process.env.FIREBASE_PROJECT_ID || 'cookcue-4dfbd').trim();
const REQUIRE_FIREBASE_AUTH =
  String(process.env.REQUIRE_FIREBASE_AUTH || 'false').toLowerCase() === 'true';

const NVIDIA_ENDPOINT = 'https://integrate.api.nvidia.com/v1/chat/completions';
const TEXT_MODEL = 'nvidia/nemotron-3.5-lightning-30b-a3b';
const VISION_MODEL = 'nvidia/nemotron-3.5-super-vl-120b-a12b';
const MAX_BODY_BYTES = 12 * 1024 * 1024; // 12 MB for base64 grocery/bill images
const CACHE_DIR = path.join(__dirname, 'cache', 'dish-images');
const FETCH_HEADERS = {
  'User-Agent': 'CookcueApp/1.0 (https://cookcue.local)',
  Accept: 'application/json, image/*',
};

fs.mkdirSync(CACHE_DIR, { recursive: true });
const pendingDishImages = new Map();

let cachedCerts = null;
let certsExpiresAt = 0;

async function getFirebasePublicCerts() {
  if (cachedCerts && Date.now() < certsExpiresAt) {
    return cachedCerts;
  }
  const resp = await fetch(
    'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com',
  );
  if (!resp.ok) {
    throw new Error('Unable to fetch Firebase verification certificates.');
  }
  const cacheControl = resp.headers.get('cache-control') || '';
  const maxAgeMatch = /max-age=(\d+)/i.exec(cacheControl);
  const maxAgeSec = maxAgeMatch ? Number(maxAgeMatch[1]) : 3600;
  cachedCerts = await resp.json();
  certsExpiresAt = Date.now() + maxAgeSec * 1000;
  return cachedCerts;
}

function decodeBase64Url(str) {
  const padded = str.replace(/-/g, '+').replace(/_/g, '/');
  return Buffer.from(padded, 'base64');
}

async function verifyFirebaseIdToken(authHeader) {
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    throw new Error('Missing Firebase Authorization Bearer token.');
  }
  const token = authHeader.slice(7).trim();
  const parts = token.split('.');
  if (parts.length !== 3) {
    throw new Error('Invalid Firebase ID token format.');
  }

  const header = JSON.parse(decodeBase64Url(parts[0]).toString('utf8'));
  const payload = JSON.parse(decodeBase64Url(parts[1]).toString('utf8'));
  const signature = decodeBase64Url(parts[2]);

  if (header.alg !== 'RS256' || !header.kid) {
    throw new Error('Unsupported Firebase token header.');
  }

  const certs = await getFirebasePublicCerts();
  const certPem = certs[header.kid];
  if (!certPem) {
    throw new Error('Unknown Firebase signing key.');
  }

  const verifier = crypto.createVerify('RSA-SHA256');
  verifier.update(`${parts[0]}.${parts[1]}`);
  verifier.end();
  if (!verifier.verify(certPem, signature)) {
    throw new Error('Invalid Firebase token signature.');
  }

  const nowSec = Math.floor(Date.now() / 1000);
  if (payload.aud !== FIREBASE_PROJECT_ID) {
    throw new Error('Firebase token audience mismatch.');
  }
  if (payload.iss !== `https://securetoken.google.com/${FIREBASE_PROJECT_ID}`) {
    throw new Error('Firebase token issuer mismatch.');
  }
  if (!payload.sub || typeof payload.exp !== 'number' || payload.exp <= nowSec) {
    throw new Error('Firebase token expired or missing subject.');
  }
  return payload.sub;
}

function sendJson(res, statusCode, body) {
  const json = JSON.stringify(body);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
  });
  res.end(json);
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        reject(new Error('Request payload too large.'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => {
      try {
        const raw = Buffer.concat(chunks).toString('utf8');
        resolve(raw ? JSON.parse(raw) : {});
      } catch {
        reject(new Error('Invalid JSON request body.'));
      }
    });
    req.on('error', reject);
  });
}

async function callNvidiaChat({
  messages,
  temperature = 0.4,
  maxTokens = 1000,
  vision = false,
}) {
  const payload = {
    model: vision ? VISION_MODEL : TEXT_MODEL,
    messages,
    temperature,
    max_tokens: maxTokens,
    chat_template_kwargs: { enable_thinking: false },
  };

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 45000);
  try {
    const upstream = await fetch(NVIDIA_ENDPOINT, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${NVIDIA_API_KEY}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(payload),
      signal: controller.signal,
    });
    const text = await upstream.text();
    if (!upstream.ok) {
      let detail = `Upstream AI error (HTTP ${upstream.status})`;
      try {
        const parsed = JSON.parse(text);
        detail = parsed?.error?.message || parsed?.detail || detail;
      } catch {
        // Keep sanitized detail.
      }
      const err = new Error(detail);
      err.statusCode = 502;
      throw err;
    }
    const parsed = JSON.parse(text);
    const content = parsed?.choices?.[0]?.message?.content;
    if (typeof content !== 'string' || !content.trim()) {
      const err = new Error('AI service returned empty content.');
      err.statusCode = 502;
      throw err;
    }
    return content.trim();
  } finally {
    clearTimeout(timeout);
  }
}

async function handleAiChat(req, res) {
  if (!NVIDIA_API_KEY) {
    return sendJson(res, 503, {
      error: 'AI backend is not configured on the server.',
    });
  }

  if (REQUIRE_FIREBASE_AUTH) {
    try {
      await verifyFirebaseIdToken(req.headers.authorization);
    } catch (err) {
      return sendJson(res, 401, { error: err.message });
    }
  }

  let body;
  try {
    body = await readJsonBody(req);
  } catch (err) {
    return sendJson(res, 400, { error: err.message });
  }

  const messages = Array.isArray(body.messages) ? body.messages : null;
  if (!messages || messages.length === 0) {
    return sendJson(res, 400, { error: 'messages array is required.' });
  }

  const vision = Boolean(body.vision);
  const temperature =
    typeof body.temperature === 'number' ? body.temperature : 0.4;
  const maxTokens =
    typeof body.maxTokens === 'number'
      ? Math.min(Math.max(Math.round(body.maxTokens), 64), 4096)
      : 1000;

  try {
    const content = await callNvidiaChat({
      messages,
      temperature,
      maxTokens,
      vision,
    });
    return sendJson(res, 200, { content });
  } catch (err) {
    if (err?.statusCode) {
      return sendJson(res, err.statusCode, { error: err.message });
    }
    const message =
      err?.name === 'AbortError'
        ? 'AI request timed out.'
        : 'Unable to reach AI provider from backend.';
    return sendJson(res, 504, { error: message });
  }
}

function slugifyDishName(name) {
  return (
    name
      .toLowerCase()
      .replace(/[^a-z0-9]+/g, '-')
      .replace(/^-+|-+$/g, '')
      .slice(0, 80) || 'dish'
  );
}

function extractJsonObject(raw) {
  const cleaned = raw
    .replace(/^```json\s*/gm, '')
    .replace(/^```\s*/gm, '')
    .replace(/```$/gm, '')
    .trim();
  const start = cleaned.indexOf('{');
  const end = cleaned.lastIndexOf('}');
  if (start !== -1 && end > start) {
    return JSON.parse(cleaned.slice(start, end + 1));
  }
  return JSON.parse(cleaned);
}

async function resolveDishSearchTermsWithNvidia(dishName) {
  const fallback = {
    titles: [dishName],
    mealdb: dishName,
  };
  if (!NVIDIA_API_KEY) return fallback;

  try {
    const raw = await callNvidiaChat({
      temperature: 0.1,
      maxTokens: 160,
      messages: [
        {
          role: 'system',
          content:
            'You map recipe/dish names to canonical prepared-dish Wikipedia article titles and a 1-2 word cooked meal search term. Avoid raw crops or uncooked ingredient pages. Return ONLY valid JSON.',
        },
        {
          role: 'user',
          content: `Dish name: "${dishName}". Return JSON: {"titles": ["Exact Wikipedia prepared dish title 1", "Prepared dish title 2", "Cooked dish style"], "mealdb": "1-2 word cooked dish query"}. Example for "Kanda Poha": {"titles":["Pohay","Flattened rice"],"mealdb":"Poha"}. Example for "Quick Tomato Rice": {"titles":["Tomato rice","Pulao","Fried rice"],"mealdb":"Tomato rice"}. Example for "Dal Tadka": {"titles":["Dal","Dal makhani","Tarka dal"],"mealdb":"Dal"}.`,
        },
      ],
    });
    const parsed = extractJsonObject(raw);
    const titles = Array.isArray(parsed.titles)
      ? parsed.titles
          .map((t) => (typeof t === 'string' ? t.trim() : ''))
          .filter(Boolean)
      : [];
    const mealdb =
      typeof parsed.mealdb === 'string' && parsed.mealdb.trim()
        ? parsed.mealdb.trim()
        : dishName;
    return {
      titles: [...new Set([dishName, ...titles])],
      mealdb,
    };
  } catch {
    return fallback;
  }
}

async function fetchWikipediaSummaryImage(title) {
  const slug = encodeURIComponent(title.trim().replace(/\s+/g, '_'));
  try {
    const resp = await fetch(
      `https://en.wikipedia.org/api/rest_v1/page/summary/${slug}`,
      { headers: FETCH_HEADERS, signal: AbortSignal.timeout(6000) },
    );
    if (!resp.ok) return null;
    const data = await resp.json();
    const src = data?.thumbnail?.source || data?.originalimage?.source;
    if (typeof src !== 'string' || !src.startsWith('http')) return null;
    return src;
  } catch {
    return null;
  }
}

async function searchWikipediaImage(query) {
  try {
    const url =
      'https://en.wikipedia.org/w/api.php?action=query&generator=search' +
      `&gsrsearch=${encodeURIComponent(`${query} dish food`)}` +
      '&gsrlimit=4&prop=pageimages&pithumbsize=640&format=json';
    const resp = await fetch(url, {
      headers: FETCH_HEADERS,
      signal: AbortSignal.timeout(6000),
    });
    if (!resp.ok) return null;
    const data = await resp.json();
    const pages = Object.values(data?.query?.pages || {}).sort(
      (a, b) => (a.index || 99) - (b.index || 99),
    );
    for (const page of pages) {
      const src = page?.thumbnail?.source;
      if (typeof src === 'string' && src.startsWith('http')) {
        return src;
      }
    }
    return null;
  } catch {
    return null;
  }
}

async function searchMealDbImage(query) {
  try {
    const resp = await fetch(
      `https://www.themealdb.com/api/json/v1/1/search.php?s=${encodeURIComponent(
        query,
      )}`,
      { headers: FETCH_HEADERS, signal: AbortSignal.timeout(6000) },
    );
    if (!resp.ok) return null;
    const data = await resp.json();
    const thumb = data?.meals?.[0]?.strMealThumb;
    return typeof thumb === 'string' && thumb.startsWith('http') ? thumb : null;
  } catch {
    return null;
  }
}

async function downloadImageBytes(url) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 15000);
  try {
    const resp = await fetch(url, {
      headers: {
        'User-Agent': FETCH_HEADERS['User-Agent'],
        Accept: 'image/*',
      },
      signal: controller.signal,
    });
    if (!resp.ok) return null;
    const contentType = resp.headers.get('content-type') || 'image/jpeg';
    if (!contentType.startsWith('image/')) return null;
    const buffer = Buffer.from(await resp.arrayBuffer());
    if (buffer.length < 512) return null;
    return { buffer, contentType };
  } catch {
    return null;
  } finally {
    clearTimeout(timeout);
  }
}

async function getOrResolveDishImage(dishName) {
  const slug = slugifyDishName(dishName);
  const imgPath = path.join(CACHE_DIR, `${slug}.img`);
  const metaPath = path.join(CACHE_DIR, `${slug}.json`);

  if (fs.existsSync(imgPath) && fs.existsSync(metaPath)) {
    try {
      const meta = JSON.parse(fs.readFileSync(metaPath, 'utf8'));
      const buffer = fs.readFileSync(imgPath);
      return {
        buffer,
        contentType: meta.contentType || 'image/jpeg',
      };
    } catch {
      // Cache corrupt; fall through to re-fetch.
    }
  }

  if (pendingDishImages.has(slug)) {
    return pendingDishImages.get(slug);
  }

  const job = (async () => {
    const { titles, mealdb } = await resolveDishSearchTermsWithNvidia(dishName);

    const tryDownloadAndCache = async (url) => {
      if (!url) return null;
      const downloaded = await downloadImageBytes(url);
      if (!downloaded) return null;
      fs.writeFileSync(imgPath, downloaded.buffer);
      fs.writeFileSync(
        metaPath,
        JSON.stringify({
          dishName,
          sourceUrl: url,
          contentType: downloaded.contentType,
          cachedAt: new Date().toISOString(),
        }),
      );
      return downloaded;
    };

    for (const title of titles.slice(0, 4)) {
      const hit = await tryDownloadAndCache(
        await fetchWikipediaSummaryImage(title),
      );
      if (hit) return hit;
    }

    for (const title of titles.slice(0, 2)) {
      const hit = await tryDownloadAndCache(await searchWikipediaImage(title));
      if (hit) return hit;
    }

    const mealHit = await tryDownloadAndCache(await searchMealDbImage(mealdb));
    if (mealHit) return mealHit;

    return null;
  })();

  pendingDishImages.set(slug, job);
  try {
    return await job;
  } finally {
    pendingDishImages.delete(slug);
  }
}

async function handleDishImage(req, res, parsedUrl) {
  const name = (parsedUrl.searchParams.get('name') || '').trim();
  if (!name) {
    return sendJson(res, 400, { error: 'name query parameter is required.' });
  }

  const result = await getOrResolveDishImage(name);
  if (!result) {
    return sendJson(res, 404, { error: `No image found for "${name}".` });
  }

  res.writeHead(200, {
    'Content-Type': result.contentType,
    'Content-Length': result.buffer.length,
    'Cache-Control': 'public, max-age=604800',
    'Access-Control-Allow-Origin': '*',
  });
  res.end(result.buffer);
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    return sendJson(res, 204, {});
  }

  const parsedUrl = new URL(req.url || '/', `http://localhost:${PORT}`);
  const urlPath = parsedUrl.pathname;

  if (req.method === 'GET' && urlPath === '/health') {
    return sendJson(res, 200, {
      status: 'ok',
      aiReady: Boolean(NVIDIA_API_KEY),
    });
  }

  if (req.method === 'POST' && urlPath === '/api/ai/chat') {
    return handleAiChat(req, res);
  }

  if (req.method === 'GET' && urlPath === '/api/ai/dish-image') {
    return handleDishImage(req, res, parsedUrl);
  }

  return sendJson(res, 404, { error: 'Not found' });
});

server.on('error', async (err) => {
  if (err && err.code === 'EADDRINUSE') {
    try {
      const resp = await fetch(`http://127.0.0.1:${PORT}/health`, {
        signal: AbortSignal.timeout(1500),
      });
      if (resp.ok) {
        const data = await resp.json();
        if (data && data.status === 'ok') {
          console.log(
            `Cookcue AI backend is already running on http://0.0.0.0:${PORT} (aiReady=${Boolean(
              data.aiReady,
            )}).`,
          );
          process.exit(0);
        }
      }
    } catch {
      // Fall through to occupied-port error.
    }
    console.error(
      `Port ${PORT} is already in use by another process. Free port ${PORT} or set PORT=<another_port> in backend/.env.`,
    );
    process.exit(1);
  }
  console.error('Server error:', err);
  process.exit(1);
});

server.listen(PORT, '0.0.0.0', () => {
  console.log(
    `Cookcue AI backend listening on http://0.0.0.0:${PORT} (aiReady=${Boolean(
      NVIDIA_API_KEY,
    )})`,
  );
});
