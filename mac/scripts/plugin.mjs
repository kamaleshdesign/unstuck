// Turns figma-plugin/code.ts into the code.js that Figma loads. Uses only Node (22.13 or later).
import { readFileSync, writeFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";

const folder = new URL("../figma-plugin/", import.meta.url);
const source = readFileSync(new URL("code.ts", folder), "utf8");
writeFileSync(new URL("code.js", folder), "// Made by scripts/plugin.mjs from code.ts. Do not edit.\n" + stripTypeScriptTypes(source));
