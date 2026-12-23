# Mathematical Repair and Deferral

## Adverse findings

Use adverse findings to identify the strongest supportable statement, feasible
repair, or precise unresolved obligation. Before deferring any part of a unit
with a proof defect, ill-typed statement, wrong theorem environment, omitted
hypothesis, sign or normalization mismatch, incomplete derivation, or
unsupported strengthening, determine which material the evidence still supports.

Classify each adverse finding by what the available evidence establishes.

1. A locally repairable statement, typing, proof, normalization, source, or
   computation defect.
2. A claim that is false or too strong as written but has a precise weaker or
   conditional formulation supported by the same idea.
3. An essential gap established by a verified obstruction or counterexample,
   missing fundamental construction or theorem, indispensable new data or
   assumption, or a research obligation beyond the current evidence and
   authorized scope.

## Bounded repair and independent recheck

After classifying the findings, batch related findings by dependency chain into
one repair packet containing the original evidence, current statement or proof,
affected dependencies and downstream uses, and explicit pass criteria. Do not
spawn one repair subagent per finding. For an authorized file-update or repair
endpoint, send a genuinely repairable packet to exactly one independent local
mathematical repair subagent, distinct from the adversarial reviewer and
controller, at the active normal research-mathematics tier. Give it ownership
only of the named mathematical unit and files, require it to preserve concurrent
edits, and allow one bounded repair attempt to return a candidate repair and
supporting evidence.
Use the critical-proof tier only when the bounded unit itself meets the
[critical-proof criteria](mathematical-integration.md#tier-and-scope).

Do not commission this repair pass for a retrieval, synthesis, or review-only
endpoint. Also skip it when independent review has already established an
essential gap whose indispensable missing evidence or research obligation
cannot be supplied within the current evidence and authorized scope. Record the
precise evidence, status, failed or inapplicable pass criteria, dependencies,
downstream uses, and deferred obligation instead. `proof-not-supplied`,
`review-pending`, and an unreviewed supplied proof do not establish an essential
gap and do not bar feasible authorized reconstruction.

If the candidate satisfies the packet's pass criteria, submit the candidate
repair text and affected dependencies to the required independent adversarial
[recheck](mathematical-integration.md#independent-review). For an authorized
file-update or repair endpoint, wait for clearance before restoring or
promoting the material in the requested files, including an intended
main-manuscript destination, and removing or resolving any in-scope promoted
duplicate in deferred material.

For an authorized file-update or repair endpoint, the default usage budget is one
consolidated adversarial audit, at most one bounded repair-subagent pass when a
repairable defect exists, and, only when a candidate edit exists, one
independent post-repair recheck. Retrieval, synthesis, and review-only endpoints
omit the repair pass. There is no automatic second correction pass; additional
repair iterations require an explicit user request.

## Record the unresolved remainder

If the repair attempt cannot satisfy the pass criteria, or the independent
recheck does not clear the candidate, stop without another repair iteration.
Failure of this bounded attempt does not establish that the idea is false or
that the gap is essential. For an authorized file-update or repair endpoint,
write the unresolved remainder as a precise executable task in the project's
designated deferred-material or equivalent open-obligation surface only when
that durable record is within the requested file scope. Otherwise, return the
same task and disposition in the response without writing a tracking file.
Label it `repair-pending` or `essential gap` according to the evidence rather
than treating deferred placement as a mathematical classification.

When an authorized file-update or repair endpoint includes a durable deferred
record, the entry must include the exact repair or research task, original
evidence and current statement, required evidence or inputs, acceptance test,
affected dependencies and downstream uses, and intended destination. Defer only
the unsupported remainder, retain independently supported material at its
requested destination, and use the deferred entry as a durable work queue. A
read-only response disposition records the same fields without writing them.
A vague label such as `conditional`, `non-rigorous`, `future work`, or `needs
proof` is not a promotion criterion. For an authorized file-update or repair
endpoint, when a later repair satisfies the acceptance test and independent
review, promote it within the requested file scope and resolve the in-scope
deferred task.

## Web Chat Pro boundary

Keep the current run independent of consumer ChatGPT and Web Chat Pro repair
handoffs. Do not assume these sessions can read uncommitted or local-only
changes. Do not automate a repair handoff, sign in to, message, or control a
consumer ChatGPT or Web Chat Pro session for that purpose. This prohibition does
not block read-only retrieval of the user-supplied conversation through an
already authenticated browser. Do not require the user to paste a repair
packet or return a repair response or export during the current run. A future
user-operated Web Chat Pro session may inspect a durable deferred task created
by an authorized file-update or repair endpoint after it has been committed and
pushed under separate authority. Any later response or export is a repair
proposal requiring independent review.
