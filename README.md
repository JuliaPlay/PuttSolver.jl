![Four putts on a contoured green. Each roll adjusts the aim until the ball drops at the red flag.](assets/demo.gif)

PuttSolver is a little Julia golf simulation where the ball works out how to sink its own putt.

## Try it

```julia
]add https://github.com/JuliaPlay/PuttSolver.jl GLMakie
using GLMakie, PuttSolver
explore()
```

## What you're seeing

The pale ball starts by aiming straight at the red flag. The thin contour lines connect points at the same height, so you can follow the slope that pulls the ball off course. Each miss leaves a fading trail. The ball changes its aim and speed until a green trail leads into the cup. Click **Place ball** or **Place hole**, click a spot on the green, then press **Find the putt** to try your own.

## How it works

The green is a tilted plane with a handful of smooth Gaussian hills and hollows. The **Hills** slider changes their height. Gravity pulls the ball downhill, and rolling friction slows it down. Slide **Green speed** to the right to reduce friction and let the ball roll farther.

On small slopes, acceleration is `−g ∇h − μg v / √(|v|² + ε²)`. Smoothing friction over the last 0.02 m/s keeps the roll differentiable near rest. Tsit5 integrates position and velocity for 15 seconds. The first shot uses the speed that would reach the hole on level ground.

ForwardDiff follows the whole solve to measure how the final position changes with launch angle and speed. A Levenberg–Marquardt step uses those two sensitivities to correct the miss. A correction that makes the miss worse gets another try with more damping. The ball drops if it comes within 5.4 cm of the cup at less than 1.6 m/s, even if its predicted stopping point lies beyond the hole.

On the demo green (seed `184`), the first ball stops 4.62 m from the cup and the fourth putt drops. Once Julia has warmed up, one roll takes about a tenth of a millisecond and the whole four-putt search takes under a millisecond.

## Built with

- [OrdinaryDiffEqTsit5](https://docs.sciml.ai/OrdinaryDiffEq/stable/explicit/Tsit5/) integrates the roll.
- [ForwardDiff](https://juliadiff.org/ForwardDiff.jl/stable/) differentiates the stopping point.
- [Makie](https://docs.makie.org/stable/) draws the green and handles clicks. Use GLMakie for the window or CairoMakie to record the clip with `demo()`.

## Play with the code

- Calibrate the green-speed slider in stimpmeter feet using the distance a ball rolls after leaving the ramp.
- Add a crosswind to the acceleration and see how far upwind the ball learns to aim.
- Make a trick-shot green with a wall that the ball can bank off on its way to the cup.

Look for a [good first issue](https://github.com/JuliaPlay/PuttSolver.jl/labels/good%20first%20issue) to get started.

## Where to go next

- [SciMLSensitivity.jl](https://github.com/SciML/SciMLSensitivity.jl) differentiates through ODE solves with many parameters, where forward-mode ForwardDiff gets slow.
- [Enzyme.jl](https://github.com/EnzymeAD/Enzyme.jl) does reverse-mode differentiation of ordinary Julia code.
- [OrdinaryDiffEq.jl](https://github.com/SciML/OrdinaryDiffEq.jl) has many more solvers than Tsit5, including ones for stiff problems.
