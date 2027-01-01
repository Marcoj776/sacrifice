'use strict';

const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const PUBLIC_DIR = path.resolve(__dirname, 'public');
const PORT = Number(process.env.PORT) || 8080;
const HOST = process.env.K_SERVICE ? '0.0.0.0' : '127.0.0.1';

const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.mjs': 'application/javascript; charset=utf-8',
  '.wasm': 'application/wasm',
  '.pck': 'application/octet-stream',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.css': 'text/css; charset=utf-8',
  '.ogg': 'audio/ogg',
  '.wav': 'audio/wav',
  '.mp3': 'audio/mpeg',
  '.webp': 'image/webp',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
};

const MANIFEST_BUFFER = Buffer.from(JSON.stringify({
  name: 'Sacrifice',
  short_name: 'Sacrifice',
  start_url: '/',
  display: 'fullscreen',
  display_override: ['fullscreen', 'standalone'],
  orientation: 'landscape',
  background_color: '#14171f',
  theme_color: '#14171f',
  icons: [
    { src: '/index.icon.png', sizes: '192x192', type: 'image/png' },
    { src: '/index.png', sizes: '512x512', type: 'image/png' },
  ],
}), 'utf8');

function cacheControlFor(ext) {
  if (ext === '.html') {
    return 'no-store, max-age=0';
  }
  if (ext === '.json' || ext === '.pck' || ext === '.js' || ext === '.mjs' || ext === '.wasm') {
    return 'no-cache, must-revalidate';
  }
  return 'public, max-age=3600';
}

function hashAsset(baseName, ext) {
  const filePath = path.join(PUBLIC_DIR, `${baseName}${ext}`);
  try {
    const data = fs.readFileSync(filePath);
    const hash = crypto.createHash('sha256').update(data).digest('hex').slice(0, 12);
    const versionedName = `${baseName}.${hash}${ext}`;
    return {
      filePath,
      contentType: MIME_TYPES[ext] || 'application/octet-stream',
      size: data.length,
      hash,
      versionedName,
      etag: `"${hash}"`,
    };
  } catch (err) {
    console.warn(`Warning: could not hash ${filePath}: ${err.message}`);
    return null;
  }
}

function matchesIfNoneMatch(headerValue, etag) {
  if (!headerValue) {
    return false;
  }
  return headerValue
    .split(',')
    .map((part) => part.trim())
    .some((candidate) => candidate === '*' || candidate === etag || candidate === `W/${etag}`);
}

const versionedRoutes = new Map();
let indexHtmlBuffer = null;

function buildAssetManifest() {
  const pck = hashAsset('index', '.pck');
  const js = hashAsset('index', '.js');

  if (pck) {
    versionedRoutes.set(`/${pck.versionedName}`, pck);
  }
  if (js) {
    versionedRoutes.set(`/${js.versionedName}`, js);
  }

  const indexPath = path.join(PUBLIC_DIR, 'index.html');
  try {
    const rawHtml = fs.readFileSync(indexPath, 'utf8');
    let rewrittenHtml = rawHtml;
    let rewriteOk = true;

    if (js) {
      const scriptTag = '<script src="index.js"></script>';
      if (rewrittenHtml.includes(scriptTag)) {
        rewrittenHtml = rewrittenHtml.replace(scriptTag, `<script src="${js.versionedName}"></script>`);
      } else {
        console.warn('Warning: could not find <script src="index.js"></script> in index.html; serving unmodified HTML.');
        rewriteOk = false;
      }
    }

    if (pck && rewriteOk) {
      const configMatch = rewrittenHtml.match(/const GODOT_CONFIG = (\{[^\n]+\});/);
      if (!configMatch) {
        console.warn('Warning: could not find GODOT_CONFIG in index.html; serving unmodified HTML.');
        rewriteOk = false;
      } else {
        const config = JSON.parse(configMatch[1]);
        config.mainPack = pck.versionedName;
        if (!config.fileSizes || typeof config.fileSizes !== 'object') {
          config.fileSizes = {};
        }
        config.fileSizes[config.mainPack] = pck.size;
        rewrittenHtml = rewrittenHtml.replace(
          configMatch[0],
          `const GODOT_CONFIG = ${JSON.stringify(config)};`
        );
      }
    }

    indexHtmlBuffer = Buffer.from(rewriteOk ? rewrittenHtml : rawHtml, 'utf8');
  } catch (err) {
    console.warn(`Warning: could not prepare index.html manifest: ${err.message}`);
    indexHtmlBuffer = null;
  }
}

