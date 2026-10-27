"""Inspect the fixed-basis normal-field proxy without fitting to an entry rate."""
import json
import math
from pathlib import Path
import numpy as np
from fit_curved_field import field

root = Path(__file__).resolve().parents[2]
table = json.loads((root / "assets/research/shield-curved-projector.json").read_text(encoding="utf-8"))
points = np.asarray(table["sample_positions"])
normals = np.asarray(table["sample_normals"])
images = np.asarray(table["image_positions"])
projector = np.asarray(table["projector"])
moment = np.array([math.cos(math.radians(79)), math.sin(math.radians(79))])
image_moments = np.asarray(table["coefficients_x"]) * moment[0] + np.asarray(table["coefficients_y"]) * moment[1]
closed = field(points, moment)
for image, image_moment in zip(images, image_moments):
    closed += field(points - image, image_moment)
theta = np.arctan2(points[:, 1], -points[:, 0])
inside = np.abs(theta) <= math.pi / 6
target = np.where(inside, 0.1 * np.linalg.norm(closed, axis=1), 0.0)
delta = (projector @ target).reshape(len(images), 2)
opened = closed.copy()
for image, image_moment in zip(images, delta):
    opened += field(points - image, image_moment)
ratio = np.sum(opened * normals, axis=1) / np.linalg.norm(opened, axis=1)
print("samples in window", np.sum(inside), "normal/B median", np.median(ratio[inside]),
      "min", np.min(ratio[inside]), "max", np.max(ratio[inside]),
      "target 0.1, exterior abs median", np.median(np.abs(ratio[~inside])))
