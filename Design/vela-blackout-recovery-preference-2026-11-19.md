# Blackout recovery preference

Settings → Awake offers desktop recovery and macOS lock-screen recovery. Desktop
recovery is the default. Vela records the selected mode with the display
topology when the next companion blackout starts. The same decision applies to
local input, app shutdown, and recovery by the independent watchdog.

For lock-screen recovery, Vela requests the macOS lock and checks the console
state immediately before re-enabling physical displays. If the original session
is still active on the console, restoration requires a confirmed lock. A session
that has already left the console can recover the hardware without requesting a
lock in the new console session. The stored layout remains available for retries.

Apple's LocalAuthentication framework can verify the Mac owner's password or
Touch ID for an app while the macOS session is unlocked. A local privacy screen
with that prompt would also need to isolate the physical displays through
application termination and display changes while keeping remote virtual
displays usable. The two-option setting uses only the existing recovery paths.
[Apple LocalAuthentication policy](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication)

Swift tests, the native self-test, localization and asset checks, and strict
verification of the signed debug bundle passed. Tests cover the console-state
requirement, choice persistence, settings layout, and resetting to the default.
Live black-to-lock-screen and password or Touch ID unlock acceptance is pending.
