# Working on Vela signaling

This directory is an independently deployable Cloudflare project. It must work after copying it outside the Swift repository. Read README.md for the deployment and acceptance procedure.

- Use the pinned local cf CLI via npm scripts. Use npm ci, npm test and npm run deploy -- --dry-run to check changes. A real deployment targets the operator's own account.
- Keep package.json and package-lock.json synchronized. GET /version reports the package release and the wire protocol major. Coordinate incompatible changes with both native apps and introduce a new protocol route.
- HostRoom is a SQLite-backed Durable Object scoped to one host ID. Preserve its class name, binding and persisted enrollment on upgrade. Keep shipped SQL migrations immutable and apply new migrations in order. Preserve the atomic single-use enrollment and same-credential retry.
- Only the host can open the signaling socket and obtain TURN credentials. Only its paired controller routing token can query status and send opaque calls. The host makes the final authentication and control decisions.
- The relay carries authenticated encrypted signaling. Keep desktop frames and input on WebRTC. Never log request bodies, authorization headers, pairing codes, TURN credentials, SDP, ICE candidates or desktop data.
- Keep deployment credentials and generated secrets outside the project. The public Worker bundle must contain no account-specific secrets. Tests use disposable local identities and an isolated workerd runtime.
