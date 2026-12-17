# Extended catch collections: v1 and v2 stay separate

The original v1 catch journal and the optional `sanbit.collection.v2` format
are permanently separate histories. There is no automatic merge, migration,
import/export between versions, or repair. The codec never reads a filename
or touches a profile. This format does not enable a new save, add a fish, or
admit any profile; a future caller needs separate storage ownership approval.

An existing v1 row can lack weight or disposition. V2 must not guess those
values, duplicate a past catch, or drop its original. A future guide or
aquarium uses one read-only view of confirmed rows from the separate
histories, not two species lists. That view never copies v1 rows into v2
or changes the original v1 journal.
Stock fish caught in an independently owned v2 profile are new v2 rows, not
copies of v1 rows. V2 preserves catch order, including identical separate
catches, and never changes the numeric IDs of the nine stock entries.
A new v2 row may carry an integer `appearance_seed` from 1 to 2147483647
to preserve its specific size-class appearance and body variation. If
the field is absent, canonical v2 output leaves it absent; the codec
neither generates nor inserts a seed.

V2 remains off by default. A future writer must require opt-in and prove
ownership of a separate guarded v2 profile. Before acknowledging a catch
as saved, it must durably commit its entry and idempotency receipt as one
verified operation. A retry of the same receipt returns the confirmed
outcome without adding a row; an uncertain commit is not a success.
Existing v1 rows can already carry `receipt_id` and `receipt_fence_v1`
for the v1 shop/recovery workflow. They stay with that original journal.
This v2 codec accepts neither field; the future v2 receipt belongs to
its own guarded storage boundary, not to the serialized collection row.

`encode(rows, catalog_keys)` returns `{ok, error, text}` on every path; failed
calls have no usable text. `decode(text, catalog_keys)` exposes rows only on
success. `NONCANONICAL` means a value parsed and passed the schema checks but
its bytes do not reproduce canonical output. This includes alternate spacing
and duplicate JSON keys that a parser may otherwise discard. It is not a
license to reuse parsed rows, rewrite a file, or attempt automatic recovery.
`CORRUPT` denotes invalid JSON or ill-shaped values rather than this
canonicality failure. Legacy arrays, unsupported versions, size limits and
wrong catalog keys each have a separate failure reason.
