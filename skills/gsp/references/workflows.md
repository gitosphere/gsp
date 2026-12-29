# Gitosphere workflows

Use only the sections relevant to the request. Examples use placeholders such
as `PROFILE`, `OWNER/REPO`, `ACCOUNT` (a DID or a handle), and `NUMBER`;
resolve them before execution. Verify every command and option against the
installed executable's help.

## Authentication and environment

For authenticated operations, inspect:

```sh
gsp --profile PROFILE auth status --json
```

Check `result.serverOrigin`, `securityRealmID`, `account`, `sessionStore`,
`expiresAt`, `refreshable`, and `sessionStoreCleanupPending`. Keep the selected
profile and deployment explicit throughout the task. A normal authenticated
request can refresh an expired but refreshable session. If it fails, interpret
the actual error before deciding whether interactive login is needed.

A PDS OAuth session ends two weeks after `auth login`, however often it is
refreshed. When `pdsSessionExpiresAt` is present, it shows that time; ask the
user to log in again before it for long-running or unattended use. After the
session ends, refreshes fail with `OAuthAuthorizationRejected` (`invalid_grant`)
and the message says to run `auth login` again.

When login is required, the user completes OAuth for the intended account.
`auth login ACCOUNT` is interactive; `--non-interactive` is not a substitute for
user consent. For SSH, `--no-browser` and `--callback-port PORT` support a browser
on the user's machine with a matching SSH port forward. Treat the authorization
URL as sensitive and do not copy it into Issues, PRs, or validation artifacts.

For `auth login`, omitting `--session-store` selects the platform default,
even when the profile currently records another store. On macOS this is
Keychain; on Linux it is file storage, because Linux has no Keychain backend.
On Linux, `--session-store keychain` (or a profile that records Keychain)
prints one warning on stderr and uses file storage; `auth status --json` then
reports `sessionStore: file`. Specify `--session-store file` to choose file storage
for that login. The selected store is recorded in the profile after successful
login; status and logout use that recorded store. File storage is protected
local JSON, not encrypted storage. Do not switch stores or profiles merely to
bypass a failure. Switching stores uses a new OAuth login and can require
access to the old store. With
`sessionStoreCleanupPending: true`, use the documented same-profile login
recovery; do not delete session files or lock files manually. File-store
diagnostics may inspect ownership, permissions, and symlinks without reading
secret contents. Each host authenticates independently.

## Discovery, clone, and remote setup

```sh
gsp repo search QUERY --json --non-interactive
gsp --profile PROFILE repo view OWNER/REPO --json --non-interactive
gsp --profile PROFILE repo clone OWNER/REPO DESTINATION --dry-run --json --non-interactive
gsp --profile PROFILE repo remote set OWNER/REPO --dry-run --json --non-interactive
```

Search is public and can run without login. This does not imply that viewing
private content, cloning, or modifying a repository is anonymous. Resolve the
repository identity, deployment, and destination before clone/remote setup.
Remove `--dry-run` only for an authorized setup operation. Remote setup changes
local Git configuration; do not add `--force` without resolving the conflict.

The CLI configures the installed credential helper. Let Git invoke it through
the credential protocol; never call it to display credentials. Git must support
the required `authtype` and `state` capabilities. Report a capability failure
instead of embedding tokens in a URL or replacing the authentication mechanism.
After setup, use ordinary Git for branch, commit, fetch, and push operations
within the user's request. A successful clone or fetch does not grant push access.

## Organizations, members, access, and audit

```sh
gsp --profile PROFILE org get --organization ORG --json --non-interactive
gsp --profile PROFILE member list --repo OWNER/REPO --json --non-interactive
gsp --profile PROFILE member add --repo OWNER/REPO --account ACCOUNT --role reader \
  --idempotency-key REQUEST_KEY --dry-run --json --non-interactive
gsp --profile PROFILE access explain --kind repository --repo OWNER/REPO \
  --account ACCOUNT --action read --json --non-interactive
gsp --profile PROFILE audit list --max-count 50 --json --non-interactive
```

