"""Fit normalized 2D Shue-boundary image dipoles for reproducible diagnostics.

The installed NumPy is used only to solve the offline linear system; it is not
part of the application. Parameters below are fixed before reporting outcomes.
"""
import json
import math
from pathlib import Path
import numpy as np

ALPHA = 0.58
IMAGE_COUNT = 17
SAMPLE_COUNT = 128
EXTENT = 0.95 * math.pi
NORMAL_OFFSET = 1.0


def boundary(theta):
    theta = np.asarray(theta)
    radius = (2.0 / (1.0 + np.cos(theta))) ** ALPHA
    sine, cosine = np.sin(theta), np.cos(theta)
    points = np.stack((-radius * cosine, radius * sine), axis=-1)
    slope = ALPHA * sine / (1.0 + cosine)
    normal = np.stack((-cosine - slope * sine, sine - slope * cosine), axis=-1)
    normal /= np.linalg.norm(normal, axis=-1)[..., None]
    return radius, points, normal


def field(position, moment):
    radius = np.linalg.norm(position, axis=-1)
    direction = position / radius[..., None]
    return (3 * direction * np.sum(direction * moment, axis=-1)[..., None] - moment) / radius[..., None] ** 3


def main():
    angles = np.linspace(-EXTENT, EXTENT, IMAGE_COUNT)
    _, anchors, normals = boundary(angles)
    images = anchors + NORMAL_OFFSET * normals
    u = (np.arange(SAMPLE_COUNT) + 0.5) * 2 / SAMPLE_COUNT - 1
    theta = np.sign(u) * math.pi * np.abs(u) ** 1.3
    radius, points, normals = boundary(theta)
    columns = []
    for image in images:
        for basis in np.eye(2):
            columns.append(np.sum(field(points - image, basis) * normals, axis=1))
    matrix = np.stack(columns, axis=1)
    weights = radius ** 3
    coefficients = []
    for moment in np.eye(2):
        rhs = -np.sum(field(points, moment) * normals, axis=1)
        solution, _, _, _ = np.linalg.lstsq(matrix * weights[:, None], rhs * weights, rcond=None)
        coefficients.append(solution.reshape(IMAGE_COUNT, 2))
    diag_theta = -math.pi + 2 * math.pi * (np.arange(64) + 0.5) / 64
    _, diag_points, diag_normals = boundary(diag_theta)
    for name, angle in [("previous_37deg", 37), ("default_79deg", 79), ("y_axis", 90)]:
        moment = np.array([math.cos(math.radians(angle)), math.sin(math.radians(angle))])
        fitted = coefficients[0] * moment[0] + coefficients[1] * moment[1]
        total = field(diag_points, moment)
        for image, image_moment in zip(images, fitted):
            total += field(diag_points - image, image_moment)
        nose = np.array([-1.0, 0.0])
        nose_source = field(nose, moment)
        nose_total = nose_source.copy()
        for image, image_moment in zip(images, fitted):
            nose_total += field(nose - image, image_moment)
        strength = np.linalg.norm(total, axis=1)
        mask = strength >= 0.1 * np.linalg.norm(nose_total)
        ratios = np.abs(np.sum(total * diag_normals, axis=1))[mask] / strength[mask]
        print(name, "used", len(ratios), "median", np.median(ratios), "p95", np.percentile(ratios, 95), "nose", np.linalg.norm(nose_total) / np.linalg.norm(nose_source))
    projector = np.linalg.pinv(matrix * weights[:, None]) * weights[None, :]
    output = {"image_positions": images.tolist(), "coefficients_x": coefficients[0].tolist(), "coefficients_y": coefficients[1].tolist(), "sample_positions": points.tolist(), "sample_normals": normals.tolist(), "projector": projector.tolist(), "sampling": {"image_count": IMAGE_COUNT, "samples": SAMPLE_COUNT, "image_extent_rad": EXTENT, "normal_offset_r0": NORMAL_OFFSET, "theta_distribution": "sign(u)*pi*abs(u)^1.3", "weight": "r^3", "least_squares": "unconstrained SVD"}}
    target = Path(__file__).resolve().parents[2] / "assets/research/shield-curved-projector.json"
    target.write_text(json.dumps(output, indent=2), encoding="utf-8")
    print("condition", np.linalg.cond(matrix * weights[:, None]), "max coefficient", max(np.max(np.abs(c)) for c in coefficients))
    print("saved", target)


if __name__ == "__main__":
    main()
