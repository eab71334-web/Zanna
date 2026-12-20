"""Builds the Zanna icon, logo and splash from hand-written vector art (no AI images).

Run:  python3 art/build.py      (needs playwright + chromium)
Writes PNGs into assets/ui/ and icon.png.
"""
import math
import pathlib
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
FONTS = ROOT / "assets" / "fonts"
OUT = ROOT / "assets" / "ui"
OUT.mkdir(parents=True, exist_ok=True)

INK = "#1a0d10"


def hexagons() -> str:
    # compound-eye facets
    return f"""
    <pattern id="facets" width="38" height="33" patternUnits="userSpaceOnUse" patternTransform="rotate(8)">
      <path d="M19 0 L38 11 L38 33 L19 44 L0 33 L0 11 Z" fill="none" stroke="#3a0608" stroke-opacity=".38" stroke-width="2.4"/>
      <path d="M-19 16.5 L0 27.5 M38 27.5 L57 16.5" stroke="#3a0608" stroke-opacity=".38" stroke-width="2.4"/>
    </pattern>"""


def emblem(cx: float = 512, cy: float = 520, scale: float = 1.0) -> str:
    """Front view of a cheeky cartoon fly head with wings, drawn around (512, 520) at scale 1."""
    return f"""
  <g transform="translate({cx - 512 * scale},{cy - 520 * scale}) scale({scale})">
    <defs>
      {hexagons()}
      <radialGradient id="eyeG" cx=".38" cy=".3" r=".85">
        <stop offset="0" stop-color="#ffb066"/><stop offset=".28" stop-color="#f0452a"/>
        <stop offset=".7" stop-color="#b3151d"/><stop offset="1" stop-color="#5c070f"/>
      </radialGradient>
      <linearGradient id="headG" x1="0" y1="0" x2="0" y2="1">
        <stop offset="0" stop-color="#4a3434"/><stop offset="1" stop-color="#1c1213"/>
      </linearGradient>
      <linearGradient id="wingG" x1="0" y1="0" x2="1" y2="1">
        <stop offset="0" stop-color="#ffffff" stop-opacity=".95"/><stop offset="1" stop-color="#bfe4ff" stop-opacity=".75"/>
      </linearGradient>
      <linearGradient id="trunkG" gradientUnits="userSpaceOnUse" x1="480" y1="0" x2="544" y2="0">
        <stop offset="0" stop-color="#d9a35b"/><stop offset=".5" stop-color="#f6d08e"/><stop offset="1" stop-color="#c58d45"/>
      </linearGradient>
      <clipPath id="eyeL"><ellipse cx="383" cy="492" rx="148" ry="176" transform="rotate(14 383 492)"/></clipPath>
      <clipPath id="eyeR"><ellipse cx="641" cy="492" rx="148" ry="176" transform="rotate(-14 641 492)"/></clipPath>
    </defs>

    <!-- wings -->
    <g stroke="{INK}" stroke-width="14" stroke-linejoin="round">
      <g transform="rotate(-38 330 360)">
        <ellipse cx="300" cy="330" rx="250" ry="105" fill="url(#wingG)"/>
        <path d="M110 330 Q300 305 535 330 M170 290 Q300 300 420 318 M170 372 Q300 355 440 340" fill="none" stroke="#6a8aa8" stroke-width="6" stroke-opacity=".8"/>
      </g>
      <g transform="rotate(38 694 360)">
        <ellipse cx="724" cy="330" rx="250" ry="105" fill="url(#wingG)"/>
        <path d="M489 330 Q724 305 914 330 M604 318 Q724 300 854 290 M584 340 Q724 355 854 372" fill="none" stroke="#6a8aa8" stroke-width="6" stroke-opacity=".8"/>
      </g>
    </g>

    <!-- antennae -->
    <g fill="none" stroke="{INK}" stroke-width="16" stroke-linecap="round">
      <path d="M462 360 Q430 270 392 238"/><path d="M562 360 Q594 270 632 238"/>
    </g>
    <circle cx="388" cy="232" r="24" fill="#ffcf3a" stroke="{INK}" stroke-width="12"/>
    <circle cx="636" cy="232" r="24" fill="#ffcf3a" stroke="{INK}" stroke-width="12"/>

    <!-- head -->
    <ellipse cx="512" cy="540" rx="262" ry="238" fill="url(#headG)" stroke="{INK}" stroke-width="18"/>
    <path d="M300 470 Q512 400 724 470" fill="none" stroke="#6b4b4a" stroke-opacity=".55" stroke-width="10" stroke-linecap="round"/>

    <!-- eyes -->
    <g>
      <ellipse cx="383" cy="492" rx="148" ry="176" transform="rotate(14 383 492)" fill="url(#eyeG)"/>
      <rect x="200" y="300" width="360" height="400" fill="url(#facets)" clip-path="url(#eyeL)"/>
      <ellipse cx="383" cy="492" rx="148" ry="176" transform="rotate(14 383 492)" fill="none" stroke="{INK}" stroke-width="16"/>
      <ellipse cx="335" cy="410" rx="46" ry="70" transform="rotate(24 335 410)" fill="#fff" fill-opacity=".85"/>
      <circle cx="418" cy="560" r="14" fill="#fff" fill-opacity=".6"/>
    </g>
    <g>
      <ellipse cx="641" cy="492" rx="148" ry="176" transform="rotate(-14 641 492)" fill="url(#eyeG)"/>
      <rect x="464" y="300" width="360" height="400" fill="url(#facets)" clip-path="url(#eyeR)"/>
      <ellipse cx="641" cy="492" rx="148" ry="176" transform="rotate(-14 641 492)" fill="none" stroke="{INK}" stroke-width="16"/>
      <ellipse cx="593" cy="410" rx="46" ry="70" transform="rotate(24 593 410)" fill="#fff" fill-opacity=".85"/>
      <circle cx="676" cy="560" r="14" fill="#fff" fill-opacity=".6"/>
    </g>

    <!-- cheeky brows -->
    <path d="M262 360 Q350 310 440 352" fill="none" stroke="{INK}" stroke-width="22" stroke-linecap="round"/>
    <path d="M762 360 Q674 310 584 352" fill="none" stroke="{INK}" stroke-width="22" stroke-linecap="round"/>

    <!-- feeding tube + pad -->
    <path d="M512 668 Q512 740 512 790" stroke="{INK}" stroke-width="86" stroke-linecap="round" fill="none"/>
    <path d="M512 668 Q512 740 512 790" stroke="url(#trunkG)" stroke-width="58" stroke-linecap="round" fill="none"/>
    <ellipse cx="512" cy="816" rx="92" ry="44" fill="#f4a3a8" stroke="{INK}" stroke-width="16"/>
    <ellipse cx="512" cy="806" rx="60" ry="20" fill="#ffd0d3" fill-opacity=".8"/>
    <path d="M440 650 Q512 700 584 650" fill="none" stroke="{INK}" stroke-width="14" stroke-linecap="round" stroke-opacity=".6"/>
  </g>"""