Organization commands resolve public names or explicit immutable IDs. Member
commands target an organization or repository; confirm the target, principal,
current membership, and requested role before adding, updating, or removing.
Use the separate `space member` commands only for requested Space membership
changes. Do not escalate a Gitosphere role or alter Space membership as an
automatic response to an access denial.

`access explain` asks the server to evaluate policy. An evaluated denial returns
a result on stdout with exit status `5`; it is not necessarily an error envelope.
Use the returned decision and reasons, not a locally reconstructed role hierarchy.
Audit reads are scoped to the authenticated caller and realm. Keep reports
limited to the requested evidence; do not export raw audit data unnecessarily.

## Pagination and structured output

Successful structured responses include `schemaVersion` and `result`, and may
include a request ID. Lists and searches use `--skip` and `--max-count` to
select the returned range. By default, results start at the beginning and
include up to 50 items. The CLI fetches all required API pages internally and
does not include a continuation cursor in JSON. To request a later range,
increase `--skip` while keeping the same profile, repository, and filters. Do
not claim a consistent snapshot across concurrent changes. Specify
`--state all` to include closed Issues.

## Issues and Markdown writes

Inspect the target with `issue view NUMBER --repo OWNER/REPO --json` first for
an edit or state transition. Use `--repo` to avoid ambiguous clone context.
Before filing a new Issue, look for an existing one by its words, not only its
title: `issue list --search WORDS --state all` matches titles, bodies, and
comments, and `pr list --search WORDS --state all` does the same for PRs.
Add `--sort updated --order desc` to see the most recently changed first.

```sh
gsp --profile PROFILE issue create --repo OWNER/REPO --title TITLE \
  --body-file issue.md --idempotency-key REQUEST_KEY --dry-run --json --non-interactive
gsp --profile PROFILE issue edit NUMBER --repo OWNER/REPO --body-file issue.md \
  --idempotency-key REQUEST_KEY --dry-run --json --non-interactive
```

For the authorized write, remove `--dry-run`, keeping the reviewed input. Read
the Issue back and compare the actual body, including newlines and literal
backslash sequences. Do not pass JSON-escaped Markdown as a shell argument.
Close/reopen use the same inspect, target, idempotency, and read-back discipline.
Every write generates a key when `--idempotency-key` is omitted, but automation
that may retry should supply one. Reuse a key only for identical logical
requests; an idempotency conflict is not permission to try a fresh key.

Issue comments are writes too. Add one with `issue comment NUMBER --body-file
comment.md`, and take a comment's `uri` from `issue comments NUMBER --json`
before editing it. Only the comment's author can edit it, and an edit replaces
the body only. Read the comment back after creating or editing it.

```sh
gsp --profile PROFILE issue comment NUMBER --repo OWNER/REPO --body-file comment.md \
  --idempotency-key REQUEST_KEY --json --non-interactive
gsp --profile PROFILE issue edit-comment NUMBER --repo OWNER/REPO --comment COMMENT_URI \
  --body-file comment.md --idempotency-key REQUEST_KEY --dry-run --json --non-interactive
```

On revision conflicts, fetch the current state and reconcile concurrent changes
with the user's intent before a new write. On interrupted mutations, inspect
the returned operation ID and supported `issue resume-mutation` workflow; retain
the same profile and repository. A repository without Issue records needs no
baseline step. `IssueBaselineRequired` means it holds older Issue records that an
admin must review and adopt; adoption is an administrative migration, not routine
repair for a failed edit. Do not adopt or reset data automatically.

## Pull requests, reviews, and merges

Use native Gitosphere commands for PRs. Inspect existing PRs to avoid duplicates,
and confirm the exact repository, base, head, and commits before creation.

