use crate::Vector3;
use std::f64::consts::PI;
pub const MU0: f64 = f64::from_bits(0x3eb515370fcb41e4);
pub const KB: f64 = f64::from_bits(0x3b30b0e6d55e647c);
pub const MP: f64 = f64::from_bits(0x3a609099b1eaa2c5);
pub const ME: f64 = f64::from_bits(0x39b279dcc922bcd9);
pub const QE: f64 = f64::from_bits(0x3c07a4da290c1654);
pub const AU: f64 = f64::from_bits(0x42416a5d2d360000);
pub const RSUN: f64 = f64::from_bits(0x41c4bbc510000000);
pub const G: f64 = f64::from_bits(0x3dd2589effed8acc);
pub fn add(a: Vector3, b: Vector3) -> Vector3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
pub fn mul(a: Vector3, s: f64) -> Vector3 {
    [a[0] * s, a[1] * s, a[2] * s]
}
pub fn dot(a: Vector3, b: Vector3) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
pub fn length(a: Vector3) -> f64 {
    dot(a, a).sqrt()
}
pub fn cross(a: Vector3, b: Vector3) -> Vector3 {
    [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]
}
pub fn direction(angle: f64, elevation: f64) -> Vector3 {
    let a = angle * (PI / 180.0);
    let e = elevation * (PI / 180.0);
    [a.cos() * e.cos(), a.sin() * e.cos(), e.sin()]
}
pub fn dipole(r: Vector3, m: Vector3, radius: f64) -> Vector3 {
    let d = length(r);
    if d < radius {
        return mul(m, MU0 / (2.0 * PI * radius.powf(3.0)));
    }
    let n = mul(r, 1.0 / d.max(1e-30));
    mul(
        add(mul(n, 3.0 * dot(m, n)), mul(m, -1.0)),
        MU0 / (4.0 * PI * d.powf(3.0)),
    )
}
pub fn toroid(r: Vector3, axis: Vector3, major: f64, minor: f64, turns: f64) -> Vector3 {
    let axial = dot(r, axis);
    let radial = add(r, mul(axis, -axial));
    let rho = length(radial);
    if rho < 1e-20 || (rho - major).powf(2.0) + axial * axial > minor * minor {
        return [0.0; 3];
    }
    mul(cross(axis, radial), MU0 * turns / (2.0 * PI * rho * rho))
}
pub fn magnetic_pressure(b: f64) -> f64 {
    b * b / (2.0 * MU0)
}
pub fn boris_velocity(v: Vector3, e: Vector3, b: Vector3, qm: f64, dt: f64) -> Vector3 {
    let half_e = mul(e, qm * dt * 0.5);
    let vm = add(v, half_e);
    let t = mul(b, qm * dt * 0.5);
    let s = mul(t, 2.0 / (1.0 + dot(t, t)));
    let vp = add(vm, cross(vm, t));
    add(add(vm, cross(vp, s)), half_e)
}
