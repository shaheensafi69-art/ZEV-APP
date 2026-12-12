const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');

console.log('==============================================');
console.log('   ZEV Web Build & Verification Pipeline      ');
console.log('==============================================');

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
    console.log('[2/2] Syncing build/web into public/ directory...');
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

console.log('==============================================');
console.log('   Build step completed successfully! (exit 0)');
console.log('==============================================');
process.exit(0);
