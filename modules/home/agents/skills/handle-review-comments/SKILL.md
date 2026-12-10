---
name: handle-review-comments
description: "Review-comment handling on an open PR. Use when replying to, fixing, or resolving review comments from bots or humans, or when asked to address PR feedback."
---

# Handling review comments

Reply to and resolve every open review thread from bots and humans before a human approves the PR. Answer each thread’s own claim in its own words.

## Gather the threads

Set `owner`, `repo`, and `pr` to the PR owner, repository name, and number.

```sh
gh api graphql -f query='
query($owner:String!,$repo:String!,$pr:Int!,$after:String){
  repository(owner:$owner,name:$repo){
    pullRequest(number:$pr){
      reviewThreads(first:100,after:$after){
        pageInfo{hasNextPage endCursor}
        nodes{id isResolved path line comments(first:100){nodes{databaseId author{login} body}}}
      }
    }
  }
}' -F owner="$owner" -F repo="$repo" -F pr="$pr"
```

While `hasNextPage` is true, repeat the query with `-f after="$endCursor"` using the cursor from the latest page. Gather all pages before triage. Skip resolved threads.

## Triage each thread

- **Already decided or known.** Reply with the reason the code stays as is, resolve the thread, and include the reason in the user summary.
- **Small fix or clear solution.** Implement the fix without asking. Once pushed, reply with what changed and resolve the thread.
- **Big change.** Discuss the approach with the user before writing code. Keep the thread open while it awaits a decision.

## Push fixes

Proceed with routine fixes, pushes, replies, and resolutions without asking. Make one logical commit per fix. Fold small follow-ups such as import order, typos, and formatting into the commit they belong to. Check that the PR is still open before amending or force-pushing. Flag large or potentially dangerous changes to the user before pushing.

## Reply and resolve

Use the first comment’s `databaseId` for the reply and the thread’s GraphQL `id` for resolution. Resolve only after the reply succeeds.

```sh
gh api "repos/$owner/$repo/pulls/$pr/comments/$databaseId/replies" -f body="$reply"
gh api graphql -f query='mutation($id:ID!){resolveReviewThread(input:{threadId:$id}){thread{isResolved}}}' -F id="$threadId"
```

## Summary for the user

End with a short list for each category. Identify threads resolved without a change and the reason given, threads fixed, and threads waiting on a decision.