def sunburst(w: int, h: int, cx: float, cy: float, rays: int = 20, opacity: float = 0.1) -> str:
    out = []
    r = math.hypot(w, h)
    for i in range(rays):
        a0 = 2 * math.pi * i / rays
        a1 = a0 + math.pi / rays
        out.append(
            f"M{cx:.1f} {cy:.1f} L{cx + r * math.cos(a0):.1f} {cy + r * math.sin(a0):.1f} "
            f"L{cx + r * math.cos(a1):.1f} {cy + r * math.sin(a1):.1f} Z"
        )
    return f'<path d="{" ".join(out)}" fill="#fff" fill-opacity="{opacity}"/>'


def icon_svg() -> str:
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs>
    <radialGradient id="bg" cx=".5" cy=".46" r=".75">
      <stop offset="0" stop-color="#ffd84a"/><stop offset=".45" stop-color="#ff9a1f"/><stop offset="1" stop-color="#c8321c"/>
    </radialGradient>
    <radialGradient id="vig" cx=".5" cy=".5" r=".72">
      <stop offset=".6" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#2a0606" stop-opacity=".55"/>
    </radialGradient>
    <filter id="sh" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="18" stdDeviation="16" flood-color="#3a0a00" flood-opacity=".55"/></filter>
  </defs>
  <rect width="1024" height="1024" fill="url(#bg)"/>
  {sunburst(1024, 1024, 512, 500, 22, 0.1)}
  <rect width="1024" height="1024" fill="url(#vig)"/>
  <g filter="url(#sh)">{emblem(512, 540, 0.96)}</g>
