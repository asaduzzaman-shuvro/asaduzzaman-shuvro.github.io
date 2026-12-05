# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Personal portfolio + blog for A K M Asaduzzaman (Staff Software Engineer, positioned iOS-first
with backend as a secondary strength), built with Astro + Tailwind CSS v4, statically generated
and deployed to GitHub Pages.

## Commands

```sh
npm run dev      # dev server at http://localhost:4321
npm run build    # static build to ./dist (prebuild: scripts/check-classes.sh; also content sync + type gen)
npm run preview  # serve the built ./dist locally
npm run cv       # render /cv → public/cv.pdf and /og → public/og.png (headless Chrome; deploy runs it)
npm run og       # same script as `cv` — both assets come from one build
npm run apply    # render the application pair, /cv + /letter, to ~/Downloads (never into public/; see below)
npm run letter   # same script as `apply`
PORTFOLIO=1 npm run apply -- <dir>   # the pair plus /portfolio → "… - Portfolio.pdf" (never into public/)
npm run zip      # build and package dist/ for cPanel → dist/<domain>-site.zip
npm run publish:cpanel   # upload that zip to the live site over the cPanel API, then check it (the `devops` skill runs both)
npm run banner   # render /banner → ~/Downloads/linkedin-banner.png (1584×396 LinkedIn banner; never into public/)
```

There is no test suite. The quality gate is the production build plus Lighthouse against
`npm run preview` (target: ≥90 — currently 100 — on all four categories). To run it:
`npx lighthouse@latest http://localhost:4321/ --only-categories=performance,accessibility,best-practices,seo`.

## Architecture

- **`src/data/profile.ts` is the single source of truth** for all personal data — name,
  bio, contact, social links, the contextual skill groups, and `shippedApps` (the App Store
  shelf in `AppShelf.astro`; optional icons at `src/assets/apps/<slug>.png`, else a monogram).
  Components and layouts import from here; do not hardcode personal info in components.
- **Content is markdown collections, not components.** `src/content.config.ts` defines two
  collections via the glob loader:
  - `projects/` — case studies, sorted by `order` alone via `sortProjects()` in
    `src/data/projects.ts` (home grid and CV), so iOS work leads; the first card is
    featured. The printed CV stays at two pages, the Norwegian norm, by trimming in `cv.ts`:
    no Selected work by default (`projectCount` in `cv.local.json` brings it back), the jobs
    before the current client keep their first two bullets, and Skills lists the technical
    groups only. The site itself shows everything. `type` (`professional` | `open-source`) is only a label.
    `links` is an object with optional `github`/`appstore`/`live` URLs. `cover` and `gallery`
    are `{ src, alt }` images relative to the entry (`./<slug>/feed.png`), optimized by
    `astro:assets`.
  - `blog/` — posts, sorted by `pubDate` descending.
  Both schemas have a `draft` boolean. **Draft filtering is environment-based**: every
  `getCollection` call filters with `import.meta.env.PROD ? !data.draft : true`, so drafts
  are visible in `dev` but excluded from production builds and `getStaticPaths`. The same
  ternary must be repeated wherever a collection is queried — keep it consistent.
- **Pages**: `src/pages/index.astro` composes the one-page site from `src/components/`
  section files. Detail routes are `projects/[slug].astro` and `blog/[slug].astro` (slug =
  the entry `id`). `rss.xml.js` builds the feed from the blog collection.
- **`src/layouts/Base.astro`** is the shared shell: meta/OG/Twitter tags, sitemap + RSS
  links, self-hosted font imports, the pre-paint dark-mode script, and the global
  IntersectionObserver that adds `.is-visible` to `.reveal` elements for scroll animations.
  Props cover `type="article"` (+ `publishedTime`/`modifiedTime`) for blog posts and
  `noindex`; a `head` slot takes per-page JSON-LD.
