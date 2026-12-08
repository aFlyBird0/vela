# Retina physical display replacements

WindowServer recorded the two build 35 replacement displays with 1× backing on December 8 at 18:31 local time. Build 36 used the same mode-selection code. Both physical Retina modes exceeded the ordinary virtual display budget. Vela selected 1× during creation and rounded the built-in display's logical height up by one point.

Build 37 uses the physical source's current backing and logical dimensions for representable 1× and 2× modes. The native bridge accepts an over-budget request only after checking the online physical source and its mode. The remote custom display and shared privacy display use their existing limits. Companion blackout checks the prepared replacements before the physical transition and samples independent desktop modes again after the commit.

| Physical output | Logical desktop | Original backing | Build 35 backing | Build 37 measured backing |
| --- | --- | --- | --- | --- |
| Built-in | 2056 × 1329 | 4112 × 2658 | 2056 × 1330 | 4112 × 2658 |
| External | 2560 × 1440 | 5120 × 2880 | 2560 × 1440 | 5120 × 2880 |

At 19:02 the signed build 37 replacement-mode probe created both virtual displays while leaving the physical outputs online. It read the active modes of both replacements together and returned success. WindowServer logged creation of displays 151 and 152 before terminating either one. An external polling process missed the transient additions. A fresh process confirmed only the two original screens remained, with the original modes, primary and arrangement. This test covered creation and removal. End-to-end physical disconnect and remote streaming quality were not tested.

The Swift suite passed with the optional browser transport harness skipped, and all 19 web tests passed. The host and embedded controller passed strict signature and bundle metadata checks.
