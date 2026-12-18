package game

import "core:math"

kinetics_dot :: proc(a, b: [2]f64) -> f64 {
    return a[0]*b[0] + a[1]*b[1]
}

kinetics_perp :: proc(v: [2]f64) -> [2]f64 {
    return [2]f64{-v[1], v[0]}
}

// Relative center travels p + v*(h*t). Return the entry fraction and
// B-to-A separation there, retaining the original gap for initial overlaps.
kinetics_sweep :: proc(p, v: [2]f64, h, radius: f64) -> (f64, [2]f64) {
    rr := radius*radius
    c := kinetics_dot(p, p) - rr
    if c <= 0 {return 0, p}

    toward := -kinetics_dot(p, v)
    if h <= 0 || toward <= 0 {return -1, [2]f64{}}

    // If the nearest point is the endpoint, test it directly before clamping.
    vv := kinetics_dot(v, v)
    if toward > vv*h {
        last := p + v*h
        if kinetics_dot(last, last) > rr {return -1, [2]f64{}}
    }

    // Cross-product discriminant avoids subtracting two travel-scale squares.
    lateral := kinetics_perp(v)
    cross := kinetics_dot(p, lateral)
    scale := rr*vv
    disc := scale - cross*cross
    // Allow only product roundoff at tangency, not a fixed collision skin.
    if abs(disc) <= 1e-15*scale {disc = 0}
    if disc < 0 {return -1, [2]f64{}}

    // Rationalize the entry root and recover the gap in the chord basis,
    // avoiding cancellation both near t=0 and after a long, fast sweep.
    root := math.sqrt(disc)
    t := min(1, c / ((toward + root)*h))
    return t, (lateral*cross - v*root) / vv
}

// Positions and radii use plane units, velocities units/time, acceleration
// units/time^2. Stop at the first touch on the two chords over dt. Hit time
// is a fraction in [0,1] (-1 on a miss); the normal points from B to A.
advance_pair :: proc(a, b: ^KBody, ax, ay, dt, e, mu: f32) -> KHit {
    pa := [2]f64{f64(a.x), f64(a.y)}
    pb := [2]f64{f64(b.x), f64(b.y)}
    va := [2]f64{f64(a.vx), f64(a.vy)}
    vb := [2]f64{f64(b.vx), f64(b.vy)}
    accel := [2]f64{f64(ax), f64(ay)}
    h := f64(dt)
    radius := f64(a.r) + f64(b.r)

    // The full step's midpoint velocity defines A's chord even for an
    // early hit. Only the elapsed time contributes to impact velocity.
    half_dv := accel*(0.5*h)
    t, gap := kinetics_sweep(pa-pb, (va-vb)+half_dv, h, radius)
    hit := KHit{t = f32(t)}
    elapsed := h
    if t >= 0 {elapsed *= t}
    da := (va + half_dv)*elapsed
    db := vb*elapsed
    pa += da
    pb += db
    va += accel*elapsed

    if t >= 0 {
        wa, wb := f64(a.inv), f64(b.inv)
        w := wa + wb
        relative := va - vb
        distance := math.sqrt(kinetics_dot(gap, gap))
        n := [2]f64{1, 0}
        if distance > 0 {
            n = gap / distance
        } else {
            speed := math.sqrt(kinetics_dot(relative, relative))
            if speed > 0 {n = -relative / speed}
        }
        hit.nx, hit.ny = f32(n[0]), f32(n[1])

        if t > 0 {
            // When one displacement dominates, reconstruct that coordinate
            // from the slower body to preserve tiny contact separations.
            for i in 0..<2 {
                if abs(da[i]) > abs(db[i]) + radius {
                    pa[i] = pb[i] + gap[i]
                } else if abs(db[i]) > abs(da[i]) + radius {
                    pb[i] = pa[i] - gap[i]
                }
            }
        } else if w > 0 && distance < radius {
            push := n*((radius - distance)/w)
            pa += push*wa
            pb -= push*wb
        }

        vn := kinetics_dot(relative, n)
        if w > 0 && vn < 0 {
            j := -(1 + f64(e))*vn/w
            tangent := kinetics_perp(n)
            limit := f64(mu)*j
            jt := clamp(-kinetics_dot(relative, tangent)/w, -limit, limit)
            impulse := n*j + tangent*jt
            va += impulse*wa
            vb -= impulse*wb
            hit.j = f32(j)
        }
    }

    a.x, a.y = f32(pa[0]), f32(pa[1])
    b.x, b.y = f32(pb[0]), f32(pb[1])
    a.vx, a.vy = f32(va[0]), f32(va[1])
    b.vx, b.vy = f32(vb[0]), f32(vb[1])
    return hit
}
