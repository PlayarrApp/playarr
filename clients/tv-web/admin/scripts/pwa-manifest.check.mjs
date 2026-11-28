// Build test: the built admin UI must be installable as a standalone PWA.
// It builds into a throw-away directory, then checks the built output.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, rmSync } from "node:fs";
import path from "node:path";
import { after, before, test } from "node:test";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const out = path.join(root, "node_modules", ".pwa-test-dist");

/** Read width and height from a PNG header. */
function pngSize(file) {
  const buf = readFileSync(file);
  assert.equal(buf.subarray(1, 4).toString("latin1"), "PNG", `${file} is not a PNG`);
  return `${buf.readUInt32BE(16)}x${buf.readUInt32BE(20)}`;
}

/** Map a manifest URL to a file in the build output. */
function outputFile(url) {
  const pathname = new URL(url, "https://example.com/").pathname;
  return path.join(out, pathname);
}

before(() => {
  rmSync(out, { recursive: true, force: true });
  execFileSync("pnpm", ["exec", "vite", "build", "--outDir", out, "--emptyOutDir"], {
    cwd: root,
    stdio: "inherit",
  });
});

after(() => rmSync(out, { recursive: true, force: true }));

test("built index.html links the manifest, theme colour and touch icon", () => {
  const html = readFileSync(path.join(out, "index.html"), "utf8");
  const manifest = html.match(/<link\s+rel="manifest"\s+href="([^"]+)"/);
  assert.ok(manifest, 'index.html has no <link rel="manifest">');
  assert.ok(existsSync(outputFile(manifest[1])), `manifest ${manifest[1]} is missing from the build`);
  assert.match(html, /<meta\s+name="theme-color"\s+content="#[0-9a-fA-F]{3,8}"/);
  const touch = html.match(/<link\s+rel="apple-touch-icon"\s+href="([^"]+)"/);
  assert.ok(touch, "index.html has no apple-touch-icon");
  assert.equal(pngSize(outputFile(touch[1])), "180x180");
});

test("built manifest is installable as a standalone app", () => {
  const html = readFileSync(path.join(out, "index.html"), "utf8");
  const href = html.match(/<link\s+rel="manifest"\s+href="([^"]+)"/)[1];
  const manifest = JSON.parse(readFileSync(outputFile(href), "utf8"));

  assert.ok(manifest.name && manifest.short_name && manifest.id, "name, short_name and id are required");
  assert.ok(["standalone", "fullscreen"].includes(manifest.display), `display is ${manifest.display}`);

  const origin = "https://example.com";
  const manifestUrl = new URL(href, `${origin}/`);
  const scope = new URL(manifest.scope, manifestUrl);
  const start = new URL(manifest.start_url, manifestUrl);
  assert.equal(scope.origin, origin);
  assert.equal(start.origin, origin);
  assert.ok(start.pathname.startsWith(scope.pathname), "start_url must be inside scope");
  assert.ok(manifest.theme_color && manifest.background_color);

  const icons = manifest.icons ?? [];
  for (const size of ["192x192", "512x512"]) {
    const icon = icons.find(
      (i) => i.sizes === size && i.type === "image/png" && (i.purpose ?? "any").split(" ").includes("any"),
    );
    assert.ok(icon, `no ${size} PNG icon with purpose "any"`);
    assert.equal(pngSize(outputFile(icon.src)), size, `${icon.src} is not ${size} pixels`);
  }
  const maskable = icons.find((i) => (i.purpose ?? "").split(" ").includes("maskable"));
  assert.ok(maskable, "no maskable icon");
  assert.equal(pngSize(outputFile(maskable.src)), maskable.sizes);
});
