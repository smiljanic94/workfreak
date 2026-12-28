#!/usr/bin/env python3
"""Checks that the app takes its colors, text styles, corners and spacing from the design system.

Run it from anywhere: python3 apps/ios/check-design.py
The rules are in docs/design-system.md. If a line needs an exception, say why at its end:
    .frame(...)  // mimo sistema: razlog
"""
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
PHONE = ("Workfreak/",)
ALL = ("Workfreak/", "WorkfreakWatch/", "WorkfreakWidget/", "Common/")
# Jedina mesta gde brojevi i boje smeju da stoje.
SOURCES = {"Common/Theme.swift", "Common/Style.swift"}
SKIP = "// mimo sistema:"
STEPS = {0, 1, 2, 3, 4, 5, 6, 8, 10, 12, 14, 16, 18}

RULES = [
    (ALL, r"Color\(hex:|Color\(red:|\bColor\.(red|green|blue|orange|yellow|pink|purple|gray|brown|teal|mint|cyan|indigo)\b",
     "Use a color from Theme."),
    (PHONE, r"\.system\(size:|\.font\(\.(largeTitle|title\d?|headline|subheadline|body|callout|footnote|caption\d?)\b",
     "Use .font(.app(...)) for text and .font(.symbol(...)) for an icon."),
    (PHONE, r"cornerRadius:(?: CGFloat =)? \d", "Use a corner from Radius."),
    (PHONE, r"(?<!Uneven)RoundedRectangle\((?!.*\.continuous).*\)", "Add style: .continuous."),
    (PHONE, r"\.padding\((?:\.horizontal, )?18\)", "Use Space.page."),
    (PHONE, r'\bText\("(?!Workfreak"|kcal"|kg"|cm"|g")[^"\\]*[A-Za-zČĆŠĐŽčćšđž]{2}', 'Put the text in L("…") and translate it.'),
]


def problems(path: str, text: str):
    for number, line in enumerate(text.split("\n"), 1):
        code = line.strip()
        if code.startswith("//") or SKIP in line:
            continue
        for folders, pattern, advice in RULES:
            if path.startswith(folders) and re.search(pattern, code):
                yield number, code, advice
        if path.startswith(PHONE):
            for value in re.findall(r"\bspacing: (\d+)\b", code):
                if int(value) not in STEPS:
                    yield number, code, "Use a step from the spacing scale."


def main() -> int:
    found = 0
    for folder in ALL:
        for file in sorted((ROOT / folder).rglob("*.swift")):
            path = file.relative_to(ROOT).as_posix()
            if path in SOURCES:
                continue
            for number, code, advice in problems(path, file.read_text(encoding="utf-8")):
                found += 1
                print(f"apps/ios/{path}:{number}: {advice}\n    {code[:120]}")
                if os.environ.get("GITHUB_ACTIONS"):
                    print(f"::error file=apps/ios/{path},line={number}::{advice} See docs/design-system.md.")
    print(f"{found} problem(s). The rules are in docs/design-system.md." if found else "Everything follows the design system.")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
