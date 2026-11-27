"""Keep the SVG typing caret in the text run, independent of font metrics.

GitHub image proxies permit declarative SVG animation, but not JavaScript.
Each prefix therefore includes its own inline caret instead of guessing x offsets.
"""
from pathlib import Path
import html
import re

path = Path(__file__).resolve().parents[1] / "docs/media/hero.svg"
svg = path.read_text()
svg = re.sub(r'  <clipPath id="typed">.*?</clipPath>\n', '', svg, flags=re.S)
start = svg.index('  <!-- state B: editing')
end = svg.index('  <!-- state C:', start)
text = "/Users/Shared/Projects/Website Redesign"
frames = []
for index in range(len(text)+1):
    begin = 0.36 + 0.28*index/len(text)
    finish = 0.36 + 0.28*(index+1)/len(text) if index < len(text) else 0.71
    frames.append(f'''    <text x="150" y="340" font-size="22" fill="#F2F3F5" opacity="0" xml:space="preserve">{html.escape(text[:index])}<tspan fill="#5E9BFF">▏</tspan><animate attributeName="opacity" dur="10s" repeatCount="indefinite" calcMode="discrete" keyTimes="0;{begin:.6f};{finish:.6f};1" values="0;1;0;0"/></text>''')
svg = svg[:start] + '''  <!-- state B: editing; caret shares text layout with each visible prefix -->
  <g class="f" opacity="0">
    <rect x="146" y="318" width="235" height="30" rx="4" fill="#2F5FD0"><animate attributeName="opacity" dur="10s" repeatCount="indefinite" calcMode="discrete" keyTimes="0;0.36;1" values="1;0;0"/></rect>
    <text x="150" y="340" font-size="22" fill="#FFFFFF">/Users/Shared/Projects<animate attributeName="opacity" dur="10s" repeatCount="indefinite" keyTimes="0;0.36;1" values="1;0;0" calcMode="discrete"/></text>
''' + '\n'.join(frames) + '''
    <animate attributeName="opacity" dur="10s" repeatCount="indefinite" keyTimes="0;0.29;0.30;0.70;0.72;1" values="0;0;1;1;0;0"/>
  </g>
''' + svg[end:]
path.write_text(svg)
