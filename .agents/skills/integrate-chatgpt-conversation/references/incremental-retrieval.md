# Incremental Retrieval

Use incremental retrieval by default for a previously read conversation,
especially when asked for its latest rounds.

1. Locate the retained original text and its completeness record in working
   context, source artifacts, or original tool outputs. The reusable prefix
   needs verified history-start evidence, ordered roles and turn identities or
   positions, complete bodies, and an exact last complete turn. A manuscript
   note, count, hash without its text, summary, or unresolved truncated capture
   does not supply that prefix.
2. Open the exact live identity and retrieve back to an overlap with that prefix.
   Match exposed message or turn identities, roles, order, and the full content
   of at least one complete known question and answer pair. If the boundary is
   ambiguous, extend the overlap with adjacent turns until their content and
   order identify a unique position, including when stable identities are
   unavailable. A matching title or conversation identifier alone is insufficient.
3. Retain only the prefix through the last verified overlap message. Retrieve
   the complete contiguous live suffix through the newest visible turn,
   including selected passages and attachment markers. Replace any previously
   retained turns after the boundary with this suffix, accounting for changed
   or removed turns and rechecking their affected dispositions. Check each
   newly retrieved body for truncation and recover failed new responses with
   [Transcript Completeness](transcript-completeness.md). If a retained turn
   fails to render, reuse its complete recorded body only when the live overlap
   and stable identities support it and there is no evidence of an edit or
   branch change.
4. Stop older pagination or upward scrolling at the verified overlap. Reuse the
   prefix's history-start evidence; do not scroll to the top, re-extract its
   unchanged bodies, or repeat unaffected mathematical reviews merely to make
   the retrieval current. Recheck the live overlap, suffix and newest turn after
   hydration before downstream work.
5. If overlap mismatches, an earlier edit or regeneration is exposed, or the
   selected branch changes, extend recovery back to an unchanged verified
   boundary and replace the affected suffix. Read from the beginning if you
   cannot verify that the retained prefix belongs to the current branch
   through that boundary, or if its original history-start or body-completeness
   evidence is missing.

As part of the [completeness evidence](transcript-completeness.md#completeness-evidence-and-invalidation),
record the reused prefix's capture boundary and verification date, the live
overlap identities and content check, the newly retrieved range, and the latest
turn. Distinguish reused evidence from freshly read text. Do not claim that
the whole history was re-read.
