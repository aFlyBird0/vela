# Multi-finger trackpad acceptance

The browser trackpad provides the following actions.

| Gesture | Action |
| --- | --- |
| One-finger slide | Relative pointer movement |
| One-finger tap or two quick taps | Left click or double-click |
| Long press or two-finger tap | Right click |
| Two-finger slide | Horizontal and vertical remote scrolling |
| Three-finger slide | Left-button drag, released when any finger lifts |
| Four-finger left or right swipe | Next or previous desktop |
| Four-finger up or down swipe | Mission Control or app windows |

The existing mouse buttons, drag toggle, and keyboard panel remain available. The guide in Mouse and touch describes the pad gestures in English and Simplified Chinese.

A three-finger drag starts only after all three fingers move coherently beyond the threshold. Adding a finger to committed scrolling or dragging ends that gesture without dispatching another action. Five-finger chords are ignored. Cancellation, focus loss, and view-only release or block input.

## Validation

- Existing gesture checks passed all 39 cases in 390 × 844 and 844 × 390 browser fixtures. The dedicated pad checks passed 14 cases at each size.
- Multi-finger checks passed 20 cases covering coherent dragging, all four desktop swipe directions, repeated taps, finger additions and removals, cancellation, focus loss, and view-only blocking.
- All 47 pinch checks passed. Both-language layouts passed at widths 320, 420, 421, 800, and 801 and at 844 × 390. The final regression run served the same isolated fixture assets through browser request interception after intermittent loopback server timeouts.
- The 19 web unit tests, English source validation, matching translation catalogs, and original companion asset checks passed.

Browser checks use synthetic media and input channels. Physical phone browsers can reserve some multi-finger gestures for the operating system. Device-level gesture delivery and real remote macOS actions require phone acceptance.
