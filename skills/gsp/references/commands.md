# gsp command reference

Every command shown by `gsp --help` is listed here. The installed executable's
`--help` is still the authority for its options; check it before use, because a
server may reject an operation the client offers.

Common options apply to authenticated commands: `--profile`, `--json`,
`--verbose`, `--non-interactive`, `--timeout-seconds`, and `--session-store`.
`--verbose` also writes one `gsp timing:` line to standard error for each
stage of a command: the session lock, Keychain or session file reads and
writes, session refreshes, and each HTTP or XRPC request with its NSID, host,
and status. Each line gives the offset from the start of the process and the
duration in milliseconds. The lines never include tokens, bodies, or query
strings, and standard output is unchanged.
Lists take `--skip` and `--max-count` (default 50) and may take `--no-pager`.
Every write takes an optional `--idempotency-key` (generated when omitted) and
follows the rules in [workflows.md](workflows.md). Issue and PR commands select the repository with
`-R, --repo OWNER/NAME`; repository commands take a positional repository.
`ACCOUNT` below is a DID or a handle. gsp resolves a handle to its DID before
sending the request, and exits `64` when it cannot. The `OWNER` of a personal
repository is its account, as a DID or a handle; output always shows the DID.
An `OWNER` or `--organization` name that looks like a handle (contains a dot) is
always resolved as a handle; select an Organization with such a name by ID.

Roles in the "Who" column are the minimum Gitosphere role on the target
(`reader` < `writer` < `admin`, and `owner` has every `admin` permission).
"service admin" means the deployment's service administrator; Organization and
repository owners cannot use those commands. The server decides; treat the
column as guidance, not as a permission check.

## Authentication

| Command | Purpose | Who |
| --- | --- | --- |
| `auth login [ACCOUNT]` | Authorize and store a DPoP-bound session. Interactive OAuth; `--no-browser` and `--callback-port` support SSH, `--pds` overrides the PDS origin, and `--permission-set` selects the OAuth permission set (default `dev.gitosphere.authRepository`). After a successful login at a terminal, it may offer on stderr to add an email address for mention notifications (see `notify email`). | Any user |
| `auth status` | Show non-secret session status: account, server, realm, store, expiry, `refreshable`, and when present the PDS session start and end (`pdsSessionStartedAt`, `pdsSessionExpiresAt`). Does not refresh. | Any user |
| `auth logout` | Delete the selected profile's session. | Any user |
| `auth use PROFILE` | Select the default profile without changing its credentials. | Any user |
| `auth id-token --audience AUD --repo OWNER/NAME` | Issue a short-lived OIDC ID token for the signed-in account acting for one repository, for a relying party such as Claude API Workload Identity Federation. `--repo` is required and needs read access. `--lifetime SECONDS` (60-3600, default 300) sets how long it stays valid; `--output FILE` writes the token with mode 0600 instead of standard output. A token can be exchanged once, so issue one per exchange. A server without an ID token key fails with `IdTokenIssuerNotConfigured` (exit 3). | reader |

## Organizations and members

| Command | Purpose | Who |
| --- | --- | --- |
| `org create --name NAME` | Create an Organization. Supports `--dry-run`. | Any signed-in user; becomes owner |
| `org get --organization NAME` or `--organization-id ID` | Show an Organization. | Member |
| `org list` | List Organizations visible to you. | Any user |
| `member list` | List members of an Organization (`--organization`, `--organization-id`) or repository (`-R/--repo`, `OWNER/NAME` or a repository ID). | Member |
| `member add --account ACCOUNT --role ROLE` | Add a member with role `owner`, `admin`, `writer`, or `reader`. | admin |
| `member update --account ACCOUNT --role ROLE` | Change a member's role. | admin |
| `member remove --account ACCOUNT --yes` | Remove a member. Asks for confirmation unless `--yes` is given. | admin |
| `org syncer register --account ACCOUNT` | Register a dedicated account as the Organization's space syncer, so the server can read its Space repositories in the background. Opens the authorization page and waits for the outcome; sign in as the syncer account. `--no-browser` prints the URL and still waits; `--non-interactive` prints the URL and a request ID without waiting (read the outcome with `status --request-id`). Supports `--dry-run`. | owner |
| `org syncer remove --yes` | Remove the space syncer and try to revoke its session. Space membership stops following the Organization until a syncer is registered again. Asks for confirmation unless `--yes` is given. Supports `--dry-run`. | admin |
| `org syncer status` | Show the space syncer, its state, and when its session ends. `--request-id` shows the outcome of your registration. | Member |

