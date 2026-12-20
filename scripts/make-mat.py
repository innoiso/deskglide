#!/usr/bin/env python3
"""Rebuild the bundled printable surface with Python 3 and reportlab."""
from math import cos, sin, pi
from pathlib import Path
from random import Random

from reportlab.lib.pagesizes import letter
from reportlab.lib.units import mm
from reportlab.pdfgen.canvas import Canvas

path = Path(__file__).resolve().parents[1] / "docs" / "DeskGlide-Mat.pdf"
path.parent.mkdir(exist_ok=True)
c = Canvas(str(path), pagesize=letter, invariant=True, pageCompression=1)
c.setAuthor("DeskGlide")
c.setTitle("DeskGlide tracking mat")
c.setSubject("Print at actual size on matte paper. Compare the 50 mm guide with a ruler.")
dark = 0.09
gray = 0.30


def label(x, y, text, size=9, bold=False, ink=dark, align="left"):
    c.setFillGray(ink)
    c.setFont("Helvetica-Bold" if bold else "Helvetica", size)
    draw = {"left": c.drawString, "center": c.drawCentredString, "right": c.drawRightString}
    draw[align](x, y, text)


def mark(x, y):
    c.setFillGray(dark)
    p = c.beginPath()
    p.moveTo(x, y)
    for dx, dy in [(17, -10), (9, -12), (5, -19)]:
        p.lineTo(x+dx, y+dy)
    p.close()
    c.drawPath(p, fill=1, stroke=0)
    c.setStrokeGray(gray)
    c.setLineWidth(2.3)
    c.line(x+10, y-14, x+14, y-20)


def scale(x, y, distance, text, vertical=False):
    c.saveState()
    c.translate(x, y)
    if vertical:
        c.rotate(90)
    c.setLineCap(0)
    c.setLineWidth(.9)
    c.setStrokeGray(dark)
    c.line(0, 0, distance*mm, 0)
    for i in range(0, distance+1, 5):
        h = 6 if i in (0, distance) else 3 if i % 10 == 0 else 1.6
        c.line(i*mm, -h, i*mm, h)
    label(distance*mm/2, 9, text, 8, True, align="center")
    c.restoreState()


mark(39, 758)
label(63, 741, "DeskGlide", 20, True)
label(573, 750, "TRACKING MAT    /    01", 9, True, align="right")
label(573, 736, "Print at 100% on matte paper. Check the 50 mm line with a ruler.",
      9, ink=gray, align="right")

# Irregular speckle at several sizes. No tiling, repeated rows or grid aliasing.
# The camera can see different patches as the phone slides in either direction.
x0, y0, w, h = 56, 121, 517, 599
rng = Random(1432026)
c.saveState()
clip = c.beginPath()
clip.rect(x0, y0, w, h)
c.clipPath(clip, stroke=0)
c.setLineCap(1)
for n in range(5000):
    x = rng.uniform(x0, x0+w)
    y = rng.uniform(y0, y0+h)
    angle = rng.uniform(0, 2*pi)
    radius = rng.uniform(.7, 2.5)
    width = rng.uniform(1.1, 3.4)
    length = rng.uniform(2.5, 9.6)
    color = rng.choice([.08, .1, .17, .29, .45, .54])
    if n % 3:
        c.setFillGray(color)
        c.circle(x, y, radius, stroke=0, fill=1)
    else:
        c.setStrokeGray(color)
        c.setLineWidth(width)
        c.line(x, y, x+cos(angle)*length, y+sin(angle)*length)
c.restoreState()

scale(46, 121, 50, "50 mm   /   AWAY", True)
scale(56, 94, 50, "50 mm   /   RIGHT")
scale(239, 94, 30, "30 mm   /   GAP")
label(573, 99, "LEARN AXES", 8, True, align="right")
label(573, 86, "Slide right 5 cm, then away 5 cm.", 9, ink=gray, align="right")
c.setStrokeGray(.76)
c.setLineWidth(.6)
c.line(39, 74, 573, 74)

# A side view of a smooth support with the camera overhanging the edge.
c.setFillGray(.11)
c.roundRect(43, 55, 94, 9, 4, stroke=0, fill=1)
c.roundRect(68, 51, 12, 6, 2, stroke=0, fill=1)
c.setFillGray(.54)
c.roundRect(87, 31, 43, 24, 2.5, stroke=0, fill=1)
c.setStrokeGray(.38)
c.setLineWidth(.8)
c.line(39, 30, 141, 30)
c.setDash(1.5, 1.2)
c.line(70, 49, 61, 32)
c.line(78, 49, 90, 32)
c.setDash()
label(159, 57, "Leave space for light", 11, True)
label(159, 43, "Use any stable support that slides easily. Keep the camera and flashlight clear.", 9, ink=gray)
label(159, 30, "Start 2-3 cm above the page. Raise the phone if the dots look blurry in Lens view.",
      9, ink=gray)
c.showPage()
c.save()
print(path)
