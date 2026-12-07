# Vela Privacy Screen recovery

On macOS 27.2.1, the signed diagnostic build received
`kCGErrorNotImplemented` (1006) from `CGAcquireDisplayFadeReservation`
while only the replacement virtual displays were online. A standalone
reservation probe returned the same error with the built-in and external
displays online. The probe did not apply a fade.

Vela prepares an opaque privacy window on a dedicated virtual display before
turning off the physical outputs. It sets the physical displays to mirror that
source while they are still online. WindowServer retains their mirror
configuration while the outputs are disabled. A local recovery request can
then re-enable the mirrors without needing a hardware fade. Vela checks the
resulting topology before allowing device-owner authentication. The desktop
remains on separate virtual displays, and the privacy source is excluded from
the remote display picker.

Swift tests, localization, and companion asset checks passed. On the same Mac,
a synthetic display probe confirmed that WindowServer retained a mirror across
disable and re-enable, and that the original arrangement could then be restored.
The probe left the physical primary display unchanged. The user confirmed that
privacy-screen recovery worked with the replacement signed build. The report
did not specify the authentication method or cover watchdog recovery.
