const express = require('express');
const compression = require('compression');
const path = require('path');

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

// Serve static assets with caching headers
app.use(
  express.static(publicPath, {
    maxAge: '7d',
    setHeaders: (res, filePath) => {
      // Ensure correct MIME types for WebAssembly and Flutter scripts
      if (filePath.endsWith('.wasm')) {
        res.setHeader('Content-Type', 'application/wasm');
      } else if (filePath.endsWith('.js')) {
        res.setHeader('Content-Type', 'application/javascript; charset=UTF-8');
      } else if (filePath.endsWith('.json')) {
        res.setHeader('Content-Type', 'application/json; charset=UTF-8');
      }

      // Do not cache index.html, version.json, or sw.js so users always get the latest version
      if (
        filePath.endsWith('index.html') ||
        filePath.endsWith('version.json') ||
        filePath.endsWith('sw.js') ||
        filePath.endsWith('flutter_bootstrap.js')
      ) {
        res.setHeader('Cache-Control', 'no-cache, no-store, must-revalidate');
      }
    },
  })
);

// SPA fallback: any request not handled by static files falls back to index.html
app.use((req, res) => {
  res.sendFile(path.join(publicPath, 'index.html'));
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`ZEV Flutter Web Server running on port ${PORT}`);
});
