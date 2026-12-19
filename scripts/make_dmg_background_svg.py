import sys

WIDTH = 660
HEIGHT = 400
ICON_Y = 190
ARROW_START_X = 268
ARROW_END_X = 392


def build() -> str:
	head: int = 22
	return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{HEIGHT}" viewBox="0 0 {WIDTH} {HEIGHT}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F7F9FC"/><stop offset="1" stop-color="#E6EBF1"/></linearGradient>
  </defs>
  <rect width="{WIDTH}" height="{HEIGHT}" fill="url(#bg)"/>
  <g fill="none" stroke="#9AA6B6" stroke-width="10" stroke-linecap="round" stroke-linejoin="round">
    <path d="M{ARROW_START_X},{ICON_Y} H{ARROW_END_X} M{ARROW_END_X - head},{ICON_Y - head} L{ARROW_END_X},{ICON_Y} L{ARROW_END_X - head},{ICON_Y + head}"/>
  </g>
</svg>
'''


if __name__ == "__main__":
	with open(sys.argv[1], "w") as handle:
		handle.write(build())
