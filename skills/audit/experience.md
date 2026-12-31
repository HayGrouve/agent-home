# Stage 2: Experience

Can people use it, and is anything key missing?

## Competitors

Find three to five products people would realistically use instead, including local ones in the project's language. "A spreadsheet" counts if that is the honest answer. Show the list to the user once and wait for changes, then record it in the profile with links and the date.

Go through each one's core journey and write down how many steps it takes, what it does better, and what it leaves out. Use public pages and reviews; leave sign-ups to the user. Mark what you saw yourself and what you only read about.

## Missing features

Look in two places.

**The life of a thing.** For each kind of thing people keep here (a recipe, a job, a bill), walk its whole life: create, find again among many, change, copy, undo, delete, share, take out (print, export), and come back to it a month later on another device. Write down each step as works, awkward or missing. On a site with nothing to keep, walk the visitor's questions instead: what is it, is it for me, what does it cost, can I trust it, what do I do next.

**The competitors.** A competitor having something does not make it a gap.

Either way it becomes a finding only when both hold:

1. It serves this project's purpose and a core journey.
2. People hit a wall without it, or most competitors treat it as basic.

Everything else goes under **Skip on purpose** with the reason. That list is as useful as the findings.

## Core journeys

Walk each journey in the browser as a first-time visitor, at 375px and at 1440px. At every screen, answer:

- Is it clear what this is and what to do next?
- Is the main action the most prominent thing?
- Can this step go, or be filled in automatically?
- After acting, is it clear what happened, and can it be undone?

Compare the step count with the competitors'.

## Structure

- Navigation names match what people look for, and the current place is visible.
- Important things are at most two steps from the start.
- The same thing has the same name everywhere, matching `GLOSSARY.md`.
- Back, refresh and shared links keep the view.

## States

Force each one on every main screen: empty, loading, error, very long text, a lot of items, slow network, offline, signed out. An empty screen says what to do first. An error says how to recover.

## Accessibility and small screens

Run the `browser-qa` skill on the core journey pages for its visual and accessibility sections, and bring its findings over. Add:

- Measured contrast for text and controls, in light and dark.
- The core journey completed with the keyboard alone.
- Zoom at 200% without lost content.

## Interface guidelines

Fetch `https://raw.githubusercontent.com/vercel-labs/web-interface-guidelines/main/command.md` and apply its rules on accessibility, focus, forms, content handling, navigation, touch and safe areas. The project's own conventions and language win where they differ. Group repeats of one rule into one finding with a count.
