# Global shortcut settings

The Shortcuts page supports six actions. The original shortcut still toggles
manual keep-awake with the selected mode, and an existing assignment is read
from the legacy preference. Each of the three keep-awake modes has its own
action that starts a manual session or changes its mode. Agent watch and
physical display blackout use the same entry points as the existing controls.
New actions are unassigned by default.

The app saves shortcuts by action ID. A chord that conflicts with another
action or with macOS leaves the previous assignment in place. Users can clear
any shortcut. Reset restores the original chord and clears the five optional
assignments. Recording suppresses Vela shortcut actions and ends when the user
leaves the page or the window loses focus.

Swift, web, localization, asset, and native self-tests passed, along with the
watch-policy test and signed preview verification. The native self-test covers
legacy preferences, conflict handling, persistence, reset, page and window
cancellation, and delivery to the display, system, and Agent actions. The lid
and blackout shortcuts were registered in the isolated self-test. Live closed-lid
and physical display transitions remain pending.