function sendFileStream(req, res, filePath, headers) {
  if (matchesIfNoneMatch(req.headers['if-none-match'], headers.ETag)) {
    res.writeHead(304, {
      ETag: headers.ETag,
      'Cache-Control': headers['Cache-Control'],
    });
    res.end();
    return;
  }

  res.writeHead(200, headers);
  if ((req.method || 'GET') === 'HEAD') {
    res.end();
    return;
  }

  const stream = fs.createReadStream(filePath);
  stream.on('error', () => {
    if (!res.headersSent) {
      res.writeHead(500, { 'Content-Type': 'text/plain; charset=utf-8' });
    }
    res.end('Internal Server Error');
  });
  stream.pipe(res);
}

buildAssetManifest();

const server = http.createServer((req, res) => {
  const method = req.method || 'GET';
  if (method !== 'GET' && method !== 'HEAD') {
    res.writeHead(405, { 'Content-Type': 'text/plain; charset=utf-8', Allow: 'GET, HEAD' });
    res.end('Method Not Allowed');
    return;
  }

  const rawUrl = (req.url || '/').split('?')[0].split('#')[0];

  if (rawUrl === '/healthz') {
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(method === 'HEAD' ? undefined : 'ok');
    return;
  }

  if (rawUrl === '/manifest.webmanifest') {
    res.writeHead(200, {
      'Content-Type': MIME_TYPES['.webmanifest'],
      'Content-Length': MANIFEST_BUFFER.length,
      'Cache-Control': 'no-cache, must-revalidate',
    });
    res.end(method === 'HEAD' ? undefined : MANIFEST_BUFFER);
    return;
  }

  if ((rawUrl === '/' || rawUrl === '/index.html') && indexHtmlBuffer !== null) {
    res.writeHead(200, {
      'Content-Type': MIME_TYPES['.html'],
      'Content-Length': indexHtmlBuffer.length,
      'Cache-Control': 'no-store, max-age=0',
      Pragma: 'no-cache',
    });
    res.end(method === 'HEAD' ? undefined : indexHtmlBuffer);
    return;
  }

  if (versionedRoutes.has(rawUrl)) {
    const asset = versionedRoutes.get(rawUrl);
    sendFileStream(req, res, asset.filePath, {
      'Content-Type': asset.contentType,
      'Content-Length': asset.size,
      'Cache-Control': 'public, max-age=31536000, immutable',
      ETag: asset.etag,
    });
    return;
  }

  let decodedPath;
  try {
    decodedPath = decodeURIComponent(rawUrl);
  } catch {
    res.writeHead(400, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Bad Request');
    return;
  }

  if (decodedPath.includes('\0')) {
    res.writeHead(400, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Bad Request');
    return;
  }

  const relativePath = decodedPath === '/' ? 'index.html' : decodedPath.replace(/^\/+/, '');
  const resolvedPath = path.resolve(PUBLIC_DIR, relativePath);

  if (resolvedPath !== PUBLIC_DIR && !resolvedPath.startsWith(PUBLIC_DIR + path.sep)) {
    res.writeHead(403, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('Forbidden');
    return;
  }

  fs.stat(resolvedPath, (statErr, stats) => {
    if (statErr || !stats.isFile()) {
      res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' });
      res.end('Not Found');
      return;
    }

    const ext = path.extname(resolvedPath).toLowerCase();
    const contentType = MIME_TYPES[ext] || 'application/octet-stream';
    const etag = `"${stats.size.toString(16)}-${Math.floor(stats.mtimeMs).toString(16)}"`;
    const headers = {
      'Content-Type': contentType,
      'Content-Length': stats.size,
      'Cache-Control': cacheControlFor(ext),
      ETag: etag,
    };
    if (ext === '.html') {
      headers.Pragma = 'no-cache';
    }
    sendFileStream(req, res, resolvedPath, headers);
  });
});

server.listen(PORT, HOST, () => {
  console.log(`Listening on http://localhost:${PORT}`);
});
