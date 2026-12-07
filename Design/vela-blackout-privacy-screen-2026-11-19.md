# Vela Privacy Screen recovery

The third recovery choice reconnects physical displays alongside the existing
virtual displays. Vela covers the physical displays and presents a macOS
authentication prompt from the screen where the user selects Unlock Physical
Displays. It keeps the virtual desktop and remote video active and pauses
remote input. After authentication, Vela restores the original arrangement and
retires the replacement virtual displays. Cancellation leaves the privacy screen
open.

The display watchdog requests the native macOS lock when it has to recover
without app authorization. The privacy screen depends on the app windows, so
content can be exposed between abnormal app exit and system locking.

The signed debug build passed strict code signature and bundle metadata
verification, the native self-test, and the watch policy checks. Swift tests
passed, with the opt-in browser transport fixture skipped. The tests cover the
recovery policy and legacy records. The native self-test covers all three
choices, persistence, localized refresh, and reset. Web client, localization,
and companion asset checks passed.

Physical display reattachment, mirrored displays, live verification in the
system authentication prompt, and watchdog fallback after app termination
remain pending a real-device run.
