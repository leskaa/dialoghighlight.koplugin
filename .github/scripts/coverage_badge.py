from pathlib import Path
import re
import sys

report = Path(sys.argv[1]).read_text()
total = re.search(r"^Total\s+(\d+)\s+(\d+)\s+[\d.]+%\s*\Z", report, re.M)
if not total:
    sys.exit("Missing LuaCov total")
hits, missed = map(int, total.groups())
if not hits + missed:
    sys.exit("Empty coverage report")
percent = 100 * hits / (hits + missed)
label = "100%" if not missed else f"{min(percent, 99.99):.2f}%"
color = "#4c1" if percent >= 90 else "#dfb317" if percent >= 80 else "#e05d44"
print(f"""<svg xmlns="http://www.w3.org/2000/svg" width="116" height="20" role="img" aria-label="coverage {label}">
  <title>Line coverage {label}</title>
  <clipPath id="edge"><rect width="116" height="20" rx="3"/></clipPath>
  <g clip-path="url(#edge)">
    <rect width="66" height="20" fill="#555"/>
    <rect x="66" width="50" height="20" fill="{color}"/>
  </g>
  <g text-anchor="middle" fill="white" font-family="Verdana,DejaVu Sans,sans-serif" font-size="11">
    <text x="33" y="14">coverage</text>
    <text x="91" y="14">{label}</text>
  </g>
</svg>""")
