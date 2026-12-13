const express = require('express');
const compression = require('compression');
const path = require('path');
const fs = require('fs');

const app = express();
const PORT = process.env.PORT || 3000;

// Enable gzip / brotli compression
app.use(compression());

// Health check endpoint
app.get('/health', (req, res) => {
  res.status(200).json({ status: 'ok', app: 'zev-flutter-web', timestamp: new Date().toISOString() });
});

// Path to static Flutter web build
const publicPath = path.join(__dirname, 'public');

// Pre-compressed Brotli / Gzip middleware for instant static delivery
app.use((req, res, next) => {
  if (req.method !== 'GET' && req.method !== 'HEAD') return next();

  let reqPath = req.path;
  if (reqPath === '/' || reqPath === '') reqPath = '/index.html';
  const filePath = path.join(publicPath, reqPath);

  const isDynamic = reqPath.endsWith('index.html') || 
                    reqPath.endsWith('version.json') || 
                    reqPath.endsWith('sw.js') || 
                    reqPath.endsWith('flutter_bootstrap.js');

  const acceptEncoding = req.headers['accept-encoding'] || '';
  const canBrotli = /\bbr\b/.test(acceptEncoding);
  const canGzip = /\bgzip\b/.test(acceptEncoding);

  if (canBrotli && fs.existsSync(filePath + '.br')) {
    if (isDynamic) {
      res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
    } else {
      res.setHeader('Cache-Control', 'public, max-age=31536000, immutable');
    }
    res.setHeader('Content-Encoding', 'br');
    res.setHeader('Vary', 'Accept-Encoding');
    if (filePath.endsWith('.wasm')) res.setHeader('Content-Type', 'application/wasm');
    else if (filePath.endsWith('.js')) res.setHeader('Content-Type', 'application/javascript; charset=UTF-8');
    else if (filePath.endsWith('.json')) res.setHeader('Content-Type', 'application/json; charset=UTF-8');
    return res.sendFile(filePath + '.br');
  }

  if (canGzip && fs.existsSync(filePath + '.gz')) {
    if (isDynamic) {
      res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
    } else {
      res.setHeader('Cache-Control', 'public, max-age=31536000, immutable');
    }
    res.setHeader('Content-Encoding', 'gzip');
    res.setHeader('Vary', 'Accept-Encoding');
    if (filePath.endsWith('.wasm')) res.setHeader('Content-Type', 'application/wasm');
    else if (filePath.endsWith('.js')) res.setHeader('Content-Type', 'application/javascript; charset=UTF-8');
    else if (filePath.endsWith('.json')) res.setHeader('Content-Type', 'application/json; charset=UTF-8');
    return res.sendFile(filePath + '.gz');
  }

  next();
});

// Serve static assets with 1-year immutable caching headers
app.use(
  express.static(publicPath, {
    maxAge: '365d',
    immutable: true,
    setHeaders: (res, filePath) => {
      if (filePath.endsWith('.wasm')) {
        res.setHeader('Content-Type', 'application/wasm');
      } else if (filePath.endsWith('.js')) {
        res.setHeader('Content-Type', 'application/javascript; charset=UTF-8');
      } else if (filePath.endsWith('.json')) {
        res.setHeader('Content-Type', 'application/json; charset=UTF-8');
      }

      if (
        filePath.endsWith('index.html') ||
        filePath.endsWith('version.json') ||
        filePath.endsWith('sw.js') ||
        filePath.endsWith('flutter_bootstrap.js')
      ) {
        res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
        res.setHeader('Pragma', 'no-cache');
        res.setHeader('Expires', '0');
      }
    },
  })
);

// SPA fallback: any request not handled by static files falls back to index.html
app.use((req, res) => {
  res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
  res.sendFile(path.join(publicPath, 'index.html'));
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`ZEV Flutter Web Server running on port ${PORT}`);
});
