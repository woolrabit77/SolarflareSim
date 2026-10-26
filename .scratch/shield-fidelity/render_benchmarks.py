"""Requested static figure, using installed ReportLab scientific line charts."""
import csv
import json
from pathlib import Path
from reportlab.graphics.shapes import Drawing, String, Rect
from reportlab.graphics.charts.lineplots import LinePlot
from reportlab.graphics import renderSVG
from reportlab.lib import colors

root = Path(__file__).resolve().parents[2]
out = root / "docs/validation"
data = json.loads((out / "shield-omni-20150317.json").read_text(encoding="utf-8-sig"))
rows = data["rows"]
with (out / "shield-omni-20150317.csv").open("w", encoding="utf-8-sig", newline="") as f:
    writer = csv.DictWriter(f, list(rows[0])); writer.writeheader(); writer.writerows(rows)
drawing = Drawing(950, 740)
drawing.add(Rect(0, 0, 950, 740, fillColor=colors.white, strokeColor=colors.white))
drawing.add(String(75, 710, "OMNI 2015-03-17: pressure balance vs Shue (1998)", fontSize=19))
drawing.add(String(75, 686, "114 original-flag rows; 31 excluded gaps; local Y = GSM Bz; Te assumed 150,000 K", fontSize=11))
series = [([("balance_r0_rp", "#226b9d"), ("shue1998_r0_rp", "#b56721")], "Nose distance / Earth radii", 4, 12),
          ([("dynamic_pressure_npa", "#226b9d")], "Dynamic pressure / nPa", 0, 22),
          ([("absolute_relative_difference_pct", "#765175")], "Absolute difference / %", 0, 18)]
for index, (metrics, title, low, high) in enumerate(series):
    bottom = 480 - 200 * index
    chart = LinePlot(); chart.x = 75; chart.y = bottom; chart.width = 810; chart.height = 135
    chart.xValueAxis.valueMin = 0; chart.xValueAxis.valueMax = 12; chart.xValueAxis.valueSteps = list(range(0, 13, 2))
    chart.xValueAxis.labelTextFormat = lambda hour: f"{int(hour):02d}:00"
    chart.yValueAxis.valueMin = low; chart.yValueAxis.valueMax = high
    chart.yValueAxis.visibleGrid = True; chart.yValueAxis.gridStrokeColor = colors.HexColor("#e4e5e7")
    chart.joinedLines = 1
    pieces, strokes, dashed = [], [], []
    for j, (key, color) in enumerate(metrics):
        segment, previous = [], None
        for row in rows:
            if previous is not None and row["utc_s"] - previous > 300:
                if len(segment) > 1: pieces.append(segment); strokes.append(color); dashed.append(j == 1)
                segment = []
            segment.append(((row["utc_s"] - 1426550400) / 3600, row[key])); previous = row["utc_s"]
        if len(segment) > 1: pieces.append(segment); strokes.append(color); dashed.append(j == 1)
    chart.data = pieces
    for j, color in enumerate(strokes):
        chart.lines[j].strokeColor = colors.HexColor(color); chart.lines[j].strokeWidth = 1.6
        if dashed[j]: chart.lines[j].strokeDashArray = [5, 3]
    drawing.add(chart); drawing.add(String(75, bottom + 154, title, fontSize=12))
drawing.add(String(75, 644, "Blue solid: total-pressure balance, compression 2     Orange dashed: Shue empirical fit", fontSize=11))
drawing.add(String(375, 38, "2015-03-17 UTC", fontSize=12))
drawing.add(String(75, 18, "Shue is a crossing-derived empirical model; no direct crossing observations are compared here.", fontSize=10))
renderSVG.drawToFile(drawing, str(out / "shield-omni-20150317.svg"))
print(json.dumps(data["summary"], ensure_ascii=False, indent=2))
