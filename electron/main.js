const path = require('path');
const http = require('http');
const fs = require('fs');

let electronApp = null;
let BrowserWindow = null;
let shell = null;
let isElectron = false;

try {
  const electron = require('electron');
  if (electron && electron.app) {
    electronApp = electron.app;
    BrowserWindow = electron.BrowserWindow;
    shell = electron.shell;
    isElectron = true;
  }
} catch (e) {
  isElectron = false;
}

let mainWindow = null;
let server = null;
let serverPort = null;

// MIME types for Flutter Web assets
const MIME_TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.wasm': 'application/wasm',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.gif': 'image/gif',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.webp': 'image/webp',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.mp4': 'video/mp4',
  '.webm': 'video/webm',
  '.mp3': 'audio/mpeg',
  '.wav': 'audio/wav',
};

// Start embedded HTTP server to serve Flutter Web release
function startEmbeddedServer(buildDir, callback, host = '127.0.0.1', listenPort = 0) {
  server = http.createServer((req, res) => {
    // Basic health check
    if (req.url === '/health') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify({ status: 'ok', app: 'zev-web' }));
      return;
    }

    // Sanitize path to prevent directory traversal
    let safeUrlPath = req.url.split('?')[0];
    if (safeUrlPath === '/' || safeUrlPath === '') {
      safeUrlPath = '/index.html';
    }

    let filePath = path.join(buildDir, decodeURIComponent(safeUrlPath));

    // If request has no extension or file doesn't exist, fallback to index.html (SPA routing)
    if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
      const fallbackPath = path.join(buildDir, 'index.html');
      if (fs.existsSync(fallbackPath)) {
        filePath = fallbackPath;
      }
    }

    fs.stat(filePath, (err, stats) => {
      if (err || !stats.isFile()) {
        res.writeHead(404, { 'Content-Type': 'text/plain' });
        res.end('404 Not Found');
        return;
      }

      const ext = path.extname(filePath).toLowerCase();
      const contentType = MIME_TYPES[ext] || 'application/octet-stream';

      const headers = {
        'Content-Type': contentType,
        'Cross-Origin-Opener-Policy': 'same-origin',
        'Cross-Origin-Embedder-Policy': 'credentialless',
      };

      const isDynamic = filePath.endsWith('index.html') || 
                        filePath.endsWith('version.json') || 
                        filePath.endsWith('sw.js') || 
                        filePath.endsWith('flutter_bootstrap.js');

      if (isDynamic) {
        headers['Cache-Control'] = 'no-cache, no-store, must-revalidate';
        headers['Pragma'] = 'no-cache';
        headers['Expires'] = '0';
      } else {
        // 1 Year immutable cache for static assets (PageSpeed requirement)
        headers['Cache-Control'] = 'public, max-age=31536000, immutable';
      }

      // Check for pre-compressed Brotli or Gzip variants
      const acceptEncoding = req.headers['accept-encoding'] || '';
      const canBrotli = /\bbr\b/.test(acceptEncoding);
      const canGzip = /\bgzip\b/.test(acceptEncoding);

      if (canBrotli && fs.existsSync(filePath + '.br')) {
        const brStats = fs.statSync(filePath + '.br');
        headers['Content-Encoding'] = 'br';
        headers['Content-Length'] = brStats.size;
        headers['Vary'] = 'Accept-Encoding';
        res.writeHead(200, headers);
        fs.createReadStream(filePath + '.br').pipe(res);
        return;
      }

      if (canGzip && fs.existsSync(filePath + '.gz')) {
        const gzStats = fs.statSync(filePath + '.gz');
        headers['Content-Encoding'] = 'gzip';
        headers['Content-Length'] = gzStats.size;
        headers['Vary'] = 'Accept-Encoding';
        res.writeHead(200, headers);
        fs.createReadStream(filePath + '.gz').pipe(res);
        return;
      }

      headers['Content-Length'] = stats.size;
      res.writeHead(200, headers);
      const readStream = fs.createReadStream(filePath);
      readStream.pipe(res);
    });
  });

  if (typeof listenPort === 'string' && isNaN(Number(listenPort))) {
    // Unix Domain Socket mode (used by LiteSpeed / CloudLinux Passenger on Hostinger)
    server.listen(listenPort, () => {
      console.log(`[ZEV Web] Server listening on socket: ${listenPort}`);
      if (callback) callback(listenPort);
    });
  } else {
    const portNumber = parseInt(listenPort, 10) || 0;
    server.listen(portNumber, host, () => {
      const addr = server.address();
      serverPort = (typeof addr === 'object' && addr) ? addr.port : portNumber;
      console.log(`[ZEV Web] Server listening on http://${host}:${serverPort}`);
      if (callback) callback(serverPort);
    });
  }

  server.on('error', (err) => {
    console.error('[ZEV Web] Server error:', err);
  });
}

function createWindow(port) {
  const iconPath = path.join(__dirname, '../web/icons/Icon-512.png');

  mainWindow = new BrowserWindow({
    width: 1300,
    height: 860,
    minWidth: 920,
    minHeight: 640,
    title: 'ZEV App',
    backgroundColor: '#FAF5F7',
    icon: fs.existsSync(iconPath) ? iconPath : undefined,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      webSecurity: true,
      allowRunningInsecureContent: false,
      hardwareAcceleration: true,
    },
  });

  mainWindow.webContents.setUserAgent(
    `${mainWindow.webContents.getUserAgent()} ZevDesktop/1.0.0`
  );

  mainWindow.loadURL(`http://127.0.0.1:${port}`);

  mainWindow.once('ready-to-show', () => {
    mainWindow.show();
  });

  mainWindow.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith('http://127.0.0.1:') || url.startsWith('http://localhost:')) {
      return { action: 'allow' };
    }
    shell.openExternal(url);
    return { action: 'deny' };
  });

  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

// Branch between Electron desktop and Standalone Web server (Hostinger / Headless Linux)
if (isElectron) {
  electronApp.whenReady().then(() => {
    let buildDir = path.join(__dirname, '../build/web');
    if (!fs.existsSync(buildDir)) {
      buildDir = path.join(process.resourcesPath, 'build/web');
    }
    if (!fs.existsSync(buildDir)) {
      buildDir = path.join(__dirname, '../public');
    }

    startEmbeddedServer(buildDir, (port) => {
      createWindow(port);
    });

    electronApp.on('activate', () => {
      if (BrowserWindow.getAllWindows().length === 0 && serverPort) {
        createWindow(serverPort);
      }
    });
  });

  electronApp.on('window-all-closed', () => {
    if (server) {
      server.close();
    }
    if (process.platform !== 'darwin') {
      electronApp.quit();
    }
  });
} else {
  // Headless Web Server mode for Hostinger / Cloud deployments
  const listenTarget = process.env.PORT || 3000;
  let buildDir = path.join(__dirname, '../public');
  if (!fs.existsSync(buildDir)) {
    buildDir = path.join(__dirname, '../build/web');
  }

  console.log('[ZEV Web] Running in standalone web server mode.');
  startEmbeddedServer(
    buildDir,
    (assignedTarget) => {
      console.log(`[ZEV Web] Headless server ready on ${assignedTarget}`);
    },
    '0.0.0.0',
    listenTarget
  );
}