- **Structured data** lives in `src/data/schema.ts` (Person/WebSite on home, BlogPosting,
  CreativeWork for projects), built from `profile.ts`. Always serialize with its `jsonLd()`
  (escapes `<`) into `<script is:inline type="application/ld+json" slot="head" set:html=…>`.
- **Sitemap** (`@astrojs/sitemap` in `astro.config.mjs`): `filter` drops `/og/`; `serialize`
  adds `<lastmod>` to blog posts (and `/blog/`) by reading their frontmatter with `fs`,
  since collections aren't available at config time. Drafts are skipped. Pages without a real
  date get no lastmod — don't invent one.

## Conventions that matter

- **Dark mode** is class-based (`.dark` on `<html>`), set before paint by an inline script
  in `Base.astro` reading `localStorage.theme` (falls back to `prefers-color-scheme`).
  `localStorage.theme` is an override only: picking the system's own appearance clears it,
  and with nothing stored the page follows a system change live. `@media (prefers-contrast:
  more)` in `global.css` answers Increase Contrast (faint → muted, 3:1 hairlines).
  Tailwind's dark variant is wired via `@custom-variant dark` in `src/styles/global.css`,
  not a config file (Tailwind v4 is CSS-first — theme tokens live in the `@theme` block in
  that file, there is no `tailwind.config.js`).
- **Animations** use the `.reveal` class (hidden until scrolled into view, and only when JS
  runs: the head script sets `js` on `<html>` and the CSS hides `.js .reveal`, so the page
  reads with scripts off). Anything inside
  `@media (prefers-reduced-motion: reduce)` in `global.css` disables them — respect that
  when adding motion.
- **Accent color** is exposed as `--color-accent-*` theme tokens; use `text-accent-600`,
  `bg-accent-500`, etc., rather than raw hex.
- **Colours come only from the `@theme` tokens** (`fg`, `muted`, `faint`, `line`, `line-strong`,
  `panel`, `base`, `accent-400/500/600`, `on-accent`). They swap under `.dark` on their own, so
  no `dark:` colour pairs. Tailwind emits nothing for an unknown colour, and the class fails
  silently. `scripts/check-classes.sh` runs as `prebuild` and fails the build on the old
  theme's `lime`, `mono-label`, stock `slate-*` and `accent-50/700`. Small uppercase labels use
  `.kicker`; it is unlayered CSS, so a colour utility beside it does not override it.
  Long-form text uses plain `prose`; `global.css` maps the typography plugin onto the tokens.
- **`text-base` is a color, not a size.** The `--color-base` token makes `text-base` paint
  text in the page background (invisible). Use `text-[1rem]` for 16px type.
- **Internal links end in `/`** (`/blog/`, `/projects/x/`). `trailingSlash: 'always'` in
  `astro.config.mjs` matches how Pages serves `x/index.html`; a link without the slash costs
  a 301 in production and 404s in dev. Anchors (`/#work`) and files (`/cv.pdf`) are exempt.

## Build gotcha (do not remove)

`package.json` has `"overrides": { "vite": "7.3.5" }`. Astro 6 runs Vite 7, but
`@tailwindcss/vite` otherwise pulls its own Vite 8, and the two majors have incompatible
plugin bindings — the build fails with `Missing field tsconfigPaths`. The override forces a
single Vite. Re-test the build before changing or removing it.

`npm audit` reports a transitive esbuild dev-server advisory whose "fix" downgrades Astro to
2.x. Ignore it — it doesn't affect a static build, and the downgrade would break the site.

## Deployment

Live at https://asaduzzaman.xyz, **served from cPanel** (Hostever: nameservers
`dns1`–`dns4.hostever.com`, `A` → the cPanel server). GitHub Pages
(`asaduzzaman-shuvro.github.io`) is a secondary copy that 301s to the custom domain.

