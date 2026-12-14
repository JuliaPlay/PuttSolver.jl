const DEMO_SEED = 184
const TEE = (2.0, 2.5)
const CUP = (13.5, 7.0)

function control_slider(panel, row, label, values, initial, format)
    heading = GridLayout(panel[row, 1])
    colsize!(heading, 1, Auto(false))
    Label(heading[1, 1], label; halign = :left)
    slider = Slider(panel[row+1, 1]; range = values, startvalue = initial)
    Label(heading[1, 2], lift(format, slider.value); halign = :right,
          color = PLAY.muted, fontsize = 14)
    slider
end

function make_controls(panel, mode)
    colsize!(panel, 1, Relative(1))
    play_section!(panel, 1, "Green")
    new_green = Button(panel[2, 1]; label = "New green", width = Relative(1))
    hills = control_slider(panel, 3, "Hills", 0:0.05:2, 1.0, x -> "$(round(x; digits=2))×")
    speed = control_slider(panel, 5, "Green speed", 0.12:-0.005:0.04, DEFAULT_MU,
                           x -> "μ = $(round(x; digits=3))")
    play_section!(panel, 7, "Putt")
    modes = GridLayout(panel[8, 1])
    function mode_button(col, value, label)
        color = lift(m -> m == value ? PLAY.green : PLAY.grid, mode)
        ink = lift(m -> m == value ? PLAY.bg : PLAY.text, mode)
        Button(modes[1, col]; label, buttoncolor = color, labelcolor = ink,
               width = Relative(1))
    end
    ball = mode_button(1, :ball, "Place ball")
    hole = mode_button(2, :hole, "Place hole")
    find = Button(panel[9, 1]; label = "Find the putt", width = Relative(1),
                  buttoncolor = PLAY.green, labelcolor = PLAY.bg, font = :bold)
    Label(panel[10, 1], "Each miss helps choose the next angle and speed.";
          word_wrap = true, tellwidth = false, halign = :left, justification = :left,
          color = PLAY.muted, fontsize = 15)
    rowgap!(panel, 9)
    rowgap!(panel, 6, 24)
    rowgap!(panel, 9, 14)
    colgap!(modes, 8)
    (; new_green, hills, speed, ball, hole, find)
end

function draw_green!(ax, green, start, hole, ball, ballsize)
    xs, ys = range(0, 16; length=181), range(0, 10; length=115)
    z = lift(g -> [elevation(g, x, y) for x in xs, y in ys], green)
    cmap = play_colormap(PLAY.green)
    heatmap!(ax, xs, ys, z; colormap=cgrad([cmap[0.025], cmap[0.31]]), interpolate=true)
    contour!(ax, xs, ys, z; levels=collect(-0.8:0.01:0.8),
             color=(PLAY.light, 0.20), linewidth=0.85)
    limits!(ax, 0, 16, 0, 10)
    for interaction in (:rectanglezoom, :scrollzoom, :dragpan, :limitreset)
        deregister_interaction!(ax, interaction)
    end
    lines!(ax, [Point2f(0.65,0.73), Point2f(0.65,0.63), Point2f(2.65,0.63),
                Point2f(2.65,0.73)]; color = PLAY.light, linewidth = 1.3)
    text!(ax, 1.65, 0.84; text="2 m", align=(:center,:bottom), fontsize=12, color=PLAY.light)
    translate!(scatter!(ax, start; markersize=10, color=PLAY.panel, strokewidth=1.5,
                        strokecolor=PLAY.light), 0, 0, 2)
    translate!(scatter!(ax, hole; markersize=16, color=PLAY.red, strokewidth=2,
                        strokecolor=PLAY.panel), 0, 0, 3)
    pole = lift(h -> [h, h + Vec2f(0,0.86)], hole)
    flag = lift(h -> [h + Vec2f(0,0.88), h + Vec2f(0.55,0.74), h + Vec2f(0,0.59)], hole)
    translate!(lines!(ax, pole; color=PLAY.red, linewidth=2.5), 0, 0, 4)
    translate!(poly!(ax, flag; color=PLAY.red), 0, 0, 4)
    translate!(scatter!(ax, ball; markersize=ballsize, color=PLAY.light), 0, 0, 5)
end

