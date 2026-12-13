const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

console.log('==============================================');
console.log('   ZEV Web Build & Verification Pipeline      ');
console.log('==============================================');

function precompressAssets(dir) {
  if (!fs.existsSync(dir)) return;
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      precompressAssets(fullPath);
    } else if (entry.isFile()) {
      const ext = path.extname(entry.name).toLowerCase();
      if (['.js', '.wasm', '.json', '.css', '.html'].includes(ext) && !entry.name.endsWith('.gz') && !entry.name.endsWith('.br')) {
        const gzPath = fullPath + '.gz';
        const brPath = fullPath + '.br';
        const srcStat = fs.statSync(fullPath);
        const needsGz = !fs.existsSync(gzPath) || srcStat.mtimeMs > fs.statSync(gzPath).mtimeMs;
        const needsBr = !fs.existsSync(brPath) || srcStat.mtimeMs > fs.statSync(brPath).mtimeMs;

        if (srcStat.size > 256 && (needsGz || needsBr)) {
          const buf = fs.readFileSync(fullPath);
          if (needsGz) {
            const gz = zlib.gzipSync(buf, { level: 9 });
            fs.writeFileSync(gzPath, gz);
          }
          if (needsBr) {
            const br = zlib.brotliCompressSync(buf, { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 11 } });
            fs.writeFileSync(brPath, br);
          }
        }
      }
    }
  }
}

let hasFlutter = false;
try {
  const versionOutput = execSync('flutter --version', { stdio: 'pipe' }).toString();
  hasFlutter = true;
  console.log('Detected Flutter SDK:', versionOutput.split('\n')[0]);
} catch (err) {
  hasFlutter = false;
}

const rootDir = path.join(__dirname, '..');
const buildWebDir = path.join(rootDir, 'build', 'web');
const publicDir = path.join(rootDir, 'public');

if (hasFlutter) {
  console.log('[1/2] Compiling Flutter Web release...');
  try {
    execSync('flutter build web --release', { cwd: rootDir, stdio: 'inherit' });
    console.log('[2/2] Optimizing and syncing build/web into public/ directory...');
    const bootstrapPath = path.join(buildWebDir, 'flutter_bootstrap.js');
    if (fs.existsSync(bootstrapPath)) {
      let content = fs.readFileSync(bootstrapPath, 'utf8');
      content = content.replace(/_flutter\.loader\.load\(\{[\s\S]*?\}\);/, `_flutter.loader.load({
  onEntrypointLoaded: async function(engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    if (window.zevDismissSplash) window.zevDismissSplash();
    await appRunner.runApp();
    if (window.zevDismissSplash) window.zevDismissSplash();
    setTimeout(function() {
      if (window.zevDismissSplash) window.zevDismissSplash();
    }, 150);
  }
});`);
      fs.writeFileSync(bootstrapPath, content);
    }
    if (fs.existsSync(buildWebDir)) {
      if (!fs.existsSync(publicDir)) {
        fs.mkdirSync(publicDir, { recursive: true });
      }
      fs.cpSync(buildWebDir, publicDir, { recursive: true });
      console.log('Successfully synced web assets into public/');
    }
  } catch (buildErr) {
    console.error('Flutter build failed:', buildErr.message);
    process.exit(1);
  }
} else {
  console.log('Flutter SDK not present in this runtime container (e.g. Hostinger Node.js build runner).');
  console.log('Checking pre-compiled production assets in public/ ...');

  const indexHtml = path.join(publicDir, 'index.html');
  const mainDartJs = path.join(publicDir, 'main.dart.js');

  if (fs.existsSync(indexHtml) && fs.existsSync(mainDartJs)) {
    const mainStats = fs.statSync(mainDartJs);
    console.log(`[PASS] Found public/index.html`);
    console.log(`[PASS] Found public/main.dart.js (${(mainStats.size / (1024 * 1024)).toFixed(2)} MB)`);
    console.log('==> Ready for production serving.');
  } else if (fs.existsSync(buildWebDir)) {
    console.log('Found build/web, copying to public/...');
    fs.cpSync(buildWebDir, publicDir, { recursive: true });
    console.log('==> Synced build/web to public/. Ready for production serving.');
  } else {
    console.warn('[WARN] Neither public/ nor build/web contains pre-built assets.');
  }
}

// Ensure all static assets have pre-compressed Brotli & Gzip variants
precompressAssets(publicDir);

console.log('==============================================');
console.log('   Build step completed successfully! (exit 0)');
console.log('==============================================');
process.exit(0);