**Publishing to cPanel (the live site): the `devops` skill** (`.claude/skills/devops/`, run
`/devops`). It builds once with `npm run zip`, asks, uploads with `npm run publish:cpanel`, checks
the live site, and then asks again before refreshing the Pages copy.

- `npm run zip` (`scripts/cpanel-zip.sh`) re-renders the CV + share card, builds, adds an
  `.htaccess` (404 page; 301 `www`/`http` → `https://<domain>`), and zips `dist/` without the
  Pages-only `CNAME`/`.nojekyll` to `dist/<domain>-site.zip` (or `npm run zip -- <path>`). The
  next build wipes `dist/`, so the zip never reaches a Pages deploy.
- `npm run publish:cpanel` (`scripts/cpanel-upload.sh`) never builds: it uploads the files in that
  zip through the cPanel API (`Fileman/upload_files` on port 2083, one request per directory;
  SSH is closed on the host), assets first and `.htaccess` last, then checks the live site.
  `-- --dry-run`, `--check`, `--probe` and `--verify` are its other modes.
- The API token is in the **macOS Keychain**, service `portfolio-cpanel`, with the cPanel
  username as the account. It is never in a file here (the repo is public) and never pasted into
  a chat. `CPANEL_HOST` and `CPANEL_DIR` override the host (default: the domain) and the folder
  (default `public_html`).
- **It overwrites and never deletes.** `public_html` holds things that are not in `dist`
  (`.well-known`, `cgi-bin`), so there is no mirror step; a page removed from the site stays live
  until it is deleted by hand in File Manager.
- The host's firewall (Imunify360) answers some scripted requests with a "One moment, please..."
  browser check. The script detects it and stops; do not retry around it.
- **Not yet proven against the server (written 2026-11-19).** Only the dry run has run: no
  token was stored, and a plain request to port 2083 got the bot check. Until `--check` and
  `--probe` pass, the working way to publish is still by hand: upload the zip to `public_html` in
  File Manager and Extract, overwriting. Remove this note once a `/devops` run has verified.

DNS is edited in cPanel's Zone Editor, which holds the Google Search Console `TXT` verification
record (keep it) and the SPF `TXT` record.

**Custom domain.** `public/CNAME` (`asaduzzaman.xyz`) is the **only** place the domain is
written: `astro.config.mjs` derives `SITE` from it (and fails the build if it isn't a bare
hostname), `src/pages/robots.txt.ts` generates robots from `site`, and `deploy.sh` and
`cpanel-zip.sh` read it. To change domains, edit that one file and run `npm run og`. It must
also ship in every Pages deploy — `deploy.sh` force-pushes `dist/`, and a `gh-pages` without
`CNAME` drops the custom domain from the Pages settings.

**GitHub Pages — branch-based** (`npm run deploy`, i.e. `scripts/deploy.sh`): builds and
force-pushes `dist/` to the `gh-pages` branch, which Pages serves. `dist/.nojekyll` is
required so the `_astro/` directory isn't stripped by Jekyll. This is used because the local
`gh` token lacks the `workflow` scope.

**To switch to auto-deploy-on-push (preferred):** run `gh auth refresh -h github.com -s
workflow`, move `docs/deploy-workflow.yml.disabled` back to `.github/workflows/deploy.yml`,
commit + push, and set the Pages source to "GitHub Actions" in repo settings.

`SITE` (from `public/CNAME`) is the deployed origin, used for canonical URLs, sitemap, RSS,
robots, JSON-LD, and the host printed on the CV and share card — re-run `npm run og` after
changing it.

**Search engines.** Verification tokens go in `seo` in `profile.ts` (empty = no tag rendered).
Google Search Console: prefer a *Domain* property for `asaduzzaman.xyz`, verified by a DNS
`TXT` record at the registrar (covers `www` and both schemes, no code change). The fallback is
a *URL-prefix* property with the HTML-tag method: paste the `content` value into
`seo.googleSiteVerification` and deploy. Then click Verify and submit `sitemap-index.xml`
under Sitemaps. Bing Webmaster Tools: import from Search Console (no token needed), or use its
meta-tag method with `seo.bingSiteVerification`.

