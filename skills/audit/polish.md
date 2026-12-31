# Stage 3: Polish

Does it feel finished? Most findings here are Medium or Low.

## Overall design

Look at full-page screenshots of the main pages, at 375px and 1440px, before reading any code. Label these findings `Judgement`, name the element, and say what you would change. Write a line for each question even when the answer is good:

- **First impression**: after five seconds, what does the page say it is, and who is it for? Is that right?
- **Hierarchy**: what does the eye meet first, second and third? Is that the order of importance?
- **Layout**: do spacing and alignment show what belongs together? Is any screen crowded, empty or stretched?
- **Type**: do size and weight separate heading, text and detail? Are lines a comfortable length?
- **Character**: does it look made for this purpose and audience, or like an untouched template?

End with the one change that would improve the design most.

## Color

Write this summary under the stage heading even when there is nothing to fix:

- **The scheme**: each role (background, text, primary, accent, success, warning, danger) with its value in light and dark, and where it is defined.
- **Strays**: how many hardcoded colors bypass those roles, and the worst files.
- **Judgement**: whether it works. Does it suit the purpose and audience? Does one color own the main action? Does each color keep one meaning? Does it stand apart from the competitors? Say what you would change and why, or that you would leave it.

Contrast was measured in stage 2. Re-measure any color you suggest.

## Motion

- Things that appear, move or leave do so in a way that explains the change. Pages, dialogs, lists and toasts feel related.
- Timings and easings come from a small shared set.
- Every press gets an immediate response.
- `prefers-reduced-motion` is respected.
- Motion that only decorates and slows people down is a finding too.

## Icons

- One family, one stroke weight, a small set of sizes.
- One icon per meaning, one meaning per icon.
- Less familiar ones have a visible label.

## Consistency

- Spacing, radius, shadow and type sizes come from a scale. Count the one-offs.
- Buttons, inputs and cards look the same across pages. Hover, focus, active and disabled states all exist.
- Screenshots of the main pages side by side look like one product, in light and dark.

## Wording

- Buttons say what happens. Errors and empty screens sound like the rest of the product.
- One language and one form of address throughout, as the project's docs define it.
- No placeholder text, leftover template copy or typos.

## Sharing and search

Public pages only. The basics were covered in stage 1.

- Each page has its own title and description, written for the person searching.
- Shared links show the right image and text. Render the image and look at it.
- Structured data fits the content and validates.
- Favicon, app icons and theme color are the project's own.

## Speed people notice

Measured on a preview or production build: LCP under 2.5s, CLS under 0.1, INP under 200ms. Images are sized and compressed, and fonts load without a jump.

## Interface guidelines

Fetch `https://raw.githubusercontent.com/vercel-labs/web-interface-guidelines/main/command.md` and apply the rules stage 2 left out: animation, typography, images, theming, locale, hover states and copy. The project's own conventions and language win where they differ. Group repeats of one rule into one finding with a count.
