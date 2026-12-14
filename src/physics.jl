const GRAVITY = 9.81
const SMOOTH_SPEED = 0.02
const HOLE_RADIUS = 0.054
const CAPTURE_SPEED = 1.6
const DEFAULT_MU = 0.065

struct Bump
    x::Float64
    y::Float64
    amplitude::Float64
    invwidth²::Float64
end

struct Green
    tilt_x::Float64
    tilt_y::Float64
    bumps::Vector{Bump}
    hills::Float64
end

"""
    random_green(; seed, hills = 1.0)

Make a reproducible 16 by 10 metre green. `hills` scales its Gaussian bumps
and hollows while preserving the underlying tilt.
"""
function random_green(; seed, hills = 1.0)
    rng = Xoshiro(seed)
    tilt() = 0.01 * (2rand(rng) - 1)
    tx, ty = tilt(), tilt()
    tilt_scale = max(1.0, hypot(tx, ty) / 0.01)
    bumps = [Bump(16rand(rng), 10rand(rng), 0.12 * (2rand(rng) - 1),
                  inv((1.5 + 1.5rand(rng))^2)) for _ in 1:rand(rng, 4:7)]
    Green(tx / tilt_scale, ty / tilt_scale, bumps, hills)
end

@inline function bump_height(b, dx, dy)
    b.amplitude * exp(-0.5 * b.invwidth² * (dx*dx + dy*dy))
end

function elevation(g, x, y)
    z = g.tilt_x*x + g.tilt_y*y
    for b in g.bumps
        z += g.hills * bump_height(b, x - b.x, y - b.y)
    end
    z
end

function gradient(g, x, y)
    gx, gy = g.tilt_x + zero(x), g.tilt_y + zero(y)
    for b in g.bumps
        dx, dy = x - b.x, y - b.y
        k = g.hills * b.invwidth² * bump_height(b, dx, dy)
        gx -= k*dx
        gy -= k*dy
    end
    gx, gy
end

function roll!(du, u, (green, mu), t)
    x, y, vx, vy = u
    gx, gy = gradient(green, x, y)
    drag = mu * GRAVITY / sqrt(vx*vx + vy*vy + SMOOTH_SPEED^2)
    du[1] = vx
    du[2] = vy
    du[3] = -GRAVITY*gx - drag*vx
    du[4] = -GRAVITY*gy - drag*vy
    nothing
end

"""
    putt(green, start, angle, speed; mu = 0.065, T = 15.0)

Roll from `start` in metres with angle in radians and speed in m/s.
Return the Tsit5 solution sampled every 0.02 s, with states `[x, y, vx, vy]`.
Angle and speed can carry ForwardDiff derivatives.
"""
function putt(green, start, angle, speed; mu = DEFAULT_MU, T = 15.0)
    sn, cs = sincos(angle)
    u = [start[1], start[2], speed*cs, speed*sn]
    problem = ODEProblem(roll!, u, (0.0, T), (green, mu))
    solve(problem, Tsit5(); reltol = 1e-6, abstol = 1e-8, saveat = 0.02)
end

function capture_time(traj, hole)
    radius² = HOLE_RADIUS^2
    x, y, vx, vy = first(traj.u)
    if hypot(x-hole[1], y-hole[2]) <= HOLE_RADIUS && hypot(vx, vy) < CAPTURE_SPEED
        return first(traj.t)
    end
    for i in 2:length(traj.u)
        a, b = traj.u[i-1], traj.u[i]
        dx, dy = b[1]-a[1], b[2]-a[2]
        rx, ry = a[1]-hole[1], a[2]-hole[2]
        len² = dx*dx + dy*dy
        # Intersect the sampled segment with the cup, then check speed inside it.
        center = iszero(len²) ? 0.0 : -(rx*dx + ry*dy) / len²
        s = clamp(center, 0, 1)
        (rx+s*dx)^2 + (ry+s*dy)^2 <= radius² || continue
        half = iszero(len²) ? Inf : sqrt(max(0, (radius² - (rx+center*dx)^2 -
                                                 (ry+center*dy)^2) / len²))
        lo, hi = max(0, center-half), min(1, center+half)
        dvx, dvy = b[3]-a[3], b[4]-a[4]
        dv² = dvx*dvx + dvy*dvy
        slow = iszero(dv²) ? lo : clamp(-(a[3]*dvx + a[4]*dvy)/dv², lo, hi)
        if hypot(a[3]+slow*dvx, a[4]+slow*dvy) < CAPTURE_SPEED
            return traj.t[i-1] + slow*(traj.t[i]-traj.t[i-1])
        end
    end
    nothing
end

"""
    holed(traj, hole)

Return whether the ball passes within 0.054 m of the cup at less than 1.6 m/s.
Position and velocity are interpolated between saved samples.
"""
holed(traj, hole) = !isnothing(capture_time(traj, hole))

"""
    find_putt(green, start, hole; mu = 0.065, maxiter = 25)

Aim straight at the cup, then adjust angle and speed with damped Newton steps
using ForwardDiff through the roll. Return each attempted shot with its
`angle`, `speed`, `trajectory`, final `miss_distance` in metres and `holed` flag.
"""
function find_putt(green, start, hole; mu = DEFAULT_MU, maxiter = 25)
    maxiter >= 1 || throw(ArgumentError("maxiter must allow an initial putt"))
    dx, dy = hole[1]-start[1], hole[2]-start[2]
    shot = [atan(dy, dx), sqrt(2 * mu * GRAVITY * hypot(dx, dy))]
    simulate(q) = putt(green, start, q[1], q[2]; mu)
    residual(traj) = traj.u[end][1:2] .- [hole[1], hole[2]]
    function attempt(q)
        trajectory = simulate(q)
        (; angle=q[1], speed=q[2], trajectory, miss_distance=norm(residual(trajectory)),
           holed=holed(trajectory, hole))
    end

    best = attempt(shot)
    attempts = [best]
    damping = 0.12
    while length(attempts) < maxiter && !attempts[end].holed && best.miss_distance >= 0.02
        J = ForwardDiff.jacobian(residual ∘ simulate, shot)
        normal = J' * J
        scale = Diagonal(max.(diag(normal), 1e-8))
        rhs = J' * residual(best.trajectory)
        while length(attempts) < maxiter
            step = (normal + damping * scale) \ rhs
            trial = shot - step
            trial[2] = max(0.0, trial[2])
            result = attempt(trial)
            push!(attempts, result)
            if result.holed || result.miss_distance < best.miss_distance
                shot, best = trial, result
                damping = max(1e-6, damping/2)
                break
            end
            damping *= 4
        end
    end
    attempts
end
