# Run the app signed in

For an `app with logins`. Everything happens in a throwaway clone with invented people and data, so nothing here needs a real account, key or backend.

## 1. Make the clone

Clone the project into a temporary folder, `git remote remove origin`, and install. Leave env files behind: with none present, nothing can reach a real backend.

Read how the project signs people in and whether it has seed data (`AGENTS.md`, `README`, `e2e/`, `convex/seed.ts`). A documented test mode that needs no real keys beats the rest of this file.

## 2. Start a Convex backend

Give each clone its own `HOME` and ports, so that runs stay apart. Set `HOME` for the Convex commands only, because `agent-browser` finds its browser through the real one:

```bash
cvx() { HOME=<temp folder> CONVEX_AGENT_MODE=anonymous npx convex "$@"; }
cvx dev --local-cloud-port <port> --local-site-port <port+1>
```

- Leave it running in the background. It writes the local address to `.env.local`.
- It may also open a dashboard on a port near 6790.
- The server outlives the command. Stop it through its port: `kill $(lsof -ti tcp:<port> -sTCP:LISTEN)`.
- Node actions need Node 22, 24 or 26 on `PATH`.
- When a push stops on a missing variable, set a placeholder: `cvx env set NAME value`. Use `https://audit.invalid` for an address.

## 3. Sign in

**Clerk**: from the root of the clone, before `convex dev`, run `node <this skill's folder>/scripts/local-sign-in.mjs`. It makes two people, `a` and `b`, and the backend accepts only them. Then:

1. Point the Clerk package at the stand-in, in `tsconfig.json` paths: `"@clerk/nextjs": ["./audit-clerk.tsx"]`, or the package the app uses.
2. If the app imports Clerk's server package, write a second stand-in with just the exports it uses, reading the same `audit-user` cookie.
3. Add a placeholder publishable key to `.env.local`: `pk_test_` plus the base64 of `audit.invalid$`.
4. If a page stays on its loading state, look at the content security policy first: allow `ws://` and `http://127.0.0.1:<port>` in the clone.
5. Set the cookie in the browser with `document.cookie = 'audit-user=a; path=/'` and reload.

`.audit-tokens.json` holds the tokens, for calling functions directly as `a`, `b` or nobody.

**Other sign-in**: set the project's own secrets to placeholders and use its real sign-in form.

The stand-in replaces Clerk itself, so sign-in pages, session length and Clerk's settings stay not checked.

## 4. Walk

Load the seed data, or make a week's worth of ordinary data by hand. Complete every core journey as `a`, then open `a`'s addresses as `b` and signed out. After each step that saves, compare the screen with the stored record (`cvx data <table>`).

You are done when every core journey ended in stored data that matches what was typed, or in a finding. Then stop the servers and delete the clone and its `HOME`.
