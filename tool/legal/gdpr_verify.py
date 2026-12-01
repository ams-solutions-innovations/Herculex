"""Check that every paragraph of the source XHTML appears verbatim in the output.

Usage: python3 -I tool/legal/gdpr_verify.py <cellar.xhtml> <out_dir>
"""

import glob
import re
import sys
import xml.etree.ElementTree as ET

NS = "{http://www.w3.org/1999/xhtml}"


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def main():
    src, out_dir = sys.argv[1], sys.argv[2]
    body = ET.parse(src).getroot().find(f"{NS}body")
    output = norm(" ".join(open(f, encoding="utf-8").read()
                           for f in glob.glob(f"{out_dir}/*.md")))
    # Superscripts render as "(n)" in the output; compare without them.
    output_plain = re.sub(r"\(\d+\)", "", output).replace("  ", " ")
    paras = [p for p in body.iter(f"{NS}p")]
    missing = []
    for p in paras:
        text = norm("".join(p.itertext()))
        if not text:
            continue
        plain = norm(re.sub(r"\(\d+\)", "", text))
        if text not in output and plain not in output_plain:
            missing.append(text[:100])
    src_words = len(norm(" ".join("".join(p.itertext()) for p in paras)).split())
    print(f"{len(paras)} source paragraphs, {len(missing)} not found verbatim; "
          f"source words {src_words}, output words {len(output.split())}")
    for m in missing[:8]:
        print("  MISSING:", m)


if __name__ == "__main__":
    main()
