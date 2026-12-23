# Transcript Completeness

## Authenticated-browser extraction

When using a browser, verify the applicable history boundary. For a follow-up,
use [Incremental Retrieval](incremental-retrieval.md) to establish the overlap.

1. Enumerate each visible batch of role-bearing messages. Record exposed turn identities or positions, roles, exact character lengths, interruption or error states, and attachment markers. Extract the batch before scrolling can remove it from the DOM.
2. Accumulate turns across batches in chronological order. Match overlaps using stable exposed identities or verified neighboring content and ordering. Identical text can occur in distinct turns; do not deduplicate by text alone.
3. Extract the complete text of the initial read or the live overlap and contiguous suffix in a follow-up. Split long messages into fixed, non-overlapping ranges small enough to avoid tool-output truncation. Concatenate ranges in order and verify that their total length equals the measured message length.
4. Load older turns until the beginning of the accessible history is established on an initial read, or stop at the verified overlap on an incremental follow-up. A stable DOM container count does not prove either boundary: virtualized pages can replace messages while keeping the same count. If ordering, overlap, or the applicable history boundary cannot be verified, report retrieval as incomplete.
5. Record attachment names and markers that may sit outside normal message containers.
6. After a short hydration wait or meaningful reload, recheck the exact conversation identity, verified overlap and newly retrieved sequence, message lengths and content, and newest visible turn. Resume extraction if hydration or newer content changed them; an unchanged retained prefix does not require another full read.
7. Continue recovery while it produces new evidence. Stop at a genuine authentication, permission, missing-resource, or persistent-rendering blocker and report what remains inaccessible.

## Attachment evidence

Verify required attachment bodies separately from the transcript. Inspect each
with an appropriate authorized reader or state that its body remains outside
the evidence boundary. Preserve visible attachment markers in either case.

## Completeness evidence and invalidation

Before claiming "fully retrieved", "all turns", or "nothing omitted", keep a
per-conversation evidence record in working context. Record the exact identity,
retrieval surface, first and last turn identifiers or opening excerpts, how the
history start was established or validly reused, observed counts and their
units (messages or paired turns), pagination boundary, unresolved truncation,
and attachment limits. A coverage matrix built from a recent-turn window
cannot certify the whole conversation unless that window joins a complete
retained prefix through the verified overlap.

Keep retrieval evidence and review history in working context by default.
Write these details to a file only when the user or project rules explicitly
require them and the current request authorizes that write. An existing
[disposition record](downstream-integration.md#disposition-records) alone
does not justify adding a retrieval log. Report any limits that affect the
requested result.

If a user correction or another surface reveals earlier missing turns,
invalidate the prior completeness claim and whole-source coverage clearance.
Preserve already supported work, recover the missing history, rebuild the
source inventory, and recheck affected dispositions before repeating a
whole-source claim. Do not use the existing TeX or its prior retrieval note as
independent evidence that the source was fully read.

## Retrieval completion

The workflow is complete only when retrieval satisfies all of the following:

- exact conversation identity appropriate to the supplied mention or URL;
- verified start-of-history evidence from the current read or a validated retained prefix, and the per-conversation completeness record, not merely connector pagination exhaustion;
- every accessible turn on the current branch covered by the full initial read or by a verified retained prefix and its contiguous live suffix, in chronological order with its role and no per-item truncation;
- the newest visible turn after hydration is complete;
- visible interruption, failure, and attachment markers; and
- an explicit attachment boundary for every attachment needed downstream.