</svg>"""


def logo_svg() -> str:
    fl = (FONTS / "LilitaOne-Regular.ttf").as_uri()
    fa = (FONTS / "Lalezar-Regular.ttf").as_uri()
    stack = lambda txt, x, y, size, fam, ls=0: "".join(
        f'<text x="{x}" y="{y + d}" font-family="{fam}" font-size="{size}" letter-spacing="{ls}" text-anchor="middle" '
        f'fill="{col}" stroke="{col}" stroke-width="{sw}" stroke-linejoin="round">{txt}</text>'
        for d, col, sw in [(26, "#5a1708", 44), (20, "#5a1708", 44), (14, "#5a1708", 44), (8, "#5a1708", 44)]
    )
    face = lambda txt, x, y, size, fam, ls=0: (
        f'<text x="{x}" y="{y}" font-family="{fam}" font-size="{size}" letter-spacing="{ls}" text-anchor="middle" '
        f'fill="{INK}" stroke="{INK}" stroke-width="44" stroke-linejoin="round">{txt}</text>'
        f'<text x="{x}" y="{y}" font-family="{fam}" font-size="{size}" letter-spacing="{ls}" text-anchor="middle" '
        f'fill="url(#txtG)" stroke="#ffffff" stroke-opacity=".0" stroke-width="0">{txt}</text>'
        f'<text x="{x}" y="{y}" font-family="{fam}" font-size="{size}" letter-spacing="{ls}" text-anchor="middle" '
        f'fill="url(#gloss)">{txt}</text>'
    )
    return f"""<svg xmlns="http://www.w3.org/2000/svg" width="1700" height="760" viewBox="0 0 1700 760">
  <style>
    @font-face {{ font-family: 'Lilita'; src: url('{fl}'); }}
    @font-face {{ font-family: 'Lalezar'; src: url('{fa}'); }}
  </style>
  <defs>
    <linearGradient id="txtG" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#fff7b0"/><stop offset=".45" stop-color="#ffc61e"/><stop offset="1" stop-color="#ff7a00"/>
    </linearGradient>
    <linearGradient id="gloss" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#fff" stop-opacity=".55"/><stop offset=".42" stop-color="#fff" stop-opacity="0"/>
    </linearGradient>
    <filter id="drop" x="-10%" y="-10%" width="120%" height="130%"><feDropShadow dx="0" dy="14" stdDeviation="12" flood-color="#000" flood-opacity=".5"/></filter>
  </defs>
  <g filter="url(#drop)">
    <g transform="rotate(-3 850 380)">
      <g>{emblem(290, 385, 0.56)}</g>
      <g font-family="Lilita">
        <text x="1110" y="390" font-family="Lilita" font-size="360" text-anchor="middle" letter-spacing="6"
              fill="#5a1708" stroke="#5a1708" stroke-width="44" stroke-linejoin="round" transform="translate(0,22)">ZANNA</text>
        <text x="1110" y="390" font-family="Lilita" font-size="360" text-anchor="middle" letter-spacing="6"
              fill="{INK}" stroke="{INK}" stroke-width="44" stroke-linejoin="round">ZANNA</text>
        <text x="1110" y="390" font-family="Lilita" font-size="360" text-anchor="middle" letter-spacing="6" fill="url(#txtG)">ZANNA</text>
        <text x="1110" y="390" font-family="Lilita" font-size="360" text-anchor="middle" letter-spacing="6" fill="url(#gloss)">ZANNA</text>
      </g>
      <g font-family="Lalezar">
        <text x="1110" y="650" font-family="Lalezar" font-size="310" text-anchor="middle"
              fill="#5a1708" stroke="#5a1708" stroke-width="38" stroke-linejoin="round" transform="translate(0,16)">زنّة</text>
        <text x="1110" y="650" font-family="Lalezar" font-size="310" text-anchor="middle"
              fill="{INK}" stroke="{INK}" stroke-width="38" stroke-linejoin="round">زنّة</text>
        <text x="1110" y="650" font-family="Lalezar" font-size="310" text-anchor="middle" fill="#fff6d6">زنّة</text>
      </g>
    </g>
  </g>
</svg>"""


def splash_html(logo_png: pathlib.Path) -> str:
    return f"""<html><body style="margin:0;width:1280px;height:720px;overflow:hidden;background:
      radial-gradient(ellipse at 50% 45%, #1f4a52 0%, #0e2a30 55%, #071619 100%);position:relative">
  <svg style="position:absolute;inset:0" width="1280" height="720">{sunburst(1280, 720, 640, 330, 26, 0.035)}</svg>
  <img src="{logo_png.as_uri()}" style="position:absolute;left:50%;top:46%;transform:translate(-50%,-50%);width:900px">
  <style>@font-face{{font-family:'Lilita';src:url('{(FONTS/'LilitaOne-Regular.ttf').as_uri()}')}}</style><div style="position:absolute;bottom:70px;width:100%;text-align:center;font:400 24px Lilita, sans-serif;letter-spacing:6px;color:#f5d98a;opacity:.8">
    LOADING
  </div>
</body></html>"""


def main() -> None:
    tmp = pathlib.Path("/tmp/claude-0/zanna_art")
    tmp.mkdir(parents=True, exist_ok=True)

    def shot(b, html: str, out: pathlib.Path, w: int, h: int, transparent: bool = False) -> None:
        f = tmp / (out.stem + ".html")
        f.write_text(html, encoding="utf-8")
        pg = b.new_page(viewport={"width": w, "height": h})
        pg.goto(f.as_uri())
        pg.wait_for_timeout(500)
        pg.screenshot(path=str(out), omit_background=transparent)
        pg.close()

    with sync_playwright() as p:
        b = p.chromium.launch(args=["--allow-file-access-from-files"])
        shot(b, f"<body style='margin:0'>{icon_svg()}</body>", ROOT / "icon.png", 1024, 1024)
        em = f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{emblem(512, 540, 1.0)}</svg>'
        shot(b, f"<body style='margin:0;background:transparent'>{em}</body>", OUT / "emblem.png", 1024, 1024, True)
        shot(b, f"<body style='margin:0;background:transparent'>{logo_svg()}</body>", OUT / "logo.png", 1700, 760, True)
        shot(b, splash_html(OUT / "logo.png"), OUT / "splash.png", 1280, 720)
        b.close()


if __name__ == "__main__":
    main()
