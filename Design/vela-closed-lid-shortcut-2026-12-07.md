# Closed-lid keep-awake shortcut

The shortcut selects closed-lid mode and starts a manual session. A session
that resumed in system keep-awake after thermal recovery can re-enter
closed-lid mode when explicitly requested. Manual startup shows when it is
waiting for administrator approval and reports a failed start.

Vela refreshes the pending watchdog lease during the authorization dialog.
Disconnecting removes the pending lease and ends the authorization process.
The watchdog still requires a fresh lease. Vela confirms the setting and
watchdog before acquiring the closed-lid assertions.

The native self-test sends the production Carbon shortcut to an app delegate
with an isolated lid service. It verifies mode selection, assertion acquisition,
restarting closed-lid mode after fallback, idempotent activation, and release on
stop. The watch-policy checks exercise the watchdog with a fake power command.
Live administrator approval and physical lid closure remain unverified.
