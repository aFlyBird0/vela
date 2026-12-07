# Self-hosted WebRTC internet access — 2026-12-06

The native controller can pair with one host during an authenticated LAN desktop session when explicitly permitted by the host. The cloud service routes authenticated encrypted signaling. The native host retains session, capture, input and display ownership. Each deployment has its own Worker, SQLite Durable Object namespace and TURN credentials. The standalone deployment guide includes forced-relay acceptance steps.

## Local verification

- Copied the deployment directory outside the Swift checkout, installed from the lockfile, built the Worker, ran the local workerd integration test and completed a deployment dry run with the HostRoom binding.
- Exercised one-time enrollment and idempotent retries, separation of host and viewer credentials, host replacement, stale viewer rejection, socket round trips and simulated TURN credential issuance.
- Ran Swift tests including authenticated signaling envelope changes and independent remembered-device scopes. The optional synthetic browser transport harness was skipped in the standard Swift invocation.
- Ran native viewport, watch policy, application self-test, web unit, localization and companion asset checks.

Public deployment, real TURN allocation and control of a second Mac across networks require the operator's Cloudflare deployment and a paired test Mac. These were not exercised in this local run.