```sh
gsp --profile PROFILE pr list --repo OWNER/REPO --json --non-interactive
gsp --profile PROFILE pr create --repo OWNER/REPO --base BASE --head HEAD \
  --title TITLE --body-file pr.md --idempotency-key REQUEST_KEY \
  --dry-run --json --non-interactive
gsp --profile PROFILE pr view NUMBER --repo OWNER/REPO --json --non-interactive
```

Push the authorized branch to the intended Gitosphere remote before creating
the PR. Do not publish it to a GitHub mirror instead. Use `Closes #N` only when
the change completes the Issue; use `See #N` for partial work. Preserve the body
with a file and confirm it through read-back after creation or editing.

Reviews and comments are writes. If requested, inspect the current PR and round,
then use the installed `pr review` options (`--comment`, `--approve`, or
`--request-changes`) and body-file support. Supply a stable key where supported.
`pr comment --dry-run` and `pr review --dry-run` have the server check and sign the
record without writing it to your PDS; repeating the write with the same key
returns the same record.

```sh
gsp --profile PROFILE pr comments NUMBER --repo OWNER/REPO --json --non-interactive
gsp --profile PROFILE pr comment NUMBER --repo OWNER/REPO --body-file comment.md \
  --idempotency-key REQUEST_KEY --json --non-interactive
gsp --profile PROFILE pr edit-comment NUMBER --repo OWNER/REPO --comment COMMENT_URI \
  --body-file comment.md --idempotency-key REQUEST_KEY --dry-run --json --non-interactive
```

`pr comment` takes `--at PATH:LINE` (or `PATH:START-END`, `base:PATH:LINE` for a
removed line, `PATH` for the whole file) for a finding on the diff, and `--blocking`
for one that must be resolved before merging. The lines must be inside one hunk of
`pr diff --round ROUND`; for code outside the diff, comment on the pull request
without `--at`. On `InvalidDiffLocation`, pick lines from the ranges in the message. Only a
comment's author can edit it with `pr edit-comment`; take its `uri` from
`pr comments --json`. Editing replaces the body only and keeps the round and
position. Reply to a comment with `pr comment NUMBER --reply-to COMMENT_URI`; replies
are one level deep and inherit the comment's round and location. In
`pr comments --json`, group replies by `replyTo`, and use `context` for the
commented lines and `locationChanged` to see whether an earlier-round location
still matches the current round. Read the comment back after creating or editing it. Keep verification evidence
separate from unverified scope and never infer approval from a request to read.

Read review bodies and decisions with `pr reviews NUMBER --json`; the reviewer DID is
`reviewer`, and `qualifying` marks the reviews the current decision counts. `pr status --json`
lists the counted approvers in `approvers`.

`requiredApprovals` comes from the ref rule of the base branch; see it with
`gsp ruleset check BRANCH`. A rule that requires approvals reports
`review_required` until enough qualifying approvals arrive. When it requires none, a PR
without qualifying approvals reports `not_required`, not `approved`. Inspect `mergeable`
and `blockingReasons` as well. Change requests, blocking findings, failed verification,
merge permissions, and head matching still apply. Older clients cannot decode
`not_required`; install a compatible CLI before updating the server. Repository
workflow instructions may still require a review independently of server policy.

A request to create a PR does not authorize merging it. For an authorized merge,
inspect `pr status` and `pr view`, pin the full expected head SHA, and verify the
merge with the supported dry-run before applying it:

```sh
gsp --profile PROFILE pr merge NUMBER --repo OWNER/REPO \
  --match-head-commit EXPECTED_FULL_SHA --idempotency-key REQUEST_KEY \
  --dry-run --json --non-interactive
```

The current merge/Issue-close contract requires `issueCloseVersion: 1` in the
dry-run response. On `MergeCloseContractUnavailable`, report incompatibility;
do not bypass the gate. A merge can succeed while auto-closing Issues fails:
stdout retains the merge result and `issueCloseResults`, stderr can report
`IssueAutoCloseIncomplete`, and the process exits `3`. Inspect those results
before retrying. Resume supported incomplete work with the same profile,
repository, PR, expected SHA, and key; do not create another merge or reinterpret
the entire operation as failed. Verify final PR and Issue states separately.

