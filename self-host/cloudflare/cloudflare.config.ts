import { bindings, defineConfig, exports } from "cf/config";
import * as entrypoint from "./src/worker.js" with { type: "cf-worker" };

export default defineConfig({
  worker: {
    name: "vela-signaling",
    entrypoint,
    compatibilityDate: "2026-12-06",
    exports: { HostRoom: exports.durableObject({ storage: "sqlite" }) },
    env: { HOSTS: bindings.durableObject({ worker: "vela-signaling", exportName: "HostRoom" }) }
  }
});
