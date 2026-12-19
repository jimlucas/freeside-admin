# Freeside Admin development instructions

- Target the installed Freeside 3.93 system; consult `jimlucas/Freeside` on `FREESIDE_3_BRANCH` rather than master for the upstream implementation.
- Before implementing or changing a display, inspect the corresponding legacy renderer and native model methods. Cross-reference applicable global Freeside configuration options in `FS::Conf` and individual employee preferences (including `$curuser->option(...)`). Honor existing settings and defaults rather than inventing equivalent settings. If local behavior may differ from upstream, identify the difference and confirm ambiguous choices with the user.
- Record applicable configuration keys, employee preferences, and their effects in the administrator documentation. Test both enabled and disabled values and relevant fallback cases.
- Keep current development read-only; preserve native employee authorization and agent/customer scoping. Do not add write operations or change existing data/configuration without explicit approval.
- Keep release changes scoped, update version and changelog, and distinguish automated checks from live integration acceptance.
