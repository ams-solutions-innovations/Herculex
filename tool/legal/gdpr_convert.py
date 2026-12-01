"""Convert the Official Journal XHTML of Regulation (EU) 2016/679 to Markdown.

Usage: python3 -I tool/legal/gdpr_convert.py <cellar.xhtml> <out_dir> <lang: en|sl>

The wording is copied verbatim; only layout changes (whitespace is collapsed,
numbered points become one line each). Output:
  00-preamble.md, 01-recitals.md, art-001.md .. art-099.md, 99-closing.md,
  INDEX.md
"""

import os
import re
import sys
import xml.etree.ElementTree as ET

NS = "{http://www.w3.org/1999/xhtml}"
LABELS = {
    "en": {"recitals": "Recitals", "preamble": "Preamble", "closing": "Closing formula",
           "notes": "Notes", "index": "Index", "article": "Article"},
    "sl": {"recitals": "Uvodne izjave", "preamble": "Preambula", "closing": "Sklepni del",
           "notes": "Opombe", "index": "Kazalo", "article": "Člen"},
}


def tag(el):
    return el.tag.replace(NS, "")


def classes(el):
    return set((el.get("class") or "").split())


def text_of(el):
    """Visible text of an inline run, superscript note tags kept as (n)."""
    parts = []

    def walk(node):
        if node.text:
            parts.append(node.text)
        for child in node:
            # Note markers are `(<span class="oj-super">1</span>)` in the
            # source: the brackets are already in the text, so copy as-is.
            walk(child)
            if child.tail:
                parts.append(child.tail)

    walk(el)
    return re.sub(r"\s+", " ", "".join(parts)).strip()


def render_block(el, out, indent=""):
    """Append Markdown lines for a block element (p, table, div)."""
    t = tag(el)
    if t == "p":
        s = text_of(el)
        if s:
            out.append(f"{indent}{s}")
            out.append("")
    elif t == "table":
        for row in [r for r in el.findall(f".//{NS}tr") if _own_row(el, r)]:
            cells = [c for c in row if tag(c) == "td"]
            if not cells:
                continue
            label = text_of(cells[0]) if len(cells) > 1 else ""
            body_cells = cells[1:] if len(cells) > 1 else cells
            first = True
            for cell in body_cells:
                for child in cell:
                    if tag(child) == "p":
                        s = text_of(child)
                        if not s:
                            continue
                        prefix = f"{label} " if first and label else ""
                        out.append(f"{indent}{prefix}{s}")
                        out.append("")
                        first = False
                    elif tag(child) == "table":
                        render_block(child, out, indent + "    ")
                    elif tag(child) == "div":
                        render_div(child, out, indent + ("    " if not first else ""))
                        first = False
            if first and label:
                out.append(f"{indent}{label}")
                out.append("")
    elif t == "div":
        render_div(el, out, indent)


def _own_row(table, row):
    """True when [row] belongs to [table] itself, not to a nested table."""
    parent_map = {c: p for p in table.iter() for c in p}
    node = parent_map.get(row)
    while node is not None and tag(node) != "table":
        node = parent_map.get(node)
    return node is table


def render_div(div, out, indent=""):
    for child in div:
        render_block(child, out, indent)


def write(path, lines):
    text = "\n".join(lines).rstrip() + "\n"
    text = re.sub(r"\n{3,}", "\n\n", text)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def main():
    src, out_dir, lang = sys.argv[1], sys.argv[2], sys.argv[3]
    lab = LABELS[lang]
    os.makedirs(out_dir, exist_ok=True)
    root = ET.parse(src).getroot()
    body = root.find(f"{NS}body")
    by_id = {el.get("id"): el for el in body.iter() if el.get("id")}

    # Recitals: div#rct_N
    recitals = [by_id[f"rct_{n}"] for n in range(1, 200) if f"rct_{n}" in by_id]
    rec_lines = [f"# {lab['recitals']}", ""]
    for r in recitals:
        render_div(r, rec_lines)
    write(os.path.join(out_dir, "01-recitals.md"), rec_lines)

    # Articles: div#art_N
    index = [f"# {lab['index']}", ""]
    articles = 0
    for el in body.iter():
        eid = el.get("id") or ""
        if re.fullmatch(r"cpt_[IVX]+", eid) or re.fullmatch(r"cpt_[IVX]+\.sct_\d+", eid):
            heads = [text_of(p) for p in el.iter(f"{NS}p")
                     if classes(p) & {"oj-ti-section-1", "oj-ti-section-2"}][:2]
            level = "##" if "sct_" not in eid else "###"
            index += ["", f"{level} {' — '.join(h for h in heads if h)}"]
            index.append("")
        m = re.fullmatch(r"art_(\d+)", eid)
        if not m:
            continue
        n = int(m.group(1))
        title = next((text_of(p) for p in el.iter(f"{NS}p") if "oj-ti-art" in classes(p)), "")
        subtitle = next((text_of(p) for p in el.iter(f"{NS}p") if "oj-sti-art" in classes(p)), "")
        lines = [f"# {title}", "", f"## {subtitle}", ""]
        for child in el:
            if child.find(f".//{NS}p[@class='oj-ti-art']") is not None or "oj-ti-art" in classes(child):
                continue
            if "eli-title" in classes(child):
                continue
            render_block(child, lines)
        fname = f"art-{n:03d}.md"
        write(os.path.join(out_dir, fname), lines)
        index.append(f"- [{title} — {subtitle}]({fname})")
        articles += 1
    write(os.path.join(out_dir, "INDEX.md"), index)

    # Preamble: everything in body before the first recital that is a <p>,
    # plus the "Whereas"/"HAVE ADOPTED" lines; notes collected separately.
    first_rct = recitals[0] if recitals else None
    pre_lines = [f"# {lab['preamble']}", ""]
    notes = []
    seen_first = False
    for el in body.iter():
        if el is first_rct:
            seen_first = True
        if tag(el) != "p":
            continue
        c = classes(el)
        if "oj-note" in c:
            notes.append(text_of(el))
            continue
        if seen_first:
            continue
        if c & {"oj-doc-ti", "oj-normal", "oj-hd-ti", "oj-hd-oj", "oj-hd-lg", "oj-hd-date"}:
            s = text_of(el)
            if s:
                pre_lines += [s, ""]
    # "HAVE ADOPTED THIS REGULATION:" sits between the recitals and Article 1.
    adopted = [text_of(p) for p in body.iter(f"{NS}p")
               if "oj-normal" in classes(p) and re.search(r"ADOPTED|SPREJELA", text_of(p))]
    pre_lines += adopted[:1] + [""]
    if notes:
        pre_lines += [f"## {lab['notes']}", ""]
        for note in notes:
            pre_lines += [note, ""]
    write(os.path.join(out_dir, "00-preamble.md"), pre_lines)

    # Closing: oj-final block (binding clause + place/date) and signatories.
    close_lines = [f"# {lab['closing']}", ""]
    seen = set()
    for el in body.iter():
        if "oj-final" in classes(el) or "oj-signatory" in classes(el):
            for p in el.iter(f"{NS}p"):
                if p in seen:
                    continue
                seen.add(p)
                s = text_of(p)
                if s:
                    close_lines += [s, ""]
    write(os.path.join(out_dir, "99-closing.md"), close_lines)

    print(f"{lang}: {len(recitals)} recitals, {articles} articles, {len(notes)} notes")


if __name__ == "__main__":
    main()
