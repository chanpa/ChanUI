# Issue tracker

Use GitHub Issues in `chanpa/ChanUI` for issues and specs. Pass `--repo chanpa/ChanUI` to `gh` issue commands. Check for an existing issue before filing one.

## Feature workflow

Follow the [contributor workflow](../../AGENTS.md#issue-branch-and-pull-request-workflow). Record the problem, implementation plan, and verification steps in the issue before creating the feature branch. Link the issue from the pull request and record checks performed and checks still pending.

## Publishing and fetching

- Publish a spec or ticket with `gh issue create --repo chanpa/ChanUI --title "<title>" --body-file <path>`. Update an existing issue when it already covers the work.
- Fetch a ticket with `gh issue view <number> --repo chanpa/ChanUI --json number,title,body,labels,comments`.
- Use GitHub sub-issues and native issue dependencies when available. Otherwise, describe the parent and blockers explicitly in the ticket body. A ticket is unblocked when all its blockers are closed.

## Triage

**PRs as a request surface: no.**

Use the [triage label mapping](triage-labels.md) when querying or updating GitHub issues.