## Generated assets (see `public/README-assets.md`)

**The share image is generated.** `src/pages/og.astro` is a 1200×630 brand card (noindex,
excluded from the sitemap) that `npm run og` screenshots to `public/og.png`, the default
`og:image` (`seo.ogImage` in `profile.ts`). Edit the page or the data, not the PNG.

The About photo is `src/assets/portrait.jpg` (1200px square crop, EXIF stripped), rendered via
`astro:assets` `<Image>` so the build emits small WebP variants — don't move it to `public/`.

**The CV is generated, not hand-made.** `src/pages/cv.astro` is a print-styled A4 page built
from `profile.ts` (summary, experience, skills, education, languages) plus the projects
collection; `npm run cv` (`scripts/render-assets.sh`) prints it to `public/cv.pdf`. Edit the data,
not the PDF. Keep heading letter-spacing tight on that page — wide tracking makes PDF text
extractors (and ATS parsers) split words into letters. It deliberately has no phone or
address. The paper styles it shares with `/letter` live in `src/styles/paper.css`.

**The CV is unpublished since 2026-11-09** (CVs are tailored per application instead):
`profile.cv` is `null`, which hides the "Download CV" buttons in Hero and About; `/cv/` is
`noindex` and out of the sitemap but stays in the build as the print source; `npm run zip` and
`npm run deploy` leave `cv.pdf` out of `dist/`, and the cPanel `.htaccess` answers 410 Gone for
`/cv.pdf`. To publish again: set `profile.cv` to `'/cv.pdf'`, restore the canonical link in
`cv.astro`, drop `/cv/` from the sitemap filter, and run the deploy with `SHIP_CV=1`.

**Per-application CVs come from the `build-cv` skill in `.claude/skills/build-cv/` (decided
2026-11-07, replacing an earlier plan to build them in an external kit).** It takes a posting,
spawns `cv-researcher` (web research), `cv-gap-reviewer` (compares `profile.ts` with the ad
against the private facts file) and `cv-builder` (writes `cv.local.json`, renders, checks), the
three agents in `.claude/agents/`, and ends with a verdict. Its source of truth is
`src/data/cv.facts.md` (gitignored): the confirmed work history, preferences, hard filter and
banned tools. Nothing goes on a tailored CV that is not in that file. `scripts/check-cv.sh <pdf>`
is the gate: two pages, no em or en dash, no repeated six-word phrase, no banned tool. The
verdict log is `docs/plans/job-log.md` (gitignored). The skill first asks which CV to work
from: the site CV, or one the user made by hand (Google Docs, a PDF link or path, a DOCX). A
hand-made CV is reviewed against the same facts file, comes back as a fact-gated list of exact
edits the user makes in their own tool, and passes `check-cv.sh` on the PDF they export; its text
stays in the session scratchpad, never in the repo. `LETTER_ONLY=1 npm run apply` prints the
letter without the site CV for that case.

