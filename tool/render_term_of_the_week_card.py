#!/usr/bin/env python3
"""Render a 1200x630 Open Graph / social preview card PNG for a Term of the Week edition.

Uses pure Python stdlib + `rsvg-convert` for crisp vector curves, typography,
radial App Dark backdrop, double-ledger inset frame, and calligraphic diamond divider.

Usage:
  python3 tool/render_term_of_the_week_card.py --edition totw_000001 --out web/images/term-of-the-week/totw_000001.png
"""

from __future__ import annotations

import argparse
import base64
import html
import json
import subprocess
import tempfile
import textwrap
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DRAFTS_PATH = ROOT / "curriculum" / "dictionary" / "term_of_the_week_editions_draft.json"
LOGO_PATH = ROOT / "assets" / "horse_logo.png"
WORDMARK_PATH = ROOT / "assets" / "horse_text.png"


def png_data_uri(path: Path) -> str:
    raw = path.read_bytes()
    return "data:image/png;base64," + base64.b64encode(raw).decode("ascii")


def build_svg(edition: dict) -> str:
    copy = edition["approvedCopy"]
    term = html.escape(copy["term"].strip())
    aka = (copy.get("alsoKnownAs") or "").strip()
    definition_lines = textwrap.wrap(copy["definition"].strip(), width=66)[:3]
    notice_lines = textwrap.wrap(copy["noticeThis"].strip(), width=70)[:2]
    canonical_path = copy.get("canonicalPath") or "/Dictionary"
    url_label = html.escape(f"horseandriderscompanion.com{canonical_path}")

    logo_uri = png_data_uri(LOGO_PATH) if LOGO_PATH.exists() else ""
    wordmark_uri = png_data_uri(WORDMARK_PATH) if WORDMARK_PATH.exists() else ""

    y = 112
    eyebrow_y = y
    y += 58
    title_y = y
    y += 28

    aka_svg = ""
    if aka:
        aka_svg = (
            f'<text x="112" y="{y + 8}" fill="#B7C1C3" font-family="Liberation Serif, Georgia, serif" '
            f'font-style="italic" font-size="22">Also known as {html.escape(aka)}</text>'
        )
        y += 38

    def_svg_parts: list[str] = []
    for line in definition_lines:
        y += 38
        def_svg_parts.append(
            f'<text x="112" y="{y}" fill="#ECF0ED" font-family="Liberation Sans, DejaVu Sans, sans-serif" '
            f'font-size="27" font-weight="400">{html.escape(line)}</text>'
        )

    divider_y = y + 48
    notice_lbl_y = divider_y + 48
    notice_svg_parts: list[str] = []
    ny = notice_lbl_y
    for line in notice_lines:
        ny += 35
        notice_svg_parts.append(
            f'<text x="112" y="{ny}" fill="#F0F2EE" font-family="Liberation Sans, DejaVu Sans, sans-serif" '
            f'font-size="25" font-weight="400">{html.escape(line)}</text>'
        )

    # End-knot + center-bead diamond divider centered at x=600, y=divider_y (width 520: 340..860)
    cx = 600
    cy = divider_y
    left_clasp = 362
    right_clasp = 838

    return f"""<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630" viewBox="0 0 1200 630">
  <defs>
    <linearGradient id="bgGrad" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="#132D33"/>
      <stop offset="50%" stop-color="#0C2025"/>
      <stop offset="100%" stop-color="#071518"/>
    </linearGradient>
    <radialGradient id="atmoGlow" cx="78%" cy="12%" r="72%">
      <stop offset="0%" stop-color="#2A5961" stop-opacity="0.34"/>
      <stop offset="100%" stop-color="#2A5961" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="cardGrad" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#173339"/>
      <stop offset="100%" stop-color="#0F2429"/>
    </linearGradient>
  </defs>

  <!-- Midnight-teal backdrop -->
  <rect width="1200" height="630" fill="url(#bgGrad)"/>
  <rect width="1200" height="630" fill="url(#atmoGlow)"/>

  <!-- Main surface card -->
  <rect x="44" y="36" width="1112" height="558" rx="22" fill="url(#cardGrad)" stroke="#628388" stroke-opacity="0.40" stroke-width="1.5"/>

  <!-- Double-ledger ornamental gold inset border -->
  <rect x="55" y="47" width="1090" height="536" rx="15" fill="none" stroke="#D9AE79" stroke-opacity="0.72" stroke-width="1.35"/>
  <rect x="61" y="53" width="1078" height="524" rx="11" fill="none" stroke="#D9AE79" stroke-opacity="0.40" stroke-width="1.0"/>

  <!-- Eyebrow & Term -->
  <text x="112" y="{eyebrow_y}" fill="#E4B66E" font-family="Liberation Sans, DejaVu Sans, sans-serif" font-size="18" font-weight="700" letter-spacing="3.2">TERM OF THE WEEK</text>
  <text x="112" y="{title_y}" fill="#F0F2EE" font-family="Liberation Serif, Georgia, serif" font-size="56" font-weight="700">{term}</text>
  {aka_svg}

  <!-- Definition -->
  {"".join(def_svg_parts)}

  <!-- Quiet End-Knot + Center-Bead Diamond Divider -->
  <g stroke="#D9AE79" fill="#D9AE79" stroke-linecap="round" stroke-linejoin="round">
    <line x1="{left_clasp + 14}" y1="{cy}" x2="{cx - 18}" y2="{cy}" stroke-opacity="0.65" stroke-width="1.4"/>
    <line x1="{cx + 18}" y1="{cy}" x2="{right_clasp - 14}" y2="{cy}" stroke-opacity="0.65" stroke-width="1.4"/>
    <!-- Center open diamond + center dot + flanking dots -->
    <polygon points="{cx},{cy - 6.5} {cx + 6.5},{cy} {cx},{cy + 6.5} {cx - 6.5},{cy}" fill="none" stroke-opacity="0.88" stroke-width="1.5"/>
    <circle cx="{cx}" cy="{cy}" r="1.9" fill-opacity="0.92" stroke="none"/>
    <circle cx="{cx - 13}" cy="{cy}" r="1.6" fill-opacity="0.72" stroke="none"/>
    <circle cx="{cx + 13}" cy="{cy}" r="1.6" fill-opacity="0.72" stroke="none"/>
    <!-- Left end clasp -->
    <polygon points="{left_clasp - 8.5},{cy} {left_clasp},{cy - 5.5} {left_clasp + 8.5},{cy} {left_clasp},{cy + 5.5}" fill="none" stroke-opacity="0.85" stroke-width="1.4"/>
    <circle cx="{left_clasp}" cy="{cy}" r="1.8" fill-opacity="0.9" stroke="none"/>
    <path d="M {left_clasp - 19} {cy} C {left_clasp - 15} {cy - 4.2}, {left_clasp - 11} {cy - 4.2}, {left_clasp - 8.5} {cy} C {left_clasp - 11} {cy + 4.2}, {left_clasp - 15} {cy + 4.2}, {left_clasp - 19} {cy} Z" fill-opacity="0.82" stroke="none"/>
    <path d="M {left_clasp + 4.5} {cy - 4} C {left_clasp + 9.5} {cy - 6.5}, {left_clasp + 13.5} {cy - 3.8}, {left_clasp + 15.5} {cy} C {left_clasp + 13.5} {cy + 3.8}, {left_clasp + 9.5} {cy + 6.5}, {left_clasp + 4.5} {cy + 4}" fill="none" stroke-opacity="0.8" stroke-width="1.35"/>
    <!-- Right end clasp -->
    <polygon points="{right_clasp + 8.5},{cy} {right_clasp},{cy - 5.5} {right_clasp - 8.5},{cy} {right_clasp},{cy + 5.5}" fill="none" stroke-opacity="0.85" stroke-width="1.4"/>
    <circle cx="{right_clasp}" cy="{cy}" r="1.8" fill-opacity="0.9" stroke="none"/>
    <path d="M {right_clasp + 19} {cy} C {right_clasp + 15} {cy - 4.2}, {right_clasp + 11} {cy - 4.2}, {right_clasp + 8.5} {cy} C {right_clasp + 11} {cy + 4.2}, {right_clasp + 15} {cy + 4.2}, {right_clasp + 19} {cy} Z" fill-opacity="0.82" stroke="none"/>
    <path d="M {right_clasp - 4.5} {cy - 4} C {right_clasp - 9.5} {cy - 6.5}, {right_clasp - 13.5} {cy - 3.8}, {right_clasp - 15.5} {cy} C {right_clasp - 13.5} {cy + 3.8}, {right_clasp - 9.5} {cy + 6.5}, {right_clasp - 4.5} {cy + 4}" fill="none" stroke-opacity="0.8" stroke-width="1.35"/>
  </g>

  <!-- Notice this -->
  <text x="112" y="{notice_lbl_y}" fill="#E4B66E" font-family="Liberation Sans, DejaVu Sans, sans-serif" font-size="20" font-weight="700" letter-spacing="0.8">Notice this</text>
  {"".join(notice_svg_parts)}

  <!-- Footer hairline & brand lockup -->
  <line x1="112" y1="490" x2="1088" y2="490" stroke="#628388" stroke-opacity="0.34" stroke-width="1.2"/>
  {f'<image href="{logo_uri}" x="112" y="505" width="44" height="44" preserveAspectRatio="xMidYMid meet"/>' if logo_uri else ''}
  {f'<image href="{wordmark_uri}" x="168" y="514" width="310" height="26" preserveAspectRatio="xMinYMid meet"/>' if wordmark_uri else ''}
  <text x="1088" y="534" text-anchor="end" fill="#F29A81" font-family="Liberation Sans, DejaVu Sans, sans-serif" font-size="20" font-weight="600">{url_label}</text>
</svg>
"""


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--edition", required=True, help="Edition ID (e.g. totw_000001)")
    parser.add_argument("--out", required=True, help="Output PNG path")
    args = parser.parse_args()

    data = json.loads(DRAFTS_PATH.read_text(encoding="utf-8"))
    edition = next((e for e in data["editions"] if e["editionId"] == args.edition), None)
    if edition is None:
        raise SystemExit(f"Edition not found: {args.edition}")

    svg_text = build_svg(edition)
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile("w", suffix=".svg", encoding="utf-8", delete=True) as tmp:
        tmp.write(svg_text)
        tmp.flush()
        subprocess.run(
            ["rsvg-convert", "-w", "1200", "-h", "630", "-o", str(out_path), tmp.name],
            check=True,
        )
    print(f"Rendered {out_path} ({out_path.stat().st_size:,} bytes)")


if __name__ == "__main__":
    main()
