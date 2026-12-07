// Run on the deployment operator's machine. Read the master secret from stdin.
import { createHmac, randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
const master = readFileSync(0, "utf8").trim();
if (!/^[0-9a-f]{64}$/.test(master)) throw new Error("Expected a 32-byte hexadecimal enrollment secret on stdin.");
const id = randomUUID();
process.stdout.write(id + "." + createHmac("sha256", master).update(id).digest("hex") + "\n");
