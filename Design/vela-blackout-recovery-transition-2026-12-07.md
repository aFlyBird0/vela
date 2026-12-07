# Blackout recovery transition

The macOS 27.2.1 loginwindow log for a reported recovery showed the locked
notification about 600 ms before activation of the lock-screen menu bar.
Neither the session lock flag nor its notification establishes that the lock
interface has finished drawing on the reattached displays.

System lock recovery keeps the physical displays disconnected while loginwindow
sets up its interface. It uses a black display fade through reattachment and
the arrangement change, then allows time for the lock interface to redraw.

The Vela Privacy Screen now reconnects the physical outputs separately from
arranging them. The watchdog allows topology changes during preparation and
requires the expected arrangement once Vela confirms that its windows have
been displayed. Bounded diagnostic events identify the selected mode, successful
presentation, and the stage where the session fell back to the system lock.
The earlier recovery record did not preserve enough information to identify the
stage that failed during the reported privacy-screen attempt.

Swift tests passed, including the presentation-state regression, with the
opt-in synthetic browser transport fixture skipped. Web unit tests, localization
and asset checks, signed bundle verification, the watch-policy test, and the
native self-test passed. Live verification of both protected recovery modes
with built-in and external displays remains pending.
