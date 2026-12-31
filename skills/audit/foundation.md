# Stage 1: Foundation

Is it safe, and does it work?

## Map the entry points first

List every way in from outside: public Convex queries, mutations and actions, HTTP and API routes, server actions, server functions, webhooks, and form targets. For each one, note:

- who can call it,
- which records it reads, returns or writes,
- the line that guards it, or "none",
- the line that limits the size and number of what it accepts, or "none".

Build the list by searching for definitions, then compare its length with the search count. The map is done when the numbers match. A site with no backend needs one line saying so. Keep the map as working notes; the checklist gets the findings.

## Access

- The server checks sign-in where the data is read. Middleware and hidden buttons do not count.
- Identity comes from the session, never from an argument.
- Every record reached by an id is checked against its owner or role.
- One visibility rule per kind of record, applied the same way on every path that reaches it. List the paths.
- Responses carry only fields the caller may see.
- Functions meant for the server only are internal.
- Webhooks verify their signature.
- Production uses production sign-in keys, and admin roles cannot be self-assigned.

## Input

- The server validates type, length and count on every entry point that writes, including how many records one person can pile up. Client-side validation is a courtesy.
- User text cannot become HTML, a query, a shell command or a redirect target.
- When the server fetches an address a user supplied, it can reach public hosts only.
- Uploads are limited by type and size and tied to the person who uploaded them.

## Abuse and cost

- Anything that costs money per call (AI, email, SMS, storage) has a limit per person and a ceiling overall.
- Public forms resist bots.
- Reads stay bounded as the data grows.

## Secrets and dependencies

- Tracked files and git history hold no secrets. Use `gitleaks` if it is installed, otherwise search for key patterns.
- Variables exposed to the browser (`NEXT_PUBLIC_`, `VITE_`) hold public values only.
- `pnpm audit --prod` (or the lockfile's equivalent): one finding per package to upgrade, naming the worst flaw this project's code can reach. Reproduce it against this project's code in a local test where you can, and rate it by that result. When hosting probably shields it, say so and rate it Medium.
- Pages send sensible security headers, including protection against being framed.

## Data safety

- Destructive actions ask first or can be undone.
- Typed text survives Back, a reload, a tap outside, a shortcut and a switch of account or workspace, or the app asks first. Try each on every form.
- Double submits, two open tabs and retries do not duplicate or overwrite work.
- Deleting a record deals with everything that points to it.
- People can delete their account and data. A privacy policy covers what is collected.
- Saved data has a backup that runs by itself and has been restored once. When you cannot see the settings, ask the owner under **Needs checking**.

## It works

- Typecheck, lint, tests and build pass. CI runs them.
- The client code of each core journey, read start to finish, does what the screen promises: filters, search, forms and live updates included.
- Every core journey completes in the browser, signed out and signed in, with no page or console errors.
- **Everyday input**: list every place that interprets what people type (money, amounts, dates, times, phone numbers, names, search, imports). Run each with ten or more ways this audience really writes it: local separators and units, abbreviations, words around the number, several values at once, a "not". Compare what is stored with what the person meant. Rate a wrong value saved without a warning by what it costs the person.
- **Undo and stop**: every action that promises to stop, cancel, undo or remove something does so afterwards too. Run it, then look at what is stored and at what happens next.
- Each page with an id or filter in its address behaves when opened directly by someone signed out, by a different user, and with a wrong id.
- Unknown addresses and crashes show a helpful page. Check in a browser: `curl` can get a different answer.
- Failures in production reach someone.

## Found by search engines

Public pages only. These belong here because addresses are hard to change after launch.

- The raw HTML (`curl`, no JavaScript) has the title, description, main heading and content.
- One host is canonical. Redirects, canonical tags, `og:url` and the sitemap all agree on it, and other domains redirect to it.
- `robots.txt` and the sitemap exist, and let the right pages in.
- Addresses are readable and stable, and `lang` matches the content.
