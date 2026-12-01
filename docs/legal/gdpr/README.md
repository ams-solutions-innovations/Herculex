# GDPR — Regulation (EU) 2016/679, full text

The complete General Data Protection Regulation in English (`en/`) and
Slovenian (`sl/`), kept in the repo so the law can be quoted and linked from
code reviews, ADRs and the compliance docs without leaving the editor.

| File | Contents |
|---|---|
| `00-preamble.md` | Title, legal basis ("Having regard to…"), the 21 footnotes |
| `01-recitals.md` | Recitals (1)–(173) |
| `art-001.md` … `art-099.md` | One file per article, number and title as headings |
| `99-closing.md` | "This Regulation shall be binding…", place, date, signatories |
| `INDEX.md` | Chapters, sections and every article with its title |

## Source and fidelity

- **Source:** Official Journal of the European Union, L 119, 4 May 2016,
  CELEX `32016R0679`. Retrieved on 2026-12-01 as XHTML from the EU
  Publications Office (`http://publications.europa.eu/resource/celex/32016R0679`).
- **Wording is verbatim.** Only the layout changed: whitespace is collapsed and
  each numbered point is on its own line. Every one of the 1,821 source
  paragraphs was checked to appear word for word in the output, in both
  languages (`tool/legal/gdpr_verify.py`).
- **Not applied:** corrigenda published after 4 May 2016. For the corrected
  consolidated wording see EUR-Lex.
- **Not authentic:** only the Official Journal edition is legally binding. This
  copy is for reference.
- **Reuse:** © European Union, https://eur-lex.europa.eu. Reuse is authorised
  under Commission Decision 2011/833/EU, provided the source is acknowledged.

To regenerate (e.g. to add a language), fetch the XHTML with
`Accept: application/xhtml+xml` and `Accept-Language: <iso-639-2>` from the
URL above, then run `tool/legal/gdpr_convert.py` and `tool/legal/gdpr_verify.py`.

## Where Herculex touches it most

Herculex stores health data (workouts, body measurements, nutrition, sleep,
recovery), which is a **special category** under Article 9, see
[`../../GDPR_ARTICLE_9_COMPLIANCE.md`](../../GDPR_ARTICLE_9_COMPLIANCE.md).
The articles that come up most:

- [Art. 5](en/art-005.md) principles · [Art. 6](en/art-006.md) lawful basis ·
  [Art. 7](en/art-007.md) consent · [Art. 9](en/art-009.md) special categories
- [Art. 12–22](en/INDEX.md) data-subject rights, incl.
  [Art. 15](en/art-015.md) access, [Art. 17](en/art-017.md) erasure,
  [Art. 20](en/art-020.md) portability
- [Art. 25](en/art-025.md) privacy by design · [Art. 28](en/art-028.md)
  processors (Supabase, Google) · [Art. 30](en/art-030.md) records of
  processing · [Art. 32](en/art-032.md) security · [Art. 33–34](en/art-033.md)
  breach notification · [Art. 35](en/art-035.md) DPIA
- [Art. 44–49](en/art-044.md) transfers outside the EU