**A tailored CV is rendered the same way, never into `public/`.** `src/data/cv.ts` reads
`src/data/cv.local.json` (gitignored: `headline`, `destination`, `permit`, `availableFrom`, and
per-application `summary`, `bullets` keyed by job period, `skills` rows, `projectCount`, `hideSite`) only
under `CV_LOCAL=1`; otherwise `/cv` prints the defaults — the real title and the location with
**no relocation line** (removed at the user's request on 2026-11-07) — which is what `npm run cv`
deploys. The header has no GitHub link (closed-source work; TripSplit keeps its repo link in
Selected work) and never says who pays for a move. The headline follows the level of the
posting ("Senior iOS Engineer" for a senior role) while the experience section keeps the real
title, and the summary then carries `levelNote` saying the level is a choice. The summary is
`summaryLead` + that note + `summaryBody` from `profile.ts`; the move is stated once, in the
header line, never repeated in the summary. Experience bullets lead with hands-on work (the roles applied
for are senior IC roles); leadership is one bullet. Never invent a start date — `availableFrom`
unset prints nothing.

**The application letter is generated too, and never deployed.** `src/pages/letter.astro`
returns an empty 204 unless `LETTER=1`, so a plain build writes no `dist/letter/` (a 404 would
render the custom 404 page there instead); it is also filtered from the sitemap. Per-application
values (company, role, greeting, opening) come from `src/data/letter.local.json`, which is
**gitignored because this repo is public** — only `letter.ts` defaults are committed. Its header
reads the same `cv.local.json` values as the CV so the pair agrees. `npm run apply`
(`scripts/render-application.sh`, also `npm run letter`) builds with `LETTER=1 CV_LOCAL=1`,
prints both PDFs to `~/Downloads` (or `npm run apply -- <dir>`), then rebuilds plain so `dist/`
is clean. Body paragraphs carry `[TODO …]` markers for facts still to be filled in.

**The portfolio PDF is generated the same way, and never deployed.** Some application forms ask
for a portfolio as an extra document. `src/pages/portfolio.astro` is a two-page print page: the
App Store shelf with icons, the numbers strip, `portfolioHighlights` from `profile.ts` (engineering
work by theme; it restates the experience bullets, so add nothing there the bullets do not say),
and the case studies from the projects collection, starting on page two. It returns an empty 204
unless `PORTFOLIO=1` (the same gate as `/letter`) and is filtered from the sitemap.
`PORTFOLIO=1 npm run apply -- <dir>` prints it next to the CV and the letter; its header reads
`cv.local.json`, so the three documents agree. The script unsets `PORTFOLIO` for its final plain
build, because unlike `LETTER` the variable comes in from the caller's environment. Em dashes in
case-study text are printed as colons on this page only.

**`hideSite` in `cv.local.json`** leaves the site address out of the CV, letter and portfolio
headers, for an application whose documents say things the public site does not yet say. The
public CV never reads that file, so it always prints the site.

Work history lives in `experience` in `profile.ts` (years only; month-level dates live on the
resume and LinkedIn, aligned to the resume on 2026-10-28). **Lead with the client, not the
employer:** the user is a consultant
to DN Media Group (earlier SPENN) employed by Cefalo, so experience lines, bio, summary and case
studies read "DN Media Group · consultant via Cefalo" — a Norwegian recruiter knows DN, not
Cefalo. **Never write NHST in public text** (the group's former name; a code comment may keep
it). **Relocation, by audience.** The target is Europe: Norway first, then the Nordics and
Central Europe — but that ranking lives only in the gitignored notes and memory. **Nothing
public ranks a country**: the site says "the Nordics and Central Europe" (`profile.availability`)
and "Dhaka → Europe" in the strip and About, because a hiring manager in Stockholm or Vienna
who reads "Norway first" learns they are second choice. The CV and letter headers print the
location only by default (`locationLine()` in `cv.ts`); `profile.relocation` ("Relocating to
Europe") survives on the LinkedIn banner. A tailored copy prints "Dhaka, Bangladesh · Relocating
to <destination> on a <permit> · available from <date>" from the gitignored `cv.local.json`, and
the letter body names the country from `country` in `letter.local.json`. A relocation line, where
one is printed, covers the move only: it never says who pays (no "self-funded" — that gives away
relocation money) and never implies the employer has no permit work. Keep claims to what the resume states or what the user has
answered in writing in `docs/plans/` (gitignored); new case studies stay `draft: true` until
signed off. When describing the AI tooling, name capabilities, never internal system, vendor or
client-infra names — those identify the client's stack, not the user's skill.

## Working docs

`docs/research/` (committed) holds the research that shaped this site. `docs/plans/` is
gitignored (local-only planning scratch).
