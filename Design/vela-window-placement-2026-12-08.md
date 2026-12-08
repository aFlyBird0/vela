# Companion window placement on two displays

On December 8, 2026 at 18:31 local time (UTC+8), signed trial build 35 ran one disconnect through the menu bar on the reported Mac. The built-in display was primary and the external display was to its left. Both applications exposed a writable AX main window with a WindowServer window number. WeChat was on an inactive desktop on the external display. An onscreen-only query omitted that window. Soi was visible on the built-in display.

| Window | Original physical display | Immediately after disconnect | Target virtual display | Final observed display | AX position result | Frame matched |
| --- | --- | --- | --- | --- | --- | --- |
| WeChat main window | 2 | 148 | 149 | 149 | 0 | Yes |
| Soi main window | 1 | 148 | 148 | 148 | 0 | Yes |

A separate WindowServer query found both windows on virtual display 148 before correction. After correction both windows were onscreen. Their final positions and dimensions matched the countdown snapshot. Neither window needed a size write. An independent read of macOS desktop membership also placed the two windows on separate virtual displays. macOS assigned WeChat a new desktop ID on its replacement display.

The local companion-window-layout event at 10:31:28 UTC recorded three tracked windows and two exact placements. A third window had no position write and remained on display 148 with target 149. This run verified the two reported main windows. It did not verify placement of every application or reproduction of the original Spaces.

The Swift tests completed with zero failures. The browser transport harness test was skipped. Both app bundles passed strict signature and property list validation.

## Build 36 follow-up

During the same virtual-only session, a read-only AX query identified the third application's main window as a native fullscreen window. Its process was the ChatGPT executable with bundle identifier `com.openai.codex`. The window belonged to a single-window fullscreen Space on display 148. Its AX position was read-only and its fullscreen flag was writable. Build 35 skipped fullscreen elements before issuing a position write. Its event recorded no AX write code and did not record the window number or skip branch.

Build 36 takes a WindowServer inventory across desktops at countdown start and refreshes it before the switch. Geometry survives an incomplete AX enumeration. A read-only probe using the updated capture code recorded two fullscreen windows of the same application on different inactive desktops. The app exposed an AX handle for only one. Both windows had distinct, uniquely matching native AppKit window-selection menu items. The probe did not press them.

A regression test supplied 24 window numbers from one application on three displays, with overlapping bounds and only one onscreen row. It verified every original screen, local origin and size and excluded an offscreen surface without a Space. A separate placement simulation used fake WindowServer and AX calls with all 24 windows initially on one display. All 24 finished at their saved frames across the three replacements, including a fullscreen exit, move and re-entry. Rejecting the fullscreen position write yielded 23 exact placements and restored the affected window’s fullscreen state. The Swift suite passed with the optional browser transport harness skipped.

Live acceptance for build 36 still requires a disconnect with ordinary windows on multiple desktops and a standalone fullscreen window on the external screen. Check the final screen, position, size, and fullscreen state for each window. The native Window menu fallback and fullscreen transitions can change the active desktop. Split View groups, minimized windows, and hidden applications are preserved. Their geometry may remain under macOS control.
