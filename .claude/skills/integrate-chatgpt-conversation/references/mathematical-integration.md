# Fail-Closed Mathematical Integration

## Classification

The mixed-tier controller must not certify the conversation's mathematics or
clear a proposed change because the transcript is confident, detailed, or
internally coherent. Automatically treat a candidate file update as
mathematical when it could add, remove, strengthen, weaken, restate, or reorder:

- a theorem, lemma, proposition, corollary, definition, conjecture, or claimed
  consequence;
- a proof step, formula derivation, hypothesis, quantifier, domain, map, sign,
  constant, normalization, limit, convergence claim, boundary case, or
  well-definedness assertion; or
- a citation, source statement, computation, or example used to justify one of
  those items.

If classification is uncertain, trigger the audit. Classify an edit as purely
editorial or mechanical only when the controller can identify why every printed
claim, hypothesis, dependency, proof role, and source attribution remains
unchanged.

## Source evidence and proof status

For each mathematical unit, locate both its statement and any supplied proof,
not just its formula or numerical checks. Include that proof and its exact
source locator in the existing bounded review packet. Review the supplied
argument before commissioning reconstruction or a replacement proof; do not
open a fresh research task merely because integration has not reviewed it yet.

Keep source evidence, review status, and editorial placement separate in the
coverage matrix and any deferred entry:

- `review-pending`: a proof is supplied but independent review is incomplete;
  name the existing proof and the unchecked steps. The task is to review it.
- `access-blocked`: the needed proof or certificate body is inaccessible;
  identify the missing item and do not infer a mathematical gap.
- `repair-pending`: review found a concrete defect; identify its location,
  failed step, and repair acceptance test.
- `proof-not-supplied`: no proof was found within the verified source scope;
  state that scope, not that no proof exists.
- `verified`: independent review cleared the exact statement and dependencies;
  retain its proof location and verification evidence even if placement remains
  deferred by user instruction.

Use `essential gap` only under the adverse-finding criteria in
[Mathematical Repair and Deferral](mathematical-repair.md). Do not turn
`review-pending` into `repair-pending` or `essential gap` by inaction, and do not
describe the agent's unfinished verification as an unfinished mathematical
proof. A successful finite calculation closes only the steps it establishes;
it neither replaces the supplied general argument nor excuses leaving that
argument unreviewed without an explicit review boundary.

When later evidence re-proves a recorded identity, compare statements,
normalizations, hypotheses and proof mechanisms. Distinguish a genuinely new
result from an independent proof or a new certificate of the same result.
After clearance, reconcile the affected statement's status across the current
manuscript, deferred tasks, coverage matrix and dispositions: close the resolved
steps, point to the accepted proof, and leave only the exact residual tasks.
Preserve dated historical limitations as history, not active obligations.
Reuse valid review evidence while the claim and dependencies are unchanged;
this reconciliation does not require another review agent or a new tracker.

## Independent review

Before returning a substantive mathematical assertion or verdict, or before any
mathematical edit, assemble a bounded, source-bound pre-audit packet containing
the original transcript proposal; every supplied proof and exact source locator;
the current project statement or proof; the exact candidate text and, when a
file change exists, its delta from the current text; explicit pass criteria;
every affected claim; and all dependencies and downstream uses needed to assess
it. Give that packet and its original source evidence to a fresh, independent,
read-only reviewer at the normal research-mathematics tier, subject to the
[critical-proof criteria](#tier-and-scope). Do not send the
whole transcript or manuscript by default; expand the packet only when the
reviewer identifies additional context required for a valid judgment.
Include the source-first coverage rows for the affected examples or units. Ask
the same reviewer to check both the correctness of proposed mathematics and
whether a source claim or proof role was omitted or misclassified as background.
A review of manuscript changes alone cannot clear source coverage; this check
does not require an additional reviewer or repair loop.

For an adverse independent finding, read [Mathematical Repair and Deferral](mathematical-repair.md)
before deciding whether to repair or defer an affected unit.

Prepare only a candidate change the reviewer establishes, repairs, or explicitly
preserves as conditional, heuristic, or open. For the post-edit recheck, provide
the complete source-bound packet: the original proposal, supplied proof and
locators, pre-audit pass criteria and disposition, final candidate and exact
delta, and every affected dependency and downstream use. Reuse the original
adversarial reviewer for this ordinary recheck by default; require a fresh
reviewer only for a main theorem, a possible fatal gap, or another explicit
critical-proof freshness requirement. The writer, repairer, and mixed-tier
controller cannot perform this clearance. Obtain both reviews before applying
the final mathematical edit. If a required review or evidence is unavailable,
keep the edit or substantive mathematical verdict pending and record the exact
review or access blocker using the statuses above. Reserve proof repair for
defects identified by independent review.

Reuse a mathematical clearance only when the exact claim, source proof and
support, source locators, dependencies, and downstream uses remain unchanged.
Any change to one of those inputs invalidates the affected part of the clearance
and requires a new bounded review of that part; unaffected clearance may remain
valid.

## Tier and scope

Route an ordinary question about theorem truth, hypotheses, well-definedness,
signs, normalizations, or a local proof gap to the normal research-mathematics
tier. Reserve the critical-proof tier for a main theorem, a possible fatal gap,
a long dependent lemma chain, new proof search, an unresolved adversarial
challenge, or another unusually high-cost failure. Do not run transcript
retrieval, routine integration, or the entire manuscript at the critical-proof
tier solely because the conversation contains mathematics. A focused audit does
not become a whole-manuscript journal referee unless the user requests
manuscript-wide or submission review, or another active workflow requires it.

## Mathematical completion

Before reporting completion, confirm the following for each mathematical unit.

- For an authorized file-update or repair endpoint, obtain independent
  adversarial clearance or reduce the unresolved remainder to a precisely
  scoped executable task. Place supported material in the intended main
  artifact and write durable deferred tasks when those writes are in scope.
  A read-only endpoint instead returns the reviewed disposition and task in
  its response.
- Locate supplied proofs and obtain independent review. When blocked, record
  their source locators and mark them `review-pending` or `access-blocked` as
  appropriate.
- Link every cleared unit to its accepted proof and reconcile its affected
  active obligations. Keep distinct unresolved claims open even if they
  share a topic or formula. Report this reconciliation in the response for a
  read-only endpoint and in the scope-approved files for a file-update or
  repair endpoint.
- Complete the required independent mathematical pre-audit and final-candidate
  recheck for substantive mathematical changes.