Membership writes support `--dry-run`.
Gitosphere membership is separate from Space membership.

## Repositories

| Command | Purpose | Who |
| --- | --- | --- |
| `repo create NAME` | Create a repository and publish its record. `--public` stores metadata on your PDS; `--internal` or `--private` store it in a Space. | Any user |
| `repo view [REPOSITORY]` | Show a repository; defaults to the current clone. | reader, or anyone for public |
| `repo list` | List repositories visible to you. | Any user |
| `repo search [QUERY]` | Search public repositories; works without login. | Anyone |
| `repo deactivate [REPOSITORY] --yes` | Deactivate a repository. Its data is kept for 90 days; the output shows until when and the command to restore it. Asks for confirmation unless `--yes` is given. Supports `--dry-run`. | admin |
| `repo reactivate [REPOSITORY]` | Restore a deactivated repository within its 90 days. `OWNER/NAME` is looked up among the deactivated repositories in `repo list`; pass the ID when two share a name. | admin |
| `repo clone REPOSITORY [DIRECTORY]` | Clone with ephemeral Git grants and set up the credential helper. | reader |
| `repo remote set REPOSITORY` | Configure a repository-local remote and credential helper (`--remote`, `--force`). | reader |
| `repo tree [REPOSITORY]` | List files at `--ref` and `--path`. | reader |
| `repo blob PATH [REPOSITORY]` | Show a file at `--ref`. On a terminal, the content goes to `GSP_VIEWER`, then `bat --file-name PATH`, then the pager (`GSP_PAGER`, `PAGER`, `less`); an empty `GSP_VIEWER` or `--no-pager` writes it directly. Pipes, redirects, `--json`, and `--non-interactive` always get the bytes unchanged. `--color auto|always|never`. | reader |
| `repo diff BASE HEAD` | Show the unified diff between two exact commits (`-R/--repo`, `--color`, `--no-pager`). | reader |
| `repo repair-space-policy` | Point a private repository's Space at the current Gitosphere managing app. Use `--dry-run` first. | admin |

## Spaces

| Command | Purpose | Who |
| --- | --- | --- |
| `space member put --space URI --account ACCOUNT --read BOOL --write BOOL --yes` | Set both read and write permissions for a Space member. | Space owner |
| `space member add --space URI --account ACCOUNT --yes` | Older form replaced by `space member put`; prefer `put`. | Space owner |
| `space member list --space URI` | List Space members. | Space owner |
| `space delete --space URI --yes` | Delete the Space of a private repository after Gitosphere has fully deleted the repository (90 days after `repo deactivate`). The server is asked first; a Space still in use (`SpaceInUse`) or unknown to the server (`SpaceNotRetired`) is kept, exit 3. Your records in the Space are deleted; other members' records stay in their PDS. Supports `--dry-run`. | Space owner |
| `space delete --space URI --verification-space URI --yes` | Delete a disposable verification Space without asking Gitosphere. The two URIs must match. | Space owner |

Space commands support `--dry-run`, which validates without contacting the PDS.
Changing Space membership does not change Gitosphere roles.

## Service administration

