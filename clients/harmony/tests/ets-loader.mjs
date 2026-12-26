// Loads a decorator-free `.ets` module under node, so its behaviour can be tested without the HarmonyOS SDK.
//
// `core/` (except its type declarations) is loaded for real, as is every file named in `real`. Every other import (`@kit.*`, repositories, navigation, logging)
// becomes a stub: a name in `stubs` gives that value, any other name gives a function that does nothing.
import fs from "node:fs";
import { registerHooks, stripTypeScriptTypes } from "node:module";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const etsRoot = path.join(path.dirname(fileURLToPath(import.meta.url)), "..", "entry", "src", "main", "ets");

function namesImported(source, specifier) {
  const names = new Set();
  for (const match of source.matchAll(/import\s+(?:type\s+)?\{([^}]*)\}\s*from\s*['"]([^'"]+)['"]/g)) {
    if (match[2] !== specifier) continue;
    for (const part of match[1].split(",")) {
      const name = part.trim().split(/\s+as\s+/)[0];
      if (name.length > 0) names.add(name);
    }
  }
  return [...names];
}

export async function loadEts(entry, { real = [], stubs = {} } = {}) {
  globalThis.etsStubs = stubs;
  const realFiles = new Set([entry, ...real].map((file) => path.join(etsRoot, file)));
  const core = path.join(etsRoot, "core") + path.sep;
  // `core/Types` holds interfaces only, and node cannot drop an import that is not marked `type`: stub it.
  const isReal = (file) => realFiles.has(file) || (file.startsWith(core) && !file.startsWith(path.join(core, "Types")));
  registerHooks({
    resolve(specifier, context, next) {
      const parent = context.parentURL ?? "";
      if (!parent.startsWith(pathToFileURL(etsRoot).href)) return next(specifier, context);
      const parentFile = fileURLToPath(parent);
      if (specifier.startsWith(".")) {
        const target = path.resolve(path.dirname(parentFile), specifier);
        const found = [target, `${target}.ets`, `${target}.ts`].find((file) => fs.existsSync(file) && fs.statSync(file).isFile());
        if (found && (isReal(found))) {
          return { url: pathToFileURL(found).href, shortCircuit: true };
        }
      }
      const names = namesImported(fs.readFileSync(parentFile, "utf8"), specifier);
      const code = names.map((name) => `export const ${name} = globalThis.etsStubs[${JSON.stringify(name)}] ?? (() => undefined);`);
      return { url: `data:text/javascript,${encodeURIComponent(`${code.join("\n")}\nexport {};`)}`, shortCircuit: true };
    },
    load(url, context, next) {
      if (!url.startsWith("file:") || !fileURLToPath(url).startsWith(etsRoot)) return next(url, context);
      const source = stripTypeScriptTypes(fs.readFileSync(fileURLToPath(url), "utf8"));
      return { format: "module", source, shortCircuit: true };
    },
  });
  return import(pathToFileURL(path.join(etsRoot, entry)).href);
}

/** Lets every settled promise run its continuations. */
export function settle() {
  return new Promise((resolve) => setImmediate(resolve));
}
