---
name: devops
description: Build this portfolio and publish it to the live site on cPanel (asaduzzaman.xyz at Hostever), then check the live site and, with a second consent, refresh the GitHub Pages copy. Use it for "/devops", "publish the site", "ship the site", "upload the site to cPanel", "push the site live", "deploy the portfolio", "is the live site up to date". It uploads over the cPanel API with a token kept in the macOS Keychain. This is not the GitHub Actions `deploy` skill (test/stage/prod workflows for work repos): in this repo, publishing the site means this skill.
---

# DevOps: publish the portfolio

The live site is served from cPanel. `npm run zip` builds the site into a zip;
`npm run publish:cpanel` (`scripts/cpanel-upload.sh`) uploads that zip's files over the cPanel
API and checks the live site. This skill runs the two with the stops a live upload needs. Read
the header of `scripts/cpanel-upload.sh` for the modes and environment variables.

## Rules

- **Ask before every upload**, in this run. An earlier yes, an approved plan, or "/devops"
  itself is not the yes: the user confirms after seeing what will ship.
- **Ask again before GitHub Pages.** `npm run deploy` force-pushes the `gh-pages` branch.
- **Never commit, tag or push anything else.** The build re-renders the tracked
  `public/cv.pdf` and `public/og.png`, so the tree may be dirty afterwards: say so and stop.
- **Never read, print or ask for the token.** It lives in the Keychain (service
  `portfolio-cpanel`); only the script reads it. If it is missing, the user stores it themselves.
- **Never delete on the server.** The upload overwrites and adds. Do not add a mirror or a
  delete step: `public_html` holds things that are not in `dist` (`.well-known`, `cgi-bin`). A
  page removed from the site stays live until the user deletes it in File Manager; when the diff
  since the last publish removes a page, tell them which path to delete.
- **Report what happened, not what was meant to.** "Uploaded" and "verified" are two results.
  Paste the script's check lines.

## Steps

### 1. Preflight

Print the branch, `git rev-parse --short HEAD`, and `git status --short`. What ships is the
working tree, not HEAD: if there are uncommitted changes, name them in the confirmation.

Run `npm run publish:cpanel -- --check`.

- **No token in the Keychain:** give the user these two steps and stop.
  1. cPanel > Security > Manage API Tokens > create a token.
  2. Run it themselves, so the token never enters the chat (it prompts for the token):
     `! security add-generic-password -s portfolio-cpanel -a <cpanel-username> -w`
- **Certificate does not match:** the script names `CPANEL_HOST`; ask the user for the server
  name cPanel shows, and run again with `CPANEL_HOST=<name>`.
- **Bot check ("One moment, please..."):** the host's firewall challenged the request. Relay
  the script's message and stop. Do not retry in a loop, and do not try to get around the
  check: repeated attempts make a firewall trust the address less.

The first time the skill is ever used (or after the host or the script changed), also run
`npm run publish:cpanel -- --probe` with the user's go-ahead. It writes two tiny files to
`~/tmp/devops-probe/` on the server, outside the site, and proves the upload call before
`public_html` is touched.

### 2. Build once

`npm run zip`, then `npm run publish:cpanel -- --dry-run`. The build happens here and only
here: the upload sends this zip, so what the user approves is what ships. `SHIP_CV=1 npm run
zip` publishes the CV again; do that only when the user asks for it.

### 3. Confirm

Ask once, with: HEAD and any uncommitted files, the file count from the dry run, and the
target (`asaduzzaman.xyz`, `public_html`).

### 4. Upload and verify

`npm run publish:cpanel`. It uploads assets, then HTML, then `.htaccess`, then checks: the
home page is byte-identical to the one uploaded, `/sitemap-index.xml` is 200, `/cv.pdf` is 410,
`http://` answers 301 to `https://`. The `www` redirect is a warning only.

- **Upload failed part-way:** nothing was deleted and assets go first, so the old pages still
  work. Show the server's reason; running again is safe (it overwrites).
- **Uploaded but not verified** (bot check): say exactly that and ask the user to look at the
  site in a browser. **Stop before step 5**: the Pages deploy rebuilds and wipes `dist/`, zip
  included, and `npm run publish:cpanel -- --verify` needs that zip. Go on to Pages only once
  `--verify` passed or the user says the site looks right.
- **A check failed:** show the line. Do not call the publish done.

### 5. GitHub Pages

The Pages copy only redirects to the custom domain. Ask whether to refresh it; on yes,
`npm run deploy`. It builds again (its `dist` needs `CNAME` and `.nojekyll`, which the cPanel
zip leaves out).

### 6. Report

Three lines: what was uploaded (count, HEAD), each check's result, Pages done or skipped. Then
`git status --short`, and stop.