| Command | Purpose | Who |
| --- | --- | --- |
| `traffic status` | Show admission limits and paused targets. | service admin |
| `traffic pause --target TARGET` | Pause new requests for `auth`, `invite`, `api-write`, `body-write`, `git-read`, `git-write`, or `git-push` (repeatable). | service admin |
| `traffic resume --target TARGET` | Resume paused targets. | service admin |
| `quota usage --scope SCOPE --subject SUBJECT` | Show usage for a `did`, `organization`, or `repository`. For a `did`, this includes how many issues, comments, pull requests, and reviews were created today and when the count resets. | Yourself, an active member, or a reader of the repository; service admin for any |
| `quota show --scope SCOPE --subject SUBJECT` | Show the effective limits; `default` scope is also accepted. | Same as `quota usage` |
| `quota list` | List configured quotas. | service admin |
| `quota set --scope SCOPE --subject SUBJECT` | Set `--repository-limit`, `--byte-limit`, `--push-limit`, or, for an account, `--daily-create-limit`. Limits you omit, except the daily one, are fixed at their current values. | service admin |
| `quota reset --scope SCOPE --subject SUBJECT` | Remove an override and return to the default. | service admin |
| `quota reconcile --scope SCOPE --subject SUBJECT` | Recalculate recorded usage. | service admin |
| `invite create` | Issue an invitation code. The code is shown only in the first successful response. A service admin may set `--max-uses` and `--expires-in-seconds`; anyone else issues one-use codes that last 30 days, within the monthly allowance. | service admin, or an admitted user with a verified email (`notify email set`) |
| `invite status` | Show how many invitations you can issue this month, and when the next month starts (00:00 Japan time on the 1st). `--did ACCOUNT` reads another account. | Any admitted user; service admin for `--did` |
| `invite list` | List invitation metadata without codes. | service admin for every invitation; anyone else sees their own |
| `invite revoke INVITE_ID --yes` | Revoke an invitation; it cannot be restored. Asks for confirmation unless `--yes` is given. | service admin |
| `invite redeem` | Redeem a code for your DID. Read it with `--code-file PATH` or `--code-file -`; otherwise it is prompted without echo. | Any user |
| `invite allowance set ACCOUNT` | Set the monthly allowance with `--monthly N` (`0` stops issuing), or return to the default with `--reset`. Codes already issued stay valid. | service admin |
| `access status` | Show your own service admission status. | Any user |
| `access list` | List service admissions; `--invited-by ACCOUNT` lists only the accounts admitted with that account's invitations. | service admin |
| `access grant ACCOUNT` | Grant service access. | service admin |
| `access suspend ACCOUNT --yes` | Suspend service access until `access resume`. Asks for confirmation unless `--yes` is given. | service admin |
| `access resume ACCOUNT` | Resume suspended access. | service admin |

Administrative writes support `--dry-run`.
Treat invitation codes as secrets.

## Access decisions and audit

| Command | Purpose | Who |
| --- | --- | --- |
| `access explain --kind KIND --account ACCOUNT --action ACTION` | Ask the server to evaluate a policy decision for an `organization`, `project`, `repository`, `space`, or `record` target. An evaluated denial exits `5` with the decision on stdout. | Member of the target |
| `audit list` | List secret-safe audit events visible to you. | Any user |

## Issues

| Command | Purpose | Who |
| --- | --- | --- |
| `issue create` | Create an Issue (`--title`, `--body`, `--body-file`, `--parent`, `--milestone NAME`). If the milestone cannot be set after the Issue is created, the error names the Issue: `IssueMilestonePending` (exit 75) means a retry with the same `--idempotency-key` sets it on that Issue; any other code means do not create the Issue again, and set it with `issue edit`. Without `--title`, an interactive run opens an editor: the first line is the title, the rest the body. | writer |
| `issue list` | List Issues. `--state open|closed|all` and relation filters `--parent`, `--related`, `--blocking`, `--blocked-by`, `--has-children`, `--blocked`, and `--milestone NAME` (open or closed). The fourth column is the author as `handle (DID)` and the last is the milestone; scripts should read `--json`. JSON adds `author`, `authorHandle`, and `milestone` (`milestoneId`, `name`, `state`). `--search WORDS` keeps Issues whose title, body, or comments contain every word (substring, up to 16 words); it adds a `MATCHED` column and `matchedIn`, and cannot be combined with relation filters or `--milestone`. `--sort number|created|updated` and `--order asc|desc` order the list or the search (default: ascending number); `updated` is the last change to the Issue itself, not its comments, and JSON adds `updatedAt`. A server that predates sorting fails with `SortUnsupported` instead of returning number order. | reader |
| `issue view ISSUE` | Show an Issue with its author as `handle (DID)`, its milestone, its relations and, except with `--json`, its comments. JSON adds `author`, `authorHandle`, and `milestone`. | reader |
| `issue edit ISSUE` | Edit the title or body (with no option, an interactive run opens an editor with the current title and body), or change exactly one relation (`--parent`, `--remove-parent`, `--add-sub-issue`, `--remove-sub-issue`, `--add-related`, `--remove-related`, `--add-blocking`, `--remove-blocking`, `--add-blocked-by`, `--remove-blocked-by`). Repeating a relation option is rejected. `--milestone NAME` replaces the milestone and `--remove-milestone` removes it; neither can be combined with content or relation edits. | writer |
| `issue close ISSUE` | Close an Issue. | writer |
| `issue reopen ISSUE` | Reopen an Issue. | writer |
| `issue comment ISSUE` | Add a comment (`--body`, `--body-file`; opens an editor when neither is given). `--dry-run` signs the comment without writing it. | writer |
| `issue comments ISSUE` | List an Issue's comments, oldest first. Edited comments carry `updatedAt`. | reader |
| `issue edit-comment ISSUE --comment URI` | Replace the body of a comment you wrote (`--body`, `--body-file`). The comment keeps its record key and creation time. | The comment's author, with writer |
| `issue delete-comment ISSUE --comment URI` | Delete the text of a comment. Gitosphere keeps only who wrote it, when, and who deleted it; the list shows `(deleted by ROLE at TIME)` in its place, and replies stay. The record in the author's PDS is not deleted. It cannot be undone: gsp asks first, and without a prompt it requires `--yes`. `--dry-run` only checks that the comment is an AT URI and, for `OWNER/NAME`, that the repository resolves; it sends nothing to the server, so it does not check that the comment exists or that you may delete it. Pass the repository by id (`--repo ID`) when you cannot read it by name. | The comment's author, a repository admin, or a service operator |
| `issue delete-body ISSUE` | Delete every version of an Issue's body. The title, number, state, relations, and comments stay; `issue view` shows `(deleted by ROLE at TIME)` in place of the body, and the body can no longer be edited. The records in the authors' PDS are not deleted. It cannot be undone: gsp asks first, and without a prompt it requires `--yes`. gsp reads the Issue for its URI; a service operator without a role passes it with `--uri`. | The Issue's author, a repository admin, or a service operator |
| `issue adopt-baseline` | Review existing Issue records with `--dry-run`, then adopt them with the returned `--source-digest`. Needed only when Issue changes fail with `IssueBaselineRequired`; a repository without Issue records adopts an empty baseline with its first Issue. An administrative migration, not routine repair. | admin |
| `issue resume-mutation OPERATION_ID` | Resume publishing and committing a prepared Issue mutation after an interruption. | The original writer |

