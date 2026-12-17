# Extended catch collections: v1 and v2 stay separate

The original v1 catch journal and the optional `sanbit.collection.v2` format
are permanently separate histories. There is no automatic merge, migration,
import/export between versions, or repair. The codec never reads a filename
or touches a profile. This format does not enable a new save, add a fish, or
admit any profile; a future caller needs separate storage ownership approval.

An existing v1 row can lack weight or disposition. V2 must not guess those
values, duplicate a past catch, or drop its original. A future view can show
the histories separately, but showing them does not mean converting them.
Stock fish caught in an independently owned v2 profile are new v2 rows, not
copies of v1 rows. V2 preserves catch order, including identical separate
catches, and never changes the numeric IDs of the nine stock entries.

`encode(rows, catalog_keys)` returns `{ok, error, text}` on every path; failed
calls have no usable text. `decode(text, catalog_keys)` exposes rows only on
success. `NONCANONICAL` means a value parsed and passed the schema checks but
its bytes do not reproduce canonical output. This includes alternate spacing
and duplicate JSON keys that a parser may otherwise discard. It is not a
license to reuse parsed rows, rewrite a file, or attempt automatic recovery.
`CORRUPT` denotes invalid JSON or ill-shaped values rather than this
canonicality failure. Legacy arrays, unsupported versions, size limits and
wrong catalog keys each have a separate failure reason.
