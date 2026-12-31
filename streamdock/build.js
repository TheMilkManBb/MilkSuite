// Builds the installers: release/com.milksuite.streamdock.milksuite.sdPlugin (the in-game buttons) and
// release/com.milksuite.streamdock.parts.sdPlugin (MilkSuite's pages, a group of their own in VSD Craft),
// each a ZIP holding one same-named folder (the layout VSD Craft / Stream Dock installs), with the program
// bundled into one plugin/index.js so the app's built-in Node needs nothing else.
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { zipSync, unzipSync } = require('fflate');

const out = path.join(__dirname, 'release');
fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });
const version = JSON.parse(fs.readFileSync(path.join(__dirname, 'package.json'))).version;

function build(NAME) {
const bundle = path.join(out, 'bundle-' + NAME);
const src = path.join(__dirname, NAME);
execFileSync(process.execPath, [require.resolve('@vercel/ncc/dist/ncc/cli.js'), 'build', path.join(src, 'plugin', 'index.js'), '-m', '-q', '-o', bundle], { stdio: 'inherit' });

const files = {};
(function collect(dir, prefix) {
    for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
        if (e.name.startsWith('.')) continue;
        const full = path.join(dir, e.name), rel = prefix + e.name;
        if (e.isDirectory()) { if (rel !== 'plugin') collect(full, rel + '/'); }
        else files[NAME + '/' + rel] = fs.readFileSync(full);
    }
})(src, '');
for (const f of fs.readdirSync(bundle)) files[NAME + '/plugin/' + f] = fs.readFileSync(path.join(bundle, f));

const manifest = JSON.parse(files[NAME + '/manifest.json']);
if (manifest.Version !== version) throw new Error('manifest Version ' + manifest.Version + ' is not ' + version);
for (const a of manifest.Actions) {
    if (!files[NAME + '/' + a.Icon]) throw new Error('missing icon ' + a.Icon);
    if (a.PropertyInspectorPath && !files[NAME + '/' + a.PropertyInspectorPath]) throw new Error('missing settings panel ' + a.PropertyInspectorPath);
}
if (!files[NAME + '/plugin/index.js']) throw new Error('no program');

const zip = zipSync(files, { level: 6 });
if (Object.keys(unzipSync(zip)).length !== Object.keys(files).length) throw new Error('zip check failed');
fs.writeFileSync(path.join(out, NAME), zip);
console.log('made release/' + NAME, zip.length, 'bytes,', Object.keys(files).length, 'files');
}

build('com.milksuite.streamdock.milksuite.sdPlugin');
build('com.milksuite.streamdock.parts.sdPlugin');