`ISSUE` accepts `NUMBER`, `#NUMBER`, `OWNER/REPO#NUMBER`, or an Issue AT URI.
Passing `--body` or `--body-file` to `issue edit` stores the body as Markdown
even when the text is unchanged; an unchanged editor session sends nothing.
Without a terminal (`--non-interactive`, `--json`, or no TTY), no editor opens: `issue create` and
`pr create` then need `--title`, and `issue edit` and `pr edit` need a content option. The hidden
`--editor` flag of older versions is still accepted.

When gsp opens an editor, it sets `GITOSPHERE_EDIT_KIND` (`issue`, `pullRequest`, `issueComment`,
`pullRequestComment`, or `pullRequestReview`), `GITOSPHERE_EDIT_ACTION` (`create` or `edit`),
`GITOSPHERE_EDIT_NUMBER` (the Issue or pull request number, when there is one), and `GITOSPHERE_REPO`
(a value `--repo` accepts) in the editor's environment, plus `GITOSPHERE_PROFILE`,
`GITOSPHERE_SERVER_ORIGIN`, `GITOSPHERE_SECURITY_REALM_ID`, and `GITOSPHERE_ACCOUNT` when the run chose
them. gsp started inside the editor therefore talks to the same server and repository. Only
identifiers are passed, never a token, a session, or the body.

## Milestones

A milestone groups a repository's Issues by release or another goal. An Issue has at most one;
pull requests have none. Commands select a milestone by its name, which is unique in the
repository, open or closed, and case-sensitive. `-R/--repo` selects the repository. A missing
milestone exits 3 with `RecordNotFound`, a name already in use with `Conflict`, and a server
without milestones with `MilestonesUnsupported`. The writes support `--dry-run`.

| Command | Purpose | Who |
| --- | --- | --- |
| `milestone list` | The milestones, the earliest due date first and those without one last. `--state open|closed|all` (default `open`). JSON is `milestones[]` with `milestoneId`, `name`, `description`, `dueOn`, `state`, `openIssueCount`, `closedIssueCount`, `createdAt`, `createdBy`, `updatedAt`, `updatedBy`. | repository reader |
| `milestone view NAME` | One milestone, open or closed, with its Issue counts. | repository reader |
| `milestone create NAME` | Create an open milestone. `--description TEXT`, `--due-on YYYY-MM-DD` (shown only; nothing happens when it passes). | writer |
| `milestone edit NAME` | Change `--name`, `--description` (empty removes it), or `--due-on` / `--remove-due-on`; options left out keep their values. Issues keep a renamed milestone. | writer |
| `milestone close NAME` | Close a milestone. Its Issues do not change, and it can still be set on Issues. | writer |
| `milestone reopen NAME` | Reopen a closed milestone. | writer |
| `milestone delete NAME` | Delete a milestone and take it off its Issues; the Issues stay. It cannot be undone: gsp asks first with the number of Issues, and without a prompt it requires `--yes`. `--dry-run` returns `issueCount`. | writer |

