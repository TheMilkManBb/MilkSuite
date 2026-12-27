// Copies the engine's .wasm file and the licences next to the bundle.
const fs = require("fs"), path = require("path");
const out = path.join(__dirname, "..", "ui", "games", "vendor");
fs.copyFileSync(require.resolve("wasmoon-lua5.1/dist/liblua5.1.wasm"), path.join(out, "liblua5.1.wasm"));
const lic = ["wasmoon-lua5.1", "lodash"].map(p => `---- ${p} ----\n` + fs.readFileSync(path.join(__dirname, "node_modules", p, "LICENSE"), "utf8")).join("\n");
fs.writeFileSync(path.join(out, "LICENSES.txt"), lic);
