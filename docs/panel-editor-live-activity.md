# Local panel editor and Live Activity candidate — 1 December 2026

This is local work, not a published release or a physical-device acceptance report.
The candidate identifies as 1.13.0 (292); no GitHub release/feed/tag was changed.

## Live Activity

| Operation | Source quantity | User-visible presentation |
| --- | --- | --- |
| Download any archive | Actual received/expected bytes | Stage percentage and formatted bytes; unknown total stays indeterminate |
| Community Apps installation | Completed files, including required assets/FALs | Percentage in compact island; explicitly labelled files when expanded |
| FW Packages installation | 200 internal work units per file: staging/verification and activation | Percentage only; internal work units are never labelled as files |
| Firmware staging | Aggregate bytes of the six updater files | Sending-to-Flipper percentage and bytes, not a claim that flashing has finished |

Community base/extra downloads say which archive is being transferred (1 of 2,
2 of 2); progress is per visible stage/archive, not an invented overall duration.
Unknown Content-Length is not zero or 100%. Unfinished work is not rounded up to
100%. Success still follows existing SHA/MD5, compatibility, commit and rollback
rules. The durable FW Package progress numerator/denominator use the same units.

Updates remain coalesced. A byte callback is bound to a run and phase/file scope;
late download/write callbacks cannot overwrite a later phase or a replacement
activity. Terminal FIFO/cancellation/heartbeat behavior remains. Optional new
Codable fields preserve activities encoded by older versions.

The actual shared widget card uses native fonts/SF icons and a bounded SwiftUI
track. Tests check 320/393-point widths, actual filled pixels, unknown lengths,
legacy state and delayed callbacks. They do not prove iPhone background scheduling
or ActivityKit delivery on a physical phone.

## Panel editor

Settings → Flipper desktop opens the new screen. Probing capabilities is read-only.
Opening the editor is explicit and launches registered `Desktop` with an owned
nonce-bound argument. Existing apps are not stopped automatically. Saving uses the
existing Desktop Settings FAP on SD; the phone has no arbitrary file-write path.
The matching firmware/resources must advertise Runtime capability `p=1`.

- Visibility, order and startup are one confirmed layout save.
- Auto-switch interval is a separate confirmed save: Off/5/10/15/30/60s.
- A prior cosmetic setup is backed up on the phone before the first write in a
  session. Restoring it only stages a draft, using a fresh device generation;
  it is NOT an SD backup and does not replay old requests.
- An uncertain save blocks further writes until a fresh read. There is no
  automatic write replay. An unrelated app/session cannot be closed by Done.
- Native 128×64 preview PNGs use the production renderer and stock fonts/icons,
  sample data, and the exact page position/count. The status bar is omitted.

The firmware side defaults to the original three pages; Time is optional. These
new firmware changes must not be installed while the strict 4KiB reserve gate is
red. The previous verified local `panelnav1` candidate is separate and unchanged.
The Live Activity fixes can work independently of panel-editor firmware support.
