# Shared HiDPI privacy screen

In build 24 on macOS 27.2.1, both HiDPI virtual sources came online, and the
mirror transaction returned success. WindowServer attached both physical
outputs to one source, so the expected per-display mirror check aborted
blackout before the outputs were disabled.

A probe using temporary virtual displays reproduced the mirror-group merge.
Separate mirror transactions established both groups, but a later enable
operation did not reliably restore them. The probe did not disable or
reconfigure the physical outputs.

Vela now uses one shared HiDPI source, based on the largest supported backing
size derived from the physical modes. The display transition cover stays in
place through reconnect and mode stabilization. Each physical display returns
to its own saved mode and arrangement after authentication.

The previously shipped shared-source implementation completed recovery on the
reported dual-display setup. Live verification of this shared HiDPI build
remains pending.
