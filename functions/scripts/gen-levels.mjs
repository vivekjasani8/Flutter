// Copies each level's id, order and par from the game's level files
// (assets/levels) into src/levels.json, so the server checks completions
// against exactly the levels the app ships. Runs before every build.
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const levelsDir = join(here, "..", "..", "assets", "levels");
const index = JSON.parse(readFileSync(join(levelsDir, "index.json"), "utf8"));

const levels = index.levels.map((file, i) => {
  const level = JSON.parse(readFileSync(join(levelsDir, file), "utf8"));
  return { id: level.id, index: i, parTaps: level.difficulty?.parTaps ?? 0 };
});

writeFileSync(
  join(here, "..", "src", "levels.json"),
  JSON.stringify(levels, null, 2) + "\n",
);
console.log(`levels.json: ${levels.length} levels`);
