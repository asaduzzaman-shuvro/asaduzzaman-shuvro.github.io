// Cover-letter defaults. The per-application values (company, role, greeting, opening, country, and optionally the whole body)
// come from src/data/letter.local.json, which is gitignored — this repo is public, so a letter
// addressed to a real company must never be committed. The body is built in letter.astro
// from profile.ts; `[TODO …]` markers are gaps that still need a real story or number.

export interface LetterInput {
  company: string;
  role: string;
  greeting: string;
  /** One or two sentences on why this company — written fresh for each application. */
  opening: string;
  /**
   * The employer's country ("Norway", "Germany"…). The location paragraph says "relocate to
   * <country>": a letter goes to one employer, so it names their country and never ranks it
   * against others. The site names regions only, never a ranking.
   */
  country: string;
  /**
   * The whole body for one application, paragraph by paragraph, between the greeting and the
   * sign-off. Unset: the default paragraphs in letter.astro, built from profile.ts with
   * `opening` and `country`. Set it when the defaults don't fit the posting (another country's
   * permit route, gaps to name, no claim the CV already makes).
   */
  body?: string[];
}

export const letterDefaults: LetterInput = {
  company: '[Company]',
  role: 'Senior iOS Engineer',
  greeting: 'Dear Hiring Manager,',
  opening: '',
  country: 'Europe',
};