## Pull requests

| Command | Purpose | Who |
| --- | --- | --- |
| `pr create` | Create a PR from `--head` into `--base` (`--title`, `--body`, `--body-file`). Without `--title`, an interactive run opens an editor: the first line is the title, the rest the body. | writer |
| `pr list` | List PRs (`--state open|closed|merged|all`, `--author ACCOUNT`). `--search WORDS` keeps PRs whose title, body, comments, or reviews contain every word, like `issue list --search`; it cannot be combined with `--author`. `--sort number|created|updated` and `--order asc|desc` work as in `issue list`; `updated` does not count comments or reviews. | reader |
| `pr view NUMBER` | Show a PR with its rounds; the human output ends with the current round's reviews. JSON stays the PR alone. | reader |
| `pr edit NUMBER` | Edit the title or body (`--title`, `--body`, `--body-file`; with none, an interactive run opens an editor with the current title and body). | writer |
| `pr diff NUMBER` | Show the unified diff for a round (`--round`, `--color`, `--no-pager`). | reader |
| `pr comment NUMBER` | Add a comment or finding (`--body`, `--body-file`, `--round`, `--at [base:|head:]PATH[:LINE[-END]]`, `--severity info|low|medium|high|critical`, `--category`, `--blocking`). `--at` lines must be inside one hunk of the round's diff on that side; `--at PATH` comments on a changed file. A location outside the diff fails with `InvalidDiffLocation` (exit 3), whose message lists the lines the diff shows. `--path`, `--side`, `--start-line`, and `--line` remain for compatibility. `--reply-to COMMENT_URI` replies to a top-level comment of the same PR; a reply takes that comment's round and location, so it rejects `--round`, `--at`, the location options, `--severity`, `--category`, and `--blocking`, and the server rejects other targets with `InvalidReplyTo`. Opens an editor when no body option is given. `--dry-run` has the server check and sign the comment without writing it to your PDS. | writer |
| `pr comments NUMBER` | List comments (`--round`) as threads: current-round threads first, then `Earlier rounds`; line comments show an excerpt of the commented lines from the recorded commit, and earlier-round comments show `outdated` or `unchanged`. JSON stays a flat `comments[]` with `replyTo`, `context` (excerpt lines), and `locationChanged`. Each comment's `uri` identifies it for editing and replies. Authors show as `handle (DID)` from the handle verified when the comment was signed; the DID is authoritative. | reader |
| `pr edit-comment NUMBER --comment URI` | Replace the body of a comment you wrote (`--body`, `--body-file`). Its round, position, severity, blocking flag, and creation time are kept. | The comment's author, with writer |
| `pr delete-comment NUMBER --comment URI` | Delete the text of a comment, like `issue delete-comment`. Its round, position, severity, blocking flag, replies, and thread verdicts are kept. | The comment's author, a repository admin, or a service operator |
| `pr review NUMBER` | Record one of `--comment`, `--approve`, or `--request-changes` (`--body`, `--body-file`, `--evidence-file`, `--unverified`). `--dry-run` has the server sign the review without writing it to your PDS. | writer; approval excludes the PR author |
| `pr reviews NUMBER` | List reviews (`--round`) with their decision, reviewer as `handle (DID)`, round, and plain-text body: current round first, then `Earlier rounds`. `counts` marks the reviews the current decision is made from (`qualifying`); JSON is `reviews[]`. | reader |
| `pr status NUMBER` | Show approvals with the approvers as `handle (DID)`, blocking findings (and how many wait for a re-check), and whether the PR is mergeable. JSON adds `approvers` (`did`, `handle`, `reviewUri`) next to `status`. | reader |
| `pr threads NUMBER` | List blocking threads by state: `unresolved` in the round raised or last confirmed, `pending-recheck` once a later round exists, `resolved`. A thread whose lines a later round left unchanged is carried over and stays `unresolved`. Shows the earlier excerpt, any proposal, and `Now:` with the estimated place and excerpt in the current round. `--state` filters; JSON is `threads[]` of comment views with `threadState`, `proposedVerdict`, and `currentLocation`. | reader |
| `pr resolve NUMBER --thread URI --verdict VERDICT --reason TEXT` | Give a verdict on a blocking thread: `addressed`, `no-longer-applies`, or `still-applies` (with `--at` for its location in the current round; without `--at`, the estimated place is used when it is inside the round's diff). The thread's author and repository admins decide; the PR author can only propose `addressed` or `no-longer-applies`. Supports `--idempotency-key` and `--dry-run`. | writer |
| `pr merge NUMBER --match-head-commit SHA` | Merge the reviewed head. Use `--dry-run` first. The base branch's ref rule must allow updates and may require approvals (see Ref rules). | The base branch's rule `minimumRole` (admin for `main` by default) |
| `pr close NUMBER` | Close an open PR without merging it (`pr reopen` opens it again). `--comment-file PATH` (`-` for stdin) posts a comment first; if the close then fails, exit 3 with `PullRequestClosePending`, and a retry with the same `--idempotency-key` closes without posting the comment again (`PullRequestCloseRefused` means it was closed or merged meanwhile; do not retry). Refuses merged (`PullRequestMerged`), closed (`PullRequestClosed`), and merging (`PullRequestMergeInProgress`) PRs. Supports `--dry-run`. | writer |
| `pr reopen NUMBER` | Reopen a closed PR. Same `--comment-file`, `--idempotency-key`, and `--dry-run` behavior as `pr close` (`PullRequestReopenPending` / `PullRequestReopenRefused`). Refuses open (`PullRequestOpen`) and merged (`PullRequestMerged`) PRs, and PRs whose base and head another open PR uses (`PullRequestOpenConflict`). Warns when the head or base branch is missing. | writer |

## Ref rules

A repository's ref rules decide who can create, update, and delete each branch and tag. The
first rule by `priority`, then by pattern length, decides; a ref that no rule matches is refused.
Rules bind owners and admins too; there is no bypass, so an admin recovers by changing the rules.
`-R/--repo` selects the repository (else `GITOSPHERE_REPO` or the checkout). A server without the
methods exits 3 with `RulesetUnsupported`.

| Command | Purpose | Who |
| --- | --- | --- |
| `ruleset list` | The rules in the order they are applied. JSON is `rules[]` with `pattern`, `minimumRole`, `allowCreate`, `allowUpdate`, `allowDelete`, `requireFastForward`, `requirePullRequest`, `requiredApprovals`, `priority`, `updatedAt`, `updatedBy`. | repository reader |
| `ruleset view PATTERN` | One rule by its exact pattern; `RulesetNotFound` (exit 3) when there is none. | repository reader |
| `ruleset check BRANCH` | The rule that applies to a branch (`refs/heads/BRANCH`) or a full ref such as `refs/tags/v1`. JSON `rule` is absent when no rule matches. | repository reader |
| `ruleset set PATTERN` | Create the rule or change it; fields left out keep their values. `--min-role` (writer, admin, or owner), `--[no-]allow-create`, `--[no-]allow-update`, `--[no-]allow-delete`, `--[no-]require-fast-forward`, `--[no-]require-pull-request` (direct pushes may not update an existing branch; merges still can), `--required-approvals 0-10` (approvals a merge into the branch needs), `--priority 0-1000`. A new pattern needs `--min-role` and `--priority`. Patterns start with `refs/heads/` or `refs/tags/` and may end in `*`; pull request fields are for branches only, and a rule cannot both require pull requests and allow deletes. Supports `--dry-run`. Older push sessions fail with `git-push-policy-stale` after a change. | repository admin |
| `ruleset delete PATTERN --yes` | Delete the rule; refs only it matched are refused afterwards. Asks for confirmation unless `--yes` is given. Supports `--dry-run`. | repository admin |

## Mentions

A body mentions someone with `@handle`; saving it resolves every handle to a DID and rejects ones
that do not resolve. A `.` or `-` right after a handle ends it, so `@alice.example.com.` at the end of a
sentence mentions `alice.example.com`. To find who to mention while writing:

| Command | Purpose | Who |
| --- | --- | --- |
| `mention candidates` | Handles a body in the repository can mention (`-R/--repo`, else `GITOSPHERE_REPO` or the checkout). `--issue N` or `--pull-request N` puts that Issue's or pull request's author, commenters, and reviewers first; repository members follow, but only for people with a role on the repository. `--prefix TEXT` keeps handles starting with it (a leading `@` and ASCII case are ignored). JSON has `candidates` (`did`, `handle`, `reasons`) and `complete`; `complete: false` means some handles could not be checked in time, so run it again. A server without the method exits 3 with `MentionCandidatesUnsupported`. | repository reader |
| `lsp` | A Language Server Protocol server on stdio for the editor, not for scripts. In an editor that gsp opened (`GITOSPHERE_EDIT_KIND` and `GITOSPHERE_REPO` set), typing `@` in a Markdown body offers the handles `mention candidates` lists, with the DID as the detail; not inside code, links, or images. Elsewhere it offers nothing and reports no error. Only completion is provided; keep a Markdown server for the rest. | repository reader |

## Events

Events carry identifiers only (`type`, `pullRequest`, `round`, `roundReason`,
`issue`, `state`, `actor`); read the PR or Issue again for its content. Each event
has a `cursor` string. Save the cursor of the last event you processed and pass it
to `--after` to continue. Exit status 6 (`CursorExpired`) means the events after the
cursor are no longer kept (30 days): drop the cursor and read the current state again.
A cursor from another repository exits 64 (`CursorMismatch`). `--kind` filters
without holding the cursor back. Event types are listed in the server's
`docs/repository-events.md`.

| Command | Purpose | Who |
| --- | --- | --- |
| `events list` | Print events after `--after`, from the oldest kept event without it (`--kind`, `--max-count` up to 1000, `--no-pager`). JSON has `events` and `nextCursor`. `gsp events` alone runs this. | reader |
| `events watch` | Keep polling (`--interval`, default 10 seconds) and print each new event as one JSON line. Without `--after` it starts from now. Temporary failures are retried; other failures exit with their status. `--pull-request`, `--issue`, `--actor ACCOUNT` and `--round` print only matching events (all must match). `--count N` exits 0 after N matching lines; `--wait-seconds S` (requires `--count`) exits 75 (`EventWaitTimedOut`) if they do not arrive in time. | reader |

An event consumer that restarts the command can resume like this:

```sh
gsp events watch --repo OWNER/NAME ${CURSOR:+--after "$CURSOR"}
```

To wait for one event and get control back when it arrives, let the command end by itself
instead of piping it into `grep -m1` or `jq` (gsp only notices a closed pipe on its next write):

```sh
gsp events watch --repo OWNER/NAME --kind pullRequest.review.submitted \
  --actor did:plc:REVIEWER --pull-request 12 --count 1 --wait-seconds 1200
```

Exit 0 means the line was printed; resume later from its `cursor`. Exit 75 with
`EventWaitTimedOut` means nothing matched in time; read the state directly before waiting again.

## Notifications

A notification records that someone mentioned you in an Issue, a pull request, or a comment on
either. It carries who, where, and when, never the text; read the target again for its content.
You only ever see your own notifications, and only for repositories you can still read. Editing a
body notifies only the people it newly mentions. Reviews do not notify yet.

| Command | Purpose | Who |
| --- | --- | --- |
| `notifications list` | Your unread notifications, newest first (`--all` includes read ones; `--skip`, `--max-count`, `--no-pager`). JSON has `notifications` with `id`, `actor`, `repository`, `subject` (`kind`, `issueNumber` or `pullRequestNumber`, `recordUri`), `createdAt`, `read`, and `deliveryFailed: true` when delivery to your destinations gave up (the human STATE then reads `unread (not delivered)`). When a mention you wrote reached none of someone's destinations, you get a notification with `subject.kind` `undeliveredMention`, your own `actor`, and `undeliveredRecipients` (up to 100) with `undeliveredCount`; `notifications show` names everyone it did not reach, without saying why. `gsp notifications` alone runs this. | you |
| `notifications show ID` | Show the Issue or pull request the notification points to (as `issue view` or `pr view` does) and mark it read. JSON has `notification` and `view`, the `result` of that view. A missing notification, another user's, or one you can no longer read exits 3 with `RecordNotFound`; if the target cannot be shown, its error is returned and the notification stays unread. | you |
| `notifications read ID...` / `notifications read --all` | Mark notifications read. With IDs, if any is not yours or not readable, nothing is marked (`RecordNotFound`). JSON has `ids`. `--dry-run` lists the notifications that would be marked and marks none. | you |

### Delivery to your own destination

A destination also receives a short message for each new mention: who, where, and a
`gsp notifications show` command, never the text. If delivery gives up, gsp prints one line on stderr
after other commands at a terminal (at most once an hour, not with `--json` or `--non-interactive`)
while such notifications are unread; read them to stop it. You can have one webhook, such as an ntfy topic,
and one email address. A webhook URL is a secret: give it with `--url-file PATH` or `--url-file -`
(stdin), never on the command line. The server keeps it encrypted and shows only its host. A server
without a delivery key refuses with `NotificationDeliveryUnavailable` (exit 3, category
`configuration`, not retryable).

An email address becomes a destination only after you verify it: `notify email set ADDRESS` mails a
six-digit code, and `notify email verify CODE` finishes. Nothing else is sent to it before that, and
an address you verified earlier keeps receiving until the new one is verified. Output shows the
address only masked (`maskedAddress`, such as `b***@example.com`). A code works for 15 minutes and
five tries; a wrong, expired, or used-up code all fail as `EmailVerificationFailed` (exit 3). Codes
are mailed at most once a minute and five times a day (`EmailVerificationRateLimited`, exit 75,
retryable later). A server that does not send email refuses with `EmailDeliveryUnavailable` (exit
3, category `configuration`, not retryable).

After `auth login` succeeds, gsp may ask on stderr whether to add an email address: yes (enter the
address and the code, or leave the code for `notify email verify`), later (ask at the next login),
or never (saved on the server, so other devices do not ask; undo with `notify email prompt ask`). It asks only at a terminal: not with
`--json` or `--non-interactive`, not when stdin is not a TTY or `GITOSPHERE_PROMPT_DISABLED` is set,
and not when the server does not send email, you already have an email destination, or you chose
never. A sent but unverified address is not a destination yet, so the next login asks again. A
failed step prints one line on stderr; whatever happens there, the login's output and exit code do
not change.

| Command | Purpose | Who |
| --- | --- | --- |
| `notify status` | Whether the server delivers (`available`) and sends email (`emailAvailable`, absent from older servers), whether login offers email (`emailPrompt`: `ask` or `never`), your destinations (`kind`, `format`, `enabled`, `host`, `maskedAddress` for email, `createdAt`, `updatedAt`), and your 20 most recent deliveries (`id`, `kind`, `notificationId`, absent for a test message, `state`, `attempts`, `errorCode`, `createdAt`, `finishedAt`). | you |
| `notify webhook set --url-file PATH\|-` | Set or replace your webhook. The URL must be https on port 443 at a host the server allows (ntfy.sh by default); otherwise `WebhookHostNotAllowed` or `ValidationFailed` (exit 3). `--format text\|json` (server default `text`), `--disable` keeps it without sending, `--dry-run` validates without saving. JSON has `destination` and `dryRun`. Example: `printf '%s' https://ntfy.sh/TOPIC \| gsp notify webhook set --url-file -`. | you |
| `notify webhook remove` | Remove your webhook. JSON has `deleted` (false when there was none). `--dry-run` reads your settings and removes nothing. | you |
| `notify email set ADDRESS` | Mail a verification code to ADDRESS. `--dry-run` checks the address without mailing. JSON has `maskedAddress`, `expiresAt` (absent for a dry run), and `dryRun`. An address the server does not send to fails as `InvalidEmailAddress` (exit 3). | you |
| `notify email verify CODE` | Verify your address with the mailed code; it then receives your mentions. JSON has `destination`. | you |
| `notify email remove` | Remove your email destination and any address waiting to be verified. JSON has `deleted`. `--dry-run` reads your settings and removes nothing; it cannot see an address waiting to be verified, which the real run also removes. | you |
| `notify email prompt ask\|never` | Choose whether `auth login` offers to add an email address (`ask`) or not (`never`). Saved on the server, so it applies on every machine and profile. JSON has `emailPrompt`. | you |
| `notify test` | Queue one test message for each enabled destination; see how it ended with `notify status`. JSON has `deliveryIds` (empty when none is enabled). | you |

## Shell completion

| Command | Purpose | Who |
| --- | --- | --- |
| `completion SHELL` | Write a completion script for `bash`, `zsh`, or `fish` to stdout. | Anyone |
