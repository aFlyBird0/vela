# Browser trackpad area acceptance

The Mouse panel now exposes a dedicated control area in Trackpad mode. It sends relative pointer movement, tap clicks, long-press and two-finger tap right clicks, and two-finger horizontal and vertical scrolling. The drag button keeps the left mouse button held while moving on the pad. Scrolling in the pad stays remote when the video is zoomed. Direct touch hides the area. The browser remembers the selected mode.

In portrait, the panel sits below the video and reserves its measured height. The existing landscape sidebar remains available. Switching modes, canceling a pointer, closing the panel, losing focus, and entering view-only release held input.

## Validation

- All 19 web unit tests passed.
- Browser fixtures passed 21 localization, 36 session, 39 existing gesture, and 14 dedicated pad checks in both 390 × 844 and 844 × 390 viewports.
- All 47 pinch checks passed. Responsive layout checks passed in both languages at widths 320, 420, 421, 800, and 801 and at 844 × 390. The pad fits its panel at each size. The portrait video and panel occupy separate regions.
- Chromium's native touch dispatch moved the pointer and produced a tap click through the dedicated area. This used synthetic WebRTC and input channels.
- English source, matching translation catalogs, and original companion assets passed validation.

These checks use isolated browser fixtures and synthetic pixels. Physical phone browsers and remote macOS input have not been tested for this change.
