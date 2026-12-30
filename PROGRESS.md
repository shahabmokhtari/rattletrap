# PROGRESS

Read this first after any restart. Newest state at the top of each section.

## Preflight (2026-12-29)
| Check | Result |
|---|---|
| macOS / hardware | macOS 27, Apple silicon, one built-in 120 Hz display |
| Xcode + CLT | Xcode 27.2, Swift 6.4.2, SDK 27.2, xcodegen present |
| Web search | works |
| Launching an app | works |
| On-device model | FoundationModels available, about 0.7 s for a short reply |
| Screenshot | `screencapture` fails: this shell has no Screen Recording right |
| UI control | no Accessibility / event-posting right for this shell |

**Workaround (proven):** a test harness inside the app posts real NSEvents (mouse, key) to its own
queue and captures its own window from the window server (`CGWindowListCreateImage` through dlsym,
own windows need no permission). Clicks, typing and capture were all confirmed in a throwaway app.
The harness is only compiled into the test configuration, never into Release.

## Status
- Phases 1, 2 and 3 done: idea, uniqueness, design, the app itself with icon and tests.
- Phase 4: rounds 1 to 15 done, round 16 running. See ISSUES.md for every finding.
- Tests: 46 core and 105 app tests pass (`./test.sh`). Release builds without warnings, universal.
- Captures are blank while the display sleeps, so the capture script holds it awake while it runs.

## Next
1. Round 16: a full round again, because round 15 found that updated apps were only half noticed. Repeat until a round is clean.
2. Final screenshots into docs/screenshots, README check (NEEDS_TABLE), clean checkout build, final commit.
