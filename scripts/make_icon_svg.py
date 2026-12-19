import sys

PANEL_W = 300
PANEL_H = 540
PANEL_Y = 236
PANEL_R = 34
HEAD_H = 86
LEFT_X = 168
RIGHT_X = 1024 - 168 - PANEL_W
ROW_WIDTHS = [160, 120, 176, 104]
BADGE_CX = 512
BADGE_CY = 530
BADGE_R = 72
BLUE = "#3F86F4"
GREEN = "#2FC872"


def panel(x: int, head: str, glyph: str) -> str:
	inner: int = PANEL_W - 2 * PANEL_R
	out: str = f'''
  <g filter="url(#panelShadow)"><rect x="{x}" y="{PANEL_Y}" width="{PANEL_W}" height="{PANEL_H}" rx="{PANEL_R}" fill="#F4F6FA"/></g>
  <path d="M{x + PANEL_R},{PANEL_Y} h{inner} a{PANEL_R},{PANEL_R} 0 0 1 {PANEL_R},{PANEL_R} v{HEAD_H - PANEL_R} h-{PANEL_W} v-{HEAD_H - PANEL_R} a{PANEL_R},{PANEL_R} 0 0 1 {PANEL_R},-{PANEL_R} z" fill="{head}"/>
  {glyph}'''
	for index, width in enumerate(ROW_WIDTHS):
		y: int = 356 + index * 92
		out += f'''
  <path d="M{x + 30},{y} h18 l8,8 h22 a6,6 0 0 1 6,6 v26 a6,6 0 0 1 -6,6 h-48 a6,6 0 0 1 -6,-6 v-34 a6,6 0 0 1 6,-6 z" fill="{head}" opacity="0.9"/>
  <rect x="{x + 104}" y="{y + 13}" width="{width}" height="20" rx="10" fill="#CDD5E0"/>'''
	return out


def build() -> str:
	cx: int = LEFT_X + PANEL_W // 2
	monitor: str = f'''<g fill="none" stroke="#FFFFFF" stroke-width="9" stroke-linejoin="round" stroke-linecap="round">
    <rect x="{cx - 24}" y="254" width="48" height="34" rx="5"/><path d="M{cx - 11},303 h22 M{cx},289 v13"/></g>'''
	px: int = RIGHT_X + PANEL_W // 2
	phone: str = f'''<g fill="none" stroke="#FFFFFF" stroke-width="9" stroke-linejoin="round">
    <rect x="{px - 16}" y="250" width="32" height="56" rx="8"/></g><circle cx="{px}" cy="295" r="4.5" fill="#FFFFFF"/>'''
	half: int = 38
	head: int = 20
	top: int = BADGE_CY - 20
	bottom: int = BADGE_CY + 20
	return f'''<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2F3846"/><stop offset="1" stop-color="#151A22"/></linearGradient>
    <filter id="iconShadow" x="-10%" y="-10%" width="120%" height="125%"><feDropShadow dx="0" dy="12" stdDeviation="14" flood-color="#000000" flood-opacity="0.35"/></filter>
    <filter id="panelShadow" x="-10%" y="-10%" width="120%" height="120%"><feDropShadow dx="0" dy="6" stdDeviation="8" flood-color="#000000" flood-opacity="0.35"/></filter>
    <filter id="badgeShadow" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="8" stdDeviation="10" flood-color="#000000" flood-opacity="0.4"/></filter>
  </defs>
  <rect x="100" y="100" width="824" height="824" rx="185" fill="url(#bg)" filter="url(#iconShadow)"/>
  <rect x="101.5" y="101.5" width="821" height="821" rx="183.5" fill="none" stroke="#FFFFFF" stroke-opacity="0.08" stroke-width="3"/>
  {panel(LEFT_X, BLUE, monitor)}
  {panel(RIGHT_X, GREEN, phone)}
  <g filter="url(#badgeShadow)"><circle cx="{BADGE_CX}" cy="{BADGE_CY}" r="{BADGE_R}" fill="#FFFFFF"/></g>
  <g fill="none" stroke="#1C2430" stroke-width="15" stroke-linecap="round" stroke-linejoin="round">
    <path d="M{BADGE_CX - half},{top} h{2 * half} M{BADGE_CX + half - head},{top - head} l{head},{head} l-{head},{head}"/>
    <path d="M{BADGE_CX + half},{bottom} h-{2 * half} M{BADGE_CX - half + head},{bottom - head} l-{head},{head} l{head},{head}"/>
  </g>
</svg>
'''


if __name__ == "__main__":
	with open(sys.argv[1], "w") as handle:
		handle.write(build())