To close a PR without merging it (for example, a throwaway acceptance PR):

```sh
gsp --profile PROFILE pr close NUMBER --repo OWNER/REPO \
  --comment-file reason.md --idempotency-key REQUEST_KEY --non-interactive --json
```

A dry-run close runs first, so a PR that cannot be closed gets no comment.
The comment is posted before the close. If the close fails after the comment,
stdout keeps the comment, stderr reports `PullRequestClosePending`, and the
process exits `3`; retry with the same key to close without a second comment.
`PullRequestCloseRefused` instead means someone else closed or merged the PR
after the comment; do not retry, check it with `gsp pr view`.
Delete the head branch only after the PR is closed, because an open PR without
its head cannot show its diff. `gsp pr reopen NUMBER` opens a closed PR again
with the same options; push the head branch back if the output warns that it is
missing.

## Failure handling

Use process status as the first discriminator, then parse any JSON error on
stderr. The error envelope has top-level `schemaVersion`, `exitCode`, and `error`;
fields such as `category`, `code`, `retryable`, `retryAfterSeconds`, and `requestId`
are under `error`. Human-readable messages are diagnostics, not stable selectors.
Inspect stdout too, because a nonzero exit can accompany a decision or partial
result. If an older CLI emits text instead, preserve its process status and safe
diagnostic rather than inventing JSON fields.

| Exit | Meaning | Action |
| --- | --- | --- |
| 0 | Success | Inspect the result and verify writes when applicable. |
| 1 | Unexpected failure | Inspect safe diagnostics and establish any write outcome. |
| 2 | Cancelled | Stop; do not automatically restart the operation. |
| 3 | API failure | Inspect the error code, compatibility, conflicts, and partial results. |
| 4 | Authentication/session failure | Diagnose the selected profile/store; use same-profile login only when needed. |
| 5 | Access denied | Inspect a returned decision or error; do not escalate privileges automatically. |
| 6 | Event cursor expired | Drop the saved cursor, read the current state again, then follow new events. |
| 64 | Invalid usage/configuration | Recheck installed help and explicit target configuration. |
| 75 | Temporary failure | Respect retry metadata; retry safe reads within a bounded budget, reconcile writes first. |

When a write fails after its request may have been sent (`error.category` is
`transport`, `temporary`, `unexpected`, or `cancelled`, or `error.retryable` is
true) and gsp generated its key, the error carries `error.idempotencyKey`. Retry
the same command with `--idempotency-key` set to that value so the write applies
at most once; do not retry with a fresh key. A key you supplied is not echoed.
For `invite create`, a retry that replays an invitation which was in fact
created does not return its code again; if the code was lost, revoke that
invitation and issue a new one.

A missing target exits 3. `ResourceNotFound` means the selected repository (or
organization) does not exist or you cannot read it; the two are not told apart.
`RecordNotFound` means the repository was found but the Issue, pull request, or
notification you named was not. Tree, blob, and diff reads, and mention candidates,
also answer `ResourceNotFound` for a missing path, revision, Issue, or pull request;
the message says which.

Writes that cannot be undone, or that remove another account's access (`invite
revoke`, `member remove`, `access suspend`, `ruleset delete`, `milestone delete`,
`org syncer remove`, `repo deactivate`, `space delete`, `space member put`, and the
comment and body deletions), ask `[y/N]` on a terminal. Without a prompt (`--json`,
`--non-interactive`, or no terminal) they exit 64 with `--yes is required ...` and
send nothing. Pass `--yes` only for a write the user authorized; `--dry-run` never
asks.

`retryable: true` does not prove that repeating a write is safe. A timeout or lost
response can occur after a mutation was accepted. Preserve operation IDs and
idempotency keys privately for recovery, verify current state, and report an
unresolved outcome when the available interface cannot establish it.