"""
    build_explorer(; seed, size = (1200, 720))

Build the interactive green without displaying it. Return `(; fig, state)`.
The state's `controls` expose the panel widgets. After a search, call
`PuttSolver.advance!(state)` once per frame until it returns false.
"""
function build_explorer(; seed = DEMO_SEED, size = (1200, 720))
    with_theme(juliaplay_theme(accent = PLAY.green)) do
        fig, ax, panel, status = play_figure("PuttSolver",
            "Watch a golf ball learn how to read a green."; accent = PLAY.green, size)
        colsize!(fig.layout, 2, Fixed(round(Int, size[1]/4)))
        start, hole = Observable(Point2f(TEE)), Observable(Point2f(CUP))
        green = Observable(random_green(; seed))
        ball, ballsize = Observable(start[]), Observable(13.0)
        mode = Observable(:ball)
        draw_green!(ax, green, start, hole, ball, ballsize)
        controls = make_controls(panel, mode)
        state = (; ax, status, green, seed=Ref(seed), start, hole, ball, ballsize,
                 mode, controls, strokes=NamedTuple[], frame=Ref(0), per_stroke=Ref(48))
        ready!(state)
        for (button, m) in ((controls.ball, :ball), (controls.hole, :hole))
            on(button.clicks) do _
                mode[] = m
                status[] = "Click on the green to place the $m."
            end
        end
        on(events(ax).mousebutton; priority = 2) do event
            if event.button == Mouse.left && event.action == Mouse.press && is_mouseinside(ax.scene)
                place!(state, mouseposition(ax.scene))
                return Consume(true)
            end
            Consume(false)
        end
        on(controls.new_green.clicks) do _
            state.seed[] += 1
            green[] = random_green(; seed=state.seed[], hills=controls.hills.value[])
            ready!(state)
        end
        on(controls.hills.value) do hills
            green[] = random_green(; seed=state.seed[], hills)
            ready!(state)
        end
        on(controls.speed.value) do _
            ready!(state)
        end
        on(controls.find.clicks) do _
            run_find!(state)
        end
        (; fig, state)
    end
end

function ready!(s)
    for stroke in s.strokes
        delete!(s.ax, stroke.line)
    end
    empty!(s.strokes)
    s.frame[] = 0
    s.ball[], s.ballsize[] = s.start[], 13.0
    s.status[] = "Click to place the $(s.mode[]), or find the putt."
end

function place!(s, p)
    0 <= p[1] <= 16 && 0 <= p[2] <= 10 || return
    target = s.mode[] == :ball ? s.start : s.hole
    target[] = Point2f(p)
    ready!(s)
end

function replay_points(a, hole)
    sol = a.trajectory
    if a.holed
        stop = searchsortedfirst(sol.t, capture_time(sol, hole)) - 1
    else
        x, y = sol.u[end]
        stop = findlast(u -> hypot(u[1]-x, u[2]-y) > 0.02, sol.u)
        stop = something(stop, 1)
    end
    points = [Point2f(sol.u[i][1], sol.u[i][2]) for i in 1:max(1, stop)]
    push!(points, a.holed ? Point2f(hole) : Point2f(sol.u[end][1:2]))
end

function result_message(a, index, start, hole)
    a.holed || return "attempt $index: missed by $(round(Int, 100 * a.miss_distance)) cm"
    direct = atan(hole[2]-start[2], hole[1]-start[1])
    delta = rad2deg(rem2pi(a.angle-direct, RoundNearest))
    side = delta >= 0 ? "left" : "right"
    "holed on attempt $index ($(round(a.speed; digits=2)) m/s, $(round(abs(delta); digits=1))° $side of the hole)"
end

function run_find!(s)
    ready!(s)
    start, hole = Tuple(Float64.(s.start[])), Tuple(Float64.(s.hole[]))
    attempts = find_putt(s.green[], start, hole; mu=s.controls.speed.value[])
    for (i, a) in enumerate(attempts)
        points = Observable(Point2f[])
        line = lines!(s.ax, points; color=a.holed ? PLAY.green : PLAY.light,
                      linewidth=a.holed ? 4 : 2)
        translate!(line, 0, 0, 1)
        push!(s.strokes, (; points, line, path=replay_points(a, hole), holed=a.holed,
                            message=result_message(a, i, start, hole)))
    end
    s.status[] = "attempt 1: aiming straight at the hole"
    attempts
end

function advance!(s)
    per = s.per_stroke[]
    s.frame[] >= length(s.strokes)*per && return false
    index, tick = divrem(s.frame[], per) .+ 1
    s.frame[] += 1
    stroke = s.strokes[index]
    if tick == 1
        for i in 1:index-1
            s.strokes[i].line.color = (PLAY.light, 0.74^(index-i))
        end
        s.status[] = index == 1 ? "attempt 1: aiming straight at the hole" : "attempt $index: adjusting the aim and speed"
    end
    roll_end = max(2, round(Int, 0.76 * per))
    fraction = min(1, (tick-1)/(roll_end-1))
    tip = 1 + round(Int, fraction*(length(stroke.path)-1))
    stroke.points[] = stroke.path[1:tip]
    s.ball[] = stroke.path[tip]
    s.ballsize[] = stroke.holed ? 13 * clamp(1 - (tick-roll_end)/(0.12 * per), 0, 1) : 13.0
    tick >= roll_end && (s.status[] = stroke.message)
    true
end

"""
    explore()

Open the putting green with the active interactive Makie backend and animate
each search until the window closes.
"""
function explore()
    fig, state = build_explorer()
    display(fig)
    while events(fig).window_open[]
        advance!(state)
        sleep(1/30)
    end
    nothing
end

"""
    demo(path = "demo.gif")

Record six seconds of putting on the demo green at 960 × 576 and 20 fps.
Activate a Makie backend before calling.
"""
function demo(path = "demo.gif")
    fig, state = build_explorer(; size=(960, 576))
    attempts = run_find!(state)
    state.per_stroke[] = div(110, length(attempts))
    mkpath(dirname(abspath(path)))
    record(fig, path, 1:120; framerate=20, px_per_unit=1) do frame
        frame > 4 && advance!(state)
    end
    path
end
